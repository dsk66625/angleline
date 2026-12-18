class_name TrialWorld
extends Node3D

## Static practice yard. D/01 shares the lighting, surface batches and skyline.
## Dust2 supplies its own palette and lighting through the same world interface.

const SHADER_SKY = preload("res://art/dust2/coastal_sky.gdshader")
const CLIMATE = preload("res://art/dust2/textures/climate.png")
const YardFinish := preload("res://art/range/yard_finish.gd")
const Dockyard := preload("res://art/range/dockyard.gd")
const WHITE_INK := Color("#d6dacc")
const BLUE_INK := Color("#243d4b")
const AMBER_INK := Color("#f7a33f")

var _materials: Dictionary = {}
var _boxes: Dictionary = {}
var _disc_mesh := CylinderMesh.new()
var _yard: YardFinish
var shared_sky: Sky


static func callout_at(pos: Vector3) -> String:
	if pos.x >= 6.8 and pos.z <= 5.0 and pos.z >= -13.0:
		return "KZ 跳台区"
	if pos.z <= -4.0:
		return "靶场靶区"
	if pos.x <= 1.2 and pos.z <= 4.0 and pos.z >= -2.5:
		return "C/01 急停角"
	return "靶场出生区"


func _ready() -> void:
	_palette()
	_lighting()
	_structure()
	_range_markings()
	_jump_course()
	_target(1, Vector3(-4.7, 1.52, -9.5), 0.57)
	_target(2, Vector3(0.15, 1.52, -17.0), 0.62)
	_target(3, Vector3(4.15, 1.64, -27.5), 0.70)
	_target(4, Vector3(-2.35, 1.68, -38.0), 0.78)
	_build_batches()


func _palette() -> void:
	_yard = YardFinish.new()
	_materials = YardFinish.palette()
	for finish in YardFinish.TINTS:
		_boxes[finish] = []
	_disc_mesh.top_radius = 1.0
	_disc_mesh.bottom_radius = 1.0
	_disc_mesh.height = 1.0
	_disc_mesh.radial_segments = 48
	_disc_mesh.rings = 0


# Preserve the same sky and material RIDs across all three maps. Replacing
# the material before the next draw leaks pending GL radiance textures on
# immediate quit in the compatibility renderer.
func _prepare_sky(desert: float) -> void:
	if shared_sky == null:
		shared_sky = Sky.new()
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_SKY
		mat.set_shader_parameter("climate", CLIMATE)
		shared_sky.sky_material = mat
	var sky_mat := shared_sky.sky_material as ShaderMaterial
	sky_mat.set_shader_parameter("desert", desert)


func _lighting() -> void:
	_prepare_sky(0.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = shared_sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c5dcf5")
	env.ambient_light_energy = 0.56
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_light_color = Color("#bdd6e2")
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.07
	var environment_node := WorldEnvironment.new()
	environment_node.environment = env
	add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47.0, -34.0, 0.0)
	sun.light_color = Color("#ffe7c7")
	sun.light_energy = 0.93
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.26
	sun.directional_shadow_max_distance = 54.0
	sun.shadow_bias = 0.16
	sun.shadow_normal_bias = 1.60
	add_child(sun)


func _box(center: Vector3, size: Vector3, finish: String, solid: bool = false) -> void:
	var transforms: Array = _boxes[finish]
	transforms.append(Transform3D(Basis.from_scale(size), center))
	if solid:
		var body := StaticBody3D.new()
		body.position = center
		body.set_meta("surface", SpatialAudio.surface_for_finish(finish))
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		body.add_child(collider)
		add_child(body)


func _build_batches() -> void:
	_yard.build(self, _boxes, _materials, _disc_mesh)


## Trim stays flush inside each existing cover silhouette. No new bodies.
func _girder(a: Vector3, b: Vector3, width: float, depth: float, finish: String) -> void:
	var basis := Basis.looking_at((b - a).normalized(), Vector3.FORWARD)
	var profile := Vector3(width, depth, a.distance_to(b))
	_boxes[finish].append(Transform3D(basis.scaled_local(profile), (a + b) * 0.5))


