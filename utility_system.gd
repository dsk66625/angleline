class_name UtilitySystem
extends Node3D

## Server-authoritative Flashbang, Smoke Grenade, and C4 world visuals,
## deterministic 128 Hz bounce physics, smoke sightline occlusion,
## CS2-calibrated flashbang blind math, and procedural 48 kHz SFX.

enum { KIND_FLASH = 0, KIND_SMOKE = 1 }

const TICK := 1.0 / 128.0
const GRAVITY := 14.2
const NADE_RADIUS := 0.075
const FLASH_FUSE_TICKS := 198        # 1.55 s
const SMOKE_REST_TICKS := 18         # ~0.14 s settled on ground
const SMOKE_MAX_FLIGHT_TICKS := 480  # 3.75 s failsafe
const SMOKE_BLOOM_TICKS := 54        # 0.42 s expansion
const SMOKE_HOLD_TICKS := 2304       # 18.0 s full cover
const SMOKE_FADE_TICKS := 192        # 1.50 s dissipation
const SMOKE_TOTAL_TICKS := SMOKE_HOLD_TICKS + SMOKE_FADE_TICKS
const SMOKE_RADIUS := 4.1
const SMOKE_HEIGHT_OFFSET := 1.35

# 28-puff dense overlapping tactical plume (unit sphere offsets + puff scale + vertical shade).
const SMOKE_PUFFS := [
	[Vector3(0.0, 0.08, 0.0), 0.60, 0.90],
	[Vector3(0.44, -0.08, 0.14), 0.54, 0.94],
	[Vector3(-0.44, -0.08, -0.12), 0.54, 0.94],
	[Vector3(0.14, -0.08, 0.44), 0.54, 0.92],
	[Vector3(-0.16, -0.08, -0.44), 0.54, 0.92],
	[Vector3(0.35, -0.04, -0.35), 0.50, 0.95],
	[Vector3(-0.35, -0.04, 0.35), 0.50, 0.95],
	[Vector3(0.32, 0.24, 0.24), 0.48, 1.00],
	[Vector3(-0.32, 0.24, -0.24), 0.48, 1.00],
	[Vector3(0.24, 0.24, -0.32), 0.48, 0.98],
	[Vector3(-0.24, 0.24, 0.32), 0.48, 0.98],
	[Vector3(0.0, 0.38, 0.0), 0.52, 1.04],
	[Vector3(0.58, -0.16, -0.10), 0.46, 0.88],
	[Vector3(-0.58, -0.16, 0.10), 0.46, 0.88],
	[Vector3(0.08, -0.16, 0.58), 0.46, 0.88],
	[Vector3(-0.08, -0.16, -0.58), 0.46, 0.88],
	[Vector3(0.44, 0.12, -0.44), 0.44, 0.96],
	[Vector3(-0.44, 0.12, 0.44), 0.44, 0.96],
	[Vector3(0.0, -0.18, 0.0), 0.58, 0.84],
	[Vector3(0.52, 0.06, 0.34), 0.42, 0.94],
	[Vector3(-0.52, 0.06, -0.34), 0.42, 0.94],
	[Vector3(-0.34, 0.06, 0.52), 0.42, 0.94],
	[Vector3(0.34, 0.06, -0.52), 0.42, 0.94],
	[Vector3(0.18, 0.44, 0.16), 0.38, 1.03],
	[Vector3(-0.18, 0.44, -0.16), 0.38, 1.03],
	[Vector3(-0.18, 0.42, 0.20), 0.36, 1.01],
	[Vector3(0.20, 0.42, -0.18), 0.36, 1.01],
	[Vector3(0.0, 0.20, 0.38), 0.42, 0.97],
]

var projectiles: Array[Dictionary] = []
var smokes: Array[Dictionary] = []
var sounds: Dictionary = {}

var _next_id := 1
var _nade_nodes: Dictionary = {}   # id -> Node3D
var _smoke_nodes: Dictionary = {}  # id -> {"node": MultiMeshInstance3D, "mat": StandardMaterial3D}
var _pops: Array[Dictionary] = []  # temporary flash/explosion spheres
var _c4_prop: Node3D
var _c4_led_mat: StandardMaterial3D
var _c4_light: OmniLight3D
var _c4_beep_timer := 0.0
var _c4_led_flash := 0.0

