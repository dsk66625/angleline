extends SceneTree
## godot --headless --path . --fixed-fps 128 --script res://avatar_check.gd

const Fighter = preload("res://fighter.gd")
const WEAPONS := ["Aim/Pistol", "Aim/Rifle", "Aim/Knife"]

var errors := 0
var fighter: TrialFighter
var avatar: VmAvatar


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	fighter = Fighter.new()
	root.add_child(fighter)
	fighter.position = Vector3(2.0, 1.05, -3.0)
	fighter.show_avatar(Color("#67b4c2"))
	avatar = fighter.get_node_or_null("Avatar") as VmAvatar
	if avatar == null:
		_expect(false, "show_avatar did not mount a VmAvatar on the fighter")
	else:
		_check_head_and_legs()
		_check_weapons()
		_check_mesh_budget()
		await _check_stationary_aim()
	fighter.free()
	print("AVATAR_CHECK errors=", errors)
	quit(0 if errors == 0 else 1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func _bounds(node: MeshInstance3D) -> AABB:
	return node.global_transform * node.get_aabb()


func _check_head_and_legs() -> void:
	var shell := avatar.get_node("Head/Shell") as MeshInstance3D
	var collar := avatar.get_node("Head/Collar") as MeshInstance3D
	var boots := avatar.get_node("Boots") as MeshInstance3D
	var thigh := avatar.get_node("ThighL") as MeshInstance3D
	var shin := avatar.get_node("ShinL") as MeshInstance3D
	var collider := fighter._collider
	var shell_height := _bounds(shell).size.y
	var stand_knee_angle := 0.0
	for stance: float in [0.0, 0.5, 1.0]:
		var snapshot := fighter.state()
		snapshot["stance"] = stance
		snapshot["yaw"] = 0.60
		fighter.restore(snapshot)
		var height := (collider.shape as BoxShape3D).size.y
		var expected := lerpf(Fighter.STAND_HEIGHT, Fighter.DUCK_HEIGHT, stance)
		var body_top := collider.global_position.y + height * 0.5
		var head := _bounds(shell).merge(_bounds(collar))
		var lower_ratio := (head.position.y - fighter.global_position.y) / height
		var crown_error := absf(head.end.y - body_top)
		var knee_angle := thigh.global_basis.y.angle_to(shin.global_basis.y)
		if stance == 0.0:
			stand_knee_angle = knee_angle
		_expect(is_equal_approx(height, expected), "Unexpected collision height at stance %.2f" % stance)
		_expect(crown_error <= 0.03, "Helmet outside the hull height at stance %.2f" % stance)
		_expect(lower_ratio >= 0.74 and lower_ratio <= 0.80, "Head lower edge outside the hit band")
		_expect(_bounds(shell).size.y >= 0.25 and absf(_bounds(shell).size.y - shell_height) < 0.001,
				"Helmet or face changed height")
		for piece in [shell, collar, thigh, shin]:
			_expect(piece.global_basis.get_scale().is_equal_approx(Vector3.ONE), "Rigid piece scaled: " + str(piece.name))
		_expect(absf(_bounds(boots).position.y - fighter.global_position.y) < 0.015, "Feet left the hull floor")
		if stance == 1.0:
			_expect(knee_angle > stand_knee_angle + 0.50, "Knees did not fold during the crouch")
		print("AVATAR_STANCE stance=%.1f hull_m=%.4f top_error_m=%.4f lower_ratio=%.3f shell_m=%.3f knee_deg=%.1f" %
				[stance, height, crown_error, lower_ratio, _bounds(shell).size.y, rad_to_deg(knee_angle)])


func _check_weapons() -> void:
	for slot in WEAPONS.size():
		var snapshot := fighter.state()
		snapshot["weapon"] = slot
		snapshot["stance"] = 0.0
		fighter.restore(snapshot)
		for i in WEAPONS.size():
			var model := avatar.get_node(WEAPONS[i]) as MeshInstance3D
			_expect(model.is_visible_in_tree() == (i == slot), "Wrong visibility for " + WEAPONS[i])
	var rifle := avatar.get_node(WEAPONS[Fighter.RIFLE]) as MeshInstance3D
	avatar.sync_pose(0.0, 0.0, 1.0, Fighter.RIFLE)
	var left := avatar.get_node("Aim/HandL") as MeshInstance3D
	var right := avatar.get_node("Aim/HandR") as MeshInstance3D
	var left_grip := rifle.to_local(left.global_position)
	var right_grip := rifle.to_local(right.global_position)
	for pitch: float in [-1.3, -0.25, 0.0, 0.35, 1.3]:
		avatar.sync_pose(0.4, pitch, 1.0, Fighter.RIFLE)
		var expected := Fighter.look_direction(0.4, clampf(pitch, -0.65, 0.65))
		_expect((-rifle.global_basis.z).is_equal_approx(expected), "Incorrect rifle direction at pitch %.2f" % pitch)
		_expect(rifle.to_local(left.global_position).is_equal_approx(left_grip)
				and rifle.to_local(right.global_position).distance_to(right_grip) < 0.001,
				"Hand lost its rifle grip under pitch")
	var knife := avatar.get_node(WEAPONS[Fighter.KNIFE]) as MeshInstance3D
	var state := fighter.state()
	state["weapon"] = Fighter.KNIFE
	fighter.restore(state)
	var rest := knife.global_transform
	state["shots"] += 1
	fighter.restore(state)
	var swung := not rest.is_equal_approx(knife.global_transform)
	_expect(swung, "Knife swing did not start from a snapshot")
	print("AVATAR_LOADOUT slots=3 pitch_samples=5 knife_swing=", swung)


func _check_mesh_budget() -> void:
	var nodes := 1 + avatar.find_children("*", "", true, false).size()
	var surfaces := 0
	var visible_surfaces := 0
	for node in avatar.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		surfaces += mesh.mesh.get_surface_count()
		if mesh.is_visible_in_tree():
			visible_surfaces += mesh.mesh.get_surface_count()
	_expect(nodes <= 26 and surfaces <= 22 and visible_surfaces <= 18, "Opponent mesh budget exceeded")
	print("AVATAR_MESH nodes=%d surfaces=%d visible=%d" % [nodes, surfaces, visible_surfaces])


func _check_stationary_aim() -> void:
	# Host simulation takes the early return for an unchanged standing stance.
	# Update the look angle on two separate idle ticks through the real input path.
	var rifle := avatar.get_node(WEAPONS[Fighter.RIFLE]) as MeshInstance3D
	for pitch: float in [-0.42, 0.33]:
		await physics_frame
		fighter.step({"weapon": Fighter.RIFLE, "pitch": pitch, "yaw": 0.61}, 1.0 / 128.0)
		await physics_frame
		_expect((-rifle.global_basis.z).is_equal_approx(Fighter.look_direction(0.61, pitch)),
				"Host standing pose did not follow an idle look change")
	print("AVATAR_HOST idle_pitch_samples=2")
