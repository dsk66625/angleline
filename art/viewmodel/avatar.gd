class_name VmAvatar
extends Node3D

## Rigid, vertex-coloured pieces for the D/01 opponent. Moving pieces share
## one surface each, with a second finish on the head for the reflective trim.
const FABRIC := Color("#465b62")
const WEBBING := Color("#2f3d44")
const ARMOUR := Color("#546668")
const EDGE := Color("#9ba8a0")
const HELMET := Color("#5e6e70")
const RUBBER := Color("#293337")
const GLOVE := Color("#5f594c")
const OPTIC := Color("#d89c4f")
const REFLECTIVE := "reflective"
enum { PISTOL, RIFLE, KNIFE, AWP, M4A1S }
const THIGH := 0.434
const SHIN := 0.421
const UPPER_ARM := 0.293
const FOREARM := 0.264

var _materials := VmGeo.mats()
var _head := Node3D.new()
var _collar: MeshInstance3D
var _body: MeshInstance3D
var _aim := Node3D.new()
var _weapons: Array[MeshInstance3D] = []
var _m4_silencer: MeshInstance3D
var _thighs: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _sleeves: Array[MeshInstance3D] = []
var _forearms: Array[MeshInstance3D] = []
var _hands: Array[MeshInstance3D] = []
var _stance := -1.0
var _weapon := -1
var _swing: Tween
var _pitch_source: Callable
var _heights: Vector2


func _init(team := Color("#67b4c2"), heights := Vector2(72, 54) * 0.0254, pitch_source := Callable()) -> void:
	name = "Avatar"
	_heights = heights
	_pitch_source = pitch_source
	set_physics_process(_pitch_source.is_valid())
	_head.name = "Head"
	add_child(_head)
	_aim.name = "Aim"
	add_child(_aim)
	_build_head(team)
	_build_body(team)
	_build_limbs(team)
	_build_weapons()
	sync_pose(0.0, 0.0, 0.0, RIFLE)


func _physics_process(_delta: float) -> void:
	# The host can receive a new look angle while the remote stance is held.
	# Snapshots and stance transitions also sync immediately through sync_pose.
	if _pitch_source.is_valid():
		_aim.rotation.x = clampf(_pitch_source.call(), -0.65, 0.65)


func _mesh(parent: Node3D, label: String, parts: Dictionary) -> MeshInstance3D:
	var mesh := VmGeo.merge(parts, _materials)
	mesh.name = label
	parent.add_child(mesh)
	return mesh


## Cross sections ascend in Y; section.y is the offset toward the front (-Z).
func _rings(parts: Dictionary, colour: Color, sections: Array[Vector4], center := Vector3.ZERO, power := 0.79) -> void:
	VmGeo.loft(parts, VmGeo.MATTE, colour, sections, center, Vector3(-PI * 0.5, 0.0, 0.0), 12, power)


func _pad(parts: Dictionary, colour: Color, size: Vector3, at: Vector3, tilt := Vector3.ZERO, finish := VmGeo.MATTE) -> void:
	VmGeo.bevel(parts, finish, colour, size, at, tilt, minf(size.x, size.y) * 0.20)