func _case_trim(center: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	for side in [-1.0, 1.0]:
		var front := center + Vector3(0, half.y * 0.52, (half.z + 0.008) * side)
		_box(front, Vector3(size.x * 0.33, 0.114, 0.02), "gasket")
		_box(front + Vector3(0, 0.025, 0.015 * side), Vector3(size.x * 0.25, 0.04, 0.024), "zinc")
		_box(center + Vector3((half.x + 0.007) * side, half.y * 0.48, 0), Vector3(0.02, 0.1, size.z * 0.34), "gasket")
		for end in [-1.0, 1.0]:
			var edge := center + Vector3((half.x - 0.12) * end, 0, (half.z + 0.006) * side)
			_box(edge, Vector3(0.074, size.y, 0.02), "steel")
			_box(edge + Vector3(0, half.y - 0.072, 0.016 * side), Vector3(0.11, 0.14, 0.026), "trim")
	_box(center - Vector3.UP * (half.y - 0.055), Vector3(size.x + 0.022, 0.11, size.z + 0.022), "trim")


func _structure() -> void:
	_box(Vector3(0, -0.25, -15), Vector3(26, 0.5, 58), "floor", true)
	_box(Vector3(0, 2.25, 13.7), Vector3(26, 4.5, 0.6), "concrete", true)
	_box(Vector3(0, 3.5, -43.6), Vector3(26, 7, 0.7), "cream", true)
	_box(Vector3(0, 0.85, -43.17), Vector3(26, 1.7, 0.15), "teal")
	_box(Vector3(0, 1.82, -43.17), Vector3(26, 0.13, 0.15), "orange")
	_box(Vector3(0, 6.98, -43.5), Vector3(26.3, 0.27, 0.85), "charcoal")
	for x in [-12.7, 12.7]:
		_box(Vector3(x, 2.0, -15), Vector3(0.6, 4, 58), "concrete", true)
		_box(Vector3(x, 3.99, -15), Vector3(0.8, 0.20, 58.2), "charcoal")
		_box(Vector3(x * 0.974, 0.46, -15), Vector3(0.08, 0.92, 57.3), "steel")
		_box(Vector3(x * 0.973, 0.99, -15), Vector3(0.08, 0.11, 57.3), "orange")
		for z in range(-40, 13, 6):
			_box(Vector3(x * 0.964, 2.0, z), Vector3(0.27, 4.0, 0.32), "cream")
	# A ribbed service annex and clerestory form the western skyline.
	# Inner face recessed 6 cm behind the side wall face: coplanar faces
	# z-fought at grazing angles over the shared z span.
	_box(Vector3(-15.06, 3.3, -19), Vector3(5.2, 6.6, 29), "teal")
	_box(Vector3(-14.9, 6.67, -19), Vector3(6.1, 0.24, 30), "charcoal")
	for z in range(-32, -4, 2):
		_box(Vector3(-12.42, 5.45, z), Vector3(0.18, 1.20, 1.80), "trim")
		_box(Vector3(-12.32, 5.45, z), Vector3(0.07, 1.05, 1.65), "glass")
		_box(Vector3(-12.27, 5.45, z), Vector3(0.06, 1.08, 0.075), "deep")
		_box(Vector3(-12.24, 5.74, z), Vector3(0.08, 0.064, 1.69), "zinc")
	_box(Vector3(-12.25, 4.79, -19), Vector3(0.55, 0.11, 28), "charcoal")
	# A simple gantry gives the sight line a readable frame.
	for x in [-10.7, 10.7]:
		_box(Vector3(x, 2.6, -30), Vector3(0.44, 5.2, 0.55), "steel", true)
		_box(Vector3(x, 0.6, -30), Vector3(0.66, 1.2, 0.72), "yellow", true)
	_box(Vector3(0, 5.25, -30), Vector3(21.9, 0.52, 0.62), "steel", true)
	_box(Vector3(0, 5.25, -29.68), Vector3(3.9, 0.49, 0.05), "yellow")
	_sign("RANGE / 03", Vector3(0, 5.25, -29.63), 0.29, BLUE_INK)
	_sign("ANGLELINE", Vector3(0, 4.3, -43.18), 1.32, BLUE_INK)
	_box(Vector3(0, 5.52, -30), Vector3(22.26, 0.14, 0.85), "charcoal")
	_box(Vector3(0, 6.39, -30), Vector3(22.26, 0.10, 0.18), "zinc")
	for i in 14:
		var from := Vector3(-10.95 + i * 1.56, 5.59 if i % 2 == 0 else 6.37, -30)
		_girder(from, from + Vector3(1.56, 0.78 if i % 2 == 0 else -0.78, 0), 0.096, 0.11, "deep")
	for x in [-10.7, 10.7]:
		_box(Vector3(x, 2.95, -29.714), Vector3(0.24, 3.41, 0.05), "trim")
		for y in [0.23, 0.91]:
			_box(Vector3(x, y, -30), Vector3(0.68, 0.14, 0.74), "charcoal")
	# The right edge of this panel sits just left of the spawn aim line.
	_box(Vector3(-1.85, 1.28, 1.00), Vector3(3.2, 2.56, 0.65), "teal", true)
	_box(Vector3(-1.85, 2.53, 1.0), Vector3(3.27, 0.12, 0.72), "charcoal")
	_box(Vector3(-0.37, 1.26, 1.34), Vector3(0.18, 2.38, 0.035), "orange")
	_corner_panel()
	# Distant silhouettes give the skyline depth; they sit outside the walls
	# and carry no collision.
	var port := Dockyard.new()
	port.shed(Vector3(-23, 5.0, -26), Vector3(9, 10, 16), Dockyard.DECK)
	port.shed(Vector3(-21, 5.4, -12), Vector3(6, 10.8, 9))
	port.shed(Vector3(21, 3.5, -9), Vector3(7, 7, 12))
	port.shed(Vector3(25, 6.0, -31), Vector3(11, 12, 18), Dockyard.DECK)
	port.crane(Vector3(15, 0, -58), -1.0, 19.0)
	port.floodlights(Vector3(-14.5, 0, -37))
	port.floodlights(Vector3(14.5, 0, -20))
	port.build(self)
	# Roof plant on the western annex.
	for z in [-28, -19, -10]:
		_box(Vector3(-15.2, 7.15, z), Vector3(1.5, 0.8, 1.5), "charcoal")
		_box(Vector3(-15.2, 7.62, z), Vector3(1.1, 0.14, 1.1), "steel")
	_box(Vector3(-12.6, 6.95, -19), Vector3(0.22, 0.22, 28), "steel")
	# Lamp fixtures under the gantry beam (emissive only, no extra lights).
	for x in [-8.0, -2.7, 2.7, 8.0]:
		_box(Vector3(x, 4.94, -30), Vector3(0.62, 0.10, 0.34), "lamp")
		_box(Vector3(x, 5.02, -30), Vector3(0.10, 0.16, 0.10), "charcoal")
	# Ready bench against the rear wall, seen when turning around at spawn.
	_box(Vector3(0, 0.46, 13.05), Vector3(7, 0.14, 0.55), "steel", true)
	_box(Vector3(0, 0.86, 13.32), Vector3(7, 0.62, 0.10), "steel", true)
	for x in [-3.2, -1.1, 1.1, 3.2]:
		_box(Vector3(x, 0.20, 13.05), Vector3(0.12, 0.40, 0.5), "rubber", true)
	_ready_line()


func _corner_panel() -> void:
	# The broad face is left bare at the player's eye level so shot decals
	# remain on the solid wall. The orange datum strip marks the peek edge.
	_box(Vector3(-1.86, 0.15, 1.339), Vector3(3.17, 0.30, 0.035), "trim")
	_box(Vector3(-3.384, 1.38, 1.341), Vector3(0.12, 2.16, 0.036), "trim")
	_box(Vector3(-1.90, 2.406, 1.339), Vector3(2.88, 0.1, 0.034), "deep")
	for x in [-3.38, -0.37]:
		for y in [0.44, 2.30]:
			_box(Vector3(x, y, 1.364), Vector3(0.044, 0.044, 0.014), "rim")
	for i in 4:
		var y := 0.63 + i * 0.14
		_girder(Vector3(-0.46, y, 1.363), Vector3(-0.28, y + 0.091, 1.363), 0.067, 0.012, "trim")
	for x in [-3.01, -2.89, -2.77]:
		_girder(Vector3(x, 2.015, 1.334), Vector3(x + 0.098, 2.20, 1.334), 0.069, 0.016, "orange")
	_sign("RANGE 03", Vector3(-2.24, 2.105, 1.334), 0.092, WHITE_INK)
	_sign("C/01", Vector3(-1.89, 1.54, 1.329), 0.62, WHITE_INK)
	_box(Vector3(-1.91, 1.094, 1.331), Vector3(2.14, 0.021, 0.021), "mint")
	_sign("CORNER", Vector3(-2.48, 0.864, 1.33), 0.185, WHITE_INK)
	_sign(">>", Vector3(-1.069, 0.864, 1.33), 0.219, AMBER_INK)
	for side in [-2.97, -1.26]:
		for i in 3:
			_box(Vector3(side + 0.2, 0.083 + 0.062 * i, 1.361), Vector3(0.42, 0.025, 0.012), "zinc")


func _ready_line() -> void:
	# Recessed equipment room and canopy on the reverse side of the firing line.
	_box(Vector3(0, 2.30, 13.366), Vector3(8.06, 2.13, 0.086), "teal")
	_box(Vector3(0, 3.61, 12.99), Vector3(9.48, 0.18, 0.95), "charcoal")
	_box(Vector3(0, 3.64, 12.503), Vector3(9.48, 0.074, 0.045), "yellow")
	_sign("READY / LINE", Vector3(0, 2.47, 13.287), 0.542, WHITE_INK, PI)
	_sign("ANGLELINE   /   03", Vector3(0, 1.75, 13.287), 0.157, AMBER_INK, PI)
	for x in [-3.0, 0.0, 3.0]:
		_box(Vector3(x, 3.44, 12.77), Vector3(1.8, 0.15, 0.14), "lamp")
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 4.08, 1.76, 13.326), Vector3(0.20, 3.5, 0.17), "charcoal")
		_box(Vector3(side * 6.42, 1.55, 13.36), Vector3(3.9, 3.10, 0.13), "trim")
		for i in 5:
			var x: float = (5.0 + i * 0.72) * side
			_box(Vector3(x, 1.46, 13.30), Vector3(0.694, 2.67, 0.065), "cladding")
			_box(Vector3(x + 0.19, 1.48, 13.254), Vector3(0.058, 0.22, 0.04), "trim")
			for j in 3:
				_box(Vector3(x, 2.38 + j * 0.096, 13.259), Vector3(0.43, 0.047, 0.024), "deep")
	_box(Vector3(0, 4.51, 13.6), Vector3(26.15, 0.19, 0.85), "charcoal")