var _puff_mesh: SphereMesh
var _smoke_shader: Shader
var _flash_body_mesh: CylinderMesh
var _smoke_body_mesh: CylinderMesh
var _band_mesh: CylinderMesh
var _mat_flash: StandardMaterial3D
var _mat_flash_band: StandardMaterial3D
var _mat_smoke_can: StandardMaterial3D
var _mat_smoke_band: StandardMaterial3D
var _pop_mesh: SphereMesh


func _ready() -> void:
	_build_shared_assets()
	_build_c4_prop()
	_build_sounds()


func _build_shared_assets() -> void:
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = SMOKE_RADIUS
	_puff_mesh.height = SMOKE_RADIUS * 2.0
	_puff_mesh.radial_segments = 18
	_puff_mesh.rings = 12

	_smoke_shader = Shader.new()
	_smoke_shader.code = """
		shader_type spatial;
		render_mode unshaded, cull_back, depth_draw_opaque;
		uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
		uniform vec3 cloud_center = vec3(0.0);
		varying vec3 v_world;
		varying vec3 v_wnorm;

		float billow(vec3 p) {
			float n1 = sin(p.x * 1.15 + p.z * 0.85) * cos(p.y * 1.35 - p.x * 0.65);
			float n2 = sin(p.z * 2.35 - p.y * 1.90 + p.x * 1.10) * 0.5;
			float n3 = cos(p.x * 3.80 + p.y * 3.10 - p.z * 2.75) * 0.25;
			return (n1 + n2 + n3) * 0.55;
		}

		void vertex() {
			vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float w = billow(wpos * 0.55 + vec3(0.0, -TIME * 0.35, 0.0));
			VERTEX += NORMAL * (w * 0.22);
			v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		}

		void fragment() {
			vec3 rel = (v_world - cloud_center) / 4.2;
			float h = clamp(rel.y * 0.55 + 0.52, 0.0, 1.0);
			float radial = clamp(length(rel.xz), 0.0, 1.2);
			float n = billow(v_world * 0.82 + vec3(TIME * 0.14, -TIME * 0.28, TIME * 0.10));
			float n_fine = billow(v_world * 2.15 + vec3(-TIME * 0.22, -TIME * 0.42, 0.0));
			// Smooth cloud-wide sun direction (not per-sphere hard Lambert!) so puffs merge seamlessly.
			vec3 sun_dir = normalize(vec3(0.45, 0.78, 0.42));
			vec3 macro_n = normalize(mix(normalize(rel + vec3(0.0, 0.25, 0.0)), v_wnorm, 0.28));
			float lit = clamp(dot(macro_n, sun_dir) * 0.5 + 0.5, 0.0, 1.0);
			float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 1.6);
			vec3 shadow_col = vec3(0.50, 0.52, 0.53);
			vec3 mid_col = vec3(0.69, 0.70, 0.68);
			vec3 top_col = vec3(0.84, 0.83, 0.79);
			vec3 col = mix(shadow_col, mid_col, clamp(h * 0.8 + lit * 0.35, 0.0, 1.0));
			col = mix(col, top_col, smoothstep(0.42, 0.96, lit * 0.65 + h * 0.45));
			col += vec3(0.065, 0.062, 0.056) * n + vec3(0.032) * n_fine;
			col = mix(col, top_col * 0.96, fresnel * 0.22 * (0.4 + 0.6 * radial));
			ALBEDO = col * COLOR.rgb;
			if (fade_alpha < 0.995) {
				ALPHA = clamp(fade_alpha * (1.0 - fresnel * 0.35), 0.0, 1.0);
			}
		}
	"""

	_flash_body_mesh = CylinderMesh.new()
	_flash_body_mesh.top_radius = 0.042
	_flash_body_mesh.bottom_radius = 0.042
	_flash_body_mesh.height = 0.15
	_flash_body_mesh.radial_segments = 12

	_smoke_body_mesh = CylinderMesh.new()
	_smoke_body_mesh.top_radius = 0.048
	_smoke_body_mesh.bottom_radius = 0.048
	_smoke_body_mesh.height = 0.17
	_smoke_body_mesh.radial_segments = 12

	_band_mesh = CylinderMesh.new()
	_band_mesh.top_radius = 0.050
	_band_mesh.bottom_radius = 0.050
	_band_mesh.height = 0.036
	_band_mesh.radial_segments = 12

	_mat_flash = StandardMaterial3D.new()
	_mat_flash.albedo_color = Color("#545c63")
	_mat_flash.roughness = 0.45
	_mat_flash_band = StandardMaterial3D.new()
	_mat_flash_band.albedo_color = Color("#58d1f0")
	_mat_flash_band.emission_enabled = true
	_mat_flash_band.emission = Color("#3eb4d6")
	_mat_flash_band.emission_energy_multiplier = 0.45

	_mat_smoke_can = StandardMaterial3D.new()
	_mat_smoke_can.albedo_color = Color("#4d5a47")
	_mat_smoke_can.roughness = 0.65
	_mat_smoke_band = StandardMaterial3D.new()
	_mat_smoke_band.albedo_color = Color("#e3e7e3")
	_mat_smoke_band.roughness = 0.55

	_pop_mesh = SphereMesh.new()
	_pop_mesh.radius = 1.0
	_pop_mesh.height = 2.0
	_pop_mesh.radial_segments = 14
	_pop_mesh.rings = 8


