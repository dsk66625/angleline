extends SceneTree
## godot --headless --path . --script res://vm_action_check.gd

const DT := 1.0 / 128.0
var rig := VmRig.new()
var actor := TrialFighter.new()
var camera := Camera3D.new()
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	camera.fov = preload("res://main.gd").VERTICAL_FOV
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	root.add_child(camera)
	camera.add_child(rig)
	actor.grounded = true
	for gun in [TrialFighter.PISTOL, TrialFighter.RIFLE]:
		_check_reload(gun)
		_check_fire(gun)
	_check_reload(TrialFighter.M4A1S)
	_check_pistol_inspect()
	_check_slash()
	await _check_framing()
	actor.free()
	camera.free()
	for message in errors:
		printerr(message)
	print("VM_ACTION_CHECK errors=", errors.size())
	quit(1 if not errors.is_empty() else 0)


func _tick(dt := DT) -> void:
	rig.tick(dt, actor, Vector2.ZERO)


func _equip(weapon: int) -> void:
	actor.weapon = weapon
	actor.reloading = 0.0
	_tick()
	_tick(rig.deploy_duration(weapon))


func _reload_phase(u: float) -> void:
	actor.reloading = TrialFighter.RELOAD_DURATION[actor.weapon] * (1.0 - u)
	_tick()


func _check_reload(gun: int) -> void:
	_equip(gun)
	var weapon := rig.weapons[gun]
	var mag: Node3D = weapon.get_node("Mag")
	var spare: Node3D = weapon.get_node("HandSupport/MagSpare")
	var support: Node3D = spare.get_parent()
	var is_rifle := gun == TrialFighter.RIFLE or gun == TrialFighter.M4A1S
	var fetch := 0.46 if is_rifle else 0.44
	var seat := 0.72 if is_rifle else 0.74
	var rest := mag.transform
	var grip := spare.transform
	_reload_phase(0.10)
	_expect(mag.visible and not spare.visible, "Original magazine lost before release")
	_reload_phase(0.38)
	_expect(not mag.visible and not spare.visible, "Discarded magazine persisted")
	_reload_phase(fetch + 0.01)
	_expect(not mag.visible and spare.is_visible_in_tree(), "Support hand fetched an invisible magazine")
	_check_sleeves(weapon)
	var pickup := support.position
	_reload_phase(0.61)
	var projected := _screen_bounds(spare.get_child(0))
	var viewport := root.get_visible_rect()
	var on_screen := projected.intersection(viewport).get_area() / projected.get_area()
	var thumb: Node3D = support.get_node("ThumbMCP/ThumbPIP")
	_expect(on_screen > 0.75 and viewport.has_point(camera.unproject_position(thumb.global_position)),
		"Carried magazine or supporting thumb was cut off while approaching the well")
	_reload_phase(seat - 0.00001)
	_expect(spare.visible and spare.transform.is_equal_approx(grip) and support.position.distance_to(pickup) > 0.08,
		"Magazine did not travel with the support hand")
	# Compare four bounds corners in weapon space on both sides of handoff.
	# This catches mismatched handedness and different origins baked into the two meshes.
	var carry_points := _mesh_points(weapon, spare)
	_reload_phase(seat + 0.00001)
	_expect(mag.visible and not spare.visible and mag.transform.is_equal_approx(rest),
		"Seated magazine was hidden or left displaced")
	var mounted_points := _mesh_points(weapon, mag)
	var gap := 0.0
	for i in carry_points.size():
		gap = maxf(gap, carry_points[i].distance_to(mounted_points[i]))
	_expect(gap < 0.0005, "Magazine jumped on seating for slot %s: %s m" % [gun, gap])
	var rack := 0.84 if is_rifle else 0.86
	var part: Node3D = weapon.get_node("Handle" if is_rifle else "Slide")
	var moving_mesh: MeshInstance3D = part.get_child(0)
	_reload_phase(rack)
	var index: Node3D = support.get_node("IndexMCP/IndexPIP")
	var pad := Vector3.FORWARD * VmHands.LEN["index"].y * 0.65
	var contact := moving_mesh.to_local(index.to_global(pad))
	_expect(moving_mesh.get_aabb().grow(0.001).has_point(contact), "Index missed the moving part")
	var before_stroke := part.position
	_reload_phase(rack + 0.04)
	var sliding_contact := moving_mesh.to_local(index.to_global(pad))
	_expect(before_stroke.distance_to(part.position) > 0.04 and contact.distance_to(sliding_contact) < 0.0005,
		"Support hand lost contact while the part was moving")
	_expect(mag.visible and not spare.visible, "Installed magazine disappeared during rack")
	_reload_phase(1.0)
	_expect(support.transform.is_equal_approx(support.get_meta("home")), "Support hand did not return")
	_reload_phase(0.60)
	_equip(TrialFighter.KNIFE)
	_expect(mag.visible and not spare.visible and mag.transform.is_equal_approx(rest),
		"Switch during reload left magazine parts displaced")
	_expect(support.transform.is_equal_approx(support.get_meta("home")), "Switch left support wrist displaced")
	print("VM_RELOAD slot=", gun, " seat_gap_mm=", snappedf(gap * 1000.0, 0.00001),
		" carry_in_frame=", snappedf(on_screen, 0.001))