func _range_markings() -> void:
	for x in [-7.3, 6.2]:
		_box(Vector3(x, 0.009, -15.1), Vector3(0.10, 0.018, 54.0), "chalk")
	for z in range(-39, 10, 3):
		_box(Vector3(-6.94, 0.011, z), Vector3(0.6, 0.02, 0.075), "chalk")
		_box(Vector3(6.47, 0.011, z), Vector3(0.4, 0.02, 0.075), "chalk")
	_box(Vector3(0, 0.012, 3.6), Vector3(12.5, 0.024, 0.10), "yellow")
	for x in range(-6, 7, 2):
		_box(Vector3(x, 0.013, 3.85), Vector3(0.09, 0.024, 0.44), "yellow")
	for z in [-10, -20, -30, -39]:
		_box(Vector3(-8.7, 0.37, z), Vector3(1.48, 0.74, 0.22), "charcoal", true)
		_sign("%02d" % absi(z), Vector3(-8.7, 0.39, z + 0.13), 0.41, AMBER_INK)
		for x in [-9.31, -8.09]:
			_box(Vector3(x, 0.37, z + 0.115), Vector3(0.045, 0.54, 0.018), "rim")
	# Service lane dressing between the distance boards and the west wall.
	# Kept clear of the speed lane (z~8) and the Plate_01 melee area.
	var stack := 0
	for z in [-33, -23, -13, -3, 5]:
		_box(Vector3(-11.1, 0.475, z), Vector3(1.15, 0.95, 1.15), "cream", true)
		_box(Vector3(-11.1, 0.99, z), Vector3(1.19, 0.08, 1.19), "charcoal")
		_case_trim(Vector3(-11.1, 0.475, z), Vector3(1.15, 0.95, 1.15))
		if stack % 2 == 1:
			_box(Vector3(-11.0, 1.38, z + 0.1), Vector3(0.8, 0.7, 0.8), "steel", true)
		stack += 1
	for z in [-26.4, -6.4, 3.6]:
		_barrel(Vector3(-10.3, 0.45, z))


