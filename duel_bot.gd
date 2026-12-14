class_name DuelBot
extends RefCounted

const Fighter = preload("res://fighter.gd")
const Dust2 = preload("res://dust2_world.gd")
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
# Dedicated Dust2 Bomb-Site approach & retake routes in Source (X, Y) HU.
const DUST2_T_TO_A := [
	Vector2(220, -806), Vector2(300, -280), Vector2(640, 180), Vector2(640, 520),
	Vector2(640, 920), Vector2(1430, 1020), Vector2(1430, 2180), Vector2(1430, 2940),
	Vector2(1140, 2940), Vector2(1140, 2660), Vector2(1120, 2490),
]
const DUST2_T_TO_B := [
	Vector2(-1200, -806), Vector2(-1920, -580), Vector2(-1920, 120), Vector2(-1660, 420),
	Vector2(-1660, 1120), Vector2(-1980, 1340), Vector2(-1980, 2100), Vector2(-1620, 2240),
	Vector2(-1540, 2620),
]
const DUST2_CT_TO_A := [
	Vector2(460, 2200), Vector2(1120, 2200), Vector2(1430, 2200), Vector2(1430, 2940),
	Vector2(1140, 2940), Vector2(1140, 2660), Vector2(1120, 2490),
]
const DUST2_CT_TO_B := [
	Vector2(140, 2150), Vector2(-240, 2150), Vector2(-416, 2150), Vector2(-950, 2220),
	Vector2(-1220, 2220), Vector2(-1460, 2200), Vector2(-1540, 2620),
]
const REACTION := [0.34, 0.20, 0.11]
const TURN_DEGREES := [120.0, 210.0, 340.0]
const AIM_BIAS := [1.35, 0.68, 0.24]
const BURST_SIZE := [1, 2, 3]
const PEEK_TIME := [0.45, 0.34, 0.26]
const STOP_RATIO := [0.99, 0.88, 0.75]
const VIEW_CONE_COS := 0.35 # About 70 degrees either side of the crosshair.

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
var _obj_route: Array = []
var _obj_wp := 0
var _obj_tag := ""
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
	_obj_route = []
	_obj_wp = 0
	_obj_tag = ""
	_util_cooldown = 4.0


func begin_team_round(round_index: int, team: int, seed_offset: int = 0) -> void:
	var count := DUST2_ROUTES.size() if map_id == "DUST2" else ROUTES.size()
	route_index = posmod(round_index - 1 + seed_offset, count)
	_waypoint = 0
	_bot_team = team
	_mirror = -1 if team == 0 else 1
	_dust2_forward = team == 1
	_target_site = "A" if ((round_index + seed_offset) % 2 == 0) else "B"
	_contact = 0.0
	_peek = 0.0
	_side = 1 if (round_index + seed_offset) % 2 == 1 else -1
	_burst_start = 0
	_age = 0.0
	_obj_route = []
	_obj_wp = 0
	_obj_tag = ""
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


func _set_objective_route(tag: String, route: Array, actor: Fighter) -> void:
	if _obj_tag == tag and not _obj_route.is_empty():
		return
	_obj_tag = tag
	_obj_route = route
	# Start from the nearest waypoint along the route so mid-map rotations are seamless.
	var at2 := Vector2(actor.position.x, actor.position.z)
	var best_idx := 0
	var best_d := 1e9
	for i in route.size():
		var src: Vector2 = route[i]
		var w := Dust2.source_to_world(src.x, src.y, 0.0)
		var d := at2.distance_to(Vector2(w.x, w.z))
		if d < best_d:
			best_d = d
			best_idx = i
	_obj_wp = best_idx