func _build_head(team: Color) -> void:
	# Subtle silhouette lift keeps the dark uniform readable inside shadowed lanes
	# without adding extra nodes, surfaces, or lights.
	var matte := _materials[VmGeo.MATTE] as StandardMaterial3D
	matte.rim_enabled = true
	matte.rim = 0.52
	matte.rim_tint = 0.45
	matte.emission_enabled = true
	matte.emission = Color("#28353b")
	matte.emission_energy_multiplier = 0.20
	# These small surfaces carry the reflected sky tone into the shaded corridor.
	var reflective := matte.duplicate() as StandardMaterial3D
	reflective.rim_enabled = false
	reflective.emission_enabled = true
	reflective.emission = Color("#ebd4a4")
	reflective.emission_energy_multiplier = 0.62
	_materials[REFLECTIVE] = reflective
	var shell := {}
	# The face, goggle gasket and helmet all keep the same dimensions. The
	# crown's upper station is the origin, exactly at the top of the hull.
	_rings(shell, FABRIC, [
		Vector4(-0.311, 0.019, 0.076, 0.079), Vector4(-0.278, 0.020, 0.108, 0.107),
		Vector4(-0.185, 0.012, 0.122, 0.120), Vector4(-0.115, 0.0, 0.119, 0.116)])
	_rings(shell, RUBBER, [
		Vector4(-0.205, 0.014, 0.128, 0.135), Vector4(-0.176, 0.018, 0.131, 0.141),
		Vector4(-0.136, 0.011, 0.131, 0.135)])
	for side: float in [-1.0, 1.0]:
		_pad(shell, OPTIC, Vector3(0.115, 0.058, 0.030), Vector3(0.058 * side, -0.167, -0.145),
			Vector3(0.05, -side * 0.25, side * 0.045), REFLECTIVE)
		_pad(shell, ARMOUR, Vector3(0.044, 0.093, 0.10), Vector3(0.129 * side, -0.181, 0.002))
		# Sloped cheek plates meet under the lenses at the respirator.
		_pad(shell, Color("#71807c"), Vector3(0.086, 0.058, 0.032),
			Vector3(0.067 * side, -0.227, -0.110), Vector3(-0.20, -side * 0.54, side * 0.24))
		_pad(shell, Color("#bfb598"), Vector3(0.022, 0.030, 0.123),
			Vector3(0.143 * side, -0.087, 0.012), Vector3(0, 0.0, side * 0.19), REFLECTIVE)
	_pad(shell, WEBBING, Vector3(0.075, 0.071, 0.045), Vector3(0, -0.226, -0.135), Vector3(-0.21, 0, 0))
	_pad(shell, EDGE, Vector3(0.058, 0.013, 0.012), Vector3(0, -0.231, -0.158))
	_rings(shell, WEBBING, [Vector4(-0.144, 0.007, 0.155, 0.152), Vector4(-0.116, 0.006, 0.158, 0.155)])
	_rings(shell, HELMET, [
		Vector4(-0.126, 0.006, 0.160, 0.157), Vector4(-0.081, 0.004, 0.154, 0.155),
		Vector4(-0.036, 0.000, 0.129, 0.130), Vector4(-0.010, 0.000, 0.082, 0.095),
		Vector4(0.000, 0.000, 0.049, 0.063)])
	_pad(shell, team.lightened(0.30), Vector3(0.088, 0.036, 0.022), Vector3(0, -0.090, -0.153), Vector3.ZERO, REFLECTIVE)
	_mesh(_head, "Shell", shell)
	var neck := {}
	_rings(neck, FABRIC, [Vector4(0.000, 0.002, 0.130, 0.093), Vector4(0.022, 0.0, 0.144, 0.115),
		Vector4(0.066, 0.011, 0.108, 0.100), Vector4(0.141, 0.0, 0.089, 0.085)])
	_collar = _mesh(_head, "Collar", neck)


func _build_body(team: Color) -> void:
	var vest := {}
	_rings(vest, FABRIC, [Vector4(-0.115, -0.020, 0.144, 0.11), Vector4(-0.010, -0.018, 0.196, 0.143),
		Vector4(0.17, 0.0, 0.170, 0.124), Vector4(0.388, 0.021, 0.238, 0.137),
		Vector4(0.508, 0.026, 0.248, 0.135), Vector4(0.544, 0.027, 0.103, 0.091)])
	_rings(vest, WEBBING, [Vector4(0.522, 0.026, 0.087, 0.081), Vector4(0.605, 0.032, 0.074, 0.071)])
	_rings(vest, team.darkened(0.34), [
		Vector4(0.115, 0.003, 0.180, 0.146), Vector4(0.167, 0.006, 0.209, 0.159),
		Vector4(0.415, 0.023, 0.224, 0.154), Vector4(0.496, 0.023, 0.188, 0.125)])
	_pad(vest, team.lightened(0.10), Vector3(0.293, 0.164, 0.055), Vector3(0, 0.363, -0.173), Vector3(-0.09, 0, 0))
	_pad(vest, ARMOUR, Vector3(0.304, 0.247, 0.094), Vector3(0, 0.322, 0.141), Vector3(-0.11, 0, 0))
	_pad(vest, team.lightened(0.10), Vector3(0.262, 0.055, 0.023), Vector3(0, 0.375, 0.192))
	for side: float in [-1.0, 1.0]:
		_pad(vest, EDGE, Vector3(0.058, 0.030, 0.095), Vector3(side * 0.185, 0.495, 0.005), Vector3(0.06, 0, -side * 0.18))
		_pad(vest, WEBBING, Vector3(0.050, 0.201, 0.043), Vector3(side * 0.164, 0.397, -0.14), Vector3(-0.17, 0, -side * 0.22))
		_pad(vest, ARMOUR, Vector3(0.083, 0.129, 0.059), Vector3(side * 0.106, 0.187, -0.157))
	_pad(vest, ARMOUR, Vector3(0.087, 0.13, 0.067), Vector3(0, 0.19, -0.167))
	_rings(vest, WEBBING, [Vector4(0.030, 0.0, 0.197, 0.15), Vector4(0.082, 0.0, 0.198, 0.15)])
	_pad(vest, EDGE, Vector3(0.071, 0.040, 0.017), Vector3(0, 0.055, -0.149))
	_body = _mesh(self, "Vest", vest)