func _barrel(center: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.set_meta("surface", SpatialAudio.SURFACE_METAL)
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.34
	shape.height = 0.9
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	_yard.drum(center, 0.34, 0.9, "rubber")
	_yard.drum(center + Vector3.UP * 0.18, 0.343, 0.12, "mint")
	for y in [-0.441, -0.16, 0.10, 0.44]:
		_yard.drum(center + Vector3.UP * y, 0.347, 0.025, "rim")
	_yard.drum(center + Vector3(0.16, 0.455, -0.12), 0.051, 0.02, "trim")


func _jump_course() -> void:
	var heights := [0.35, 0.70, 1.05, 1.4]
	for index in heights.size():
		var height: float = heights[index]
		var z: float = 2.0 - index * 2.8
		_box(Vector3(9.0, height * 0.5, z), Vector3(2.15, height, 1.8), "steel", true)
		_box(Vector3(9.0, height - 0.08, z + 0.91), Vector3(2.12, 0.12, 0.035), "yellow")
		_box(Vector3(8.05, height + 0.007, z), Vector3(0.08, 0.014, 1.75), "chalk")
		_box(Vector3(9.95, height + 0.007, z), Vector3(0.08, 0.014, 1.75), "chalk")
		_box(Vector3(9.0, height + 0.003, z), Vector3(1.72, 0.006, 1.52), "rubber")
		for x in [8.11, 9.89]:
			_box(Vector3(x, height * 0.5 - 0.07, z + 0.906), Vector3(0.09, height - 0.14, 0.02), "trim")
		for x in [8.42, 9.58]:
			_box(Vector3(x, height * 0.5 - 0.07, z + 0.906), Vector3(0.28, 0.074, 0.02), "gasket")
		_yard.lettering("0%d" % (index + 1), Vector3(9, height + 0.010, z), 0.51, WHITE_INK, 0, true)
		_sign("0%d" % (index + 1), Vector3(9.0, height * 0.5 - 0.075, z + 0.905), minf(0.24, height * 0.39), WHITE_INK)
	_box(Vector3(9.0, 1.0, -11.0), Vector3(3.1, 2.0, 0.35), "teal", true)
	_box(Vector3(9.0, 1.92, -10.818), Vector3(3.10, 0.16, 0.022), "yellow")
	_sign("KZ / 04", Vector3(9.0, 1.52, -10.79), 0.36, WHITE_INK)
	_sign("JUMP", Vector3(9.0, 0.97, -10.79), 0.19, WHITE_INK)
	_sign("KZ / 04", Vector3(12.365, 2.63, -1.0), 0.48, BLUE_INK, -PI * 0.5)
	_yard.lettering("KZ", Vector3(9, 0.011, 4.15), 0.70, WHITE_INK, 0, true)


func _target(id: int, center: Vector3, radius: float) -> void:
	_box(Vector3(center.x, 0.09, center.z), Vector3(1.38, 0.18, 0.88), "rubber", true)
	_box(Vector3(center.x, center.y * 0.48, center.z - 0.13), Vector3(0.19, center.y, 0.23), "steel", true)
	for x in [-0.54, 0.54]:
		_box(Vector3(center.x + x, 0.09, center.z), Vector3(0.092, 0.188, 0.90), "yellow")
	_box(Vector3(center.x, 0.58, center.z - 0.009), Vector3(0.083, 0.82, 0.026), "trim")
	var body := StaticBody3D.new()
	body.name = "Plate_%02d" % id
	body.position = center
	body.add_to_group("practice_target")
	body.set_meta("target_id", id)
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 0.14
	shape.radius = radius
	collider.shape = shape
	collider.rotation.x = PI * 0.5
	body.add_child(collider)
	add_child(body)
	# Print the rings on the actual hit surface, keeping bullet marks visible.
	var shell := MeshInstance3D.new()
	shell.mesh = _disc_mesh
	shell.material_override = _materials["plate"]
	shell.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(radius, 0.14, radius)), Vector3.ZERO)
	body.add_child(shell)
	_sign("%02d" % id, Vector3(center.x, 0.09, center.z + 0.445), 0.115, WHITE_INK)


func _sign(caption: String, center: Vector3, height: float, tint: Color, rotation_y: float = 0.0) -> void:
	_yard.lettering(caption, center, height, tint, rotation_y)