func _follow_objective(actor: Fighter, final_world: Vector3) -> Vector3:
	var at2 := Vector2(actor.position.x, actor.position.z)
	if not _obj_route.is_empty() and _obj_wp < _obj_route.size():
		var src: Vector2 = _obj_route[_obj_wp]
		var w := Dust2.source_to_world(src.x, src.y, 0.0)
		var goal2 := Vector2(w.x, w.z)
		if at2.distance_to(goal2) < 0.85:
			_obj_wp += 1
		if _obj_wp < _obj_route.size():
			src = _obj_route[_obj_wp]
			w = Dust2.source_to_world(src.x, src.y, 0.0)
			goal2 = Vector2(w.x, w.z)
			var dir2 := (goal2 - at2).normalized()
			return _steer(actor, Vector3(dir2.x, 0.0, dir2.y))
	var delta := Vector3(final_world.x - actor.position.x, 0.0, final_world.z - actor.position.z)
	if delta.length() < 0.55:
		return Vector3.ZERO
	return _steer(actor, delta.normalized())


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
	var is_carrier := bool(ctx.get("is_carrier", false))
	var site_at: String = ctx.get("site_at", "")
	var bstate: String = bomb.get("state", "none")

	# Scan all living enemies for closest exposed visible threat (respecting walls & smoke!).
	var best_point := Vector3.INF
	var best_dist := 1e9
	var any_exposed := false
	if not flashed:
		var facing := Fighter.look_direction(actor.yaw, actor.pitch)
		for enemy in enemies:
			if not is_instance_valid(enemy) or not enemy.alive:
				continue
			var pt := _exposed_point_team(actor, enemy, smoke_check)
			if not pt.is_finite():
				continue
			any_exposed = true
			var d := actor.eye_position().distance_to(pt)
			var in_cone := facing.dot(actor.eye_position().direction_to(pt)) >= VIEW_CONE_COS or d < 9.0
			if in_cone and d < best_dist:
				best_dist = d
				best_point = pt

	var visible := best_point.is_finite()
	if visible:
		_contact += delta
	else:
		_contact = 0.0
		_peek = 0.0
		_burst_start = actor.shots

	# 1. Flashed fallback: cannot aim/fire, gently sidestep backward.
	if flashed:
		var evade := -Fighter.look_direction(actor.yaw, 0.0).normalized()
		var local_e := _steer(actor, evade).rotated(Vector3.UP, -float(cmd.yaw))
		cmd.move = Vector2(local_e.x, local_e.z)
		return cmd

	# 2. Dust2 Bomb Mode objective actions (Plant / Defuse) when safe from immediate close threat.
	if game_mode == "bomb" and map_id == "DUST2":
		if _bot_team == 0 and is_carrier and bstate == "carried" and not site_at.is_empty():
			if not visible or best_dist > 14.0:
				cmd.use = true
				cmd.move = Vector2.ZERO
				return cmd
		if _bot_team == 1 and bstate == "planted":
			var bpos: Vector3 = bomb.get("pos", Vector3.ZERO)
			if actor.global_position.distance_to(bpos) <= 1.85 and (not visible or best_dist > 11.0):
				_point_view(actor, cmd, bpos - actor.eye_position(), delta)
				cmd.use = true
				cmd.move = Vector2.ZERO
				return cmd

	# 3. Combat engagement against closest visible enemy!
	var wish := Vector3.ZERO
	var team_primary := _bot_primary(actor)
	if visible and _contact >= float(REACTION[difficulty]):
		# Occasional tactical smoke/flash throw by Standard/Hard Bots at mid-range!
		if difficulty >= 1 and _util_cooldown <= 0.0 and best_dist >= 11.0 and best_dist <= 26.0 and not is_carrier:
			if actor.weapon == Fighter.FLASH or actor.weapon == Fighter.SMOKE:
				_point_view(actor, cmd, best_point - actor.eye_position(), delta)
				cmd.fire_pressed = true
				_util_cooldown = 14.0
				return cmd
			elif actor.grenades[0] > 0:
				cmd.weapon = Fighter.FLASH
				_util_cooldown = 0.30
				return cmd
			elif actor.grenades[1] > 0:
				cmd.weapon = Fighter.SMOKE
				_util_cooldown = 0.30
				return cmd
		if not Fighter.is_gun(actor.weapon):
			cmd.weapon = team_primary
		wish = _engage(actor, cmd, best_point, delta)
	else:
		if not Fighter.is_gun(actor.weapon):
			cmd.weapon = team_primary
		# 4. Objective navigation in Dust2 Bomb Mode vs regular map patrol.
		if game_mode == "bomb" and map_id == "DUST2":
			if _bot_team == 0 and bstate == "dropped":
				var drop_pos: Vector3 = bomb.get("pos", Dust2.SITE_A_ANCHOR)
				wish = _follow_objective(actor, drop_pos)
			elif _bot_team == 0 and is_carrier and bstate == "carried":
				var r := DUST2_T_TO_A if _target_site == "A" else DUST2_T_TO_B
				var anchor := Dust2.SITE_A_ANCHOR if _target_site == "A" else Dust2.SITE_B_ANCHOR
				_set_objective_route("T_" + _target_site, r, actor)
				wish = _follow_objective(actor, anchor)
			elif bstate == "planted":
				var psite: String = bomb.get("site", "A")
				var bpos: Vector3 = bomb.get("pos", Dust2.SITE_A_ANCHOR if psite == "A" else Dust2.SITE_B_ANCHOR)
				if _bot_team == 1:
					var r := DUST2_CT_TO_A if psite == "A" else DUST2_CT_TO_B
					_set_objective_route("CT_RETAKE_" + psite, r, actor)
					wish = _follow_objective(actor, bpos)
				else:
					var r := DUST2_T_TO_A if psite == "A" else DUST2_T_TO_B
					_set_objective_route("T_DEFEND_" + psite, r, actor)
					wish = _follow_objective(actor, bpos)
			else:
				wish = _route_move(actor, cmd)
		else:
			wish = _route_move(actor, cmd)
		if wish.length_squared() > 0.0:
			_point_view(actor, cmd, wish, delta)
		if not any_exposed:
			cmd.weapon = team_primary
			var team_reload_at := maxi(6, int(Fighter.CAPACITY[team_primary] * 0.4))
			cmd.reload = actor.weapon == team_primary and actor.reloading <= 0.0 and actor.rounds[team_primary] <= team_reload_at

	var local := wish.rotated(Vector3.UP, -float(cmd.yaw))
	cmd.move = Vector2(local.x, local.z)
	return cmd
