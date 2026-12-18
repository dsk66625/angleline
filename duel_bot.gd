class_name DuelBot
extends RefCounted

const Fighter = preload("res://fighter.gd")
const Dust2 = preload("res://dust2_world.gd")
const Match = preload("res://duel_match.gd")
# X/Z waypoints start at B. Rotate the next route by 180° for the return patrol.
const ROUTES := [
	# Around the spawn screen, along the edge of mid.
	[Vector2(1.8, -10.3), Vector2(1.8, -6.4), Vector2(4.9, -5.9),
		Vector2(4.9, 6.5), Vector2(5.0, 10.9), Vector2(0, 14.5)],
	# Low corridor: pass between the baffles and crouch through the duct.
	[Vector2(7.9, -13.6), Vector2(7.9, -10.35), Vector2(10.85, -10.35),
		Vector2(10.85, -5.85), Vector2(7.8, -5.85), Vector2(7.8, 2.2),
		Vector2(7.8, 11.8), Vector2(5.0, 14.1), Vector2(0, 14.5)],
	# Enter the ramp from its foot, cross the broken deck, then exit through the doorway.
	[Vector2(-8.0, -16.18), Vector2(-11.15, -16.18), Vector2(-11.15, -10.0),
		Vector2(-11.15, -2.2), Vector2(-11.15, 1.5), Vector2(-7.8, 2.4),
		Vector2(-7.8, 6.95), Vector2(-4.8, 6.95), Vector2(-4.8, 12.8), Vector2(0, 14.5)],
	# Opposite corridor: take the ground-level door back into mid.
	[Vector2(-7.75, -13.5), Vector2(-7.75, -7.0), Vector2(-4.85, -7.0),
		Vector2(-4.85, 10.9), Vector2(-2.0, 13.5), Vector2(0, 14.5)],
]
# Dust2 waypoints in Source (X, Y) HU starting at CT Spawn -> T Spawn; reversed for return patrol.
const DUST2_ROUTES := [
	# Mid direct: CT Spawn -> CT Mid -> Mid Doors -> Lower Mid -> Top Mid -> Suicide -> East T Slope -> T Spawn.
	[Vector2(140, 2150), Vector2(-240, 2150), Vector2(-416, 2150), Vector2(-416, 1740),
		Vector2(-416, 1500), Vector2(-416, 1180), Vector2(-416, 560), Vector2(-416, -490),
		Vector2(220, -520), Vector2(220, -806), Vector2(-696, -806)],
	# Lower & Upper B Tunnels: CT Spawn -> Mid Doors -> Lower Tunnels -> Curved Stairs -> Upper Tunnels -> T Plat -> T Spawn.
	[Vector2(140, 2150), Vector2(-240, 2150), Vector2(-416, 2150), Vector2(-416, 1740),
		Vector2(-416, 1440), Vector2(-1082, 1440), Vector2(-1082, 1105), Vector2(-1660, 1105),
		Vector2(-1660, 420), Vector2(-1920, 120), Vector2(-1920, -580), Vector2(-1200, -806), Vector2(-696, -806)],
	# B Site rotation: CT Spawn -> CT Mid -> B Doors -> B Site -> Upper Tunnels -> Outside Tunnels -> T Plat -> T Spawn.
	[Vector2(140, 2150), Vector2(-240, 2150), Vector2(-416, 2150), Vector2(-950, 2220),
		Vector2(-1220, 2220), Vector2(-1460, 2200), Vector2(-1980, 2100), Vector2(-1980, 1340),
		Vector2(-1660, 1120), Vector2(-1660, 420), Vector2(-1920, 120), Vector2(-1920, -580),
		Vector2(-1200, -806), Vector2(-696, -806)],
	# Long A push: CT Spawn -> Elevator Ramp -> Long Cross -> Long A -> Long Corner -> Long Doors -> Outside Long -> T Spawn.
	[Vector2(460, 2200), Vector2(1120, 2200), Vector2(1430, 2180), Vector2(1430, 1020),
		Vector2(640, 920), Vector2(640, 520), Vector2(640, 180), Vector2(300, -280),
		Vector2(220, -806), Vector2(-696, -806)],
	# A Site & Short rotation: CT Spawn -> A Ramp -> Goose -> A Site -> A Short -> Short Stairs -> Catwalk -> Top Mid -> T Spawn.
	[Vector2(460, 2200), Vector2(1120, 2200), Vector2(1430, 2200), Vector2(1430, 2940),
		Vector2(1140, 2940), Vector2(1140, 2660), Vector2(420, 2660), Vector2(320, 2380),
		Vector2(320, 1900), Vector2(320, 1500), Vector2(-180, 1460), Vector2(-180, 580),
		Vector2(-360, 420), Vector2(-416, -490), Vector2(220, -520), Vector2(220, -806), Vector2(-696, -806)],
]
# Bidirectional walking corridors for the multi-level bomb map. Intersections
# share coordinates in (source X, Y, floor height). A Short is *above* CT Spawn.
# Dropped C4, entry and retake paths all use this one graph.
const BOMB_LANES := [
	# T spawn to A via Long.
	[Vector3(-1920, -806, 120), Vector3(-1200, -806, 120), Vector3(-696, -806, 120),
		Vector3(-335, -806, 120), Vector3(220, -806, 2), Vector3(220, -520, 2),
		Vector3(300, -280, 2), Vector3(640, 180, 2), Vector3(640, 520, 0),
		Vector3(640, 920, 0), Vector3(1430, 1020, 0), Vector3(1430, 1580, 0),
		Vector3(1430, 2180, 0), Vector3(1430, 2940, 128), Vector3(1140, 2940, 128),
		Vector3(1140, 2660, 96), Vector3(1120, 2490, 96), Vector3(1120, 2370, 96)],
	# Pit to Long.
	[Vector3(1430, 240, -182), Vector3(1430, 1020, 0)],
	# T platform to B via Upper Tunnels.
	[Vector3(-1920, -806, 120), Vector3(-1920, -580, 124), Vector3(-1920, 120, 13),
		Vector3(-1660, 420, 10), Vector3(-1660, 1105, 40), Vector3(-1980, 1340, 40),
		Vector3(-1980, 1730, 40), Vector3(-1980, 2100, 4), Vector3(-1540, 2220, 4),
		Vector3(-1540, 2360, 4), Vector3(-1540, 2620, 10)],
	# B Doors to A ramp through CT spawn.
	[Vector3(-1540, 2220, 4), Vector3(-1460, 2200, 4), Vector3(-1410, 2160, 4), Vector3(-1230, 2250, 10),
		Vector3(-950, 2220, -55), Vector3(-416, 2150, -120), Vector3(-240, 2150, -120),
		Vector3(140, 2150, -120), Vector3(460, 2200, -120), Vector3(1120, 2200, 0),
		Vector3(1430, 2180, 0)],
	# Top Mid to Mid Doors, with the Lower Tunnels connection.
	[Vector3(220, -520, 2), Vector3(-416, -490, 8), Vector3(-416, 420, 8),
		Vector3(-416, 735, 8), Vector3(-416, 1180, -92), Vector3(-416, 1440, -120),
		Vector3(-416, 1740, -120), Vector3(-416, 2150, -120)],
	[Vector3(-416, 1440, -120), Vector3(-1082, 1440, -108), Vector3(-1082, 1105, -24),
		Vector3(-1660, 1105, 40)],
	# Catwalk and Short stairs to A.
	[Vector3(-416, 420, 8), Vector3(-180, 580, 8), Vector3(-180, 1460, 2),
		Vector3(320, 1500, 2), Vector3(320, 1900, 96), Vector3(320, 2380, 96),
		Vector3(420, 2640, 96), Vector3(840, 2630, 96), Vector3(1140, 2660, 96)],
]
const FLANKS := [
	# Major intersections force different approaches even when the shortest
	# route for the full team would be the same.
	Vector3(-416, 1440, -120), Vector3(-1082, 1105, -24), Vector3(-1980, 2100, 4),
	Vector3(1430, 1020, 0), Vector3(320, 1900, 96),
]
# Cover different entries rather than stacking every teammate on the device.
# Source floor position and facing yaw (degrees).
const SITE_POSTS := {
	"A": [Vector4(1140, 2660, 96, 120), Vector4(1430, 2940, 128, 180),
		Vector4(420, 2640, 96, 180), Vector4(1430, 2180, 0, 180),
		Vector4(840, 2630, 96, -100), Vector4(1120, 2370, 96, 165),
		Vector4(320, 1900, 96, 180), Vector4(1430, 2630, 83, 180),
		Vector4(320, 2360, 96, 180)],
	"B": [Vector4(-1540, 2360, 4, 142), Vector4(-1980, 2100, 4, -163),
		Vector4(-2030, 2300, 4, -112), Vector4(-1460, 2200, 4, 124),
		Vector4(-1670, 2670, 10, -147), Vector4(-1980, 1730, 40, 175),
		Vector4(-1540, 2620, 10, 150), Vector4(-2030, 1910, 4, 180),
		Vector4(-1540, 2220, 4, -90)],
}
const SCAN_TICKS := 8 # Stagger broad searches across 128 Hz ticks. Re-check a locked target every tick.
const REACTION := [0.34, 0.20, 0.11]
const TURN_DEGREES := [120.0, 210.0, 340.0]
const AIM_BIAS := [1.35, 0.68, 0.24]
const BURST_SIZE := [1, 2, 3]
const PEEK_TIME := [0.45, 0.34, 0.26]
const STOP_RATIO := [0.99, 0.88, 0.75]
const VIEW_CONE_COS := 0.35 # About 70 degrees either side of the crosshair.
static var _lanes: AStar3D

