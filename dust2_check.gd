extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://dust2_check.gd
## Validates CS2 Dust2 geometry: spawn & teleport clearance, modern CS2 sightlines
## (T-Spawn Mid block, Suicide-to-CT Mid Doors gap, Long A, B Site), and real
## TrialFighter movement across all major ramps, stairs, tunnels, Xbox jump,
## July 2024 CT-to-Short solo self-boost, and crouch-jump B Window.

const Fighter = preload("res://fighter.gd")
const Dust2 = preload("res://dust2_world.gd")

var world: Dust2
var actor: Fighter
var dt: float
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	world = Dust2.new()
	root.add_child(world)
	await physics_frame
	await physics_frame
	_check_spawns()
	_check_sightlines()
	await _check_movement()
	for problem in errors:
		push_error(problem)
	print("DUST2_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _expect(ok: bool, problem: String) -> void:
	if not ok:
		errors.append(problem)


func _su(sx: float, sy: float, sz: float) -> Vector3:
	return Dust2.source_to_world(sx, sy, sz)


func _hull_clear(at: Vector3, height: float) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(Fighter.HULL_WIDTH, height, Fighter.HULL_WIDTH)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * height * 0.5)
	params.collision_mask = 1
	return world.get_world_3d().direct_space_state.intersect_shape(params, 8).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return world.get_world_3d().direct_space_state.intersect_ray(query)


func _check_spawns() -> void:
	for slot in Dust2.SPAWNS.size():
		var at: Vector3 = Dust2.SPAWNS[slot]
		_expect(_hull_clear(at, Fighter.STAND_HEIGHT), "Dust2 spawn %d standing hull collides" % slot)
		_expect(_hull_clear(at, Fighter.DUCK_HEIGHT), "Dust2 spawn %d crouched hull collides" % slot)
		for offset in [Vector3(0.35, 0, 0), Vector3(-0.35, 0, 0), Vector3(0, 0, 0.35), Vector3(0, 0, -0.35)]:
			_expect(_hull_clear(at + offset, Fighter.STAND_HEIGHT), "Dust2 spawn %d hull collides at %s" % [slot, offset])
	for idx in Dust2.TELEPORTS.size():
		var tp: Dictionary = Dust2.TELEPORTS[idx]
		var pos: Vector3 = tp["pos"]
		_expect(_hull_clear(pos, Fighter.STAND_HEIGHT), "Dust2 teleport %d (%s) standing hull collides" % [idx, tp["name"]])
	print("DUST2 spawns & teleports checked count=", Dust2.TELEPORTS.size())


func _check_sightlines() -> void:
	# 1. Modern CS2 T Spawn blocking wall MUST block T Spawn -> Mid Doors sniper line.
	var t_eye := _su(-650, -780, 128) + Vector3.UP * Fighter.STAND_EYE
	var mid_doors_eye := _su(-458, 1710, -120) + Vector3.UP * Fighter.STAND_EYE
	_expect(not _ray(t_eye, mid_doors_eye).is_empty(), "CS2 T-Spawn blocking wall must block T-Spawn to Mid Doors sightline")

	# 2. Suicide -> Mid Doors narrow vertical gap -> CT Mid MUST be open!
	var suicide_eye := _su(-458, -320, 0) + Vector3.UP * Fighter.STAND_EYE
	var ct_mid_eye := _su(-458, 2240, -120) + Vector3.UP * Fighter.STAND_EYE
	_expect(_ray(suicide_eye, ct_mid_eye).is_empty(), "Suicide to CT Mid through Mid Doors crack should be open")

	# 3. Left & right Mid Door leaves MUST block bullets outside the central gap.
	_expect(not _ray(_su(-535, 1550, -56), _su(-535, 1900, -56)).is_empty(), "Mid left door leaf should block")
	_expect(not _ray(_su(-380, 1550, -56), _su(-380, 1900, -56)).is_empty(), "Mid right door leaf should block")

	# 4. Long A avenue sightline from Long Corner to A Site.
	_expect(_ray(_su(1420, 1300, 64), _su(1420, 2680, 128)).is_empty(), "Long A to A Ramp/Goose sightline should be open")

	# 5. B Window sill blocks lower body and lintel blocks standing eye from scaffolding.
	_expect(not _ray(_su(-1230, 2670, 20), _su(-1460, 2670, 20)).is_empty(), "B Window sill should block low ray")
	_expect(_ray(_su(-1230, 2670, 76), _su(-1460, 2670, 76)).is_empty(), "B Window opening should pass mid-height ray")
	_expect(not _ray(_su(-1230, 2670, 130), _su(-1460, 2670, 130)).is_empty(), "B Window lintel should block high ray")

	# 6. Standing behind Xbox hides from Lower Mid / Mid Doors at crouch height.
	_expect(not _ray(_su(-315, 1650, -76), _su(-315, 1340, -76)).is_empty(), "Xbox should block Lower Mid crouch line")
	print("DUST2 sightlines checked")