func _mesh_points(weapon: Node3D, part: Node3D) -> PackedVector3Array:
	var mesh: MeshInstance3D = part.get_child(0)
	var bounds := mesh.get_aabb()
	var result := PackedVector3Array()
	for corner in [0, 3, 5, 7]:
		result.append(weapon.to_local(mesh.to_global(bounds.get_endpoint(corner))))
	return result


func _check_fire(gun: int) -> void:
	_equip(gun)
	var weapon := rig.weapons[gun]
	var moving: Node3D = weapon.get_node("Handle" if gun == TrialFighter.RIFLE else "Slide")
	var home := moving.position
	var index: Node3D = weapon.get_node("HandFire/IndexMCP")
	var rest_angle := index.rotation.x
	for rate in [30, 60, 128]:
		rig.notify_attack(gun)
		_tick(1.0 / rate)
		_expect(moving.position.distance_to(home) > 0.0005, "Firing part never moved")
		_expect(rig.firing(), "Shot flash skipped the first frame at %s FPS" % rate)
		for frame in ceili(rate * 0.13):
			_tick(1.0 / rate)
		_expect(moving.position.is_equal_approx(home) and is_equal_approx(index.rotation.x, rest_angle),
			"Firing part or trigger did not reach rest at %s FPS" % rate)
	rig.notify_attack(gun)
	_tick()
	var other := TrialFighter.PISTOL if gun == TrialFighter.RIFLE else TrialFighter.RIFLE
	actor.weapon = other
	_tick()
	_expect(not rig.firing() and not rig.weapons[other].get_node("Flash").visible, "Shot leaked across switch")
	_expect(moving.position.is_equal_approx(home), "Outgoing shot part did not reset")


