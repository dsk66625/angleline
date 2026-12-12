class_name Dust2World
extends TrialWorld

## Dust2 — 1:1 scale recreation of the latest CS2 Dust2 layout built entirely
## from original procedural Godot geometry and procedural materials (zero Valve
## assets). Uses Source Hammer units (1 u = 0.0254 m) converted via _su():
##   Godot +X = Source +X (East: B -> Mid -> Long A)
##   Godot +Y = Source +Z (Up)
##   Godot -Z = Source +Y (North: T Spawn -> CT Spawn / A / B)
##
## Key modern CS2 Dust2 features included:
##   - T Spawn north blocking wall preventing direct spawn-to-mid-doors sightline
##   - Mid Doors angled double doors with narrow central sniper peek gap
##   - Xbox in Lower Mid (crouch-jumpable onto Catwalk; crouched head peek from Short)
##   - July 2024 CS2 CT-to-Short solo self-boost crate stack at Elevator
##   - Crouch-jumpable B Window with exterior CT-Mid scaffolding ramp
##   - Full Upper & Lower B Tunnels with L-shaped staircase into Lower Mid
##   - Long Doors (Bedroom), Blue Container, Pit, Pit Plat, Long Car, A Ramp, Goose

const MAP_ID := "DUST2"
const MAP_NAME := "Dust2"
const U := 0.0254
const OX := -200.0
const OY := 1000.0
const OZ := 0.0

## Slot 0 = T Spawn (facing North); Slot 1 = CT Spawn (facing West toward CT Mid).
const SPAWNS := [
	Vector3((-650.0 - OX) * U, (128.0 - OZ) * U + 0.02, -(-780.0 - OY) * U),
	Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2380.0 - OY) * U),
]
const SPAWN_YAW := [0.0, PI * 0.5]

## Free-roam practice teleport points across all iconic Dust2 callouts.
const TELEPORTS := [
	{"name": "T 出生点", "pos": Vector3((-650.0 - OX) * U, (128.0 - OZ) * U + 0.02, -(-780.0 - OY) * U), "yaw": 0.0},
	{"name": "CT 出生点", "pos": Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2380.0 - OY) * U), "yaw": PI * 0.5},
	{"name": "A 包点", "pos": Vector3((1160.0 - OX) * U, (64.0 - OZ) * U + 0.02, -(2560.0 - OY) * U), "yaw": PI},
	{"name": "A 大 · 蓝箱", "pos": Vector3((960.0 - OX) * U, (0.0 - OZ) * U + 0.02, -(1020.0 - OY) * U), "yaw": -PI * 0.32},
	{"name": "A 小 · 猫道", "pos": Vector3((160.0 - OX) * U, (0.0 - OZ) * U + 0.02, -(1450.0 - OY) * U), "yaw": -PI * 0.25},
	{"name": "中路 · X 箱", "pos": Vector3((-430.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(1250.0 - OY) * U), "yaw": 0.0},
	{"name": "B 包点", "pos": Vector3((-1580.0 - OX) * U, (32.0 - OZ) * U + 0.02, -(2640.0 - OY) * U), "yaw": PI},
	{"name": "B 洞上层", "pos": Vector3((-1780.0 - OX) * U, (64.0 - OZ) * U + 0.02, -(1240.0 - OY) * U), "yaw": 0.28},
]

const BOUNDS := AABB(
	Vector3((-2320.0 - OX) * U, (-180.0 - OZ) * U, -(3240.0 - OY) * U),
	Vector3(4240.0 * U, 780.0 * U, 4520.0 * U)
)

const _DUST_JITTERED := [
	"sand_floor", "cobble", "tunnel_floor", "sandstone", "plaster",
	"plaster_warm", "stone_trim", "tunnel_wall", "wood_door",
	"crate_wood", "crate_olive", "metal_blue", "metal_rust", "barrel_red"
]

var _cylinders: Dictionary = {}


static func source_to_world(sx: float, sy: float, sz: float) -> Vector3:
	return Vector3((sx - OX) * U, (sz - OZ) * U, -(sy - OY) * U)


func _ready() -> void:
	_palette()
	_lighting()
	_t_spawn_and_plat()
	_tunnels()
	_b_site()
	_mid_and_catwalk()
	_ct_spawn_and_short()
	_long_and_a_site()
	_perimeter_and_skyline()
	_build_dust_batches()


func _palette() -> void:
	var defs := {
		"sand_floor": ["#b79e76", 0.96, 0.0, 0.24],
		"cobble": ["#a4906f", 0.94, 0.0, 0.36],
		"tunnel_floor": ["#7e786c", 0.93, 0.0, 0.34],
		"sandstone": ["#b89d72", 0.93, 0.0, 0.32],
		"plaster": ["#cab796", 0.94, 0.0, 0.26],
		"plaster_warm": ["#b5835c", 0.93, 0.0, 0.26],
		"stone_trim": ["#8b785c", 0.92, 0.0, 0.38],
		"tunnel_wall": ["#8c8577", 0.94, 0.0, 0.32],
		"wood_door": ["#6b4a2f", 0.86, 0.0, 0.45],
		"crate_wood": ["#a68454", 0.88, 0.0, 0.42],
		"crate_olive": ["#596747", 0.88, 0.05, 0.40],
		"metal_blue": ["#3f6477", 0.72, 0.22, 0.35],
		"metal_rust": ["#45413c", 0.78, 0.30, 0.35],
		"barrel_red": ["#934433", 0.74, 0.16, 0.35],
		"site_paint": ["#ae3a26", 0.92, 0.0, 0.30],
		"skyline": ["#a89679", 0.97, 0.0, 0.16],
		"window_dark": ["#25282c", 0.65, 0.10, 0.40],
	}
	var sand_tex := _desert_texture(31, 0.14, 0, 0.07)
	var cobble_tex := _desert_texture(67, 0.11, 1, 0.09)
	var block_tex := _desert_texture(113, 0.08, 2, 0.08)
	var wood_tex := _desert_texture(157, 0.09, 3, 0.10)
	var plaster_tex := _desert_texture(211, 0.06, 0, 0.05)

	for finish in defs:
		var spec: Array = defs[finish]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(spec[0])
		mat.roughness = spec[1]
		mat.metallic = spec[2]
		mat.vertex_color_use_as_albedo = true
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		var s: float = spec[3]
		mat.uv1_scale = Vector3(s, s, s)
		if finish == "sand_floor":
			mat.albedo_texture = sand_tex
		elif finish in ["cobble", "tunnel_floor"]:
			mat.albedo_texture = cobble_tex
		elif finish in ["sandstone", "tunnel_wall", "stone_trim"]:
			mat.albedo_texture = block_tex
		elif finish in ["wood_door", "crate_wood"]:
			mat.albedo_texture = wood_tex
		elif finish in ["plaster", "plaster_warm"]:
			mat.albedo_texture = plaster_tex
		_materials[finish] = mat
		_boxes[finish] = []
		_cylinders[finish] = []

	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color("#fff0cc")
	lamp.roughness = 0.4
	lamp.emission_enabled = true
	lamp.emission = Color("#ffdf9e")
	lamp.emission_energy_multiplier = 1.65
	lamp.vertex_color_use_as_albedo = true
	_materials["lamp"] = lamp
	_boxes["lamp"] = []

	# Warm low-emission tunnel bounce liner keeps dark stone silhouettes readable.
	var tunnel_liner := StandardMaterial3D.new()
	tunnel_liner.albedo_color = Color("#aba494")
	tunnel_liner.roughness = 0.95
	tunnel_liner.emission_enabled = true
	tunnel_liner.emission = Color("#b8ad94")
	tunnel_liner.emission_energy_multiplier = 0.24
	tunnel_liner.vertex_color_use_as_albedo = true
	tunnel_liner.uv1_triplanar = true
	tunnel_liner.uv1_world_triplanar = true
	tunnel_liner.uv1_scale = Vector3(0.32, 0.32, 0.32)
	tunnel_liner.albedo_texture = block_tex
	_materials["tunnel_liner"] = tunnel_liner
	_boxes["tunnel_liner"] = []


