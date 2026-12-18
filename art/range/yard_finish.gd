extends RefCounted
## Static finishes shared by the range and D/01. All stencil glyphs use one
## surface. Every element of a finish is placed with its own MultiMesh tint.

const SURFACE := preload("res://art/range/yard_surface.gdshader")
const INK := preload("res://art/range/yard_ink.gdshader")
const PLATE := preload("res://art/range/plate.gdshader")
const GLYPHS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/-<>+:"
const TINTS := {
	"floor": Color("#838486"), "concrete": Color("#a5a8a4"), "cream": Color("#bcb59e"),
	"steel": Color("#506b7c"), "teal": Color("#1c7077"), "deep": Color("#273d4d"),
	"charcoal": Color("#22313d"), "rubber": Color("#2d3a43"), "mint": Color("#77cac5"),
	"yellow": Color("#cc8d27"), "orange": Color("#da6126"), "chalk": Color("#cdcfbe"),
	"lamp": Color.WHITE, "liner": Color.WHITE, "glass": Color("#39647b"),
	"zinc": Color("#8e9da0"), "oxide": Color("#ad5131"), "cladding": Color("#768895"),
	"trim": Color("#182635"), "rim": Color("#a8b4b2"), "gasket": Color("#111c28"),
}

var _type := SurfaceTool.new()
var _drums: Array[Transform3D] = []
var _drum_tints: Array[Color] = []


func _init() -> void:
	_type.begin(Mesh.PRIMITIVE_TRIANGLES)


static func _surface(texture: Texture2D, scale: float, depth: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("surface_map", texture)
	material.set_shader_parameter("repeat_m", scale)
	material.set_shader_parameter("relief", depth)
	return material


static func _plain() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.86
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return material


static func palette() -> Dictionary:
	var lamp := _plain()
	lamp.albedo_color = Color("#ffefca")
	lamp.emission_enabled = true
	lamp.emission = Color("#ffd998")
	lamp.emission_energy_multiplier = 1.35
	var plate := ShaderMaterial.new()
	plate.shader = PLATE
	plate.set_shader_parameter("face", preload("res://art/range/plate.png"))
	return {
		"floor": _surface(preload("res://art/range/pavement.png"), 4.0, 0.36),
		"concrete": _surface(preload("res://art/range/precast.png"), 4.0, 0.30),
		"steel": _surface(preload("res://art/range/enamel.png"), 2.0, 0.45),
		"plate": plate, "lamp": lamp, "trim": _plain(),
	}


## Bake short-range soft shadows under actual solid footprints. A single L8
## texture serves the whole floor. The outside-in passes take the darkest
## overlap, so intersecting columns never produce black seams.
static func _bake_floor(parent: Node3D, slab: Transform3D, mat: ShaderMaterial) -> void:
	const RATE := 16.0
	var size := Vector2(slab.basis.x.length(), slab.basis.z.length())
	var start := Vector2(slab.origin.x, slab.origin.z) - size * 0.5
	var rect := Rect2i(Vector2i.ZERO, Vector2i((size * RATE).ceil()))
	var image := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_L8)
	image.fill(Color.WHITE)
	var footprints: Array[Rect2i] = []
	for node in parent.get_children():
		if not node is StaticBody3D or node.position.y <= 0.0:
			continue
		var shape: Shape3D = node.get_child(0).shape
		var extent: Vector3
		if shape is BoxShape3D:
			extent = shape.size * 0.5
		elif shape is CylinderShape3D:
			extent = Vector3(shape.radius, shape.height * 0.5, shape.radius)
		else:
			continue
		var aabb: AABB = node.transform * AABB(-extent, 2.0 * extent)
		if aabb.position.y > 0.07:
			continue
		var p := (Vector2(aabb.position.x, aabb.position.z) - start) * RATE
		var q := (Vector2(aabb.end.x, aabb.end.z) - start) * RATE
		footprints.append(Rect2i(Vector2i(p.round()), Vector2i((q.round() - p.round()).max(Vector2.ONE))))
	for radius: int in range(12, -1, -1):
		var value := 1.0 - 0.59 * exp(-radius * 0.34)
		var tint := Color(value, value, value)
		for footprint in footprints:
			var side := roundi(radius * 0.65)
			for pad in [Vector2i(radius, side), Vector2i(side, radius)]:
				var area := Rect2i(footprint.position - pad, footprint.size + pad * 2).intersection(rect)
				if area.has_area():
					image.fill_rect(area, tint)
	mat.set_shader_parameter("contact_map", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("pavement", true)
	mat.set_shader_parameter("floor_rect", Vector4(start.x, start.y, 1.0 / size.x, 1.0 / size.y))


func drum(center: Vector3, radius: float, height: float, finish: String) -> void:
	_drums.append(Transform3D(Basis.from_scale(Vector3(radius, height, radius)), center))
	_drum_tints.append(TINTS[finish])


func lettering(caption: String, center: Vector3, height: float, tint: Color, yaw: float = 0.0,
		floor_mark: bool = false) -> void:
	var axes := Basis(Vector3.UP, yaw)
	if floor_mark:
		axes = axes * Basis(Vector3.RIGHT, -PI * 0.5)
	var right := axes.x * height * 0.98
	var up := axes.y * height * 1.20
	var step := right * 0.86
	var pen := center - step * (caption.length() - 1) * 0.5
	var cell := Vector2(1.0 / 8.0, 1.0 / 6.0)
	for letter in caption:
		var glyph := GLYPHS.find(letter)
		if glyph >= 0:
			var tile := Vector2(glyph % 8, floori(glyph / 8.0))
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ONE, Vector2.DOWN, Vector2.ZERO]:
				_type.set_color(tint)
				_type.set_normal(axes.z)
				_type.set_uv((tile + corner) * cell)
				_type.add_vertex(pen + right * (corner.x - 0.5) + up * (0.5 - corner.y))
		pen += step


static func _batch(parent: Node3D, mesh: Mesh, material: Material, transforms: Array, tints: Array, shadows: bool) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		batch.set_instance_color(i, tints[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func build(parent: Node3D, boxes: Dictionary, materials: Dictionary, cylinder: CylinderMesh) -> void:
	_bake_floor(parent, boxes["floor"][0], materials["floor"])
	var unit := BoxMesh.new()
	var transforms := {}
	var colours := {}
	for finish: String in boxes:
		if boxes[finish].is_empty():
			continue
		var family := "trim"
		match finish:
			"steel", "teal", "cladding":
				family = "steel"
			"concrete", "cream":
				family = "concrete"
			"lamp", "liner", "floor":
				family = finish
		if not transforms.has(family):
			transforms[family] = []
			colours[family] = []
		transforms[family].append_array(boxes[finish])
		for i in boxes[finish].size():
			var colour: Color = TINTS[finish]
			if family == "concrete" or family == "steel":
				colour *= 1.0 + float((i * 11) % 7 - 3) * 0.012
				colour.a = 1.0
			colours[family].append(colour)
	for key: String in transforms:
		_batch(parent, unit, materials[key], transforms[key], colours[key], key not in ["floor", "lamp", "liner"])
	if not _drums.is_empty():
		var drum := cylinder.duplicate() as CylinderMesh
		drum.radial_segments = 24
		_batch(parent, drum, materials["trim"], _drums, _drum_tints, true)
	var signs := MeshInstance3D.new()
	signs.mesh = _type.commit()
	signs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := ShaderMaterial.new()
	ink.shader = INK
	ink.set_shader_parameter("letters", preload("res://art/range/wayfinding.png"))
	signs.material_override = ink
	parent.add_child(signs)