func _build_c4_prop() -> void:
	_c4_prop = Node3D.new()
	_c4_prop.name = "WorldC4"
	var block_mat := StandardMaterial3D.new()
	block_mat.albedo_color = Color("#7c7258")
	block_mat.roughness = 0.82
	var strap_mat := StandardMaterial3D.new()
	strap_mat.albedo_color = Color("#2c3336")
	strap_mat.roughness = 0.72
	var lcd_mat := StandardMaterial3D.new()
	lcd_mat.albedo_color = Color("#88bd7e")
	lcd_mat.emission_enabled = true
	lcd_mat.emission = Color("#6ba862")
	lcd_mat.emission_energy_multiplier = 0.5
	_c4_led_mat = StandardMaterial3D.new()
	_c4_led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_c4_led_mat.albedo_color = Color("#ff3b30")

	_add_box(_c4_prop, Vector3(0.28, 0.10, 0.19), Vector3(0, 0.05, 0), block_mat)
	_add_box(_c4_prop, Vector3(0.036, 0.106, 0.196), Vector3(-0.08, 0.05, 0), strap_mat)
	_add_box(_c4_prop, Vector3(0.036, 0.106, 0.196), Vector3(0.08, 0.05, 0), strap_mat)
	_add_box(_c4_prop, Vector3(0.13, 0.025, 0.11), Vector3(0, 0.105, 0), strap_mat)
	_add_box(_c4_prop, Vector3(0.10, 0.008, 0.034), Vector3(0, 0.120, -0.022), lcd_mat)
	_add_box(_c4_prop, Vector3(0.032, 0.026, 0.032), Vector3(0.046, 0.126, -0.038), _c4_led_mat)
	_c4_light = OmniLight3D.new()
	_c4_light.position = Vector3(0.046, 0.24, -0.038)
	_c4_light.light_color = Color("#ff3428")
	_c4_light.omni_range = 2.0
	_c4_light.light_energy = 0.0
	_c4_light.shadow_enabled = false
	_c4_prop.add_child(_c4_light)
	_c4_prop.hide()
	add_child(_c4_prop)


func _add_box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func clear_all() -> void:
	projectiles.clear()
	smokes.clear()
	for id in _nade_nodes.keys():
		var node: Node3D = _nade_nodes[id]
		if is_instance_valid(node):
			remove_child(node)
			node.free()
	_nade_nodes.clear()
	for id in _smoke_nodes.keys():
		var entry: Dictionary = _smoke_nodes[id]
		var node: Node3D = entry["node"]
		if is_instance_valid(node):
			remove_child(node)
			node.free()
	_smoke_nodes.clear()
	for pop in _pops:
		var node: Node3D = pop["node"]
		if is_instance_valid(node):
			remove_child(node)
			node.free()
	_pops.clear()
	if is_instance_valid(_c4_prop):
		_c4_prop.hide()
	_c4_beep_timer = 0.0
	_c4_led_flash = 0.0