## Procedural seamless desert textures: mode 0=sand/stucco, 1=cobble pavers,
## 2=sandstone courses, 3=timber planks.
func _desert_texture(seed_value: int, frequency: float, mode: int, strength: float) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var n := noise.get_noise_2d(x, y)
			var v := 0.95 + strength * n
			if mode == 1:
				var row := y / 32
				var shift := (row % 2) * 16
				if y % 32 < 2 or (x + shift) % 32 < 2:
					v *= 0.86
			elif mode == 2:
				var row := y / 32
				var shift := (row % 2) * 32
				if y % 32 < 2 or (x + shift) % 64 < 2:
					v *= 0.87
				elif row % 2 == 1:
					v *= 0.975
			elif mode == 3:
				var streak := noise.get_noise_2d(x * 0.25, y * 1.8)
				v = 0.94 + strength * streak
				if x % 16 < 2:
					v *= 0.82
			v = clampf(v, 0.65, 1.0)
			image.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(image)


func _lighting() -> void:
	var sky: Sky = null
	if "shared_sky" in self and get("shared_sky") != null:
		sky = get("shared_sky")
	else:
		sky = Sky.new()
		sky.sky_material = ProceduralSkyMaterial.new()
		if "shared_sky" in self:
			set("shared_sky", sky)
	var sky_mat := sky.sky_material as ProceduralSkyMaterial
	if sky_mat != null:
		sky_mat.sky_top_color = Color("#4d89bd")
		sky_mat.sky_horizon_color = Color("#ebdcca")
		sky_mat.ground_horizon_color = Color("#dfd0b8")
		sky_mat.ground_bottom_color = Color("#b09a78")
		sky_mat.sun_angle_max = 5.0

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dfd0b4")
	env.ambient_light_energy = 0.44
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.94
	env.tonemap_white = 2.6
	env.fog_enabled = true
	env.fog_light_color = Color("#e2d2b8")
	env.fog_density = 0.0014
	env.fog_sky_affect = 0.16
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -36.0, 0.0)
	sun.light_color = Color("#ffefd0")
	sun.light_energy = 0.96
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)


func _build_dust_batches() -> void:
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for finish in _boxes:
		var transforms: Array = _boxes[finish]
		if transforms.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = unit
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
			var tint := Color.WHITE
			if finish in _DUST_JITTERED:
				var value := 1.0 + (float(absi(hash(finish + str(index))) % 997) / 997.0 - 0.5) * 0.055
				tint = Color(value, value, value)
			batch.set_instance_color(index, tint)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = _materials[finish]
		add_child(instance)
	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = 0.5
	cyl_mesh.bottom_radius = 0.5
	cyl_mesh.height = 1.0
	cyl_mesh.radial_segments = 20
	cyl_mesh.rings = 0
	for finish in _cylinders:
		var transforms: Array = _cylinders[finish]
		if transforms.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = cyl_mesh
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
			batch.set_instance_color(index, Color.WHITE)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = _materials[finish]
		add_child(instance)


## Axis-aligned box in Source Hammer units [x0..x1] x [y0..y1] x [z0..z1].
func _slab(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String, solid: bool = true) -> void:
	var min_x := minf(x0, x1)
	var max_x := maxf(x0, x1)
	var min_y := minf(y0, y1)
	var max_y := maxf(y0, y1)
	var min_z := minf(z0, z1)
	var max_z := maxf(z0, z1)
	var size := Vector3((max_x - min_x) * U, (max_z - min_z) * U, (max_y - min_y) * U)
	if size.x <= 0.001 or size.y <= 0.001 or size.z <= 0.001:
		return
	var center := source_to_world((min_x + max_x) * 0.5, (min_y + max_y) * 0.5, (min_z + max_z) * 0.5)
	_box(center, size, finish, solid)


## Yaw-rotated box in Source units centered at (cx, cy) with floor at z0.
func _rot_slab(cx: float, cy: float, z0: float, sx: float, sy: float, sz: float, yaw_deg: float, finish: String, solid: bool = true) -> void:
	var size := Vector3(sx * U, sz * U, sy * U)
	var center := source_to_world(cx, cy, z0 + sz * 0.5)
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	# scaled_local applies local box dimensions BEFORE rotation (scaled would shear!).
	_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size)