var difficulty: int
var map_id := "D01"
var route_index := 0
var _waypoint := 0
var _mirror := 1
var _dust2_forward := true
var _contact := 0.0
var _peek := 0.0
var _side := 1
var _burst_start := 0
var _age := 0.0
var _bot_team := 1
var _target_site := "A"
var _obj_route := PackedVector3Array()
var _obj_wp := 0
var _obj_goal := Vector3.INF
var _best_distance := INF
var _last_progress := 0.0
var _detour := Vector3.ZERO
var _detour_time := 0.0
var _recovering := false
var _check_bomb_until := 0.0
var _squad_slot := -1
var _post_site := ""
var _post_device := Vector3.INF
var _post := Vector4.ZERO
var _scan_tick := 0
var _focus: Fighter
var _seed := 0
var _util_cooldown := 4.0

func _init(level: int = 1, arena_id: String = "D01") -> void:
	difficulty = clampi(level, 0, 2)
	map_id = arena_id if arena_id in ["D01", "DUST2"] else "D01"

func begin_round(round_index: int) -> void:
	var count := DUST2_ROUTES.size() if map_id == "DUST2" else ROUTES.size()
	route_index = posmod(round_index - 1, count)
	_waypoint = 0
	_mirror = 1
	_dust2_forward = true
	_contact = 0.0
	_peek = 0.0
	_side = 1 if round_index % 2 == 1 else -1
	_burst_start = 0
	_age = 0.0


