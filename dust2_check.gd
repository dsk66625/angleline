extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://dust2_check.gd
## Exhaustive CS2 Dust2 geometry & integrity verifier:
##   1. Spawn & teleport clearance + grounded floor checks
##   2. Dense 32 u playable-interior void-pit scan (zero holes across entire map!)
##   3. BFS walkability leak check (zero escapes outside POLY_OUTER!)
##   4. Live CS2 OpenPrefirePrac Z-elevation truth verification (20 callouts)
##   5. CS2 sightlines & Bedroom/Mid-Wall enclosure checks
##   6. 14 real TrialFighter physics/movement/jump/boost checks (including July 2024
##      CT-to-Short self-boost, Xbox->Catwalk, B Window scaffolding crouch-jump,
##      curved tunnels stairs both ways, Deep Pit -182 u, A Ramp -> Goose +128 u).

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
	_check_lighting()
	_check_spawns()
	_check_watertight_grid()
	_check_cs2_elevations()
	_check_sightlines()
	await _check_movement()
	for problem in errors:
		push_error(problem)
	print("DUST2_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _check_lighting() -> void:
	var next := 1
	for finish: String in Dust2.LightLayout.SPANS:
		var span: Array = Dust2.LightLayout.SPANS[finish]
		var boxes: Array = world._boxes.get(finish, [])
		_expect(span[0] == next and boxes.size() == span[1] and hash(boxes) == span[2],
			"Light atlas out of date for %s. Run art/dust2/bake_light.py" % finish)
		next += span[1]
	_expect(Dust2.LIGHT_INDEX.get_width() == 12 and Dust2.LIGHT_INDEX.get_height() == next,
		"Missing per-face light rectangles")
	_expect(Dust2.LIGHT_MAP.get_size() == Vector2(2048, 2048), "Wrong light atlas dimensions")
	_expect(world.has_node("CourtyardDetails"), "Missing courtyard mesh")
	print("LIGHT_CHECK receivers=", next - 1, " finishes=", Dust2.LightLayout.SPANS.size())


func _expect(ok: bool, problem: String) -> void:
	if not ok and problem not in errors:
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


func _floor_z_at(sx: float, sy: float, start_z: float = 210.0) -> float:
	var query := PhysicsRayQueryParameters3D.create(_su(sx, sy, start_z), _su(sx, sy, -235.0), 1)
	query.hit_from_inside = true
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return -9999.0
	return (hit["position"].y / Dust2.U) + Dust2.OZ


func _pt_in_poly(p: Vector2, poly: Array[Vector2]) -> bool:
	var inside := false
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		if ((a.y > p.y) != (b.y > p.y)) and (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x):
			inside = not inside
	return inside


func _is_playable_xy(sx: float, sy: float) -> bool:
	var p := Vector2(sx, sy)
	if not _pt_in_poly(p, Dust2.POLY_OUTER):
		return false
	for island in [Dust2.POLY_ISLAND_B_MID, Dust2.POLY_ISLAND_WEST_MID, Dust2.POLY_ISLAND_T_CENTER, Dust2.POLY_ISLAND_LONG_MID, Dust2.POLY_ISLAND_MID_CT]:
		if _pt_in_poly(p, island):
			return false
	if sx >= -1345.2 and sx <= -1293.5 and sy >= 2296.3 and sy <= 2649.4:
		return false
	return true


func _check_spawns() -> void:
	for slot in Dust2.SPAWNS.size():
		var at: Vector3 = Dust2.SPAWNS[slot]
		_expect(_hull_clear(at, Fighter.STAND_HEIGHT), "Dust2 spawn %d standing hull collides" % slot)
		_expect(_hull_clear(at, Fighter.DUCK_HEIGHT), "Dust2 spawn %d crouched hull collides" % slot)
		for offset in [Vector3(0.35, 0, 0), Vector3(-0.35, 0, 0), Vector3(0, 0, 0.35), Vector3(0, 0, -0.35)]:
			_expect(_hull_clear(at + offset, Fighter.STAND_HEIGHT), "Dust2 spawn %d hull collides at %s" % [slot, offset])
		var under := _ray(at + Vector3.UP * 0.4, at + Vector3.DOWN * 0.3)
		_expect(not under.is_empty(), "Dust2 spawn %d has no floor beneath it" % slot)
	for idx in Dust2.TELEPORTS.size():
		var tp: Dictionary = Dust2.TELEPORTS[idx]
		var pos: Vector3 = tp["pos"]
		_expect(_hull_clear(pos, Fighter.STAND_HEIGHT), "Dust2 teleport %d (%s) standing hull collides" % [idx, tp["name"]])
		var under := _ray(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 0.4)
		_expect(not under.is_empty(), "Dust2 teleport %d (%s) has no floor beneath it" % [idx, tp["name"]])
	var mid_door_gap := _su(-416.0, 1624.0, -56.0)
	for team in Dust2.TEAM_SPAWNS.size():
		var list: Array = Dust2.TEAM_SPAWNS[team]
		_expect(list.size() >= 16, "Dust2 team %d has fewer than 16 spawns" % team)
		for i in list.size():
			var at: Vector3 = list[i]
			_expect(_hull_clear(at, Fighter.STAND_HEIGHT), "Dust2 team %d spawn %d standing hull collides" % [team, i])
			_expect(_hull_clear(at, Fighter.DUCK_HEIGHT), "Dust2 team %d spawn %d crouched hull collides" % [team, i])
			var under := _ray(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.3)
			_expect(not under.is_empty() and absf(under["position"].y - (at.y - 0.02)) < 0.06,
				"Dust2 team %d spawn %d floor mismatch" % [team, i])
			if team == 0:
				_expect(not _ray(at + Vector3.UP * Fighter.STAND_EYE, mid_door_gap).is_empty(),
					"Dust2 T team spawn %d has direct sightline to Mid Doors" % i)
			for j in range(i + 1, list.size()):
				_expect(at.distance_to(list[j]) >= 1.5, "Dust2 team %d spawns %d and %d too close" % [team, i, j])
	# Verify A & B bombsite anchors and bomb_site_at() inclusion/exclusion.
	for pair in [["A", Dust2.SITE_A_ANCHOR], ["B", Dust2.SITE_B_ANCHOR]]:
		var site_name: String = pair[0]
		var anchor: Vector3 = pair[1]
		_expect(_hull_clear(anchor, Fighter.STAND_HEIGHT), "Dust2 site %s anchor standing hull collides" % site_name)
		var under_site := _ray(anchor + Vector3.UP * 0.5, anchor + Vector3.DOWN * 0.3)
		_expect(not under_site.is_empty(), "Dust2 site %s anchor has no floor beneath it" % site_name)
		_expect(Dust2.bomb_site_at(anchor) == site_name, "Dust2.bomb_site_at(SITE_%s_ANCHOR) mismatch" % site_name)
	_expect(Dust2.bomb_site_at(Dust2.SPAWNS[0]) == "", "T Spawn must not be inside a bombsite")
	_expect(Dust2.bomb_site_at(Dust2.SPAWNS[1]) == "", "CT Spawn must not be inside a bombsite")
	_expect(Dust2.bomb_site_at(_su(-416.0, 1624.0, -120.0)) == "", "Mid Doors must not be inside a bombsite")
	print("DUST2 spawns & teleports checked count=", Dust2.TELEPORTS.size(), " team_spawns=", Dust2.TEAM_SPAWNS[0].size() * 2, " bombsites=2")


func _check_watertight_grid() -> void:
	# 1. Dense 32 u void-pit audit across the entire playable CS2 Dust2 floorplan!
	var checked := 0
	var voids: Array[String] = []
	var sx := -2200.0
	while sx <= 1800.0:
		var sy := -1160.0
		while sy <= 3120.0:
			if _is_playable_xy(sx, sy):
				checked += 1
				# Start below ceilings when inside Lower Tunnels or CT Spawn underpass so we hit actual floor.
				var probe_z := 180.0
				if sx >= -1220.0 and sx <= -510.0 and sy >= 1312.0 and sy <= 1545.0:
					probe_z = 45.0
				elif sx >= 268.0 and sx <= 526.0 and sy >= 2040.0 and sy <= 2564.0:
					probe_z = 45.0
				elif sx >= -511.0 and sx <= -368.0 and sy >= -442.0 and sy <= -306.0:
					probe_z = 80.0
				var fz := _floor_z_at(sx, sy, probe_z)
				if fz < -200.0:
					voids.append("(%.0f,%.0f)" % [sx, sy])
			sy += 32.0
		sx += 32.0
	if not voids.is_empty():
		_expect(false, "Void holes detected at %d playable cells, first 12: %s" % [voids.size(), ", ".join(voids.slice(0, 12))])

	# 2. 3D BFS walkability leak test from T Spawn & CT Spawn on a 48 u grid:
	# verifies ZERO perimeter leaks (cannot step outside POLY_OUTER anywhere!).
	var step := 48.0
	var visited := {}
	var queue: Array[Vector3] = [
		Vector3(-696.0, -806.0, 120.0),
		Vector3(180.0, 2380.0, -120.0),
		Vector3(1430.0, 260.0, -182.0),
		Vector3(-1960.0, 2700.0, 36.0),
		Vector3(-1780.0, 1150.0, 40.0),
		Vector3(1120.0, 2560.0, 96.0),
	]
	var leaks: Array[String] = []
	while not queue.is_empty():
		var cur: Vector3 = queue.pop_front()
		var key := Vector3i(roundi(cur.x / step), roundi(cur.y / step), roundi(cur.z / 72.0))
		if visited.has(key):
			continue
		visited[key] = true
		if not _pt_in_poly(Vector2(cur.x, cur.y), Dust2.POLY_OUTER):
			leaks.append("(%.0f,%.0f,%.0f)" % [cur.x, cur.y, cur.z])
			if leaks.size() >= 8:
				break
			continue
		for d: Vector2 in [Vector2(step, 0), Vector2(-step, 0), Vector2(0, step), Vector2(0, -step)]:
			var nx: float = cur.x + d.x
			var ny: float = cur.y + d.y
			# Check horizontal torso ray at +36 u above current floor (blocks solid walls!).
			var hq := PhysicsRayQueryParameters3D.create(_su(cur.x, cur.y, cur.z + 36.0), _su(nx, ny, cur.z + 36.0), 1)
			hq.hit_from_inside = true
			if not world.get_world_3d().direct_space_state.intersect_ray(hq).is_empty():
				continue
			# Probe floor at neighbor starting +44 u above current Z (climbs ramps, drops down ledges).
			var nz := _floor_z_at(nx, ny, cur.z + 44.0)
			if nz < -200.0:
				leaks.append("VOID_STEP(%.0f,%.0f->%.0f,%.0f)" % [cur.x, cur.y, nx, ny])
				if leaks.size() >= 8:
					break
				continue
			if nz - cur.z <= 28.0:
				var nkey := Vector3i(roundi(nx / step), roundi(ny / step), roundi(nz / 72.0))
				if not visited.has(nkey):
					queue.append(Vector3(nx, ny, nz))
	if not leaks.is_empty():
		_expect(false, "Perimeter/void leaks in BFS walkability scan: %s" % ", ".join(leaks))
	print("DUST2 watertight grid checked=", checked, " voids=", voids.size(), " bfs_cells=", visited.size(), " leaks=", leaks.size())


func _check_cs2_elevations() -> void:
	# Real live CS2 de_dust2 floor Z benchmarks (from OpenPrefirePrac CS2 captures).
	var samples := [
		["T Spawn", -696.0, -806.0, 120.0, 14.0, 210.0],
		["T Plat", -1569.0, -357.0, 124.0, 14.0, 210.0],
		["Outside Tunnels", -1940.0, 420.0, 11.0, 14.0, 180.0],
		["Upper B Tunnels", -1780.0, 1150.0, 40.0, 12.0, 180.0],
		["Lower B Tunnels", -870.0, 1430.0, -108.0, 12.0, 40.0],
		["B Site Floor", -1543.0, 2077.0, 4.0, 12.0, 180.0],
		["B Bombsite", -1545.0, 2799.0, 10.0, 12.0, 180.0],
		["B Back Plat", -2078.0, 3050.0, 36.0, 12.0, 180.0],
		["B Window Sill", -1318.0, 2682.0, 122.0, 10.0, 175.0],
		["B Window Scaff", -1216.0, 2659.0, 82.0, 10.0, 175.0],
		["Lower Mid", -450.0, 1680.0, -120.0, 10.0, 10.0],
		["CT Spawn", 198.0, 2404.0, -120.0, 10.0, 40.0],
		["Catwalk", 310.0, 1550.0, 2.0, 10.0, 180.0],
		["Ninja Cubby", 450.0, 1700.0, 2.0, 10.0, 180.0],
		["A Short", 395.0, 2050.0, 96.0, 10.0, 210.0],
		["A Site", 1120.0, 2560.0, 96.0, 10.0, 210.0],
		["Goose", 1138.0, 2934.0, 128.0, 10.0, 210.0],
		["Long A", 1420.0, 1600.0, 0.0, 10.0, 180.0],
		["Deep Pit", 1430.0, 240.0, -182.0, 10.0, 180.0],
		["Pit Plat", 1700.0, 520.0, 56.0, 10.0, 180.0],
	]
	for s in samples:
		var z := _floor_z_at(s[1], s[2], s[5])
		_expect(absf(z - float(s[3])) <= float(s[4]),
			"CS2 elevation mismatch at %s (%.0f,%.0f): got %.1f expected %.1f +- %.0f" % [s[0], s[1], s[2], z, s[3], s[4]])
	print("DUST2 CS2 Z-elevations verified count=", samples.size())


func _check_sightlines() -> void:
	# 1. Modern CS2 Hanging Suicide Mid-blocker wall MUST block ALL T Spawn -> Mid Doors sightlines
	#    (center, back wall, right behind Suicide, right at the drop lip, standing AND crouched!).
	var mid_doors_targets := [
		_su(-417, 1624, -120) + Vector3.UP * Fighter.STAND_EYE,
		_su(-417, 1624, -120) + Vector3.UP * Fighter.DUCK_EYE,
		_su(-417, 1624, 18),
		_su(-417, 2240, -120) + Vector3.UP * Fighter.STAND_EYE,
	]
	var t_spawn_eyes := [
		["center stand", _su(-696, -806, 120) + Vector3.UP * Fighter.STAND_EYE],
		["back-wall stand", _su(-417, -1060, 120) + Vector3.UP * Fighter.STAND_EYE],
		["back-wall crouch", _su(-417, -1060, 120) + Vector3.UP * Fighter.DUCK_EYE],
		["mid-terrace stand", _su(-417, -806, 120) + Vector3.UP * Fighter.STAND_EYE],
		["mid-terrace crouch", _su(-417, -806, 120) + Vector3.UP * Fighter.DUCK_EYE],
		["drop-lip center stand", _su(-417, -630, 120) + Vector3.UP * Fighter.STAND_EYE],
		["drop-lip center crouch", _su(-417, -630, 120) + Vector3.UP * Fighter.DUCK_EYE],
		["drop-lip east stand", _su(-368, -630, 120) + Vector3.UP * Fighter.STAND_EYE],
		["drop-lip east crouch", _su(-368, -630, 120) + Vector3.UP * Fighter.DUCK_EYE],
		["east-slope stand", _su(-220, -806, 90) + Vector3.UP * Fighter.STAND_EYE],
	]
	for src in t_spawn_eyes:
		for tgt: Vector3 in mid_doors_targets:
			_expect(not _ray(src[1], tgt).is_empty(),
				"T Spawn (%s) -> Mid Doors/CT Mid sightline MUST be blocked!" % src[0])

	# 2. Suicide (right after drop off T Spawn AND further north) -> Mid Doors crack -> CT Mid MUST be open!
	var ct_mid_eye := _su(-417, 2240, -120) + Vector3.UP * Fighter.STAND_EYE
	_expect(_ray(_su(-417, -540, 8) + Vector3.UP * Fighter.STAND_EYE, ct_mid_eye).is_empty(),
		"Suicide drop pit (-540) -> Mid Doors crack -> CT Mid sightline should be open")
	_expect(_ray(_su(-417, -360, 8) + Vector3.UP * Fighter.STAND_EYE, ct_mid_eye).is_empty(),
		"Suicide tunnel (-360) -> Mid Doors crack -> CT Mid sightline should be open")

	# 2b. A Short / A Site / Goose MUST NOT see B Doors or CT Mid!
	var b_doors_eye := _su(-1320, 2200, 10) + Vector3.UP * Fighter.STAND_EYE
	var ct_mid_west_eye := _su(-600, 2300, -120) + Vector3.UP * Fighter.STAND_EYE
	for a_pt in [
		["A Short south", _su(380, 2120, 96)],
		["A Short mid", _su(380, 2350, 96)],
		["A Short north", _su(420, 2650, 96)],
		["A Site", _su(1120, 2560, 96)],
		["Goose", _su(1420, 2960, 128)],
	]:
		var a_eye: Vector3 = a_pt[1] + Vector3.UP * Fighter.STAND_EYE
		_expect(not _ray(a_eye, b_doors_eye).is_empty(), "%s MUST NOT see B Doors!" % a_pt[0])
		_expect(not _ray(a_eye, ct_mid_west_eye).is_empty(), "%s MUST NOT see CT Mid!" % a_pt[0])

	# 3. Left & right Mid Door leaves MUST block bullets outside the central slit.
	_expect(not _ray(_su(-475, 1480, -56), _su(-475, 1780, -56)).is_empty(), "Mid left door leaf should block")
	_expect(not _ray(_su(-355, 1480, -56), _su(-355, 1780, -56)).is_empty(), "Mid right door leaf should block")

	# 4. Regression check: Long Doors Bedroom MUST have solid west & east walls!
	_expect(not _ray(_su(430, 420, 48), _su(630, 420, 48)).is_empty(), "Bedroom west wall must block Palm->Bedroom")
	_expect(not _ray(_su(630, 500, 48), _su(1020, 500, 48)).is_empty(), "Bedroom east wall must block Bedroom->Pit sidewalk")

	# 5. Deep Pit bottom (-182 u) is sheltered from A Site, while Pit head-glitch (-48 u) sees A Ramp/Goose!
	_expect(not _ray(_su(1430, 260, -182) + Vector3.UP * Fighter.STAND_EYE, _su(1430, 2680, 128)).is_empty(),
		"Deep Pit bottom should be sheltered below Long A lip")
	_expect(_ray(_su(1430, 680, -48) + Vector3.UP * Fighter.STAND_EYE, _su(1430, 2680, 128)).is_empty(),
		"Pit head-glitch to A Ramp/Goose sightline should be open")

	# 6. Open-top B Window: sill (+122) blocks low ray, mid & HIGH sky rays pass freely, standing hull clear on sill!
	_expect(not _ray(_su(-1220, 2682, 95), _su(-1460, 2682, 95)).is_empty(), "B Window sill must block low ray")
	_expect(_ray(_su(-1220, 2682, 154), _su(-1460, 2682, 154)).is_empty(), "B Window opening must pass mid-height ray")
	_expect(_ray(_su(-1220, 2682, 220), _su(-1460, 2682, 220)).is_empty(), "B Window open top must pass high ray (+220)")
	_expect(_ray(_su(-1220, 2682, 320), _su(-1460, 2682, 320)).is_empty(), "B Window open top must pass sky ray (+320)")
	_expect(_hull_clear(_su(-1318, 2682, 122.5), Fighter.STAND_HEIGHT), "Standing hull must fit cleanly on top of open B Window sill")

	# 7. Standing behind Xbox hides from Lower Mid / Mid Doors at crouch height.
	_expect(not _ray(_su(-305, 1540, -76), _su(-305, 1320, -76)).is_empty(), "Xbox must block Lower Mid crouch line")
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


func _crouch_jump_forward(run_ticks: int, air_ticks: int = 62) -> void:
	var fwd := {"move": Vector2(0, -1)}
	if run_ticks > 0:
		await _run_ticks(run_ticks, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true})
	await _run_ticks(8, fwd)
	await _run_ticks(air_ticks, {"move": Vector2(0, -1), "crouch": true})
	await _run_ticks(18, {})


