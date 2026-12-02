class_name DuelBot
extends RefCounted

const Fighter = preload("res://fighter.gd")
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
const REACTION := [0.34, 0.20, 0.11]
const TURN_DEGREES := [120.0, 210.0, 340.0]
const AIM_BIAS := [1.35, 0.68, 0.24]
const BURST_SIZE := [1, 2, 3]
const PEEK_TIME := [0.45, 0.34, 0.26]
const STOP_RATIO := [0.99, 0.88, 0.75]
const VIEW_CONE_COS := 0.35 # About 70 degrees either side of the crosshair.

var difficulty: int
var route_index := 0
var _waypoint := 0
var _mirror := 1
var _contact := 0.0
var _peek := 0.0
var _side := 1
var _burst_start := 0
var _age := 0.0

func _init(level: int = 1) -> void:
	difficulty = clampi(level, 0, 2)

func begin_round(round_index: int) -> void:
	route_index = posmod(round_index - 1, ROUTES.size())
	_waypoint = 0
	_mirror = 1
	_contact = 0.0
	_peek = 0.0
	_side = 1 if round_index % 2 == 1 else -1
	_burst_start = 0
	_age = 0.0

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

func _route_move(actor: Fighter, cmd: Dictionary) -> Vector3:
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
	# The low-line duct has a 1.50 m lintel. Keep the crouch through contact and turns.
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
			cmd.weapon = Fighter.RIFLE
			cmd.reload = actor.weapon == Fighter.RIFLE and actor.reloading <= 0.0 and actor.rounds[Fighter.RIFLE] <= 12
	var local := wish.rotated(Vector3.UP, -float(cmd.yaw))
	cmd.move = Vector2(local.x, local.z)
	return cmd

func _engage(actor: Fighter, cmd: Dictionary, point: Vector3, dt: float) -> Vector3:
	var aim := point - actor.eye_position()
	var distance := aim.length()
	if (actor.weapon == Fighter.RIFLE and actor.rounds[Fighter.RIFLE] == 0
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
		cmd.fire = actor.weapon == Fighter.RIFLE
		cmd.fire_pressed = actor.weapon == Fighter.PISTOL and actor.cooldown <= dt
	return Vector3.ZERO