func _ankle(side: float) -> Vector3:
	return Vector3(side * 0.175, 0.109, side * 0.075)


func _build_limbs(team: Color) -> void:
	var boots := {}
	for side_index in 2:
		var side := -1.0 if side_index == 0 else 1.0
		var suffix := "L" if side_index == 0 else "R"
		var foot := _ankle(side) * Vector3(1, 0, 1)
		_rings(boots, RUBBER, [Vector4(0, 0.043, 0.089, 0.145), Vector4(0.037, 0.043, 0.09, 0.145),
			Vector4(0.082, 0.048, 0.085, 0.131), Vector4(0.152, 0.0, 0.069, 0.073)], foot)
		var thigh := {}
		_rings(thigh, FABRIC, [Vector4(-THIGH, 0.0, 0.077, 0.077), Vector4(-0.30, 0.008, 0.090, 0.099),
			Vector4(-0.12, 0.010, 0.111, 0.115), Vector4(0.035, 0.0, 0.105, 0.105)])
		_pad(thigh, ARMOUR, Vector3(0.047, 0.133, 0.114), Vector3(side * 0.096, -0.181, -0.003))
		_thighs.append(_mesh(self, "Thigh" + suffix, thigh))
		var shin := {}
		_rings(shin, FABRIC, [Vector4(-SHIN, 0.0, 0.060, 0.059), Vector4(-0.285, 0.0, 0.075, 0.075),
			Vector4(-0.16, -0.008, 0.082, 0.089), Vector4(0.03, 0.0, 0.081, 0.082)])
		_pad(shin, ARMOUR, Vector3(0.144, 0.144, 0.054), Vector3(0, -0.048, -0.063))
		_shins.append(_mesh(self, "Shin" + suffix, shin))
		var sleeve := {}
		_rings(sleeve, FABRIC, [Vector4(-UPPER_ARM, 0, 0.063, 0.064), Vector4(-0.18, 0.0, 0.075, 0.082),
			Vector4(-0.075, 0.0, 0.095, 0.100), Vector4(0.03, 0.0, 0.063, 0.079)])
		_rings(sleeve, team, [Vector4(-0.145, 0, 0.087, 0.094), Vector4(-0.105, 0.0, 0.095, 0.100)])
		_sleeves.append(_mesh(_aim, "Sleeve" + suffix, sleeve))
		var forearm := {}
		_rings(forearm, FABRIC, [Vector4(-FOREARM, 0, 0.045, 0.043), Vector4(-0.16, 0.0, 0.06, 0.061),
			Vector4(-0.065, 0.0, 0.072, 0.074), Vector4(0.022, 0.0, 0.062, 0.066)])
		_rings(forearm, WEBBING, [Vector4(-0.25, 0, 0.050, 0.049), Vector4(-0.211, 0.0, 0.054, 0.053)])
		_forearms.append(_mesh(_aim, "Forearm" + suffix, forearm))
		var hand := {}
		_pad(hand, GLOVE, Vector3(0.088, 0.091, 0.107), Vector3.ZERO, Vector3(-0.13, 0, side * 0.10))
		_pad(hand, WEBBING, Vector3(0.018, 0.064, 0.081), Vector3(side * 0.041, 0.006, 0))
		_hands.append(_mesh(_aim, "Hand" + suffix, hand))
	_mesh(self, "Boots", boots)