func _check_movement() -> void:
	var fwd := {"move": Vector2(0, -1)}

	# 1. CS2 JULY 2024 CT-TO-SHORT SOLO SELF-BOOST (Ramp -> -12 -> +25 -> +67 -> Short +96)!
	await _spawn_actor(845, 2360, -30, PI * 0.5) # Facing West (-X) on smooth Elevator Ramp
	await _crouch_jump_forward(18, 66)
	await _run_ticks(16, {})
	var b1 := _source_pos()
	_expect(actor.grounded and absf(b1.z - (-12.0)) < 6.0, "CT-Short boost step 1 (-12) failed: %s" % b1)
	await _crouch_jump_forward(22, 56)
	var b2 := _source_pos()
	_expect(actor.grounded and absf(b2.z - 25.0) < 6.0, "CT-Short boost step 2 (+25) failed: %s" % b2)
	await _crouch_jump_forward(26, 60)
	var b3 := _source_pos()
	_expect(actor.grounded and absf(b3.z - 67.0) < 6.0, "CT-Short boost step 3 (+67) failed: %s" % b3)
	actor.yaw = 0.0 # Face North (+Y) toward A Short ledge (+96)
	await _crouch_jump_forward(22, 60)
	var b4 := _source_pos()
	_expect(actor.grounded and absf(b4.z - 96.0) < 5.0 and b4.y > 2425.0, "CT-Short boost final jump to Short (+96) failed: %s" % b4)
	print("DUST2 ct-short self-boost z=", snappedf(b1.z, 0.1), " -> ", snappedf(b2.z, 0.1), " -> ", snappedf(b3.z, 0.1), " -> ", snappedf(b4.z, 0.1))

	# 2. XBOX SOLO CROUCH-JUMP TO CATWALK (-120 -> -58 -> +2)!
	await _spawn_actor(-398, 1432, -120, -PI * 0.5) # Facing East (+X) toward Xbox
	await _crouch_jump_forward(16, 62)
	var px1 := _source_pos()
	_expect(actor.grounded and absf(px1.z - (-58.0)) < 6.0, "Xbox jump 1 (-58) failed: %s" % px1)
	await _crouch_jump_forward(34, 65)
	await _run_ticks(30, fwd)
	var px2 := _source_pos()
	_expect(actor.grounded and absf(px2.z - 2.0) < 5.0 and px2.x > -235.0, "Xbox-to-Catwalk jump (+2) failed: %s" % px2)
	print("DUST2 xbox->catwalk z=", snappedf(px1.z, 0.1), " -> ", snappedf(px2.z, 0.1), " x=", snappedf(px2.x, 0.1))

	# 3. SHORT STAIRS smooth walk (Catwalk +2 -> A Short +96).
	await _spawn_actor(320, 1560, 2, 0.0)
	await _run_ticks(260, fwd)
	var ps := _source_pos()
	_expect(actor.grounded and absf(ps.z - 96.0) < 4.0 and ps.y > 1830.0, "Short stairs walk failed: %s" % ps)
	print("DUST2 short stairs y=", snappedf(ps.y, 0.1), " z=", snappedf(ps.z, 0.1))

	# 4. CT SPAWN UNDERPASS -> ELEVATOR RAMP -> LONG CROSS smooth walk (-120 -> 0).
	await _spawn_actor(180, 2200, -120, -PI * 0.5) # Facing East (+X)
	await _run_ticks(700, fwd)
	var pct := _source_pos()
	_expect(actor.grounded and absf(pct.z - 0.0) < 5.0 and pct.x > 1250.0, "CT underpass to Long Cross failed: %s" % pct)
	print("DUST2 ct-to-long x=", snappedf(pct.x, 0.1), " z=", snappedf(pct.z, 0.1))

	# 5. A RAMP smooth walk (Long Cross 0 -> Goose +128) & Goose -> A Site (+128 -> +96).
	await _spawn_actor(1440, 2180, 0, 0.0)
	await _run_ticks(480, fwd)
	var pg := _source_pos()
	_expect(actor.grounded and absf(pg.z - 128.0) < 4.0 and pg.y > 2840.0, "A Ramp to Goose (+128) walk failed: %s" % pg)
	await _spawn_actor(1140, 2900, 128, PI) # South down Goose ramp onto A Site (+96)
	await _run_ticks(160, fwd)
	var pa := _source_pos()
	_expect(actor.grounded and absf(pa.z - 96.0) < 4.0 and pa.y < 2750.0, "Goose to A Site (+96) walk failed: %s" % pa)
	print("DUST2 a-ramp->goose z=", snappedf(pg.z, 0.1), " goose->site z=", snappedf(pa.z, 0.1))

	# 6. B WINDOW exterior scaffolding ramp (+10 -> +82) & smooth standing jump through open-top B Window (+82 -> +122 -> B Site)!
	await _spawn_actor(-1225, 2290, 10, 0.0)
	await _run_ticks(260, fwd)
	var psc := _source_pos()
	_expect(actor.grounded and absf(psc.z - 82.0) < 5.0 and psc.y > 2590.0, "B Window exterior scaffolding ramp failed: %s" % psc)
	await _spawn_actor(-1220, 2682, 82, PI * 0.5) # Facing West (-X) toward open-top B Window sill (+122)
	await _run_ticks(32, fwd) # Build run speed approaching the sill
	await _tick({"move": Vector2(0, -1), "jump": true})
	await _run_ticks(130, fwd)
	for _sb in 90:
		await _tick({})
		if actor.grounded:
			break
	var pbw := _source_pos()
	_expect(actor.grounded and pbw.x < -1350.0, "B Window standing jump into B Site failed: %s" % pbw)
	# Also verify standing full-height right on top of the open B Window sill (+122 u)!
	await _spawn_actor(-1318, 2682, 122, PI * 0.5)
	var psill := _source_pos()
	_expect(actor.grounded and absf(psill.z - 122.0) < 3.0, "Standing on open-top B Window sill (+122) failed: %s" % psill)
	print("DUST2 b-window scaff z=", snappedf(psc.z, 0.1), " jump->B x=", snappedf(pbw.x, 0.1), " sill_z=", snappedf(psill.z, 0.1))

	# 7. B SITE -> B BACK PLAT MIDDLE RAMP (+4 -> +36).
	await _spawn_actor(-1920, 2300, 4, 0.0)
	await _run_ticks(160, fwd)
	var pbp := _source_pos()
	_expect(actor.grounded and absf(pbp.z - 36.0) < 4.0 and pbp.y > 2460.0, "B Back Plat middle ramp failed: %s" % pbp)

	# 8. UPPER TUNNELS -> B SITE exit (+40 -> +4).
	await _spawn_actor(-1982, 1650, 40, 0.0)
	await _run_ticks(220, fwd)
	var pbt := _source_pos()
	_expect(actor.grounded and absf(pbt.z - 4.0) < 5.0 and pbt.y > 1880.0, "Upper Tunnels -> B Site exit failed: %s" % pbt)

	# 9. UPPER TUNNELS -> CURVED STAIRS -> LOWER TUNNELS -> LOWER MID (BOTH DOWN AND UP!).
	await _spawn_actor(-1320, 1105, 40, -PI * 0.5) # East down Flight 1
	await _run_ticks(190, fwd)
	var plt1 := _source_pos()
	_expect(actor.grounded and absf(plt1.z - (-24.0)) < 6.0 and plt1.x > -1135.0, "Curved stairs flight 1 down failed: %s" % plt1)
	actor.yaw = 0.0 # North down Flight 2
	await _run_ticks(180, fwd)
	var plt2 := _source_pos()
	_expect(actor.grounded and absf(plt2.z - (-108.0)) < 6.0 and plt2.y > 1320.0, "Curved stairs flight 2 down failed: %s" % plt2)
	actor.yaw = -PI * 0.5 # East through Lower Tunnels into Lower Mid (-120)
	await _run_ticks(460, fwd)
	var plt3 := _source_pos()
	_expect(actor.grounded and absf(plt3.z - (-120.0)) < 6.0 and plt3.x > -470.0, "Lower Tunnels -> Lower Mid failed: %s" % plt3)
	# Return UP: Lower Tunnels (-108) -> Flight 2 -> Landing (-24) -> Flight 1 -> Upper Tunnels (+40)!
	await _spawn_actor(-1082, 1365, -108, PI) # South up Flight 2
	await _run_ticks(200, fwd)
	var plu1 := _source_pos()
	_expect(actor.grounded and absf(plu1.z - (-24.0)) < 6.0 and plu1.y < 1175.0, "Curved stairs flight 2 UP failed: %s" % plu1)
	actor.yaw = PI * 0.5 # West up Flight 1
	await _run_ticks(190, fwd)
	var plu2 := _source_pos()
	_expect(actor.grounded and absf(plu2.z - 40.0) < 6.0 and plu2.x < -1260.0, "Curved stairs flight 1 UP failed: %s" % plu2)
	print("DUST2 tunnels down->mid=", snappedf(plt3.z, 0.1), " up->upper=", snappedf(plu2.z, 0.1))

	# 10. MID DOORS & B DOORS smooth walk-through!
	await _spawn_actor(-416, 1520, -120, 0.0) # Straight North through central Mid Doors gap
	await _run_ticks(240, fwd)
	var pmd := _source_pos()
	_expect(actor.grounded and pmd.y > 1760.0, "Mid Doors walk-through failed: %s" % pmd)
	await _spawn_actor(-1220, 2220, 10, PI * 0.5 + 0.10) # West through counter-angled B Doors
	await _run_ticks(240, fwd)
	var pbd := _source_pos()
	_expect(actor.grounded and pbd.x < -1440.0, "B Doors walk-through failed: %s" % pbd)
	print("DUST2 doors mid_y=", snappedf(pmd.y, 0.1), " b_x=", snappedf(pbd.x, 0.1))

	# 11. LONG DOORS (Bedroom), DEEP PIT (-182 u) & PIT PLAT (+56 u)!
	await _spawn_actor(640, 220, 2, 0.0)
	await _run_ticks(440, fwd)
	var pld := _source_pos()
	_expect(actor.grounded and pld.y > 830.0, "Long Doors walk-through failed: %s" % pld)
	await _spawn_actor(1430, 860, 0, PI) # South down Deep Pit ramp (0 -> -182)
	await _run_ticks(420, fwd)
	var ppit := _source_pos()
	_expect(actor.grounded and absf(ppit.z - (-182.0)) < 5.0 and ppit.y < 300.0, "Deep Pit ramp down (-182) failed: %s" % ppit)
	actor.yaw = 0.0 # Return North UP out of Deep Pit (-182 -> 0)
	await _run_ticks(520, fwd)
	var ppit_up := _source_pos()
	_expect(actor.grounded and absf(ppit_up.z - 0.0) < 5.0 and ppit_up.y > 830.0, "Deep Pit ramp UP (0) failed: %s" % ppit_up)
	await _spawn_actor(1690, 870, 0, PI) # South up Pit Plat stairs (0 -> +56)
	await _run_ticks(220, fwd)
	var pplat := _source_pos()
	_expect(actor.grounded and absf(pplat.z - 56.0) < 5.0 and pplat.y < 670.0, "Pit Plat stairs (+56) failed: %s" % pplat)
	print("DUST2 long_y=", snappedf(pld.y, 0.1), " pit_down=", snappedf(ppit.z, 0.1), " pit_up=", snappedf(ppit_up.z, 0.1), " plat=", snappedf(pplat.z, 0.1))

	# 12. T PLAT STAIRS (+124 -> +16), OUTSIDE TUNNELS STAIRS (+10 -> +40), T SPAWN EAST RAMP (+120 -> +4)!
	await _spawn_actor(-1940, -560, 124, 0.0)
	await _run_ticks(320, fwd)
	var pt1 := _source_pos()
	_expect(actor.grounded and pt1.z < 24.0 and pt1.y > -120.0, "T Plat stairs failed: %s" % pt1)
	await _spawn_actor(-1660, 420, 11, 0.0)
	await _run_ticks(160, fwd)
	var pt2 := _source_pos()
	_expect(actor.grounded and absf(pt2.z - 40.0) < 4.0 and pt2.y > 560.0, "Outside Tunnels stairs (+40) failed: %s" % pt2)
	await _spawn_actor(-580, -820, 120, -PI * 0.5) # East down T Spawn slope (+120 -> +2)
	await _run_ticks(520, fwd)
	var pt3 := _source_pos()
	_expect(actor.grounded and absf(pt3.z - 2.0) < 5.0 and pt3.x > 160.0, "T Spawn east slope failed: %s" % pt3)
	print("DUST2 t-side plat_z=", snappedf(pt1.z, 0.1), " tun_z=", snappedf(pt2.z, 0.1), " east_z=", snappedf(pt3.z, 0.1))

	# 13. T SPAWN -> DROP INTO SUICIDE (+120 -> +8) -> SEE MID DOORS -> WALK UNDER HANGING WALL TO TOP MID!
	var ct_mid_target := _su(-417, 2240, -120) + Vector3.UP * Fighter.STAND_EYE
	await _spawn_actor(-417, -700, 120, 0.0) # On T Spawn terrace facing North toward Suicide drop
	_expect(not _ray(actor.eye_position(), ct_mid_target).is_empty(),
		"Before dropping off T Spawn, actor eye must NOT see Mid Doors/CT Mid")
	await _run_ticks(100, fwd) # Walk off Y=-618 drop lip into Suicide
	for _s in 100:
		await _tick({})
		if actor.grounded:
			break
	var psui := _source_pos()
	_expect(actor.grounded and absf(psui.z - 8.0) < 4.0 and psui.y > -610.0 and psui.y < -390.0,
		"T Spawn drop into Suicide failed: %s" % psui)
	_expect(_ray(actor.eye_position(), ct_mid_target).is_empty(),
		"After dropping into Suicide at %s, actor eye MUST see Mid Doors/CT Mid!" % psui)
	await _run_ticks(420, fwd) # Continue straight North under Hanging Wall (Z_bot=+90) into Top Mid!
	var pmid := _source_pos()
	_expect(actor.grounded and absf(pmid.z - 8.0) < 4.0 and pmid.y > 200.0,
		"Walking North under Suicide Hanging Wall into Top Mid failed: %s" % pmid)
	# Also verify active JUMP off T Spawn ledge into Suicide lands cleanly at Z=+8 and sees Mid Doors!
	await _spawn_actor(-417, -690, 120, 0.0)
	await _run_ticks(45, fwd)
	await _tick({"move": Vector2(0, -1), "jump": true})
	await _run_ticks(120, fwd)
	for _s2 in 100:
		await _tick({})
		if actor.grounded:
			break
	var pjump := _source_pos()
	_expect(actor.grounded and absf(pjump.z - 8.0) < 4.0 and pjump.y > -580.0 and pjump.y < -320.0,
		"Jumping off T Spawn into Suicide failed: %s" % pjump)
	_expect(_ray(actor.eye_position(), ct_mid_target).is_empty(),
		"After jumping into Suicide at %s, actor eye MUST see Mid Doors/CT Mid!" % pjump)
	print("DUST2 t-spawn->suicide drop y=", snappedf(psui.y, 0.1), " jump y=", snappedf(pjump.y, 0.1), " -> top-mid y=", snappedf(pmid.y, 0.1))