func spawn_grenade(kind: int, owner_id: int, origin: Vector3, velocity: Vector3) -> int:
	var id := _next_id
	_next_id += 1
	projectiles.append({
		"id": id,
		"kind": kind,
		"owner_id": owner_id,
		"pos": origin,
		"vel": velocity,
		"ticks": 0,
		"rest_ticks": 0,
		"bounces": 0,
	})
	_ensure_nade_visual(id, kind, origin)
	return id


func _ensure_nade_visual(id: int, kind: int, pos: Vector3) -> Node3D:
	if _nade_nodes.has(id) and is_instance_valid(_nade_nodes[id]):
		return _nade_nodes[id]
	var root := Node3D.new()
	var can := MeshInstance3D.new()
	can.mesh = _smoke_body_mesh if kind == KIND_SMOKE else _flash_body_mesh
	can.material_override = _mat_smoke_can if kind == KIND_SMOKE else _mat_flash
	can.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(can)
	var band := MeshInstance3D.new()
	band.mesh = _band_mesh
	band.material_override = _mat_smoke_band if kind == KIND_SMOKE else _mat_flash_band
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(band)
	root.position = pos
	add_child(root)
	_nade_nodes[id] = root
	return root


func _remove_nade_visual(id: int) -> void:
	if _nade_nodes.has(id):
		var node: Node3D = _nade_nodes[id]
		_nade_nodes.erase(id)
		if is_instance_valid(node):
			remove_child(node)
			node.free()


func _ensure_smoke_visual(id: int, pos: Vector3) -> Dictionary:
	if _smoke_nodes.has(id):
		return _smoke_nodes[id]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _puff_mesh
	mm.instance_count = SMOKE_PUFFS.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 4871 + 91
	var yaw := rng.randf_range(0.0, TAU)
	var spin := Basis(Vector3.UP, yaw)
	for i in SMOKE_PUFFS.size():
		var spec: Array = SMOKE_PUFFS[i]
		var offset: Vector3 = spin * (spec[0] as Vector3) * SMOKE_RADIUS
		var scale_f: float = float(spec[1])
		var shade: float = float(spec[2])
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_f), offset))
		# Subtle warm desert-grey per-puff tint modulation.
		var shade_mix := lerpf(0.92, 1.03, clampf((shade - 0.82) / 0.22, 0.0, 1.0))
		var col := Color(shade_mix, shade_mix, shade_mix * 0.99, 1.0)
		mm.set_instance_color(i, col)
	var mat := ShaderMaterial.new()
	mat.shader = _smoke_shader
	mat.set_shader_parameter("fade_alpha", 1.0)
	mat.set_shader_parameter("cloud_center", pos)
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	inst.scale = Vector3.ONE * 0.15
	add_child(inst)
	var entry := {"node": inst, "mat": mat}
	_smoke_nodes[id] = entry
	return entry


func _remove_smoke_visual(id: int) -> void:
	if _smoke_nodes.has(id):
		var entry: Dictionary = _smoke_nodes[id]
		_smoke_nodes.erase(id)
		var node: Node3D = entry["node"]
		if is_instance_valid(node):
			remove_child(node)
			node.free()


func spawn_pop_effect(pos: Vector3, is_explosion: bool = false) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.62, 0.22, 0.85) if is_explosion else Color(1.0, 0.99, 0.94, 0.92)
	var inst := MeshInstance3D.new()
	inst.mesh = _pop_mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	inst.scale = Vector3.ONE * (0.8 if is_explosion else 0.35)
	add_child(inst)
	_pops.append({
		"node": inst,
		"mat": mat,
		"age": 0.0,
		"dur": 0.65 if is_explosion else 0.18,
		"max_radius": 9.5 if is_explosion else 1.5,
	})