func _spawn_actor(sx: float, sy: float, sz: float, yaw: float) -> void:
	if is_instance_valid(actor):
		actor.free()
	actor = Fighter.new()
	actor.position = _su(sx, sy, sz) + Vector3.UP * 0.04
	actor.yaw = yaw
	world.add_child(actor)
	for _i in 64:
		await _tick({})
		if actor.grounded:
			return
	_expect(false, "Actor did not settle at source (%.0f, %.0f, %.0f), ended %s" % [sx, sy, sz, actor.position])


func _tick(command: Dictionary) -> void:
	await physics_frame
	actor.step(command, dt)


func _run_ticks(count: int, command: Dictionary) -> void:
	for _i in count:
		await _tick(command)


func _source_pos() -> Vector3:
	return Vector3(actor.position.x / Dust2.U + Dust2.OX, -actor.position.z / Dust2.U + Dust2.OY, actor.position.y / Dust2.U + Dust2.OZ)


func _check_movement() -> void:
	var fwd := {"move": Vector2(0, -1)}

	# 1. CS2 JULY 2024 CT-TO-SHORT SOLO SELF-BOOST!
	# Start on Elevator boost pad (X=735, Y=2308, Z=-84) facing North toward Crate 1 (Z=-36).
	await _spawn_actor(735, 2308, -84, 0.0)
	await _run_ticks(8, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true, "crouch": true})
	await _run_ticks(55, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(30, {})
	var p1 := _source_pos()
	_expect(actor.grounded and absf(p1.z - (-36.0)) < 5.0, "CT-Short boost step 1 failed: %s" % p1)
	# Turn West (yaw +PI/2) and jump onto Crate 2 (Z=+14).
	actor.yaw = PI * 0.5
	await _run_ticks(12, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true, "crouch": true})
	await _run_ticks(65, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(25, fwd)
	await _run_ticks(15, {})
	var p2 := _source_pos()
	_expect(actor.grounded and absf(p2.z - 14.0) < 5.0, "CT-Short boost step 2 failed: %s" % p2)
	# Turn North (yaw 0), walk toward the north edge of Crate 2, then crouch-jump onto A Short ledge (Z=+64)!
	actor.yaw = 0.0
	await _run_ticks(30, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true})
	await _run_ticks(10, fwd)
	await _run_ticks(65, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(35, fwd)
	var p3 := _source_pos()
	_expect(actor.grounded and absf(p3.z - 64.0) < 5.0 and p3.y > 2450.0, "CT-Short boost final jump to Short failed: %s" % p3)
	print("DUST2 ct-short self-boost z=", snappedf(p1.z, 0.1), " -> ", snappedf(p2.z, 0.1), " -> ", snappedf(p3.z, 0.1), " y=", snappedf(p3.y, 0.1))

	# 2. XBOX SOLO CROUCH-JUMP TO CATWALK!
	await _spawn_actor(-410, 1440, -120, -PI * 0.5) # Facing +X (East) toward Xbox
	await _run_ticks(18, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true, "crouch": true})
	await _run_ticks(55, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(20, {})
	var px1 := _source_pos()
	_expect(actor.grounded and absf(px1.z - (-64.0)) < 6.0, "Xbox jump 1 failed: %s" % px1)
	# Walk to east edge of Xbox, then jump + mid-air crouch onto Catwalk (-8 -> 0)!
	await _run_ticks(34, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true})
	await _run_ticks(10, fwd)
	await _run_ticks(65, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(60, fwd)
	var px2 := _source_pos()
	_expect(actor.grounded and px2.z > -4.0 and px2.x > -235.0, "Xbox-to-Catwalk jump failed: %s" % px2)
	print("DUST2 xbox->catwalk z=", snappedf(px1.z, 0.1), " -> ", snappedf(px2.z, 0.1), " x=", snappedf(px2.x, 0.1))

	# 3. SHORT STAIRS smooth walk (Catwalk Z=0 -> A Short Z=+64).
	await _spawn_actor(370, 1550, 0, 0.0)
	await _run_ticks(290, fwd)
	var ps := _source_pos()
	_expect(actor.grounded and absf(ps.z - 64.0) < 4.0 and ps.y > 1860.0, "Short stairs walk failed: %s" % ps)
	print("DUST2 short stairs y=", snappedf(ps.y, 0.1), " z=", snappedf(ps.z, 0.1))

	# 4. CT SPAWN UNDERPASS -> ELEVATOR RAMP -> LONG CROSS smooth walk.
	await _spawn_actor(180, 2240, -120, -PI * 0.5) # Facing East (+X)
	await _run_ticks(740, fwd)
	var pct := _source_pos()
	_expect(actor.grounded and absf(pct.z - 0.0) < 6.0 and pct.x > 1250.0, "CT underpass to Long Cross walk failed: %s" % pct)
	print("DUST2 ct-to-long x=", snappedf(pct.x, 0.1), " z=", snappedf(pct.z, 0.1))

	# 5. A RAMP smooth walk (Long Cross Z=0 -> A Site Z=+64).
	await _spawn_actor(1440, 2180, 0, 0.0)
	await _run_ticks(380, fwd)
	var pa := _source_pos()
	_expect(actor.grounded and absf(pa.z - 64.0) < 4.0 and pa.y > 2630.0, "A Ramp walk failed: %s" % pa)
	print("DUST2 a-ramp y=", snappedf(pa.y, 0.1), " z=", snappedf(pa.z, 0.1))

	# 6. B WINDOW crouch-jump from CT Mid scaffolding (Z=+4) through window into B Site!
	await _spawn_actor(-1220, 2670, 4, PI * 0.5) # Facing West (-X) toward B Window
	await _run_ticks(16, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true, "crouch": true})
	await _run_ticks(210, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(35, {})
	var pbw := _source_pos()
	_expect(actor.grounded and pbw.x < -1355.0 and pbw.z >= 28.0, "B Window crouch-jump failed: %s" % pbw)
	print("DUST2 b-window crouch-jump x=", snappedf(pbw.x, 0.1), " z=", snappedf(pbw.z, 0.1))

	# 7. UPPER TUNNELS -> B SITE exit ramp smooth walk.
	await _spawn_actor(-1980, 1420, 64, 0.0)
	await _run_ticks(340, fwd)
	var pbt := _source_pos()
	_expect(actor.grounded and absf(pbt.z - 0.0) < 5.0 and pbt.y > 1860.0, "Upper Tunnels to B Site walk failed: %s" % pbt)
	print("DUST2 upper-tunnels->B y=", snappedf(pbt.y, 0.1), " z=", snappedf(pbt.z, 0.1))

	# 8. UPPER TUNNELS -> L-STAIRS -> LOWER TUNNELS -> LOWER MID.
	await _spawn_actor(-1420, 1140, 64, -PI * 0.5) # East down Flight 1
	await _run_ticks(260, fwd)
	var plt1 := _source_pos()
	_expect(actor.grounded and plt1.z < -20.0 and plt1.x > -1140.0, "Tunnel stairs flight 1 failed: %s" % plt1)
	actor.yaw = 0.0 # North down Flight 2
	await _run_ticks(240, fwd)
	var plt2 := _source_pos()
	_expect(actor.grounded and absf(plt2.z - (-120.0)) < 6.0 and plt2.y > 1400.0, "Tunnel stairs flight 2 failed: %s" % plt2)
	actor.yaw = -PI * 0.5 # East through Lower Tunnels into Lower Mid
	await _run_ticks(460, fwd)
	var plt3 := _source_pos()
	_expect(actor.grounded and absf(plt3.z - (-120.0)) < 6.0 and plt3.x > -520.0, "Lower Tunnels to Lower Mid failed: %s" % plt3)
	print("DUST2 tunnels->mid x=", snappedf(plt3.x, 0.1), " z=", snappedf(plt3.z, 0.1))

	# 9. LONG DOORS (Bedroom) walk-through & PIT ramp & PIT PLAT stairs!
	await _spawn_actor(640, 240, 0, 0.0)
	await _run_ticks(440, fwd)
	var pld := _source_pos()
	_expect(actor.grounded and pld.y > 850.0, "Long Doors walk-through failed: %s" % pld)
	await _spawn_actor(1420, 860, 0, PI) # South down Pit ramp
	await _run_ticks(380, fwd)
	var ppit := _source_pos()
	_expect(actor.grounded and absf(ppit.z - (-112.0)) < 5.0 and ppit.y < 360.0, "Pit ramp walk failed: %s" % ppit)
	await _spawn_actor(1700, 1020, 0, PI) # South up Pit Plat stairs
	await _run_ticks(260, fwd)
	var pplat := _source_pos()
	_expect(actor.grounded and absf(pplat.z - 64.0) < 5.0 and pplat.y < 800.0, "Pit Plat stairs walk failed: %s" % pplat)
	print("DUST2 long-doors y=", snappedf(pld.y, 0.1), " pit z=", snappedf(ppit.z, 0.1), " pit-plat z=", snappedf(pplat.z, 0.1))

	# 10. T PLAT STAIRS to Outside Tunnels & T SPAWN EAST RAMP to Outside Long.
	await _spawn_actor(-1900, -480, 128, 0.0)
	await _run_ticks(320, fwd)
	var ptun := _source_pos()
	_expect(actor.grounded and absf(ptun.z - 0.0) < 5.0 and ptun.y > -80.0, "T Plat stairs to Outside Tunnels failed: %s" % ptun)
	await _spawn_actor(-260, -780, 128, -PI * 0.5)
	await _run_ticks(380, fwd)
	var ptlong := _source_pos()
	_expect(actor.grounded and absf(ptlong.z - 0.0) < 5.0 and ptlong.x > 260.0, "T Spawn east ramp to Outside Long failed: %s" % ptlong)
	print("DUST2 t-plat->out-tun y=", snappedf(ptun.y, 0.1), " t-spawn->out-long x=", snappedf(ptlong.x, 0.1))

	# 11. MID DOORS & B DOORS smooth player walk-through!
	await _spawn_actor(-456, 1580, -120, 0.0)
	await _run_ticks(190, fwd)
	var pmd := _source_pos()
	_expect(actor.grounded and pmd.y > 1800.0, "Mid Doors walk-through failed: %s" % pmd)
	await _spawn_actor(-1220, 2215, -14, PI * 0.5) # West through B Doors into B Site
	await _run_ticks(190, fwd)
	var pbd := _source_pos()
	_expect(actor.grounded and pbd.x < -1420.0, "B Doors walk-through failed: %s" % pbd)
	print("DUST2 mid-doors y=", snappedf(pmd.y, 0.1), " b-doors x=", snappedf(pbd.x, 0.1))