func begin_team_round(round_index: int, team: int, seed_offset: int = 0) -> void:
	var count := DUST2_ROUTES.size() if map_id == "DUST2" else ROUTES.size()
	route_index = posmod(round_index - 1 + seed_offset, count)
	_waypoint = 0
	_bot_team = team
	_mirror = -1 if team == 0 else 1
	_dust2_forward = team == 1
	# Carriers already rotate by player each round. Adding that index again
	# used to send the first five carriers to the exact same site.
	var site_seed := round_index - 1 if team == 0 else round_index + seed_offset
	_target_site = "A" if site_seed % 2 == 0 else "B"
	_contact = 0.0
	_peek = 0.0
	_side = 1 if (round_index + seed_offset) % 2 == 1 else -1
	_burst_start = 0
	_age = 0.0
	_obj_route.clear()
	_obj_wp = 0
	_obj_goal = Vector3.INF
	_best_distance = INF
	_detour_time = 0.0
	_recovering = false
	_check_bomb_until = 0.0
	_squad_slot = -1
	_post_site = ""
	_seed = seed_offset
	_scan_tick = posmod(seed_offset, SCAN_TICKS)
	_focus = null
	_util_cooldown = 5.0 + float(posmod(seed_offset, 4)) * 1.5

# Return an exposed point on the opponent, or Vector3.INF if solid scenery hides both.
func _exposed_point(actor: Fighter, opponent: Fighter) -> Vector3:
	var origin := actor.eye_position()
	var eye := opponent.eye_position()
	var chest := opponent.global_position.lerp(eye, 0.72)
	if _clear_ray(actor, origin, chest):
		return chest
	if _clear_ray(actor, origin, eye):
		return eye
	return Vector3.INF