## Advance authoritative grenade physics and smoke cloud timers (128 Hz).
## Returns list of events: {"type": "bounce" | "flash" | "smoke", "pos": Vector3, "owner_id": int}
func step_authoritative(space: PhysicsDirectSpaceState3D) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		p["ticks"] = int(p["ticks"]) + 1
		var vel: Vector3 = p["vel"]
		vel.y -= GRAVITY * TICK
		var pos: Vector3 = p["pos"]
		var step_vec := vel * TICK
		var step_len := step_vec.length()
		var ray_end := pos + step_vec + (step_vec / step_len * NADE_RADIUS if step_len > 0.0001 else Vector3.DOWN * NADE_RADIUS)
		var query := PhysicsRayQueryParameters3D.create(pos, ray_end, 1)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var normal: Vector3 = hit["normal"]
			var impact_pos: Vector3 = hit["position"] + normal * NADE_RADIUS
			var vn := vel.dot(normal)
			var tangent := vel - normal * vn
			if vn < -1.2:
				events.append({"type": "bounce", "pos": impact_pos, "owner_id": int(p["owner_id"])})
			var bounce_scale := 0.42 if normal.y > 0.6 else 0.56
			var friction := 0.72 if normal.y > 0.6 else 0.88
			vel = tangent * friction - normal * minf(0.0, vn) * bounce_scale
			if normal.y > 0.6 and vel.y < 0.65:
				vel.y = 0.0
			pos = impact_pos
			p["bounces"] = int(p["bounces"]) + 1
		else:
			pos += step_vec
		# Floor contact stability so settled grenades roll smoothly instead of micro-hopping.
		if vel.y <= 0.1:
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * (NADE_RADIUS + 0.025), 1))
			if not floor_hit.is_empty() and (floor_hit["normal"] as Vector3).y > 0.6:
				pos.y = maxf(pos.y, (floor_hit["position"] as Vector3).y + NADE_RADIUS)
				if vel.y < 0.0:
					vel.y = 0.0
				vel.x *= 0.96
				vel.z *= 0.96
				if int(p["bounces"]) == 0:
					p["bounces"] = 1
		p["pos"] = pos
		p["vel"] = vel

		var speed := vel.length()
		if speed < 0.75 and int(p["bounces"]) > 0:
			p["rest_ticks"] = int(p["rest_ticks"]) + 1
		else:
			p["rest_ticks"] = 0

		var node := _ensure_nade_visual(int(p["id"]), int(p["kind"]), pos)
		node.position = pos
		if speed > 0.4:
			node.rotate_x(TICK * 9.0)
			node.rotate_z(TICK * 6.5)

		var detonate := false
		if int(p["kind"]) == KIND_FLASH:
			detonate = int(p["ticks"]) >= FLASH_FUSE_TICKS
		else:
			detonate = int(p["rest_ticks"]) >= SMOKE_REST_TICKS or int(p["ticks"]) >= SMOKE_MAX_FLIGHT_TICKS

		if detonate:
			var pid := int(p["id"])
			var kind := int(p["kind"])
			var owner_id := int(p["owner_id"])
			projectiles.remove_at(i)
			_remove_nade_visual(pid)
			if kind == KIND_FLASH:
				spawn_pop_effect(pos, false)
				events.append({"type": "flash", "pos": pos, "owner_id": owner_id})
			else:
				var center := pos + Vector3.UP * SMOKE_HEIGHT_OFFSET
				var smoke_id := _next_id
				_next_id += 1
				smokes.append({"id": smoke_id, "pos": center, "ticks": 0})
				_ensure_smoke_visual(smoke_id, center)
				events.append({"type": "smoke", "pos": center, "owner_id": owner_id})

	for i in range(smokes.size() - 1, -1, -1):
		var s: Dictionary = smokes[i]
		s["ticks"] = int(s["ticks"]) + 1
		if int(s["ticks"]) >= SMOKE_TOTAL_TICKS:
			_remove_smoke_visual(int(s["id"]))
			smokes.remove_at(i)
		else:
			_update_smoke_visual(s)

	return events