func _build_weapons() -> void:
	# The distant silhouettes have no moving receiver parts or finger rigs.
	# All three origins coincide with the centre of the holding glove.
	var pistol := {}
	_pad(pistol, RUBBER, Vector3(0.046, 0.132, 0.074), Vector3(0, 0.0, 0.004), Vector3(-0.17, 0, 0))
	_pad(pistol, VmWeapons.STEEL, Vector3(0.054, 0.048, 0.230), Vector3(0, 0.067, -0.058))
	_pad(pistol, RUBBER, Vector3(0.045, 0.030, 0.157), Vector3(0, 0.034, -0.056))
	_weapons.append(_mesh(_aim, "Pistol", pistol))
	var rifle := {}
	_pad(rifle, WEBBING, Vector3(0.058, 0.073, 0.280), Vector3(0, 0.072, -0.045))
	_pad(rifle, Color("#896543"), Vector3(0.053, 0.078, 0.211), Vector3(0, 0.048, 0.178), Vector3(-0.096, 0, 0))
	_pad(rifle, RUBBER, Vector3(0.052, 0.121, 0.060), Vector3(0, 0.0, 0.0), Vector3(-0.20, 0, 0))
	_pad(rifle, Color("#916b47"), Vector3(0.063, 0.068, 0.189), Vector3(0, 0.065, -0.233))
	_pad(rifle, VmWeapons.STEEL, Vector3(0.031, 0.034, 0.251), Vector3(0, 0.074, -0.415))
	_pad(rifle, WEBBING, Vector3(0.037, 0.084, 0.025), Vector3(0, 0.097, -0.46))
	_pad(rifle, ARMOUR, Vector3(0.047, 0.129, 0.077), Vector3(0, -0.020, -0.090), Vector3(0.16, 0, 0))
	_pad(rifle, ARMOUR, Vector3(0.047, 0.089, 0.075), Vector3(0, -0.111, -0.123), Vector3(0.48, 0, 0))
	_weapons.append(_mesh(_aim, "Rifle", rifle))
	var knife := {}
	_pad(knife, RUBBER, Vector3(0.036, 0.044, 0.140), Vector3(0, 0, -0.01), Vector3(0.23, 0, 0))
	VmGeo.torus(knife, VmGeo.MATTE, EDGE, 0.027, 0.007, Vector3(0, -0.010, 0.072), Vector3(0, 0, PI * 0.5), 16, 10)
	# Sweeping reverse-curved CS2 Karambit talon blade, broadside profile.
	VmGeo.extrude_z(knife, VmGeo.MATTE, Color("#98b0b8"), PackedVector2Array([
		Vector2(0.0, -0.016), Vector2(0.048, -0.026), Vector2(0.095, -0.048),
		Vector2(0.132, -0.082), Vector2(0.158, -0.128), Vector2(0.156, -0.074),
		Vector2(0.130, -0.028), Vector2(0.082, 0.010), Vector2(0.0, 0.024)]), 0.012, Vector3(0, 0.016, -0.068), Vector3(0, PI * 0.5, 0))
	_weapons.append(_mesh(_aim, "Knife", knife))
	var awp := {}
	_pad(awp, Color("#465a3c"), Vector3(0.056, 0.072, 0.460), Vector3(0, 0.064, -0.080))
	_pad(awp, Color("#3a4b32"), Vector3(0.050, 0.078, 0.230), Vector3(0, 0.044, 0.195), Vector3(-0.07, 0, 0))
	_pad(awp, RUBBER, Vector3(0.050, 0.118, 0.058), Vector3(0, 0.0, 0.0), Vector3(-0.20, 0, 0))
	_pad(awp, VmWeapons.STEEL_DARK, Vector3(0.028, 0.030, 0.420), Vector3(0, 0.078, -0.490))
	_pad(awp, VmWeapons.STEEL, Vector3(0.038, 0.034, 0.068), Vector3(0, 0.078, -0.710))
	_pad(awp, RUBBER, Vector3(0.042, 0.042, 0.290), Vector3(0, 0.128, -0.055))
	_pad(awp, ARMOUR, Vector3(0.044, 0.095, 0.082), Vector3(0, -0.012, -0.105))
	_weapons.append(_mesh(_aim, "Awp", awp))
	var m4 := {}
	var m4_body := Color("#262d33")
	var m4_poly := Color("#1c2126")
	# AR receiver, classic fixed carry handle, collapsible carbine stock, A2 pistol grip,
	# cylindrical handguard, A-frame front sight, birdcage barrel & straight 20-rd box mag.
	_pad(m4, m4_body, Vector3(0.054, 0.070, 0.275), Vector3(0, 0.068, -0.040))
	_pad(m4, m4_body, Vector3(0.030, 0.038, 0.195), Vector3(0, 0.118, -0.032))
	_pad(m4, m4_poly, Vector3(0.048, 0.088, 0.205), Vector3(0, 0.052, 0.190), Vector3(-0.04, 0, 0))
	_pad(m4, RUBBER, Vector3(0.048, 0.118, 0.056), Vector3(0, 0.0, 0.0), Vector3(-0.22, 0, 0))
	_pad(m4, m4_poly, Vector3(0.054, 0.056, 0.200), Vector3(0, 0.066, -0.255))
	_pad(m4, VmWeapons.STEEL_DARK, Vector3(0.024, 0.026, 0.190), Vector3(0, 0.072, -0.435))
	_pad(m4, VmWeapons.STEEL_DARK, Vector3(0.030, 0.082, 0.034), Vector3(0, 0.100, -0.390))
	_pad(m4, VmWeapons.STEEL, Vector3(0.038, 0.130, 0.066), Vector3(0, -0.032, -0.078))
	var m4_mesh := _mesh(_aim, "M4", m4)
	var m4_sil := {}
	_pad(m4_sil, Color("#20252a"), Vector3(0.038, 0.038, 0.235), Vector3(0, 0.072, -0.630))
	_m4_silencer = _mesh(m4_mesh, "Silencer", m4_sil)
	_weapons.append(m4_mesh)