func _add_oriented_body(center: Vector3, basis: Basis, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(basis, center)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


## Walkable ramp along Source Y (Godot -Z): top surface connects (y0, z0) to (y1, z1).
func _ramp_y(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String, solid: bool = true, visual: bool = true, thick: float = 28.0) -> void:
	var run := (y1 - y0) * U
	var rise := (z1 - z0) * U
	var width := absf(x1 - x0) * U
	var length := sqrt(run * run + rise * rise)
	var t := thick * U
	var angle := atan2(rise, run)
	var basis := Basis(Vector3.RIGHT, angle)
	var mid_top := source_to_world((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var center := mid_top - (basis * Vector3.UP) * (t * 0.5)
	var size := Vector3(width, t, length)
	if visual:
		_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size)


## Walkable ramp along Source X (Godot +X): top surface connects (x0, z0) to (x1, z1).
func _ramp_x(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String, solid: bool = true, visual: bool = true, thick: float = 28.0) -> void:
	var run := (x1 - x0) * U
	var rise := (z1 - z0) * U
	var depth := absf(y1 - y0) * U
	var length := sqrt(run * run + rise * rise)
	var t := thick * U
	var angle := atan2(rise, run)
	var basis := Basis(Vector3.BACK, angle)
	var mid_top := source_to_world((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var center := mid_top - (basis * Vector3.UP) * (t * 0.5)
	var size := Vector3(length, t, depth)
	if visual:
		_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size)


## Visual steps along Source Y paired with one smooth CS2-style player-clip ramp collider.
func _stairs_y(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, steps: int, finish: String) -> void:
	_ramp_y(x0, x1, y0, y1, z0, z1, finish, true, false, 24.0)
	var base_z := minf(z0, z1) - 24.0
	for i in steps:
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var sy0 := lerpf(y0, y1, t0)
		var sy1 := lerpf(y0, y1, t1)
		var sz := lerpf(z0, z1, (t0 + t1) * 0.5)
		_slab(x0, x1, sy0, sy1, base_z, sz, finish, false)


## Visual steps along Source X paired with one smooth CS2-style player-clip ramp collider.
func _stairs_x(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, steps: int, finish: String) -> void:
	_ramp_x(x0, x1, y0, y1, z0, z1, finish, true, false, 24.0)
	var base_z := minf(z0, z1) - 24.0
	for i in steps:
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var sx0 := lerpf(x0, x1, t0)
		var sx1 := lerpf(x0, x1, t1)
		var sz := lerpf(z0, z1, (t0 + t1) * 0.5)
		_slab(sx0, sx1, y0, y1, base_z, sz, finish, false)


func _crate(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String = "crate_wood") -> void:
	_slab(x0, x1, y0, y1, z0, z1, finish, true)
	# Subtle lid trim for silhouette clarity (visual only).
	_slab(x0 - 1.5, x1 + 1.5, y0 - 1.5, y1 + 1.5, z1 - 4.0, z1 + 0.4, "stone_trim", false)


func _barrel_prop(sx: float, sy: float, z0: float, finish: String = "barrel_red") -> void:
	# Smooth 20-segment steel barrel batched in CylinderMesh MultiMesh + CylinderShape3D collider.
	var diam := 28.0 * U
	var h := 42.0 * U
	var center := source_to_world(sx, sy, z0 + 21.0)
	_cylinders[finish].append(Transform3D(Basis.from_scale(Vector3(diam, h, diam)), center))
	_cylinders["metal_rust"].append(Transform3D(Basis.from_scale(Vector3(diam * 1.04, 3.0 * U, diam * 1.04)), source_to_world(sx, sy, z0 + 14.0)))
	_cylinders["metal_rust"].append(Transform3D(Basis.from_scale(Vector3(diam * 1.04, 3.0 * U, diam * 1.04)), source_to_world(sx, sy, z0 + 29.0)))
	var body := StaticBody3D.new()
	body.position = center
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = diam * 0.5
	shape.height = h
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


## Stylized parked desert sedan/pickup cover (B Car & Long Car).
func _car_prop(cx: float, cy: float, z0: float, yaw_deg: float, body_finish: String = "metal_blue") -> void:
	# Lower chassis: 170 u long x 74 u wide x 34 u tall (crouch hides, stand peeks over hood/trunk).
	_rot_slab(cx, cy, z0 + 6.0, 172.0, 74.0, 32.0, yaw_deg, body_finish, true)
	# Cabin: 82 u long x 68 u wide x 24 u tall (top at z0 + 62 u — solid upper cover).
	_rot_slab(cx, cy, z0 + 38.0, 84.0, 68.0, 24.0, yaw_deg, "window_dark", true)
	_rot_slab(cx, cy, z0 + 60.0, 80.0, 66.0, 4.0, yaw_deg, body_finish, false)
	# Undercarriage / wheel shadow block.
	_rot_slab(cx, cy, z0, 148.0, 76.0, 12.0, yaw_deg, "metal_rust", false)


## Moroccan building mass with ground sandstone course, cream upper plaster,
## stone parapet coping, and recessed dark shutters (visual richness at low cost).
func _building(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, wall_finish: String = "sandstone", upper_finish: String = "plaster", solid: bool = true) -> void:
	var split := lerpf(z0, z1, 0.56)
	_slab(x0, x1, y0, y1, z0, z1, wall_finish, solid)
	if z1 - z0 > 180.0:
		_slab(x0 - 2.0, x1 + 2.0, y0 - 2.0, y1 + 2.0, split, z1 - 12.0, upper_finish, false)
		_slab(x0 - 6.0, x1 + 6.0, y0 - 6.0, y1 + 6.0, split - 8.0, split + 4.0, "stone_trim", false)
	_slab(x0 - 6.0, x1 + 6.0, y0 - 6.0, y1 + 6.0, z1 - 12.0, z1 + 6.0, "stone_trim", false)


func _decal_sign(caption: String, sx: float, sy: float, sz: float, pixel: float, tint: Color, yaw_deg: float = 0.0) -> void:
	_sign(caption, source_to_world(sx, sy, sz), pixel, tint, deg_to_rad(yaw_deg))


# =============================================================================
# 1. T SPAWN, T PLAT, T-MID BLOCK WALL, SUICIDE & OUTSIDE LONG
# =============================================================================
func _t_spawn_and_plat() -> void:
	# T Spawn main terrace (Z = +128) & T Plat on the left (flush with east slope X=-200 and west stairs Y=-420!).
	_slab(-2240, -200, -1040, -580, 96, 128, "sand_floor", true)
	_slab(-350, 200, -1180, -960, 96, 128, "sand_floor", true)
	_slab(-2120, -940, -600, -420, 96, 128, "cobble", true)
	_slab(-1720, -940, -420, -160, 96, 128, "cobble", true)
	# Gentle east slope down from T Spawn (+128) to Outside Long (0).
	_ramp_x(-200, 260, -1020, -560, 128, 0, "sand_floor", true)
	_slab(240, 480, -1020, -560, -32, 0, "sand_floor", true)
	# T Plat west stairs down to Outside Tunnels (Z = +128 -> 0).
	_stairs_y(-2100, -1720, -420, -100, 128, 0, 10, "stone_trim")
	# Low parapet wall separating T Plat (+128) from the west stairs drop.
	_slab(-1720, -1690, -520, -180, 128, 174, "stone_trim", true)
	_slab(-1720, -1350, -200, -165, 128, 174, "stone_trim", true)
	# T Plat corner crates & barrels.
	_crate(-1700, -1600, -340, -240, 128, 184, "crate_wood")
	_crate(-1590, -1510, -300, -220, 128, 166, "crate_olive")
	_barrel_prop(-1470, -240, 128)
	# T Spawn back crate & right side boxes.
	_crate(-2030, -1870, -890, -820, 128, 178, "crate_wood")
	_crate(-1060, -970, -600, -410, 128, 192, "crate_olive")
	_crate(-970, -900, -670, -600, 128, 172, "crate_wood")

	# MODERN CS2 T-SPAWN MID-BLOCKING WALL (blocks T Spawn -> Mid Doors sniper line!).
	# T players must move east past X=-240 or drop into Suicide to look down Mid.
	_slab(-960, -230, -610, -575, 128, 290, "sandstone", true)
	_slab(-965, -225, -615, -570, 286, 298, "stone_trim", false)
	# Supporting lower retaining wall beneath T Spawn drop into Suicide.
	_slab(-560, -340, -615, -575, -32, 130, "sandstone", true)

	# Suicide alley (drops smoothly from East T-Spawn ledge down into Top Mid at Z = 0).
	_slab(-540, -220, -590, -450, -32, 0, "sand_floor", true)
	_ramp_x(-240, -50, -590, -450, 0, 0, "sand_floor", true)
	_slab(-540, -350, -470, 260, -32, 0, "sand_floor", true)
	# Suicide jump-down landing crate/curb from T Spawn east side.
	_slab(-240, 110, -600, -440, -32, 0, "sand_floor", true)
	_ramp_x(-240, -20, -580, -450, 64, 0, "stone_trim", true)

	# Outside Long (east of central T courtyard building, Z = 0).
	_slab(80, 780, -460, 320, -32, 0, "sand_floor", true)
	_slab(110, 480, -600, -420, -32, 0, "sand_floor", true)
	# Iconic angled T-Long car/dumpster cover & crates in Outside Long.
	_car_prop(560, -60, 0, 76.0, "metal_rust")
	_crate(95, 170, -140, -40, 0, 56, "crate_wood")
	_crate(95, 155, -35, 35, 0, 42, "crate_olive")
	_barrel_prop(120, 65, 0)
	# Sign pointing toward A Long & B Tunnels.
	_decal_sign("A  LONG  ->", 240, -568, 220, 0.008, Color("#5e3c24"), 0.0)
	_decal_sign("<-  B  TUNNELS", -1300, -572, 225, 0.008, Color("#5e3c24"), 0.0)


# =============================================================================
# 2. OUTSIDE TUNNELS, UPPER B TUNNELS & LOWER B TUNNELS
# =============================================================================
func _tunnels() -> void:
	# Outside Tunnels courtyard (Z = 0).
	_slab(-2100, -1240, -140, 620, -32, 0, "sand_floor", true)
	# Steps up from Outside Tunnels (0) to Upper Tunnels (+64).
	_stairs_y(-1920, -1380, 560, 740, 0, 64, 6, "stone_trim")
	_slab(-2070, -1290, 560, 740, -32, 0, "sand_floor", false)
	# Outside Tunnels corner crates.
	_crate(-1420, -1320, -60, 50, 0, 56, "crate_wood")
	_crate(-1360, -1280, 45, 115, 0, 44, "crate_olive")

	# Tunnel entrance passage (Y: 740..1040, Z = +64, flush with Outside Tunnels steps!).
	_slab(-1760, -1560, 740, 1050, 32, 64, "tunnel_floor", true)
	_slab(-1820, -1500, 720, 1040, 240, 290, "sandstone", true)
	# Flanking exterior facades around the tunnel entrance doorway.
	_building(-2160, -1750, 720, 1040, -32, 340, "sandstone", "plaster", true)
	_building(-1570, -1240, 720, 1040, -32, 340, "sandstone", "plaster", true)
	_decal_sign("B", -1660, 712, 210, 0.014, Color("#8a3524"), 0.0)

	# Upper B Tunnels chamber (X: -2200..-1380, Y: 1020..1500, Z = +64, flush with exit ramp Y=1500 & stairs X=-1380!).
	_slab(-2210, -1380, 1020, 1500, 32, 64, "tunnel_floor", true)
	_slab(-2260, -990, 990, 1545, 258, 325, "sandstone", true)
	# Warm neutral interior tunnel liners & stone ceiling ribs for crisp visibility.
	_slab(-2195, -2185, 1030, 1490, 64, 260, "tunnel_liner", false)
	_slab(-2190, -1020, 1025, 1035, 64, 260, "tunnel_liner", false)
	for rib_x in [-2060, -1840, -1620, -1400, -1180]:
		_slab(rib_x - 14, rib_x + 14, 1020, 1500, 242, 264, "stone_trim", false)
		_slab(rib_x - 8, rib_x + 8, 1230, 1290, 236, 244, "lamp", false)
	# Upper Tunnels pillar / crates (iconic cover inside Upper B).
	_crate(-2185, -2060, 1320, 1460, 64, 152, "crate_wood")
	_rot_slab(-1780, 1340, 64, 52, 52, 52, 22.0, "crate_olive", true)
	_crate(-1500, -1410, 1230, 1320, 64, 118, "crate_wood")
	# Interior wall separating Upper Tunnels west from Lower Tunnels stairs shaft.
	_building(-1660, -1240, 1300, 1520, 32, 280, "tunnel_wall", "tunnel_wall", true)

	# L-shaped stairs connecting Upper Tunnels (+64) down to Lower Tunnels (-120).
	# Flight 1: East-ward down along X: [-1380 -> -1080] at Y: [1040..1240], Z: +64 -> -28.
	_stairs_x(-1380, -1080, 1040, 1240, 64, -28, 8, "stone_trim")
	# Corner landing at X: [-1120..-1010], Y: [1030..1220], Z = -28 (flush with Flight 2 Y=1220!).
	_slab(-1120, -1010, 1030, 1220, -56, -28, "tunnel_floor", true)
	# Flight 2: North-ward down along Y: [1220 -> 1440] at X: [-1230..-1020], Z: -28 -> -120.
	_stairs_y(-1230, -1020, 1220, 1420, -28, -120, 8, "stone_trim")
	# Enclosing back walls around the tunnel stair landing.
	_building(-1020, -960, 1000, 1340, -150, 320, "tunnel_wall", "sandstone", true)
	_slab(-1250, -1000, 1220, 1560, 100, 320, "sandstone", true)

	# Lower B Tunnels passage (X: -1240..-600, Y: 1310..1560, Z = -120, flush with Lower Mid -> zero Z-fighting!).
	_slab(-1240, -600, 1310, 1565, -152, -120, "tunnel_floor", true)
	_slab(-1240, -530, 1300, 1570, 76, 130, "sandstone", true)
	# Ceiling ribs & warm lamps in Lower Tunnels so players coming out to Mid stand out cleanly.
	for lx in [-1060, -860, -660]:
		_slab(lx - 12, lx + 12, 1310, 1560, 60, 78, "stone_trim", false)
		_slab(lx - 8, lx + 8, 1410, 1460, 56, 62, "lamp", false)
	# Lower Tunnels corner boxes.
	_crate(-1220, -1100, 1480, 1555, -120, -68, "crate_wood")
	_crate(-880, -800, 1315, 1385, -120, -68, "crate_olive")

	# Upper Tunnels north exit corridor sloping down (+64 -> 0) into B Site!
	_ramp_y(-2070, -1890, 1500, 1850, 64, 0, "tunnel_floor", true)
	_slab(-2100, -1860, 1500, 1840, 232, 290, "sandstone", true)
	_slab(-1980, -1970, 1640, 1700, 226, 234, "lamp", false)
	# Walls flanking the B Tunnels exit corridor.
	_building(-2240, -2060, 1480, 1840, -32, 340, "sandstone", "plaster", true)
	_building(-1900, -1730, 1500, 1840, -32, 340, "sandstone", "plaster", true)


# =============================================================================
# 3. BOMBSITE B, B PLAT, B BACK PLAT, B WINDOW, B DOORS & B CAR
# =============================================================================
func _b_site() -> void:
	# B Site main open courtyard floor (Z = 0, flush with CT-to-B ramp at X=-1310).
	_slab(-2220, -1310, 1830, 2900, -32, 0, "cobble", true)
	# B Closet / SE alcove notch.
	_slab(-1750, -1420, 1640, 1850, -32, 0, "cobble", true)

	# B Site Platform (orange bomb zone, Z = +32 u = +0.81 m, flush with ramp at Y=2500!).
	_slab(-1780, -1330, 2500, 2890, 0, 32, "cobble", true)
	_ramp_y(-1520, -1340, 2360, 2500, 0, 32, "stone_trim", true)
	# Painted B bombsite border lines on B Platform.
	_slab(-1770, -1355, 2505, 2517, 32.0, 33.2, "site_paint", false)
	_slab(-1770, -1355, 2865, 2877, 32.0, 33.2, "site_paint", false)
	_slab(-1770, -1758, 2505, 2877, 32.0, 33.2, "site_paint", false)
	_slab(-1367, -1355, 2505, 2877, 32.0, 33.2, "site_paint", false)

	# B Back Plat (NW corner behind site, Z = +64 u = +1.63 m, flush with ramp at Y=2490!).
	_slab(-2160, -1790, 2490, 3150, 0, 64, "cobble", true)
	_ramp_y(-2140, -1940, 2330, 2490, 0, 64, "stone_trim", true)
	# Low curb/step between B Plat (+32) and B Back Plat (+64).
	_slab(-1820, -1780, 2520, 2880, 32, 64, "stone_trim", true)

	# Iconic B Site cover: Big Box, Default/Double Stack, Site Angled Box, Back Plat Crates, B Car.
	_crate(-1900, -1780, 2360, 2475, 0, 88, "crate_wood") # Big Box / Plat edge cover
	_crate(-1710, -1620, 2530, 2620, 32, 88, "crate_wood") # Default plant box
	_crate(-1710, -1645, 2550, 2615, 88, 134, "crate_olive") # Double stack upper crate
	_rot_slab(-1610, 2770, 32, 64, 64, 58, 26.0, "crate_wood", true) # Site angled box
	_crate(-2110, -2030, 2900, 2980, 64, 120, "crate_olive") # Back Plat cover
	_crate(-2020, -1910, 3040, 3130, 64, 124, "crate_wood") # Far NW Back Plat corner
	_barrel_prop(-1850, 2680, 64)
	_barrel_prop(-1890, 2640, 64)

	# B Car (angled parked desert vehicle watching Tunnel Exit!).
	_car_prop(-1610, 1930, 0, 34.0, "metal_blue")
	# B Closet / Tunnel exit crates.
	_crate(-1880, -1790, 1840, 1930, 0, 54, "crate_wood")
	_rot_slab(-1625, 1745, 0, 64, 64, 54, 42.0, "crate_olive", true)

	# East wall separating B Site from CT Mid (at X = -1340..-1300):
	# Contains B DOORS (Y: 2120..2310) and B WINDOW (Y: 2620..2720)!
	_slab(-1340, -1300, 1840, 2120, -32, 260, "sandstone", true)
	_slab(-1340, -1300, 2310, 2620, -32, 260, "sandstone", true)
	_slab(-1340, -1300, 2720, 2900, -32, 260, "sandstone", true)
	# Overhead lintel above B Doors (clear doorway height 136 u).
	_slab(-1340, -1300, 2115, 2315, 136, 260, "sandstone", true)
	# B DOORS (angled inward wooden double doors with realistic walk-through gap).
	_rot_slab(-1335, 2150, 0, 10, 66, 134, -22.0, "wood_door", true)
	_rot_slab(-1335, 2280, 0, 10, 66, 134, 20.0, "wood_door", true)
	# B WINDOW opening (Y: 2620..2720): sill at Z=+48, lintel at Z=+116 -> 68 u opening (blocks standing 72 u, passes crouch-jump!).
	_slab(-1350, -1290, 2615, 2725, -32, 48, "stone_trim", true)
	_slab(-1345, -1295, 2615, 2725, 116, 260, "sandstone", true)
	# Exterior wooden scaffolding ramp on CT Mid side of B Window (top at Z=+4 flush at Y=2600!).
	_slab(-1300, -1155, 2600, 2750, -40, 4, "crate_wood", true)
	_ramp_y(-1300, -1155, 2380, 2600, -44, 4, "crate_wood", true)
	_decal_sign("B", -1346, 2460, 165, 0.015, Color("#9e3824"), PI * 0.5 / PI * 180.0)
	_decal_sign("B", -1700, 2882, 165, 0.015, Color("#9e3824"), 0.0)


# =============================================================================
# 4. TOP MID, LOWER MID, XBOX, CATWALK, MID DOORS & CT MID
# =============================================================================
func _mid_and_catwalk() -> void:
	# Top Mid & Palm connector to Outside Long (Z = 0, ends flush at Y=600 where Mid Slope begins!).
	_slab(-740, -120, 220, 600, -32, 0, "sand_floor", true)
	_slab(-140, 520, 290, 520, -32, 0, "sand_floor", true)
	# Top Mid cover barrels & palm-corner crates (keep Suicide->Mid Doors crack X=-458 unobstructed!).
	_barrel_prop(-260, 595, 0)
	_barrel_prop(-225, 595, 0)
	_crate(-680, -580, 670, 750, 0, 56, "crate_wood")
	_crate(-535, -482, -135, -35, 0, 54, "crate_wood")

	# Lower Mid slope (drops smoothly from Top Mid Z=0 at Y=600 to Lower Mid Z=-120 at Y=1200).
	_ramp_y(-560, -255, 600, 1200, 0, -120, "sand_floor", true)
	# Lower Mid flat floor through Xbox and Mid Doors (Z = -120, meets Lower Tunnels cleanly at X=-600).
	_slab(-600, -255, 1190, 2060, -152, -120, "sand_floor", true)

	# CATWALK (high right-side spine parallel to Lower Mid, Z = 0!).
	# Retaining wall/parapet between Catwalk (X=-255) and Lower Mid (low waist-curb on top of Catwalk).
	_slab(-268, -242, 740, 1370, 0, 32, "stone_trim", true)
	# Catwalk corner crate at SE Short Stairs turn.
	_crate(430, 510, 1345, 1430, 0, 54, "crate_wood")

	# XBOX (iconic CS2 Mid Box right beside Catwalk corner at X=-365..-255, Y=1390..1495).
	# Height = 56 u (-120 -> -64): crouch-jumpable from Lower Mid, then +56 u jump onto Catwalk (-8 -> 0)!
	_crate(-365, -255, 1390, 1495, -120, -64, "crate_wood")
	_ramp_x(-255, -205, 1390, 1495, -8, 0, "stone_trim", true)
	# Cut back Catwalk flat slab behind the Xbox ramp lip so there is zero vertical snag.
	_slab(-255, -110, 600, 1390, -152, 0, "cobble", true)
	_slab(-255, -110, 1495, 1560, -152, 0, "cobble", true)
	_slab(-205, 520, 1335, 1565, -32, 0, "cobble", true)

	# MID DOORS (Y = 1710, X: -600..-320, floor Z = -120).
	# Angled double wooden doors: classic narrow sniper view from Suicide AND ~55 u walkable gap (hull=32 u)!
	_rot_slab(-542, 1705, -120, 122, 12, 148, -12.0, "wood_door", true)
	_rot_slab(-376, 1732, -120, 122, 12, 148, 32.0, "wood_door", true)
	# Sandstone archway lintel over Mid Doors (clear height 148 u above -120 -> Z=+28).
	_slab(-610, -310, 1685, 1735, 28, 220, "sandstone", true)
	_slab(-615, -305, 1680, 1740, 214, 226, "stone_trim", false)

	# CT MID (wide lane north of Mid Doors connecting CT Spawn on east to B Doors on west).
	# East / center CT Mid at Z = -120 (meets CT Spawn cleanly at X=240 -> zero Z-fighting!).
	_slab(-720, 240, 2040, 2600, -152, -120, "sand_floor", true)
	# West CT Mid slope climbing smoothly from Z = -120 (X=-720) up to Z = 0 at B Doors (X=-1300)!
	_ramp_x(-1310, -720, 2040, 2600, 0, -120, "sand_floor", true)
	# CT Mid north scaffolding / approach apron to B Window.
	_slab(-1310, -1040, 2580, 2750, -64, -36, "cobble", true)
	# CT Mid iconic props: long dumpster/van on north wall, corner crate stack near B Doors, CT Mid crates!
	_rot_slab(-520, 2510, -120, 210, 74, 82, -7.0, "metal_blue", true)
	_crate(-1180, -1070, 2055, 2140, -28, 32, "crate_wood")
	_crate(-1070, -1010, 2055, 2115, -42, 4, "crate_olive")
	_crate(-215, -135, 2245, 2325, -120, -64, "crate_wood")
	_crate(-130, -60, 2050, 2120, -120, -72, "crate_olive")
	_rot_slab(45, 2320, -120, 84, 84, 72, 42.0, "crate_olive", true)


# =============================================================================
# 5. CT SPAWN, SHORT STAIRS, A SHORT OVERPASS & JULY 2024 SOLO SELF-BOOST CRATES
# =============================================================================
func _ct_spawn_and_short() -> void:
	# CT Spawn lower road passing UNDER A Short Overpass (X: 240..520, Y: 2050..2600, Z = -120).
	_slab(240, 530, 2050, 2600, -152, -120, "tunnel_floor", true)
	# Watertight north back wall and east pier beneath the A Short overpass at Y = 2450..2630.
	_slab(240, 545, 2590, 2630, -152, 48, "sandstone", true)
	_slab(515, 545, 2450, 2630, -152, 64, "sandstone", true)

	# SHORT STAIRS (climbs from Catwalk Z=0 at Y=1600 up to A Short Z=+64 at Y=1840).
	_slab(235, 515, 1550, 1610, -32, 0, "cobble", true)
	_stairs_y(235, 515, 1600, 1840, 0, 64, 8, "stone_trim")
	# A SHORT walkway & OVERPASS BRIDGE across CT Spawn (starts flush at Y=1840 -> zero lip!).
	# Slab thickness = 24 u (underside at Z=+40 -> 160 u = 4.06 m headroom over CT Spawn!).
	_slab(265, 520, 1840, 2810, 40, 64, "cobble", true)
	# Parapet walls on the west & east sides of the A Short overpass (open on east at Y=2440..2800 onto A Site!).
	_slab(255, 280, 2050, 2600, 64, 114, "stone_trim", true)
	# Underpass ceiling lamp for clean CT Spawn lighting.
	_slab(370, 410, 2280, 2380, 34, 41, "lamp", false)
	# Short corner crate near top of Short Stairs.
	_crate(430, 505, 1980, 2060, 64, 118, "crate_wood")

	# CT-TO-LONG ELEVATOR RAMP (climbs smoothly from CT Spawn Z=-120 at X=510 to Long Cross Z=0 at X=1215, flush with Long A!).
	_ramp_x(510, 1215, 2050, 2450, -120, 0, "sand_floor", true)
	# Support wall under A Site / Short south edge along Y = 2440..2475.
	_slab(515, 1265, 2440, 2475, -140, 64, "sandstone", true)
	# Decorative concrete drainage ribs along the south wall of CT-Long ramp (visible on CS2 radar!).
	for rx in range(580, 900, 44):
		_slab(rx, rx + 14, 2060, 2110, -115, -45, "stone_trim", false)

	# === CS2 JULY 2024 CT-TO-SHORT SOLO SELF-BOOST CRATES ===
	# At Elevator (X = 560..790, Y = 2310..2445), floor ramp is around Z = -94..-74.
	# Flat landing pad right under the boost crates at Z = -84 for crisp, deterministic solo jumps:
	_slab(545, 795, 2300, 2445, -140, -84, "cobble", true)
	# Step 1 (lower stepping crate on east side, top at Z = -36 -> +48 u rise, clean standing jump!).
	_crate(685, 785, 2325, 2435, -84, -36, "crate_wood")
	# Step 2 (upper crate right beside it, top at Z = +14 -> +50 u rise, clean standing/crouch jump!).
	_crate(565, 685, 2325, 2440, -84, 14, "crate_olive")
	# Final hop onto A Short ledge (Z = +64 -> +50 u rise, clean standing/crouch jump directly onto Short!).
	# Keep parapet open right at X = 540..720 so player lands effortlessly onto Short A!
	_decal_sign("SHORT  ^", 630, 2438, 125, 0.007, Color("#5e3c24"), 180.0)


# =============================================================================
# 6. LONG DOORS (BEDROOM), BLUE CONTAINER, PIT, LONG A, A RAMP, A SITE & GOOSE
# =============================================================================
func _long_and_a_site() -> void:
	# LONG DOORS / BEDROOM (X: 505..775, Y: 300..820, Z = 0, roofed room!).
	_slab(500, 780, 290, 830, -32, 0, "tunnel_floor", true)
	_slab(495, 785, 300, 820, 200, 260, "sandstone", true)
	_slab(615, 665, 530, 590, 194, 202, "lamp", false)
	# South Double Doors (entering Bedroom from Outside Long at Y = 315).
	_slab(500, 545, 300, 330, 0, 200, "sandstone", true)
	_slab(735, 780, 300, 330, 0, 200, "sandstone", true)
	_slab(540, 740, 300, 330, 136, 200, "sandstone", true)
	_rot_slab(562, 335, 0, 58, 10, 134, 28.0, "wood_door", true)
	_rot_slab(718, 335, 0, 58, 10, 134, -28.0, "wood_door", true)
	# North Double Doors (exiting Bedroom into Long A at Y = 805).
	_slab(500, 535, 790, 820, 0, 200, "sandstone", true)
	_slab(745, 780, 790, 820, 0, 200, "sandstone", true)
	_slab(530, 750, 790, 820, 136, 200, "sandstone", true)
	_rot_slab(558, 785, 0, 60, 10, 134, -26.0, "wood_door", true)
	_rot_slab(722, 785, 0, 60, 10, 134, 26.0, "wood_door", true)
	# Iconic Bedroom inside corner crate stack!
	_crate(675, 765, 635, 735, 0, 58, "crate_wood")
	_crate(700, 765, 650, 715, 58, 102, "crate_olive")

	# Outside Long Doors / Long Corner / Blue Container apron (Z = 0).
	_slab(480, 1800, 810, 1240, -32, 0, "sand_floor", true)
	# BLUE CONTAINER (iconic CS2 Dust2 blue-teal steel container outside Long Doors!).
	_slab(730, 960, 1130, 1230, 0, 96, "metal_blue", true)
	_slab(726, 964, 1126, 1234, 92, 99, "metal_rust", false)
	_crate(965, 1030, 1155, 1225, 0, 48, "crate_wood")
	_barrel_prop(845, 860, 0)

	# PIT & SIDEWALK & PIT PLAT (South-East of Long A).
	# Pit west sidewalk (X: 930..1245, Y: 200..820, Z = 0).
	_slab(925, 1250, 200, 830, -32, 0, "sand_floor", true)
	# Retaining wall on west edge of Pit (separates sidewalk Z=0 from Pit Z=-112).
	_slab(1235, 1255, 200, 810, -140, 14, "stone_trim", true)
	# Pit ramp sloping smoothly south from Z=0 (Y=810, flush with Long Corner!) down to Deep Pit Z=-112 (Y=340).
	_ramp_y(1245, 1595, 340, 810, -112, 0, "sand_floor", true)
	# Deep Pit floor (Y: 180..360, Z = -112).
	_slab(1245, 1595, 180, 360, -144, -112, "sand_floor", true)
	# Pit east retaining wall beneath Pit Plat.
	_slab(1585, 1608, 280, 830, -140, 66, "sandstone", true)
	# Pit Plat (elevated walkway on east edge of Pit, Z = +64, ends flush at Y=810 where stairs meet Z=+64!).
	_slab(1598, 1800, 290, 810, 32, 64, "cobble", true)
	_stairs_y(1598, 1800, 810, 990, 64, 0, 7, "stone_trim")

	# LONG A AVENUE (X: 1215..1800, Y: 1220..2280, Z = 0, keeps Long Cross wide-open & flush where A Ramp starts!).
	_slab(1215, 1625, 1220, 2280, -32, 0, "sand_floor", true)
	# Widened Car alcove on the east side of Long A (Y: 1760..2290, X: 1600..1800).
	_slab(1600, 1805, 1760, 2300, -32, 0, "sand_floor", true)
	# LONG CAR (iconic angled parked desert car on Long A!).
	_car_prop(1695, 2020, 0, 102.0, "metal_blue")

	# A RAMP (climbs smoothly from Long Cross Z=0 at Y=2280 up to A Site / Goose Z=+64 at Y=2640).
	_ramp_y(1250, 1630, 2280, 2640, 0, 64, "cobble", true, true, 64.0)
	# Solid masonry side curb / foundation under A Ramp so there is no gap beneath the slope.
	_slab(1250, 1272, 2450, 2640, -24, 64, "sandstone", false)

	# A SITE & A SHORT APPROACH & GOOSE (Z = +64; split cleanly around A Ramp Y=2280..2640 so zero step!).
	_slab(515, 1260, 2450, 2820, 32, 64, "cobble", true)
	_slab(1250, 1630, 2640, 2820, 32, 64, "cobble", true)
	_slab(1000, 1600, 2800, 3100, 32, 64, "cobble", true) # Goose back courtyard
	# Painted A bombsite zone border on A Site platform.
	_slab(985, 1300, 2440, 2452, 64.0, 65.2, "site_paint", false)
	_slab(985, 1300, 2720, 2732, 64.0, 65.2, "site_paint", false)
	_slab(985, 997, 2440, 2732, 64.0, 65.2, "site_paint", false)
	_slab(1288, 1300, 2440, 2732, 64.0, 65.2, "site_paint", false)
	# Low curb/retaining wall separating A Site plat edge from A Ramp east side.
	_slab(1255, 1280, 2450, 2770, 64, 96, "stone_trim", true)

	# Iconic A Site cover crates & barrels!
	_rot_slab(1060, 2545, 64, 68, 68, 58, 12.0, "crate_wood", true) # Default A plant crate
	_rot_slab(1055, 2610, 64, 64, 64, 96, 8.0, "crate_olive", true) # Double stack behind Default
	_crate(1210, 1270, 2550, 2615, 64, 118, "crate_wood") # Single ramp-side crate
	# A Short north-wall barrels & crates (head-glitch / corner cover).
	_crate(620, 770, 2735, 2805, 64, 118, "crate_wood")
	_barrel_prop(375, 2750, 64)
	_barrel_prop(420, 2755, 64)
	_barrel_prop(550, 2635, 64)
	_barrel_prop(890, 2735, 64)
	_barrel_prop(1340, 2905, 64)
	_barrel_prop(1385, 2915, 64)
	# Painted A & GOOSE callout stencils (anchored cleanly onto solid walls!).
	_decal_sign("A", 1150, 3082, 212, 0.018, Color("#8f3220"), 0.0)
	_decal_sign("GOOSE", 1460, 3082, 186, 0.011, Color("#8f3220"), 0.0)
	_decal_sign("A  SITE  ->", 1235, 1650, 135, 0.009, Color("#5e3c24"), -90.0)


# =============================================================================
# 7. INTERIOR BUILDING ISLANDS, WATERTIGHT PERIMETER & DESERT SKYLINE
# =============================================================================
func _perimeter_and_skyline() -> void:
	# --- 6 SOLID INTERIOR BUILDING ISLANDS (matching dark voids in CS2 Dust2 radar) ---
	# Island 1: Central T-side Courtyard Building (between Suicide & Outside Long).
	_building(-360, 105, -450, 295, -60, 390, "sandstone", "plaster_warm", true)
	# Dark shuttered upper windows on Island 1 for Moroccan character.
	for wy in [-320, -140, 40, 180]:
		_slab(-366, -356, wy - 22, wy + 22, 235, 305, "window_dark", false)
		_slab(101, 111, wy - 22, wy + 22, 235, 305, "window_dark", false)

	# Island 2: West-Central Building (between Outside Tunnels & Suicide / Top Mid).
	_building(-955, -530, -595, -170, -40, 380, "sandstone", "plaster", true)
	_building(-1280, -530, -175, 240, -40, 380, "sandstone", "plaster", true)
	_building(-1300, -720, 235, 560, -40, 360, "sandstone", "plaster", true)
	_building(-1250, -640, 555, 760, -40, 360, "sandstone", "plaster", true)
	_building(-1250, -540, 755, 1025, -40, 360, "sandstone", "plaster", true)
	# Fill notch between Upper Tunnels east stairs and Lower Mid west wall.
	_building(-1020, -535, 1020, 1315, -150, 340, "sandstone", "plaster", true)

	# Island 4: B-Mid Fortress Block (separating Lower Tunnels from CT Mid / B Doors).
	_building(-1340, -595, 1555, 2055, -160, 360, "sandstone", "plaster", true)
	# South-West B Site corner block (between Tunnel Exit & B Closet).
	_building(-1900, -1730, 1500, 1840, -40, 340, "sandstone", "plaster", true)
	_building(-1740, -1340, 1555, 1660, -40, 340, "sandstone", "plaster", true)

	# Island 5: Mid / Catwalk / CT Spawn Central Block (the iconic mid square building!).
	_building(-315, 245, 1560, 2050, -160, 380, "sandstone", "plaster_warm", true)
	for wx in [-200, -40, 120]:
		_slab(wx - 22, wx + 22, 2046, 2056, 155, 225, "window_dark", false)
		_slab(wx - 22, wx + 22, 1554, 1564, 175, 245, "window_dark", false)

	# Island 6: Large L-shaped Building between Mid/Catwalk, Long Doors & Long A!
	_building(-120, 505, 515, 1340, -60, 410, "sandstone", "plaster", true)
	_building(515, 1225, 1225, 2060, -150, 420, "sandstone", "plaster", true)
	# Block separating Long Doors Bedroom from Pit west sidewalk.
	_building(775, 935, 200, 815, -40, 350, "sandstone", "plaster_warm", true)

	# --- WATERTIGHT OUTER PERIMETER WALLS ---
	# South perimeter (behind T Spawn & Outside Long).
	_building(-2300, -330, -1100, -1030, 0, 420, "sandstone", "plaster", true)
	_building(-360, 210, -1240, -1170, 0, 420, "sandstone", "plaster", true)
	_building(190, 520, -1080, -1010, -40, 400, "sandstone", "plaster", true)
	_building(460, 820, -1020, -440, -40, 400, "sandstone", "plaster", true)
	_building(765, 940, -450, 310, -40, 380, "sandstone", "plaster", true)

	# West perimeter (along T Spawn, Outside Tunnels, Upper Tunnels, B Site, B Back Plat).
	_building(-2310, -2230, -1060, -560, 0, 420, "sandstone", "plaster", true)
	_building(-2170, -2085, -600, 620, -40, 400, "sandstone", "plaster", true)
	_building(-2260, -2190, 1000, 1520, 0, 380, "sandstone", "plaster", true)
	_building(-2280, -2200, 1830, 2490, -40, 390, "sandstone", "plaster", true)
	_building(-2230, -2145, 2480, 3170, 0, 410, "sandstone", "plaster_warm", true)

	# North perimeter (behind B Site, CT Mid, CT Spawn, A Short, A Site, Goose).
	_building(-2180, -1870, 3140, 3220, 0, 420, "sandstone", "plaster", true)
	_building(-1880, -1330, 2885, 2970, -40, 410, "sandstone", "plaster", true)
	_building(-1340, -1040, 2740, 2840, -140, 390, "sandstone", "plaster", true)
	_building(-1060, 45, 2585, 2670, -160, 400, "sandstone", "plaster", true)
	_building(30, 275, 2585, 2820, -160, 400, "sandstone", "plaster", true)
	_building(260, 1015, 2805, 2890, -140, 420, "sandstone", "plaster", true)
	# Close the Goose west corner cleanly so there is no sky gap behind A Site.
	_building(925, 1005, 2810, 3145, -40, 425, "sandstone", "plaster", true)
	_building(990, 1620, 3090, 3175, -40, 430, "sandstone", "plaster_warm", true)

	# East perimeter (behind Goose, A Site, Long A, Long Car, Pit Plat, Pit).
	_building(1615, 1710, 2290, 3140, -40, 430, "sandstone", "plaster", true)
	_building(1795, 1890, 1750, 2320, -40, 410, "sandstone", "plaster", true)
	_building(1605, 1720, 1200, 1775, -40, 410, "sandstone", "plaster", true)
	_building(1790, 1885, 280, 1230, -140, 410, "sandstone", "plaster", true)
	_building(920, 1860, 120, 210, -160, 400, "sandstone", "plaster", true)
	_building(1585, 1810, 190, 300, -160, 390, "sandstone", "plaster", true)

	# --- DISTANT MOROCCAN DESERT SKYLINE SILHOUETTES (visual only) ---
	_slab(-3100, -2500, 2200, 3400, -100, 680, "skyline", false)
	_slab(-2950, -2650, 2550, 2850, 680, 880, "skyline", false) # Minaret tower west of B
	_slab(1980, 2580, 2400, 3600, -100, 720, "skyline", false)
	_slab(2100, 2420, 2750, 3070, 720, 920, "skyline", false) # Tower east of A Goose
	_slab(-600, 400, 3400, 4100, -100, 640, "skyline", false)
	_slab(1950, 2600, 0, 1200, -100, 580, "skyline", false)
	_slab(-2900, -2350, -1300, -200, -100, 560, "skyline", false)
	_slab(-900, 500, -1900, -1350, -100, 620, "skyline", false)