func _update_smoke_visual(s: Dictionary) -> void:
	var entry := _ensure_smoke_visual(int(s["id"]), s["pos"])
	var inst: MultiMeshInstance3D = entry["node"]
	var mat: ShaderMaterial = entry["mat"]
	inst.position = s["pos"]
	mat.set_shader_parameter("cloud_center", s["pos"])
	var ticks := int(s["ticks"])
	if ticks < SMOKE_BLOOM_TICKS:
		var u := clampf(float(ticks) / float(SMOKE_BLOOM_TICKS), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - u, 3.0)
		inst.scale = Vector3.ONE * lerpf(0.15, 1.0, eased)
		mat.set_shader_parameter("fade_alpha", 1.0)
	elif ticks <= SMOKE_HOLD_TICKS:
		inst.scale = Vector3.ONE
		mat.set_shader_parameter("fade_alpha", 1.0)
	else:
		var u := clampf(float(ticks - SMOKE_HOLD_TICKS) / float(SMOKE_FADE_TICKS), 0.0, 1.0)
		inst.scale = Vector3.ONE * lerpf(1.0, 1.12, u)
		mat.set_shader_parameter("fade_alpha", 1.0 - u)


## Visual tick for pop flashes and C4 LED/beep cadence. Returns true on a C4 beep pulse.
func tick_visuals(dt: float, bomb_state: Dictionary) -> bool:
	for i in range(_pops.size() - 1, -1, -1):
		var pop: Dictionary = _pops[i]
		pop["age"] = float(pop["age"]) + dt
		var u := clampf(float(pop["age"]) / float(pop["dur"]), 0.0, 1.0)
		var inst: MeshInstance3D = pop["node"]
		var mat: StandardMaterial3D = pop["mat"]
		if u >= 1.0:
			if is_instance_valid(inst):
				remove_child(inst)
				inst.free()
			_pops.remove_at(i)
		else:
			var rad := lerpf(0.35, float(pop["max_radius"]), 1.0 - pow(1.0 - u, 2.0))
			inst.scale = Vector3.ONE * rad
			mat.albedo_color.a = (1.0 - u) * 0.85

	var bstate: String = bomb_state.get("state", "none")
	var show_prop := bstate in ["dropped", "planted"]
	_c4_prop.visible = show_prop
	if not show_prop:
		_c4_beep_timer = 0.0
		_c4_led_flash = 0.0
		_c4_light.light_energy = 0.0
		return false
	_c4_prop.position = bomb_state.get("pos", Vector3.ZERO)
	if bstate == "dropped":
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
		_c4_led_mat.albedo_color = Color("#7a1c16").lerp(Color("#ff4c3d"), pulse)
		_c4_light.light_energy = 0.35 * pulse
		return false
	# Planted C4 accelerating beep cadence (1.0 s at 40 s -> 0.14 s at final 3 s).
	var fuse_s := float(int(bomb_state.get("fuse_ticks", 0))) * TICK
	var interval := clampf(0.14 + (fuse_s / 40.0) * 0.86, 0.14, 1.0)
	_c4_beep_timer -= dt
	var beeped := false
	if _c4_beep_timer <= 0.0:
		_c4_beep_timer = interval
		_c4_led_flash = 0.16
		beeped = true
	_c4_led_flash = maxf(0.0, _c4_led_flash - dt)
	var lit := _c4_led_flash > 0.0
	_c4_led_mat.albedo_color = Color("#ff4638") if lit else Color("#521512")
	_c4_light.light_energy = 2.4 if lit else 0.0
	return beeped