func _clear_ray(actor: Fighter, origin: Vector3, end: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(origin, end, 1)
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Feel both front corners of the hull. Choose the smallest free deflection first.
func _steer(actor: Fighter, desired: Vector3) -> Vector3:
	var origin := actor.global_position + Vector3.UP * 0.72
	for angle in [0, 33, -33, 68, -68, 95, -95]:
		var dir := desired.rotated(Vector3.UP, deg_to_rad(float(angle * _side)))
		var shoulder := dir.cross(Vector3.UP) * (Fighter.HULL_WIDTH * 0.48)
		var probe := dir * 0.77
		if (_clear_ray(actor, origin + shoulder, origin + shoulder + probe)
				and _clear_ray(actor, origin - shoulder, origin - shoulder + probe)):
			return dir
	return Vector3.ZERO

func _dust2_goal(route: Array, index: int) -> Vector2:
	var idx := index if _dust2_forward else route.size() - 1 - index
	var src: Vector2 = route[idx]
	var world := Dust2.source_to_world(src.x, src.y, 0.0)
	return Vector2(world.x, world.z)

func _route_move(actor: Fighter, cmd: Dictionary) -> Vector3:
	if map_id == "DUST2":
		var at2 := Vector2(actor.position.x, actor.position.z)
		var route: Array = DUST2_ROUTES[route_index]
		var goal2 := _dust2_goal(route, _waypoint)
		if at2.distance_to(goal2) < 0.72:
			_waypoint += 1
			if _waypoint == route.size():
				_dust2_forward = not _dust2_forward
				route_index = (route_index + 1) % DUST2_ROUTES.size()
				_waypoint = 0
				route = DUST2_ROUTES[route_index]
			goal2 = _dust2_goal(route, _waypoint)
		var dir2 := (goal2 - at2).normalized()
		return _steer(actor, Vector3(dir2.x, 0.0, dir2.y))
	var at := Vector2(actor.position.x, actor.position.z) * _mirror
	var goal: Vector2 = ROUTES[route_index][_waypoint]
	if at.distance_to(goal) < 0.32:
		_waypoint += 1
		if _waypoint == ROUTES[route_index].size():
			_mirror = -_mirror
			at = -at
			route_index = (route_index + 1) % ROUTES.size()
			_waypoint = 0
		goal = ROUTES[route_index][_waypoint]
	var direction := (goal - at).normalized() * _mirror
	var wish := Vector3(direction.x, 0.0, direction.y)
	if route_index == 2 and at.x < -9.6 and _waypoint == 3:
		# Carry momentum across the 1.8 m deck gap. Also jump back onto the lip
		# if an earlier firefight interrupted the run-up.
		if actor.grounded and at.y >= -7.55 and at.y < -4.9:
			cmd.jump = true
		if at.y >= -7.7 and at.y < -4.7:
			return wish
	return _steer(actor, wish)

func _point_view(actor: Fighter, cmd: Dictionary, aim: Vector3, dt: float) -> Vector2:
	var yaw := atan2(-aim.x, -aim.z)
	var pitch := atan2(aim.y, Vector2(aim.x, aim.z).length())
	var step := deg_to_rad(float(TURN_DEGREES[difficulty])) * dt
	cmd.yaw = rotate_toward(actor.yaw, yaw, step)
	cmd.pitch = move_toward(actor.pitch, pitch, step)
	return Vector2(angle_difference(cmd.yaw, yaw), pitch - float(cmd.pitch))

func command(actor: Fighter, opponent: Fighter, delta: float) -> Dictionary:
	var cmd := {"move": Vector2.ZERO, "yaw": actor.yaw, "pitch": actor.pitch, "weapon": actor.weapon,
		"walk": false, "crouch": false, "jump": false, "reload": false, "fire": false, "fire_pressed": false}
	_age += delta
	# D/01's low-line duct has a 1.50 m lintel. Keep the crouch through contact and turns.
	if map_id == "D01":
		var at := Vector2(actor.position.x, actor.position.z) * _mirror
		cmd.crouch = at.x > 9.25 and at.y > -8.55 and at.y < -5.53
	var point := _exposed_point(actor, opponent)
	var behind_cover := not point.is_finite()
	var facing := Fighter.look_direction(actor.yaw, actor.pitch)
	var visible := not behind_cover and facing.dot(actor.eye_position().direction_to(point)) >= VIEW_CONE_COS
	if visible:
		_contact += delta
	else:
		_contact = 0.0
		_peek = 0.0
		_burst_start = actor.shots
	var wish := Vector3.ZERO
	if visible and _contact >= float(REACTION[difficulty]):
		wish = _engage(actor, cmd, point, delta)
	else:
		wish = _route_move(actor, cmd)
		if wish.length_squared() > 0.0:
			_point_view(actor, cmd, wish, delta)
		if behind_cover:
			var primary := _bot_primary(actor)
			cmd.weapon = primary
			var reload_at := maxi(6, int(Fighter.CAPACITY[primary] * 0.4))
			cmd.reload = actor.weapon == primary and actor.reloading <= 0.0 and actor.rounds[primary] <= reload_at
	var local := wish.rotated(Vector3.UP, -float(cmd.yaw))
	cmd.move = Vector2(local.x, local.z)
	return cmd


static func _bot_primary(actor: Fighter) -> int:
	return actor.primary_weapon if Fighter.is_primary(actor.primary_weapon) else Fighter.RIFLE


func _engage(actor: Fighter, cmd: Dictionary, point: Vector3, dt: float) -> Vector3:
	var primary := _bot_primary(actor)
	var aim := point - actor.eye_position()
	var distance := aim.length()
	if (actor.weapon == primary and actor.rounds[primary] == 0
			and distance < 5.5 and actor.rounds[Fighter.PISTOL] > 0):
		cmd.weapon = Fighter.PISTOL
	# Offset the intended sight angle. The fighter applies recoil to the actual shot.
	var bias := deg_to_rad(float(AIM_BIAS[difficulty]))
	aim = aim.rotated(Vector3.UP, bias * sin(_age * 3.2))
	aim.y += distance * bias * 0.55 * cos(_age * 2.6)
	var error := _point_view(actor, cmd, aim, dt)

	var burst_count := 1 if actor.weapon == Fighter.PISTOL else int(BURST_SIZE[difficulty])
	if actor.shots - _burst_start >= burst_count:
		_burst_start = actor.shots
		_peek = PEEK_TIME[difficulty]
		_side = -_side
	if _peek > 0.0:
		_peek -= dt
		var sideways := Vector3(aim.x, 0, aim.z).normalized().cross(Vector3.UP)
		return _steer(actor, sideways * _side)

	var accurate_speed := float(Fighter.RUN_SPEED[actor.weapon]) * Fighter.UNIT * Fighter.ACCURATE_SPEED_RATIO
	if actor.accuracy_speed > accurate_speed * float(STOP_RATIO[difficulty]):
		if difficulty == 0:
			return Vector3.ZERO
		return -Vector3(actor.velocity.x, 0, actor.velocity.z).normalized()
	if actor.grounded and actor.spread_degrees() == 0.0 and error.length() < deg_to_rad(1.0):
		cmd.fire = actor.weapon == primary
		cmd.fire_pressed = actor.weapon == Fighter.PISTOL and actor.cooldown <= dt
	return Vector3.ZERO


func _exposed_point_team(actor: Fighter, opponent: Fighter, smoke_check: Callable) -> Vector3:
	var origin := actor.eye_position()
	var eye := opponent.eye_position()
	var chest := opponent.global_position.lerp(eye, 0.72)
	if _clear_ray(actor, origin, chest) and (not smoke_check.is_valid() or not smoke_check.call(origin, chest)):
		return chest
	if _clear_ray(actor, origin, eye) and (not smoke_check.is_valid() or not smoke_check.call(origin, eye)):
		return eye
	return Vector3.INF


func _find_threat(actor: Fighter, enemies: Array, smoke_check: Callable) -> Vector3:
	_scan_tick = (_scan_tick + 1) % SCAN_TICKS
	var origin := actor.eye_position()
	var facing := Fighter.look_direction(actor.yaw, actor.pitch)
	var point := Vector3.INF
	var best_sq := INF
	var best: Fighter
	if is_instance_valid(_focus) and _focus.alive and _focus in enemies:
		if facing.dot(origin.direction_to(_focus.eye_position())) >= VIEW_CONE_COS:
			point = _exposed_point_team(actor, _focus, smoke_check)
			if point.is_finite():
				best = _focus
				# Keep aim on one enemy unless another is distinctly closer.
				best_sq = origin.distance_squared_to(point) * 0.75
	if _scan_tick == 0:
		for enemy: Fighter in enemies:
			if not is_instance_valid(enemy) or not enemy.alive or enemy == _focus:
				continue
			var offset := enemy.eye_position() - origin
			if offset.length_squared() >= best_sq or facing.dot(offset.normalized()) < VIEW_CONE_COS:
				continue
			var seen := _exposed_point_team(actor, enemy, smoke_check)
			if seen.is_finite():
				best_sq = origin.distance_squared_to(seen)
				best = enemy
				point = seen
	if best != _focus:
		_contact = 0.0
		_peek = 0.0
		_burst_start = actor.shots
		_focus = best
	return point


static func _build_lanes() -> void:
	_lanes = AStar3D.new()
	var ids := {}
	for lane: Array in BOMB_LANES:
		var last := -1
		for src: Vector3 in lane:
			if not ids.has(src):
				var id := ids.size()
				ids[src] = id
				_lanes.add_point(id, Dust2.source_to_world(src.x, src.y, src.z))
			var next: int = ids[src]
			if last >= 0:
				_lanes.connect_points(last, next)
			last = next


func _lane_point(actor: Fighter, pos: Vector3) -> int:
	# A geometrically closer node may be downstairs or behind a wall. Project
	# onto the nearest visible corridor instead when joining off the main path.
	var nearest := _lanes.get_closest_point(pos)
	var waist := Vector3.UP * 0.8
	if _clear_ray(actor, pos + waist, _lanes.get_point_position(nearest) + waist):
		return nearest
	var best_sq := INF
	for id in _lanes.get_point_ids():
		var p := _lanes.get_point_position(id)
		var dist_sq := p.distance_squared_to(pos)
		if dist_sq < best_sq and _clear_ray(actor, pos + waist, p + waist):
			nearest = id
			best_sq = dist_sq
	return nearest


func _follow_objective(actor: Fighter, goal: Vector3) -> Vector3:
	if _obj_goal != goal:
		if _lanes == null:
			_build_lanes()
		_obj_goal = goal
		_obj_wp = 0
		_best_distance = INF
		_detour_time = 0.0
		_obj_route = _lanes.get_point_path(_lane_point(actor, actor.position), _lane_point(actor, goal))
		# If we joined midway down a clear corridor don't reverse to its start.
		if _obj_route.size() > 1 and (actor.position - _obj_route[0]).dot(_obj_route[1] - _obj_route[0]) > 0.0:
			var waist := Vector3.UP * 0.8
			if _walk_clear(actor, actor.position + waist, _obj_route[1] + waist):
				_obj_wp = 1
	if _age < _detour_time:
		return _detour
	while _obj_wp < _obj_route.size() and actor.position.distance_to(_obj_route[_obj_wp]) < 0.82:
		_obj_wp += 1
		_best_distance = INF
	var point := _obj_route[_obj_wp] if _obj_wp < _obj_route.size() else goal
	var delta := Vector3(point.x - actor.position.x, 0.0, point.z - actor.position.z)
	var distance := delta.length()
	if distance < 0.55 and _obj_wp == _obj_route.size():
		_best_distance = INF
		return Vector3.ZERO
	if distance + 0.25 < _best_distance:
		_best_distance = distance
		_last_progress = _age
	elif _age - _last_progress > 0.7:
		# A firefight can push the bot into a jamb or behind a crate. Commit
		# to the freer side briefly so left/right probes don't cancel out.
		_detour = _find_detour(actor, point, delta.normalized())
		_detour_time = _age + 0.34
		_best_distance = INF
		return _detour
	return _steer(actor, delta.normalized())


func _walk_clear(actor: Fighter, origin: Vector3, end: Vector3) -> bool:
	var shoulder := origin.direction_to(end).cross(Vector3.UP) * (Fighter.HULL_WIDTH * 0.48)
	return (_clear_ray(actor, origin, end)
		and _clear_ray(actor, origin + shoulder, end + shoulder)
		and _clear_ray(actor, origin - shoulder, end - shoulder))


func _find_detour(actor: Fighter, point: Vector3, forward: Vector3) -> Vector3:
	var start := actor.position + Vector3.UP * 0.8
	var finish := point + Vector3.UP * 0.8
	var best := -forward
	var best_score := INF
	for angle in [65, -65, 95, -95, 135, -135, 180]:
		var wish := forward.rotated(Vector3.UP, deg_to_rad(float(angle * _side)))
		var next := start + wish * 1.85
		if _walk_clear(actor, start, next):
			var score := next.distance_to(finish)
			if not _walk_clear(actor, next, finish):
				score += 5.0
			if score < best_score:
				best_score = score
				best = wish
	return best


func _flank(actor: Fighter) -> Vector3:
	var junction: Vector3 = FLANKS[route_index]
	var goal := Dust2.source_to_world(junction.x, junction.y, junction.z)
	if _waypoint == 0 and actor.position.distance_to(goal) < 1.0:
		_waypoint = 1
	if _waypoint == 1:
		goal = Dust2.SPAWNS[0 if _dust2_forward else 1]
		if actor.position.distance_to(goal) < 1.0:
			_waypoint = 0
			_dust2_forward = not _dust2_forward
			route_index = (route_index + 1) % FLANKS.size()
	return _follow_objective(actor, goal)


func _guard_site(actor: Fighter, cmd: Dictionary, site: String, dt: float, device := Vector3.INF) -> Vector3:
	if _post_site != site or _post_device != device:
		_post_site = site
		_post_device = device
		var available: Array[Vector4] = []
		for p: Vector4 in SITE_POSTS[site]:
			var location := Dust2.source_to_world(p.x, p.y, p.z)
			if not device.is_finite() or device.distance_to(location) >= Match.C4_INTERACT_RADIUS + 0.8:
				available.append(p)
		_post = available[_squad_slot % available.size()]
		if _squad_slot >= available.size():
			_post.y += 56.0
	var wish := _follow_objective(actor, Dust2.source_to_world(_post.x, _post.y, _post.z))
	if wish.is_zero_approx():
		var scan := deg_to_rad(_post.w + 32.0 * sin(_age * 0.86 + _seed))
		_point_view(actor, cmd, Fighter.look_direction(scan, 0.0), dt)
	return wish


func _escort(actor: Fighter, allies: Array, cmd: Dictionary, dt: float) -> Vector3:
	# One escort trails the carrier. The rest keep their flanking routes.
	var carrier: Fighter
	for ally: Fighter in allies:
		if ally.has_c4:
			carrier = ally
		elif ally.peer_id < 0 and ally.peer_id > actor.peer_id:
			return _flank(actor)
	if carrier == null:
		return _flank(actor)
	var offset := carrier.position - actor.position
	if offset.length_squared() < 9.0 * 9.0 and absf(offset.y) < 1.2 and _clear_ray(actor, actor.eye_position(), carrier.eye_position()):
		_obj_goal = Vector3.INF
		if offset.length_squared() < 3.6 * 3.6:
			_point_view(actor, cmd, Fighter.look_direction(carrier.yaw, 0.0), dt)
			return Vector3.ZERO
		return _steer(actor, Vector3(offset.x, 0.0, offset.z).normalized())
	# Re-plan only after substantial movement, not every physics tick.
	var goal := carrier.position if _obj_goal.distance_to(carrier.position) > 3.5 else _obj_goal
	return _follow_objective(actor, goal)


func _bomb_move(actor: Fighter, allies: Array, cmd: Dictionary, bomb: Dictionary, carrying: bool, dt: float) -> Vector3:
	match bomb.get("state", "none"):
		"dropped":
			if _bot_team == 0:
				_recovering = true
				return _follow_objective(actor, bomb["pos"])
			return _guard_site(actor, cmd, _target_site, dt)
		"carried":
			if _bot_team == 1:
				return _guard_site(actor, cmd, _target_site, dt)
			if not carrying:
				_recovering = false
				return _escort(actor, allies, cmd, dt)
			if _recovering:
				# Prefer the near site after picking the device up mid-round.
				_recovering = false
				_target_site = "A" if actor.position.distance_squared_to(Dust2.SITE_A_ANCHOR) < actor.position.distance_squared_to(Dust2.SITE_B_ANCHOR) else "B"
			return _follow_objective(actor, Dust2.SITE_A_ANCHOR if _target_site == "A" else Dust2.SITE_B_ANCHOR)
		"planted":
			if _bot_team == 1 and int(bomb.get("defuser_id", 0)) == 0:
				return _follow_objective(actor, bomb["pos"])
			if _bot_team == 0 and _age < _check_bomb_until:
				var to_device: Vector3 = bomb["pos"] - actor.position
				if to_device.length_squared() < 4.0 * 4.0 and _clear_ray(actor, actor.eye_position(), bomb["pos"] + Vector3.UP):
					_point_view(actor, cmd, to_device, dt)
					return Vector3.ZERO
				return _follow_objective(actor, bomb["pos"])
			return _guard_site(actor, cmd, bomb["site"], dt, bomb["pos"])
	return _flank(actor)


func _may_defuse(actor: Fighter, allies: Array, bomb: Dictionary) -> bool:
	var current := int(bomb.get("defuser_id", 0))
	if current != 0:
		return current == actor.peer_id
	# Pick one nearby CT. Humans already using the device take precedence.
	var pos: Vector3 = bomb["pos"]
	var mine := actor.position.distance_squared_to(pos)
	if mine > 1.85 * 1.85:
		return false
	for ally: Fighter in allies:
		if ally == actor or ally.peer_id >= 0 or not ally.grounded:
			continue
		var other := ally.position.distance_squared_to(pos)
		if other < mine or (other == mine and ally.peer_id > actor.peer_id):
			return false
	return true


func _throw_utility(actor: Fighter, cmd: Dictionary, point: Vector3, dt: float) -> bool:
	if difficulty == 0 or _util_cooldown > 0.0 or _age < _check_bomb_until or actor.reloading > 0.0:
		return false
	var aim := point - actor.eye_position()
	if aim.length() < 11.0 or aim.length() > 26.0:
		return false
	if actor.grenades[0] + actor.grenades[1] == 0:
		return false
	# Deploy takes half a second. Keep the selected grenade equipped until it
	# can actually leave the hand, or a new threat forces a return to the gun.
	var grenade := Fighter.FLASH if actor.grenades[0] > 0 else Fighter.SMOKE
	cmd.weapon = grenade
	var error := _point_view(actor, cmd, aim, dt)
	if actor.weapon == grenade and actor.cooldown <= dt and error.length() < deg_to_rad(2.0):
		cmd.fire_pressed = true
		_util_cooldown = 14.0
	return true


## Multi-player Team & Dust2 Bomb Mode AI controller (smoke & flash aware).
func command_team(actor: Fighter, enemies: Array, ctx: Dictionary, delta: float) -> Dictionary:
	var cmd := {"move": Vector2.ZERO, "yaw": actor.yaw, "pitch": actor.pitch, "weapon": actor.weapon,
		"walk": false, "crouch": false, "jump": false, "reload": false, "fire": false,
		"fire_pressed": false, "fire_alt": false, "use": false, "drop_c4": false}
	_age += delta
	_util_cooldown = maxf(0.0, _util_cooldown - delta)
	if map_id == "D01":
		var at := Vector2(actor.position.x, actor.position.z) * _mirror
		cmd.crouch = at.x > 9.25 and at.y > -8.55 and at.y < -5.53

	var flashed := bool(ctx.get("flashed", false))
	var smoke_check: Callable = ctx.get("smoke_check", Callable())
	var game_mode: String = ctx.get("game_mode", "elim")
	var bomb: Dictionary = ctx.get("bomb", {})
	var allies: Array = ctx.get("allies", [])
	var is_carrier := bool(ctx.get("is_carrier", false))
	var site_at: String = ctx.get("site_at", "")
	var bstate: String = bomb.get("state", "none")
	if _squad_slot < 0 and map_id == "DUST2" and game_mode == "bomb":
		# Allocate by team order, not absolute peer IDs. Hosts may add bots
		# alternately to each team, leaving all CT IDs even or all odd.
		_squad_slot = _seed if allies.is_empty() else 0
		for ally: Fighter in allies:
			if ally.peer_id < 0 and ally.peer_id > actor.peer_id:
				_squad_slot += 1
		if _bot_team == 1 and (_squad_slot - _seed) % 2 != 0:
			_target_site = "B" if _target_site == "A" else "A"

	var best_point := Vector3.INF if flashed else _find_threat(actor, enemies, smoke_check)
	var visible := best_point.is_finite()
	var best_dist := INF
	if visible:
		best_dist = actor.eye_position().distance_to(best_point)
		_contact += delta
	else:
		_focus = null
		_contact = 0.0
		_peek = 0.0
		_burst_start = actor.shots

	# 1. A blinded bot cannot acquire targets or fire. Do not throw away
	# an almost finished objective to dodge a last-second flash.
	if flashed:
		if (int(bomb.get("defuser_id", 0)) == actor.peer_id and int(bomb.get("defuse_ticks", 0)) > Match.DEFUSE_TICKS * 0.75
				or int(bomb.get("planter_id", 0)) == actor.peer_id and int(bomb.get("plant_ticks", 0)) > Match.PLANT_TICKS * 0.75):
			cmd.use = true
			return cmd
		var evade := -Fighter.look_direction(actor.yaw, 0.0).normalized()
		var local_e := _steer(actor, evade).rotated(Vector3.UP, -float(cmd.yaw))
		cmd.move = Vector2(local_e.x, local_e.z)
		return cmd

	# 2. Dust2 Bomb Mode objective actions (Plant / Defuse) when safe from immediate close threat.
	if game_mode == "bomb" and map_id == "DUST2":
		# Nearby attackers react to the defuse-start sound, even if the CT
		# immediately lets go. The sound tells them where the device is, not
		# where the opponent moves next. A shot still requires actual sight.
		if _bot_team == 0 and bstate == "planted" and int(bomb.get("defuse_ticks", 0)) == 1:
			if actor.position.distance_squared_to(bomb["pos"]) <= 26.0 * 26.0:
				_check_bomb_until = _age + Match.DEFUSE_TICKS / 128.0
		if _bot_team == 0 and is_carrier and bstate == "carried" and not site_at.is_empty():
			if not visible or best_dist > 14.0 or int(bomb.get("round_ticks", Match.ROUND_TIME_TICKS)) < Match.PLANT_TICKS + 128:
				cmd.use = true
				cmd.move = Vector2.ZERO
				return cmd
		if _bot_team == 1 and bstate == "planted" and _may_defuse(actor, allies, bomb):
			var left := Match.DEFUSE_TICKS - int(bomb.get("defuse_ticks", 0))
			if not visible or best_dist > 11.0 or int(bomb.get("fuse_ticks", Match.C4_FUSE_TICKS)) < left + 128:
				_point_view(actor, cmd, bomb["pos"] - actor.eye_position(), delta)
				cmd.use = true
				cmd.move = Vector2.ZERO
				return cmd

	# 3. Combat engagement against closest visible enemy!
	var wish := Vector3.ZERO
	var team_primary := _bot_primary(actor)
	if visible and _contact >= float(REACTION[difficulty]):
		if not is_carrier and _throw_utility(actor, cmd, best_point, delta):
			return cmd
		wish = _engage(actor, cmd, best_point, delta)
	else:
		# 4. Objective navigation in Dust2 Bomb Mode vs regular map patrol.
		if game_mode == "bomb" and map_id == "DUST2":
			wish = _bomb_move(actor, allies, cmd, bomb, is_carrier, delta)
		elif map_id == "DUST2":
			wish = _flank(actor)
		else:
			wish = _route_move(actor, cmd)
		if visible:
			_point_view(actor, cmd, best_point - actor.eye_position(), delta)
		elif wish.length_squared() > 0.0:
			_point_view(actor, cmd, wish, delta)
		if not visible:
			cmd.weapon = team_primary
			var team_reload_at := maxi(6, int(Fighter.CAPACITY[team_primary] * 0.4))
			cmd.reload = actor.weapon == team_primary and actor.reloading <= 0.0 and actor.rounds[team_primary] <= team_reload_at

	if not Fighter.is_gun(actor.weapon):
		cmd.weapon = team_primary
		# A target ducking in and out of cover must not restart deployment
		# before the gun has even come back up.
		_util_cooldown = maxf(_util_cooldown, 2.5)
	var local := wish.rotated(Vector3.UP, -float(cmd.yaw))
	cmd.move = Vector2(local.x, local.z)
	return cmd