func _check_slash() -> void:
	_equip(TrialFighter.KNIFE)
	var knife := rig.weapons[TrialFighter.KNIFE]
	var blade: Node3D = knife.get_node("Knife")
	var support_rig: Dictionary = knife.get_meta("handsupport_rig")
	_expect(int(support_rig["side"]) == VmHands.LEFT, "Karambit left guard hand must be built with VmHands.LEFT")
	# Check CS2 Karambit deploy spin reaches idle cleanly without stale spin.
	actor.weapon = TrialFighter.PISTOL
	_tick()
	actor.weapon = TrialFighter.KNIFE
	_tick()
	var mid_spin := 0.0
	for _df in ceili(VmRig.KNIFE_DEPLOY / DT) + 2:
		_tick()
		mid_spin = maxf(mid_spin, blade.quaternion.angle_to(Quaternion.IDENTITY))
	_expect(mid_spin > 1.0, "Karambit deploy did not spin around the finger ring")
	_expect(blade.basis.is_equal_approx(Basis.IDENTITY), "Karambit deploy left stale blade spin")

	var thumb: Node3D = knife.get_node("HandFire/ThumbMCP/ThumbPIP")
	var closed_thumb := thumb.rotation.x
	var previous := knife.quaternion
	var largest := 0.0
	var reach := 0.0
	var start := knife.position
	# LMB Slash 1 (forehand diagonal) & Slash 2 (alternating backhand).
	rig.notify_attack(TrialFighter.KNIFE)
	_expect(rig._knife_atk_kind == VmRig.KnifeAttack.SLASH_FOREHAND, "First LMB must play forehand slash")
	for frame in ceili(VmRig.SWING / DT) + 2:
		if frame == 2:
			rig.inspect()
		_tick()
		largest = maxf(largest, previous.angle_to(knife.quaternion))
		reach = maxf(reach, start.distance_to(knife.position))
		previous = knife.quaternion
		if frame == 2:
			_expect(rig._state == "idle", "Inspect interrupted an active slash")
	_expect(largest < deg_to_rad(10.0) and reach > 0.15, "Slash had a single-frame rotation jump or no reach")
	rig.notify_attack(TrialFighter.KNIFE)
	_expect(rig._knife_atk_kind == VmRig.KnifeAttack.SLASH_BACKHAND, "Rapid second LMB did not alternate to backhand slash")
	for _f in ceili(VmRig.SWING / DT) + 2:
		_tick()
	# RMB Front Heavy Stab & Backstab Ready Stance + Backstab Execution!
	rig.set_knife_backstab_ready(true)
	for _f in 40:
		_tick()
	_expect(rig._knife_backstab_blend > 0.85, "Backstab-ready stance did not raise Karambit")
	rig.notify_attack(TrialFighter.KNIFE, true, true)
	_expect(rig._knife_atk_kind == VmRig.KnifeAttack.STAB_BACK, "RMB backstab did not trigger STAB_BACK")
	for _f in ceili(VmRig.STAB_SWING / DT) + 2:
		_tick()
	rig.set_knife_backstab_ready(false)
	rig.notify_attack(TrialFighter.KNIFE, true, false)
	_expect(rig._knife_atk_kind == VmRig.KnifeAttack.STAB_FRONT, "RMB front stab did not trigger STAB_FRONT")
	for _f in ceili(VmRig.STAB_SWING / DT) + 2:
		_tick()
	# F Inspect + Hold-F Endless Finger-Ring Spin + F-R FR-Spin Flick!
	rig.inspect()
	rig.set_inspect_held(true)
	for _f in 180:
		_tick()
	_expect(rig._inspect_looping and absf(thumb.rotation.x - closed_thumb) > 0.5,
		"Holding F did not enter continuous CS2 Karambit finger-ring spin")
	rig.set_inspect_held(false)
	_expect(rig.knife_fr_flick(), "R during Karambit inspect did not trigger classic F-R reverse flick")
	for _f in ceili(VmRig.FR_FLICK_DUR / DT) + 4:
		_tick()
	_expect(blade.basis.is_equal_approx(Basis.IDENTITY), "F-R flick left stale blade spin")
	# Re-inspect and test smooth attack interrupt (no wrist snap!).
	rig.inspect()
	for frame in 100:
		_tick()
	_expect(absf(thumb.rotation.x - closed_thumb) > 0.5, "Thumb stayed closed during knife inspection")
	var inspected := knife.position
	rig.notify_attack(TrialFighter.KNIFE)
	_tick()
	_expect(rig._state == "idle" and knife.position.distance_to(inspected) < 0.025,
		"Interrupting inspect snapped the wrist or delayed the attack")
	for frame in ceili(VmRig.SWING / DT) + 2:
		_tick()
	_expect(blade.basis.is_equal_approx(Basis.IDENTITY), "Slash left a stale inspect spin")
	_expect(is_equal_approx(thumb.rotation.x, closed_thumb), "Knife inspection left the thumb open")
	print("VM_SLASH max_deg_per_tick=", snappedf(rad_to_deg(largest), 0.001), " karambit_cs2=deploy+dual_slash+stab+backstab+hold_F+FR")