func ray_blocked_by_smoke(from: Vector3, to: Vector3) -> bool:
	var seg := to - from
	var seg_len_sq := seg.length_squared()
	if seg_len_sq < 0.0001:
		return false
	for s: Dictionary in smokes:
		var ticks := int(s["ticks"])
		if ticks < 24 or ticks > SMOKE_HOLD_TICKS + 96:
			continue
		var center: Vector3 = s["pos"]
		var r := SMOKE_RADIUS * 0.90
		var t := clampf((center - from).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest := from + seg * t
		if closest.distance_squared_to(center) <= r * r:
			return true
	return false


func smoke_density_at(point: Vector3) -> float:
	var best := 0.0
	for s: Dictionary in smokes:
		var ticks := int(s["ticks"])
		if ticks < 16 or ticks >= SMOKE_TOTAL_TICKS:
			continue
		var life_weight := 1.0
		if ticks < SMOKE_BLOOM_TICKS:
			life_weight = clampf(float(ticks) / float(SMOKE_BLOOM_TICKS), 0.0, 1.0)
		elif ticks > SMOKE_HOLD_TICKS:
			life_weight = 1.0 - clampf(float(ticks - SMOKE_HOLD_TICKS) / float(SMOKE_FADE_TICKS), 0.0, 1.0)
		var dist := point.distance_to(s["pos"])
		if dist < SMOKE_RADIUS * 1.05:
			var radial := 1.0 - smoothstep(SMOKE_RADIUS * 0.72, SMOKE_RADIUS * 1.05, dist)
			best = maxf(best, radial * life_weight * 0.94)
	return best


func compute_flash_blind(space: PhysicsDirectSpaceState3D, flash_pos: Vector3, eye_pos: Vector3, look_dir: Vector3) -> Dictionary:
	var dist := flash_pos.distance_to(eye_pos)
	if dist > 38.0:
		return {"full": 0.0, "fade": 0.0, "total": 0.0}
	var origin := flash_pos + Vector3.UP * 0.08
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, eye_pos, 1)).is_empty():
		return {"full": 0.0, "fade": 0.0, "total": 0.0}
	if ray_blocked_by_smoke(origin, eye_pos):
		return {"full": 0.0, "fade": 0.0, "total": 0.0}
	var to_flash := (origin - eye_pos).normalized()
	var dot := look_dir.normalized().dot(to_flash)
	var dist_scale := clampf(1.0 - maxf(0.0, dist - 12.0) / 26.0, 0.25, 1.0)
	var full_s := 0.0
	var fade_s := 0.0
	if dot >= 0.55:
		full_s = 2.6 * dist_scale
		fade_s = 1.4 * dist_scale
	elif dot >= 0.0:
		full_s = 0.8 * dist_scale
		fade_s = 1.2 * dist_scale
	else:
		full_s = 0.0
		fade_s = 0.45 * dist_scale
	return {"full": full_s, "fade": fade_s, "total": full_s + fade_s}


func network_state() -> Dictionary:
	var nades := []
	for p: Dictionary in projectiles:
		nades.append([int(p["id"]), int(p["kind"]), p["pos"], p["vel"]])
	var sm := []
	for s: Dictionary in smokes:
		sm.append([int(s["id"]), s["pos"], int(s["ticks"])])
	return {"n": nades, "s": sm}


func restore_network_state(data: Dictionary) -> void:
	var seen_n := {}
	projectiles.clear()
	for entry: Array in data.get("n", []):
		if entry.size() < 4:
			continue
		var id := int(entry[0])
		var kind := int(entry[1])
		var pos: Vector3 = entry[2]
		var vel: Vector3 = entry[3]
		seen_n[id] = true
		projectiles.append({"id": id, "kind": kind, "pos": pos, "vel": vel})
		var node := _ensure_nade_visual(id, kind, pos)
		node.position = pos
		if vel.length_squared() > 0.16:
			node.rotate_x(0.18)
			node.rotate_z(0.12)
	for existing_id in _nade_nodes.keys().duplicate():
		if not seen_n.has(existing_id):
			_remove_nade_visual(existing_id)

	var seen_s := {}
	smokes.clear()
	for entry: Array in data.get("s", []):
		if entry.size() < 3:
			continue
		var id := int(entry[0])
		var pos: Vector3 = entry[1]
		var ticks := int(entry[2])
		seen_s[id] = true
		var rec := {"id": id, "pos": pos, "ticks": ticks}
		smokes.append(rec)
		_update_smoke_visual(rec)
	for existing_id in _smoke_nodes.keys().duplicate():
		if not seen_s.has(existing_id):
			_remove_smoke_visual(existing_id)


func _build_sounds() -> void:
	sounds["flash_bang"] = _synth_flash_bang()
	sounds["flash_ring"] = _synth_flash_ring()
	sounds["smoke_pop"] = _synth_smoke_pop()
	sounds["nade_bounce"] = _synth_nade_bounce()
	sounds["c4_beep"] = _synth_tone(2920.0, 0.085, 0.42)
	sounds["c4_plant"] = _synth_c4_plant()
	sounds["c4_defuse"] = _synth_c4_defuse()
	sounds["c4_explode"] = _synth_c4_explode()


