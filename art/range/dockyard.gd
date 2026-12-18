extends RefCounted
## Beyond the playable perimeter. The entire port shares one opaque,
## vertex-lit batch. Rooftops never project shadows onto the duel lanes.

const Finish := preload("res://art/range/yard_finish.gd")
const DECK := Color("#506a7e")
const FASCIA := Color("#364f63")
const WALL := Color("#8799a2")
const SKY_GLASS := Color("#61869a")
const SILL := Color("#99a9a9")
const BOOM := Color("#a26146")
const RIG := Color("#495769")

var _transforms: Array[Transform3D] = []
var _tints: Array[Color] = []


func _block(pos: Vector3, size: Vector3, tint: Color) -> void:
	_transforms.append(Transform3D(Basis.from_scale(size), pos))
	_tints.append(tint)


func _brace(a: Vector3, b: Vector3, width: float, tint: Color) -> void:
	var basis := Basis.looking_at((b - a).normalized(), Vector3.FORWARD)
	_transforms.append(Transform3D(basis.scaled_local(Vector3(width, width, a.distance_to(b))), (a + b) * 0.5))
	_tints.append(tint)


## Warehouse clerestory, continuous metal coping, ventilators and a roof plant.
func shed(center: Vector3, size: Vector3, tint: Color = WALL) -> void:
	var roof := center + Vector3.UP * size.y * 0.5
	_block(center, size, tint)
	_block(roof, Vector3(size.x + 0.42, 0.24, size.z + 0.42), FASCIA)
	_block(roof - Vector3.UP * 1.48, Vector3(size.x + 0.16, 1.68, size.z + 0.16), FASCIA)
	var side := -signf(center.x)
	var window := roof + Vector3(side * (size.x * 0.5 + 0.10), -1.54, 0)
	var bays := maxi(2, int(size.z / 2.45))
	for i in bays:
		var pitch := size.z / bays
		var p := window + Vector3(0, 0, -size.z * 0.5 + pitch * (i + 0.5))
		_block(p, Vector3(0.06, 1.16, pitch - 0.19), SKY_GLASS if i % 4 != 1 else DECK)
	for end in [-1.0, 1.0]:
		var face := roof + Vector3(0, -1.54, end * (size.z * 0.5 + 0.11))
		for i in 3:
			_block(face + Vector3(size.x * 0.31 * (i - 1), 0, 0), Vector3(size.x * 0.285, 1.14, 0.08), SKY_GLASS)
	_block(roof - Vector3.UP * 1.15, Vector3(size.x+0.36, 0.078, size.z+0.32), DECK)
	_block(roof - Vector3.UP * 2.39, Vector3(size.x+0.27, 0.22, size.z+0.29), DECK)
	_block(roof + Vector3(0, 0.65, -1.25), Vector3(size.x * 0.71, 1.24, 3.0), DECK)
	for offset in [-0.90, 0.90]:
		_block(roof + Vector3(offset, 1.58, -1.25), Vector3(0.95, 0.7, 1.15), FASCIA)
		_block(roof + Vector3(offset, 1.96, -1.25), Vector3(1.23, 0.19, 1.40), SILL)


## A tower crane silhouette with a control cab and a suspended empty hook.
## The hoist ends outside the playable area, well above the sightline.
func crane(foot: Vector3, direction: float, height: float) -> void:
	var pivot := foot + Vector3.UP * height
	var span := Vector3.RIGHT * direction
	var bays := 15
	for x in [-1.0, 1.0]:
		_block(foot + Vector3(x, height * 0.5, 0), Vector3(0.33, height, 1.36), BOOM)
	for level in range(0, int(height)-1, 2):
		var side := 1.0 if level % 4 == 0 else -1.0
		_brace(foot + Vector3(side, level, 0), foot + Vector3(-side, level + 2, 0), 0.20, BOOM)
	_block(pivot, Vector3(4.8, 1.2, 3.25), DECK)
	_block(pivot + span * 1.55 - Vector3.UP * 1.54, Vector3(1.75, 2.32, 2.38), SILL)
	_block(pivot + span * 1.55 - Vector3.UP * 1.57, Vector3(1.81, 1.53, 2.43), FASCIA)
	_block(pivot - span * 6.2, Vector3(4.4, 2.27, 2.37), FASCIA)
	_block(pivot - span * 6.2 + Vector3.UP * 0.62, Vector3(4.52, 0.56, 2.43), BOOM)
	for y in [0.3, 1.7]:
		_block(pivot + span * 6.8 + Vector3.UP * y, Vector3(30.4, 0.30, 1.43), BOOM)
	for i in bays:
		var p := pivot + span * (i * 2.0 - 8.2)
		var flip := float(i % 2) * 1.4
		_brace(p + Vector3.UP * (0.3 + flip), p + span * 2.0 + Vector3.UP * (1.7 - flip), 0.21, BOOM)
	var peak := pivot + Vector3.UP * 7.0
	for side in [-1, 1]:
		_brace(peak, pivot + span * 1.57 * side + Vector3.UP * 1.8, 0.29, BOOM)
	for x in [-8.2, 11.5, 20.2]:
		_brace(peak, pivot + span * x + Vector3.UP * 1.83, 0.116, RIG)
	var pulley := pivot + span * 16.2
	_block(pulley, Vector3(2.16, 0.70, 1.70), FASCIA)
	for side in [-0.33, 0.33]:
		_block(pulley + Vector3(side, -2.1, 0), Vector3(0.10, 4.0, 0.10), RIG)
	_block(pulley - Vector3.UP * 4.30, Vector3(1.22, 0.84, 0.92), BOOM)
	_block(pulley - Vector3.UP * 4.92, Vector3(0.39, 0.52, 0.46), FASCIA)


func floodlights(foot: Vector3) -> void:
	_block(foot + Vector3.UP * 5.6, Vector3(0.28, 11.2, 0.28), FASCIA)
	_block(foot + Vector3.UP * 11.04, Vector3(2.7, 1.15, 0.43), DECK)
	for side in [-1.0, 1.0]:
		_brace(foot + Vector3.UP * 9.5, foot + Vector3(side * 1.15, 10.55, 0), 0.115, FASCIA)
	for i in 4:
		_block(foot + Vector3(i * 0.65 - 0.975, 11.04, 0.0), Vector3(0.53, 0.84, 0.48), SILL)


func build(parent: Node3D) -> void:
	# Below the collidable slab, only visible to elevated review cameras.
	_block(Vector3(0, -0.84, 0), Vector3(182, 0.54, 182), DECK)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.vertex_color_use_as_albedo = true
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.disable_receive_shadows = true
	Finish._batch(parent, BoxMesh.new(), mat, _transforms, _tints, false)