func _check_pistol_inspect() -> void:
	var duration: float = VmRig.INSPECT_TIME[TrialFighter.PISTOL]
	var weapon := rig.weapons[TrialFighter.PISTOL]
	var support: Node3D = weapon.get_node("HandSupport")
	var hand: Dictionary = weapon.get_meta("handsupport_rig")
	var rest: Transform3D = support.get_meta("home")
	for ending in ["complete", "fire", "reload"]:
		_equip(TrialFighter.KNIFE)
		_equip(TrialFighter.PISTOL)
		rig.inspect()
		for quarter in 3:
			_tick(duration * 0.25)
			var sleeve := _screen_bounds(hand["forearm"])
			var slide := _screen_bounds(weapon.get_node("Slide").get_child(0))
			var grip := _screen_bounds(weapon.get_node("Mag").get_child(0))
			_expect(sleeve.position.y > maxf(slide.end.y, grip.end.y),
				"Pistol inspect hid the slide or grip behind the sleeve")
			_expect(not hand["rest"].visible, "Static support fingers persisted through inspect")
		if ending == "complete":
			_tick(duration * 0.26)
		else:
			if ending == "fire":
				rig.notify_attack(TrialFighter.PISTOL)
			else:
				actor.reloading = TrialFighter.RELOAD_DURATION[TrialFighter.PISTOL]
			var previous := support.global_position
			for frame in ceili(VmRig.INSPECT_RELEASE / DT) + 1:
				_tick()
				_expect(previous.distance_to(support.global_position) < 0.045, "Support wrist snapped on " + ending)
				previous = support.global_position
				if ending == "reload":
					actor.reloading -= DT
			if ending == "reload":
				_expect(rig._sup_live and rig._state == "reload", "Inspect failed to hand off to reload")
				_reload_phase(1.0)
		_expect(support.transform.is_equal_approx(rest) and hand["rest"].visible,
			"Pistol support hand did not return to its baked grip after " + ending)


func _screen_bounds(mesh: MeshInstance3D) -> Rect2:
	var result := Rect2()
	for surface in mesh.mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			var point := camera.unproject_position(mesh.to_global(vertices[i]))
			if surface == 0 and i == 0:
				result.position = point
			result = result.expand(point)
	return result


func _check_sleeves(weapon: Node3D) -> void:
	for key in ["handfire_rig", "handsupport_rig"]:
		var hand: Dictionary = weapon.get_meta(key)
		var sleeve: Node3D = hand["forearm"]
		var elbow := rig.to_local(sleeve.to_global(Vector3.BACK * float(hand["sleeve_length"])))
		var expected := VmRig.ELBOW_FIRE if key == "handfire_rig" else VmRig.ELBOW_SUPPORT
		_expect(elbow.distance_to(expected) < 0.001, "Sleeve missed its elbow during reload")


func _check_framing() -> void:
	_equip(TrialFighter.KNIFE)
	var knife := rig.weapons[TrialFighter.KNIFE]
	var mesh: MeshInstance3D = knife.get_node("Knife").get_child(0)
	var points := PackedVector3Array()
	for surface in mesh.mesh.get_surface_count():
		points.append_array(mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	for size in [Vector2i(1920, 1080), Vector2i(1440, 1080)]:
		root.size = size
		await process_frame
		_tick()
		var right := 0.0
		for point in points:
			right = maxf(right, camera.unproject_position(mesh.to_global(point)).x)
		var margin: float = size.x - right
		if size.x == 1920:
			_expect(is_equal_approx(knife.position.x, VmRig.BASE_POS[TrialFighter.KNIFE].x),
				"Widescreen idle grip shifted")
		_expect(margin > size.x * 0.03 and margin < size.x * 0.20,
			"Knife tip outside expected right margin at %s: %s px" % [size, margin])
		print("VM_KNIFE_FRAME viewport=", size, " tip_right_margin_px=", snappedf(margin, 0.1))


func _expect(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