func _make_wav(samples: PackedFloat32Array, rate: int = 48000) -> AudioStreamWAV:
	var n := samples.size()
	var buf := PackedByteArray()
	buf.resize(n * 4) # Stereo 16-bit PCM
	for i in n:
		var s := roundi(clampf(samples[i], -0.92, 0.92) * 32767.0)
		if i >= n - 4:
			s = 0
		buf.encode_s16(i * 4, s)
		buf.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = buf
	return wav


func _synth_flash_bang() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.55)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4101
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var env := exp(-t * 14.0) * minf(1.0, t * 1800.0)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.32)
		var crack := sin(TAU * 190.0 * t * exp(-t * 12.0)) * exp(-t * 28.0) * 0.65
		out[i] = (noise * 0.55 + lp * 0.45) * env * 0.82 + crack * 0.45
	return _make_wav(out, rate)


func _synth_flash_ring() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 2.1)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(rate)
		var fade_in := minf(1.0, t / 0.04)
		var fade_out := pow(maxf(0.0, 1.0 - t / 2.1), 1.8)
		out[i] = (sin(TAU * 4320.0 * t) * 0.7 + sin(TAU * 4355.0 * t) * 0.3) * 0.14 * fade_in * fade_out
	return _make_wav(out, rate)


func _synth_smoke_pop() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 1.25)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5207
	var lp := 0.0
	var lp2 := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.18)
		lp2 = lerpf(lp2, lp, 0.10)
		var hiss := (lp - lp2) * 1.65
		var pop := sin(TAU * 135.0 * t) * exp(-t * 42.0) * 0.55
		var hiss_env := minf(1.0, t / 0.05) * exp(-t * 2.4) * clampf((1.25 - t) / 0.12, 0.0, 1.0)
		out[i] = pop + hiss * hiss_env * 0.55
	return _make_wav(out, rate)


func _synth_nade_bounce() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.14)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6311
	for i in count:
		var t := float(i) / float(rate)
		var env := exp(-t * 36.0) * minf(1.0, t * 2000.0)
		var metallic := sin(TAU * 1120.0 * t) * 0.5 + sin(TAU * 1790.0 * t) * 0.35 + rng.randf_range(-0.2, 0.2)
		out[i] = metallic * env * 0.48
	return _make_wav(out, rate)


func _synth_tone(freq: float, dur: float, gain: float) -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(rate)
		var env := minf(1.0, t / 0.004) * minf(1.0, (dur - t) / 0.012)
		out[i] = (sin(TAU * freq * t) * 0.8 + sin(TAU * freq * 2.0 * t) * 0.2) * gain * env
	return _make_wav(out, rate)


func _synth_c4_plant() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.24)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(rate)
		var beep1 := 1.0 if t < 0.055 else 0.0
		var beep2 := 1.0 if (t > 0.11 and t < 0.17) else 0.0
		var env := beep1 * minf(1.0, t / 0.004) + beep2 * minf(1.0, (t - 0.11) / 0.004)
		var freq := 2150.0 if beep1 > 0.0 else 2580.0
		out[i] = sin(TAU * freq * t) * env * 0.34
	return _make_wav(out, rate)


func _synth_c4_defuse() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.18)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(rate)
		var env := exp(-t * 28.0) * minf(1.0, t * 2400.0)
		out[i] = (sin(TAU * 1450.0 * t) * 0.55 + sin(TAU * 2380.0 * t) * 0.45) * env * 0.42
	return _make_wav(out, rate)


func _synth_c4_explode() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 1.75)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.09)
		var sub := sin(TAU * lerpf(85.0, 28.0, minf(1.0, t / 0.8)) * t) * exp(-t * 3.0)
		var env := minf(1.0, t / 0.006) * exp(-t * 2.1) * clampf((1.75 - t) / 0.15, 0.0, 1.0)
		out[i] = clampf((lp * 1.45 + sub * 0.65) * env * 0.85, -0.90, 0.90)
	return _make_wav(out, rate)
