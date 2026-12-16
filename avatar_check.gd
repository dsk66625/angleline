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
	fighter.team = 1 # CT Default SAS
	fighter.show_avatar(Color("#67b4c2"))
	avatar = fighter.get_node_or_null("Avatar") as VmAvatar
	if avatar == null:
		_expect(false, "show_avatar did not mount a VmAvatar on the fighter")
	else:
		_expect(avatar.faction_id() == VmAvatar.FACTION_CT, "CT team did not mount CS2 Default SAS avatar")
		_check_head_and_legs()
		_check_weapons()
		_check_mesh_budget()
		await _check_stationary_aim()
		# Also verify T Default Phoenix Connexion faction model & identical mesh budget!
		fighter.team = 0
		fighter.show_avatar(Color("#d1944c"))
		avatar = fighter.get_node_or_null("Avatar") as VmAvatar
		_expect(avatar != null and avatar.faction_id() == VmAvatar.FACTION_T, "T team did not switch to CS2 Default Phoenix avatar")
		if avatar != null:
			_check_head_and_legs()
			_check_mesh_budget()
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
	var snapshot0 := fighter.state()
	snapshot0["pitch"] = 0.0
	snapshot0["stance"] = 0.0
	fighter.restore(snapshot0)
	var shell_height := _bounds(shell).size.y
	var stand_knee_angle := 0.0
	for stance: float in [0.0, 0.5, 1.0]:
		var snapshot := fighter.state()
		snapshot["stance"] = stance
		snapshot["yaw"] = 0.60
		snapshot["pitch"] = 0.0
		fighter.restore(snapshot)
		var height := (collider.shape as BoxShape3D).size.y
		var expected := lerpf(Fighter.STAND_HEIGHT, Fighter.DUCK_HEIGHT, stance)
		var body_top := collider.global_position.y + height * 0.5
		var shell_box := _bounds(shell)
		var lower_ratio := (shell_box.position.y - fighter.global_position.y) / height
		var crown_error := absf(shell_box.end.y - body_top)
		var knee_angle := thigh.global_basis.y.angle_to(shin.global_basis.y)
		if stance == 0.0:
			stand_knee_angle = knee_angle
		_expect(is_equal_approx(height, expected), "Unexpected collision height at stance %.2f" % stance)
		_expect(crown_error <= 0.02, "Head crown outside the CS2 hull height at stance %.2f (err=%.4f)" % [stance, crown_error])
		# CS2 head shell (10.6 u = 0.269 m) sits from ~85% standing / ~80% crouched up to exact 100% hull crown!
		_expect(lower_ratio >= 0.78 and lower_ratio <= 0.88, "Head shell lower edge outside CS2 head band: %.3f" % lower_ratio)
		_expect(shell_box.size.y >= 0.24 and shell_box.size.y <= 0.30 and absf(shell_box.size.y - shell_height) < 0.002,
				"Head shell changed height or out of CS2 human scale: %.3f" % shell_box.size.y)
		# Verify CS2 head_0 hitbox capsule encloses head shell crown & chin cleanly!
		var pose := Cs2Hitbox.compute_pose(stance, 0.0, Cs2Hitbox.W_RIFLE)
		var head_cap: Dictionary = Cs2Hitbox.capsules(pose)[0]
		var cap_top: float = fighter.global_position.y + maxf((head_cap["a"] as Vector3).y, (head_cap["b"] as Vector3).y) + float(head_cap["r"])
		_expect(absf(cap_top - body_top) <= 0.015, "CS2 head_0 capsule top misaligned with hull: %.4f" % absf(cap_top - body_top))
		for piece in [shell, collar, thigh, shin]:
			_expect(piece.global_basis.get_scale().is_equal_approx(Vector3.ONE), "Rigid piece scaled: " + str(piece.name))
		_expect(absf(_bounds(boots).position.y - fighter.global_position.y) < 0.015, "Feet left the hull floor")
		if stance == 1.0:
			_expect(knee_angle > stand_knee_angle + 0.50, "Knees did not fold during the crouch")
		print("AVATAR_STANCE faction=%d stance=%.1f hull_m=%.4f top_error_m=%.4f lower_ratio=%.3f shell_m=%.3f knee_deg=%.1f" %
				[avatar.faction_id(), stance, height, crown_error, lower_ratio, shell_box.size.y, rad_to_deg(knee_angle)])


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