## Find the bend in a two-link chain of fixed lengths. The preferred bend
## direction is projected into the plane normal to its start-to-end line.
func _joint(start: Vector3, end: Vector3, upper: float, lower: float, bend: Vector3) -> Vector3:
	var line := end - start
	var distance := line.length()
	var axis := line / distance
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	return start + axis * along + bend.slide(axis).normalized() * sqrt(maxf(0.0, upper * upper - along * along))


func _link(node: Node3D, start: Vector3, end: Vector3) -> void:
	node.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, (end - start).normalized())), start)


func sync_pose(yaw: float, pitch: float, stance: float, weapon: int, m4_silenced: bool = true) -> void:
	rotation.y = yaw
	_aim.rotation.x = clampf(pitch, -0.65, 0.65)
	if _stance != stance:
		_stance = stance
		var height := lerpf(_heights.x, _heights.y, stance)
		_head.position = Vector3(0, height, -0.024 - stance * 0.062)
		# The rigid neck gaiter slides into the mask as the shoulders rise
		# around it. Its hem is the lower edge of the visual head band.
		_collar.position.y = -height * 0.24
		_body.position = Vector3(0, height - 0.907, 0.012 + stance * 0.048)
		_body.rotation.x = -0.20 * stance
		_aim.position = Vector3(0, height - 0.427, 0.002 - stance * 0.014)
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var hip := _body.position + Vector3(side * 0.134, 0.0, 0.0)
			var ankle := _ankle(side)
			var knee := _joint(hip, ankle, THIGH, SHIN, Vector3(side * 0.20, 0.0, -1.0))
			_link(_thighs[i], hip, knee)
			_link(_shins[i], knee, ankle)
	var visual_weapon := weapon if (weapon >= PISTOL and weapon <= KNIFE) else (
		AWP if weapon == TrialFighter.AWP else (M4A1S if weapon == TrialFighter.M4A1S else KNIFE))
	if _weapon != visual_weapon:
		_weapon = visual_weapon
		if _swing:
			_swing.kill()
			_swing = null
		for i in _weapons.size():
			_weapons[i].visible = i == visual_weapon
		_pose_grip(0.0)
	if _m4_silencer != null:
		_m4_silencer.visible = m4_silenced


func _pose_grip(swing_angle: float) -> void:
	var right := Vector3(0.131, -0.068, -0.251)
	var left := Vector3(0.096, -0.044, -0.429)
	var turn := 0.0
	if _weapon == PISTOL:
		right = Vector3(0.056, -0.032, -0.425)
		left = right + Vector3(-0.060, -0.018, 0.012)
	elif _weapon == KNIFE:
		var shoulder := Vector3(0.227, 0.0, 0.0)
		right = shoulder + Vector3(0.085, -0.103, -0.347).rotated(Vector3.UP, swing_angle)
		left = Vector3(-0.215, -0.035, -0.283)
		turn = swing_angle - 1.57
	_weapons[_weapon].position = right
	_weapons[_weapon].rotation.y = turn
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var shoulder := Vector3(side * 0.227, 0.0, 0.0)
		var palm := left if i == 0 else right
		var wrist := palm + Vector3(side * 0.012, -0.020, 0.038)
		var elbow := _joint(shoulder, wrist, UPPER_ARM, FOREARM, Vector3(side * 0.55, -1.0, 0.12))
		_link(_sleeves[i], shoulder, elbow)
		_link(_forearms[i], elbow, wrist)
		_hands[i].position = palm
		_hands[i].rotation.y = turn if i == 1 else 0.0


func swing_knife() -> void:
	if _weapon != KNIFE:
		return
	if _swing:
		_swing.kill()
	_pose_grip(-0.6)
	_swing = create_tween()
	_swing.tween_method(_pose_grip, -0.6, 0.85, 0.10)
	_swing.tween_method(_pose_grip, 0.85, 0.0, 0.19)
