class_name TrialFighter
extends CharacterBody3D

const UNIT := 0.0254
const RifleRecoil = preload("res://rifle_recoil.gd")
enum { PISTOL, RIFLE, KNIFE, FLASH, SMOKE, C4, AWP, M4A1S }
enum { HIT_NONE, HIT_BODY, HIT_HEAD, HIT_LEG, HIT_STOMACH }
const RUN_SPEED := [240.0, 215.0, 250.0, 245.0, 245.0, 250.0, 200.0, 225.0]
const AWP_SCOPED_SPEED := 100.0
const AWP_ZOOM_FOV_43 := [90.0, 40.0, 10.0]
const AWP_SCOPE_SETTLE := 0.22
const AWP_RESCOPE_SETTLE := 0.14
const M4_SILENCER_DURATION := 2.70
const M4_UNSILENCED_RECOIL_SCALE := 1.32
const M4_UNSILENCED_STAND_SPREAD := 0.35
const M4_MOVEMENT_SPREAD := 0.135
const M4_SINGLE_RECOVERY := 0.3389
const GRENADE_CAPACITY := [1, 1] # [flash, smoke]
const THROW_OVERHAND_SPEED := 19.2
const THROW_UNDERHAND_SPEED := 8.4
const THROW_CYCLE := 0.35
# CS2 official weapon specs: [USP-S, AK-47, Knife, Flash, Smoke, C4, AWP, M4A1-S]
const CAPACITY := [12, 30, 0, 0, 0, 0, 5, 20]
const FIRE_CYCLE := [0.17, RifleRecoil.CYCLE, 0.40, 0.35, 0.35, 0.0, 1.455, RifleRecoil.CYCLE]
const RELOAD_DURATION := [2.20, 2.43, 0.0, 0.0, 0.0, 0.0, 3.67, 3.07]
const DEPLOY_TIME := [1.00, 1.00, 1.00, 0.50, 0.50, 0.50, 1.25, 1.13]
const KNIFE_REACH := 48.0 * UNIT
const KNIFE_STAB_REACH := 32.0 * UNIT
const KNIFE_CYCLE := 0.40
const KNIFE_STAB_CYCLE := 1.00
const KNIFE_RAPID_WINDOW := 1.30
const HULL_WIDTH := 32.0 * UNIT
const STAND_HEIGHT := 72.0 * UNIT
const DUCK_HEIGHT := 54.0 * UNIT
const STAND_EYE := 64.0 * UNIT
const DUCK_EYE := 46.0 * UNIT
const GRAVITY := 800.0 * UNIT
# Effective launch speed fitted to standing jumps in 64 Hz CS2 match replays.
const STAND_JUMP_SPEED := 298.87 * UNIT
const DUCK_JUMP_SPEED := 301.993378 * UNIT
const ACCEL := 5.5
const AIR_ACCEL := 12.0
const AIR_WISH_SPEED := 30.0 * UNIT
const FRICTION := 5.2
const STOP_SPEED := 80.0 * UNIT
const GROUND_STOP_EPSILON := 3.5 * UNIT
const GROUND_REFERENCE_HZ := 64.0
const BASE_SPREAD := [0.38, 0.40165, 0.0, 0.0, 0.0, 0.0, 0.12, 0.28]
const SHOT_PENALTY := [0.32, 0.4469, 0.0, 0.0, 0.0, 0.0, 4.50, 0.30]
const RIFLE_SINGLE_RECOVERY := 0.368
const RIFLE_MOVEMENT_SPREAD := 0.17506
const RIFLE_MOVEMENT_CURVE := 0.25
const RIFLE_MAX_SPREAD_SPEED_RATIO := 0.95
const FIRE_RECOVERY_FRACTION := 0.1
const MIN_FIRE_INACCURACY := 0.00001
const ACCURATE_SPEED_RATIO := 0.34
# A diagonal Vector3 velocity at the crouch limit can round a few float32 ulps high.
const SPEED_ROUNDOFF := 0.00002 * UNIT

var yaw := 0.0
var pitch := 0.0
var eye := STAND_EYE
var weapon: int = RIFLE
var primary_weapon: int = RIFLE
var zoom_level := 0
var scope_settle := 0.0
var _bolt_rescope := 0
var m4_silenced := true
var silencer_timer := 0.0
var _silencer_target := true
var rounds := PackedInt32Array(CAPACITY)
var grenades := PackedInt32Array(GRENADE_CAPACITY)
var has_c4 := false
var fire_inaccuracy := 0.0
var accuracy_recovery_shots := 0
var cooldown := 0.0
var reloading := 0.0
var streak := 0
var shots := 0
var recoil := Vector2.ZERO
var grounded := false
var accuracy_speed := 0.0
var last_fire := 0.0
var peer_id := 0
var team := -1
var alive := true
var avatar_color := Color.TRANSPARENT

var _collider: CollisionShape3D
var _shape: BoxShape3D
var _avatar: Node3D
var _avatar_rifle: Node3D
var _avatar_pistol: Node3D
var _avatar_knife: Node3D
var _stance := 0.0
var _fire_held := false
var _fire_alt_held := false
var _knife_rapid := 0.0
var _rifle_recoil := RifleRecoil.new()
var _m4_recoil := RifleRecoil.new(RifleRecoil.M4_IMPULSES)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("fighters")
	floor_stop_on_slope = true
	# Limit collision recovery at takeoff to a hundredth of a movement unit.
	safe_margin = 0.01 * UNIT
	_shape = BoxShape3D.new()
	_collider = CollisionShape3D.new()
	_collider.shape = _shape
	add_child(_collider)
	_apply_stance()

func show_avatar(color: Color) -> void:
	var faction := VmAvatar.FACTION_T if team == 0 else (VmAvatar.FACTION_CT if team == 1 else -1)
	if is_instance_valid(_avatar):
		var av := _avatar as VmAvatar
		if avatar_color == color and (faction < 0 or av.faction_id() == faction):
			return
		remove_child(_avatar)
		_avatar.free()
		_avatar = null
	avatar_color = color
	_avatar = VmAvatar.new(color, Vector2(STAND_HEIGHT, DUCK_HEIGHT), func() -> float: return pitch, faction)
	add_child(_avatar)
	_show_avatar_weapon()

func set_alive(is_alive: bool) -> void:
	alive = is_alive
	visible = is_alive
	collision_layer = 2 if is_alive else 0
	if not is_alive:
		velocity = Vector3.ZERO
		accuracy_speed = 0.0

func set_avatar_visible(show_mesh: bool) -> void:
	if is_instance_valid(_avatar):
		_avatar.visible = show_mesh

func _piece(size: Vector3, location: Vector3, material: Material, parent: Node3D = _avatar) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var geometry := BoxMesh.new()
	geometry.size = size
	geometry.material = material
	instance.mesh = geometry
	instance.position = location
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func _show_avatar_weapon() -> void:
	if is_instance_valid(_avatar):
		(_avatar as VmAvatar).sync_pose(yaw, pitch, _stance, weapon, m4_silenced)

func _swing_avatar_knife() -> void:
	if is_instance_valid(_avatar):
		(_avatar as VmAvatar).swing_knife()

func _apply_stance() -> void:
	eye = lerpf(STAND_EYE, DUCK_EYE, _stance)
	var height := lerpf(STAND_HEIGHT, DUCK_HEIGHT, _stance)
	_shape.size = Vector3(HULL_WIDTH, height, HULL_WIDTH)
	_collider.position.y = height * 0.5
	if is_instance_valid(_avatar):
		(_avatar as VmAvatar).sync_pose(yaw, pitch, _stance, weapon, m4_silenced)

func eye_position() -> Vector3:
	return global_position + Vector3.UP * eye

func stance_ratio() -> float:
	return _stance

func intersect_hitboxes(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	return Cs2Hitbox.intersect_world_ray(origin, dir, max_dist, global_position, yaw, pitch, _stance, weapon)

func intersect_hull(origin: Vector3, dir: Vector3, max_dist: float, hit_from_inside: bool = true) -> Dictionary:
	return Cs2Hitbox.intersect_world_hull(origin, dir, max_dist, global_position, _stance, hit_from_inside)

func hitgroup_at(world_y: float) -> int:
	var height := lerpf(STAND_HEIGHT, DUCK_HEIGHT, stance_ratio())
	var ratio := clampf((world_y - global_position.y) / height, 0.0, 1.0)
	if ratio >= 0.76:
		return HIT_HEAD
	if ratio >= 0.54:
		return HIT_BODY
	if ratio >= 0.38:
		return HIT_STOMACH
	return HIT_LEG

static func is_gun(slot: int) -> bool:
	return slot == PISTOL or slot == RIFLE or slot == AWP or slot == M4A1S


static func is_primary(slot: int) -> bool:
	return slot == RIFLE or slot == AWP or slot == M4A1S


static func default_primary_for_team(side: int) -> int:
	if side == 1: # TEAM_B / CT
		return M4A1S
	return RIFLE # TEAM_A / T


func silencer_progress() -> float:
	if silencer_timer <= 0.0:
		return 0.0
	return clampf(1.0 - silencer_timer / M4_SILENCER_DURATION, 0.0, 1.0)


func silencer_target_attached() -> bool:
	return _silencer_target


static func vertical_fov_for_zoom(level: int) -> float:
	var idx := clampi(level, 0, AWP_ZOOM_FOV_43.size() - 1)
	var h43_rad := deg_to_rad(float(AWP_ZOOM_FOV_43[idx]))
	return rad_to_deg(2.0 * atan(tan(h43_rad * 0.5) * 0.75))


static func zoom_sensitivity_scale(level: int) -> float:
	if level <= 0:
		return 1.0
	var base_tan := tan(deg_to_rad(vertical_fov_for_zoom(0) * 0.5))
	var cur_tan := tan(deg_to_rad(vertical_fov_for_zoom(level) * 0.5))
	return cur_tan / base_tan


func active_run_speed_u() -> float:
	if weapon == AWP and zoom_level > 0:
		return AWP_SCOPED_SPEED
	return float(RUN_SPEED[weapon])


func reset_equipment() -> void:
	rounds = PackedInt32Array(CAPACITY)
	grenades = PackedInt32Array(GRENADE_CAPACITY)
	fire_inaccuracy = 0.0
	accuracy_recovery_shots = 0
	cooldown = 0.0
	reloading = 0.0
	zoom_level = 0
	scope_settle = 0.0
	_bolt_rescope = 0
	m4_silenced = true
	silencer_timer = 0.0
	_silencer_target = true
	streak = 0
	recoil = Vector2.ZERO
	_rifle_recoil.reset()
	_m4_recoil.reset()
	_fire_held = false
	_fire_alt_held = false
	_knife_rapid = 0.0

func respawn(at: Vector3, facing: float) -> void:
	global_position = at
	velocity = Vector3.ZERO
	grounded = false
	yaw = facing
	pitch = 0.0
	_stance = 0.0
	weapon = primary_weapon if is_primary(primary_weapon) else RIFLE
	shots = 0
	last_fire = 0.0
	accuracy_speed = 0.0
	reset_equipment()
	_apply_stance()
	_show_avatar_weapon()
	reset_physics_interpolation()

static func look_direction(yaw_angle: float, pitch_angle: float) -> Vector3:
	return Vector3(-sin(yaw_angle) * cos(pitch_angle), sin(pitch_angle),
		-cos(yaw_angle) * cos(pitch_angle))

static func turn_delta(counts: Vector2, sensitivity: float, axis_scale: Vector2) -> Vector2:
	return -counts * axis_scale * deg_to_rad(0.022 * sensitivity)

func step(command: Dictionary, dt: float) -> Dictionary:
	yaw = command.get("yaw", yaw)
	pitch = command.get("pitch", pitch)
	var next_weapon: int = command.get("weapon", weapon)
	if next_weapon != weapon and _can_equip(next_weapon):
		if weapon == RIFLE or weapon == M4A1S:
			recoil = Vector2.ZERO
		weapon = next_weapon
		if is_primary(weapon):
			primary_weapon = weapon
		_show_avatar_weapon()
		cooldown = maxf(cooldown, float(DEPLOY_TIME[weapon]))
		reloading = 0.0
		zoom_level = 0
		scope_settle = 0.0
		_bolt_rescope = 0
		silencer_timer = 0.0
		_silencer_target = m4_silenced
		fire_inaccuracy = 0.0
		accuracy_recovery_shots = 0
		streak = 0
	if not _can_equip(weapon):
		weapon = primary_weapon if is_primary(primary_weapon) else RIFLE
		zoom_level = 0
		scope_settle = 0.0
		_bolt_rescope = 0
		silencer_timer = 0.0
		_silencer_target = m4_silenced
		_show_avatar_weapon()

	var direction: Vector2 = command.get("move", Vector2.ZERO)
	var ducking: bool = command.get("crouch", false)
	var walking: bool = command.get("walk", false)
	var jump_speed := 0.0
	if grounded and command.get("jump", false):
		# Sample the takeoff stance before a simultaneous jump and duck tucks the feet.
		jump_speed = DUCK_JUMP_SPEED if _stance == 1.0 and ducking else STAND_JUMP_SPEED
	_update_stance(ducking, not grounded or (jump_speed > 0.0 and ducking), dt)
	var speed_scale := 0.52 if walking else 1.0
	if _stance > 0.0:
		speed_scale = minf(speed_scale, lerpf(1.0, 0.34, _stance))
	move_player(direction, speed_scale, jump_speed, dt)

	var previous_cooldown := cooldown
	cooldown = maxf(cooldown - dt, -dt)
	if _knife_rapid > 0.0:
		_knife_rapid = maxf(0.0, _knife_rapid - dt)
	if scope_settle > 0.0:
		scope_settle = maxf(0.0, scope_settle - dt)
	if is_gun(weapon):
		_recover_accuracy(dt)
	_rifle_recoil.advance(dt)
	_m4_recoil.advance(dt)
	if weapon == RIFLE:
		recoil = _rifle_recoil.aim_offset(_rifle_recoil.elapsed)
	elif weapon == M4A1S:
		recoil = _m4_recoil.aim_offset(_m4_recoil.elapsed)
	else:
		recoil = recoil.move_toward(Vector2.ZERO, dt * (18.0 if streak > 0 else 25.0))
	var held: bool = command.get("fire", false)
	var pressed: bool = command.get("fire_pressed", false)
	var alt_held: bool = command.get("fire_alt", false)
	var alt_pressed: bool = alt_held and not _fire_alt_held
	_fire_alt_held = alt_held
	var continued_fire := held and _fire_held
	var wants_attack := pressed or (held and (weapon != PISTOL or not _fire_held))
	_fire_held = held
	var zoom_event := -1
	var silencer_event := -1
	if weapon == AWP:
		# CS2 post-shot auto-rescope when bolt finishes (unless player cancelled or started reload).
		if _bolt_rescope > 0 and cooldown <= 0.00001 and reloading == 0.0 and rounds[AWP] > 0:
			zoom_level = _bolt_rescope
			_bolt_rescope = 0
			scope_settle = AWP_RESCOPE_SETTLE
			zoom_event = zoom_level
		if alt_pressed and reloading == 0.0:
			if cooldown > 0.00001:
				# Pressing RMB during bolt cycle cancels pending auto-rescope.
				_bolt_rescope = 0
			else:
				zoom_level = (zoom_level + 1) % 3
				scope_settle = AWP_SCOPE_SETTLE if zoom_level > 0 else 0.0
				zoom_event = zoom_level
	else:
		zoom_level = 0
		scope_settle = 0.0
		_bolt_rescope = 0
	if weapon == M4A1S:
		if silencer_timer > 0.0:
			silencer_timer = maxf(0.0, silencer_timer - dt)
			if silencer_timer == 0.0:
				m4_silenced = _silencer_target
				_show_avatar_weapon()
		elif alt_pressed and reloading == 0.0 and cooldown <= 0.00001:
			_silencer_target = not m4_silenced
			silencer_timer = M4_SILENCER_DURATION
			silencer_event = 1 if _silencer_target else 0
	else:
		silencer_timer = 0.0
		_silencer_target = m4_silenced
	if weapon == KNIFE:
		var wants_stab := alt_pressed or (alt_held and not wants_attack)
		if (not wants_attack and not wants_stab) or cooldown > 0.00001:
			return {}
		var is_stab := wants_stab and not wants_attack
		var is_rapid := (not is_stab) and _knife_rapid > 0.0
		cooldown = KNIFE_STAB_CYCLE if is_stab else KNIFE_CYCLE
		_knife_rapid = 0.0 if is_stab else KNIFE_RAPID_WINDOW
		shots += 1
		last_fire = 0.0
		_swing_avatar_knife()
		return {"origin": eye_position(), "direction": look_direction(yaw, pitch),
			"weapon": KNIFE, "range": KNIFE_STAB_REACH if is_stab else KNIFE_REACH,
			"alt": is_stab, "knife_rapid": is_rapid, "shots": shots}
	if weapon == FLASH or weapon == SMOKE:
		var g_idx := 0 if weapon == FLASH else 1
		var do_overhand := (pressed or (held and not continued_fire))
		var do_underhand := alt_pressed
		if (not do_overhand and not do_underhand) or cooldown > 0.00001 or grenades[g_idx] <= 0:
			return {}
		grenades[g_idx] -= 1
		cooldown = THROW_CYCLE
		shots += 1
		last_fire = 0.0
		var underhand := do_underhand and not do_overhand
		var speed := THROW_UNDERHAND_SPEED if underhand else THROW_OVERHAND_SPEED
		var lift := 0.10 if underhand else 0.17
		var throw_dir := look_direction(yaw, clampf(pitch + lift, deg_to_rad(-85.0), deg_to_rad(85.0)))
		var throw_origin := eye_position() + throw_dir * 0.36
		var throw_vel := throw_dir * speed + velocity * 0.35
		var thrown_weapon := weapon
		weapon = primary_weapon if is_primary(primary_weapon) else RIFLE
		_show_avatar_weapon()
		return {"throw": g_idx, "weapon": thrown_weapon, "origin": throw_origin,
			"velocity": throw_vel, "underhand": underhand, "shots": shots}
	if weapon == C4:
		return {}

	if reloading > 0.0:
		reloading = maxf(0.0, reloading - dt)
		if reloading == 0.0:
			rounds[weapon] = CAPACITY[weapon]
	var manual_reload: bool = bool(command.get("reload", false)) and rounds[weapon] < CAPACITY[weapon]
	if reloading == 0.0 and silencer_timer == 0.0 and (manual_reload or rounds[weapon] <= 0):
		reloading = RELOAD_DURATION[weapon]
		zoom_level = 0
		scope_settle = 0.0
		_bolt_rescope = 0

	if not wants_attack or cooldown > 0.00001 or reloading > 0.0 or silencer_timer > 0.0 or rounds[weapon] <= 0:
		if zoom_event >= 0:
			return {"zoom_changed": zoom_event, "origin": eye_position()}
		if silencer_event >= 0:
			return {"silencer_toggle": silencer_event == 1, "origin": eye_position()}
		return {}

	var fire_interval: float = FIRE_CYCLE[weapon]
	# Carry the fraction of a physics step between automatic shots at 600 RPM.
	var lateness := 0.0
	if (weapon == RIFLE or weapon == M4A1S) and continued_fire and previous_cooldown > 0.0 and streak > 0:
		lateness = maxf(0.0, -cooldown)
	cooldown = fire_interval - lateness
	rounds[weapon] -= 1
	shots += 1
	last_fire = spread_degrees()
	var penalty := float(SHOT_PENALTY[weapon])
	if weapon == M4A1S and not m4_silenced:
		penalty *= 1.5
	fire_inaccuracy += penalty
	streak += 1
	accuracy_recovery_shots = streak
	var offset := Vector2.ZERO
	if last_fire > 0.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(shots * 9619 + weapon * 401)
		offset = Vector2.from_angle(rng.randf_range(0.0, TAU)) * sqrt(rng.randf()) * last_fire
	var shot_recoil := recoil
	if weapon == RIFLE:
		shot_recoil = _rifle_recoil.fire(lateness)
		recoil = _rifle_recoil.aim_offset(_rifle_recoil.elapsed)
	elif weapon == M4A1S:
		var rscale := 1.0 if m4_silenced else M4_UNSILENCED_RECOIL_SCALE
		shot_recoil = _m4_recoil.fire(lateness, rscale)
		recoil = _m4_recoil.aim_offset(_m4_recoil.elapsed)
	elif weapon == AWP:
		shot_recoil = recoil
		recoil += Vector2(0.0, 3.2)
		# CS2 AWP immediately unscopes during bolt pull and schedules auto-rescope if mag isn't empty.
		_bolt_rescope = zoom_level if rounds[AWP] > 0 else 0
		zoom_level = 0
		scope_settle = 0.0
	else:
		var drift := sin(float(streak) * 0.63) * minf(float(streak) * 0.12, 1.10)
		recoil += Vector2(drift, 1.45)
	var direction_of_shot := look_direction(yaw + deg_to_rad(shot_recoil.x + offset.x),
		pitch + deg_to_rad(shot_recoil.y + offset.y))
	if rounds[weapon] == 0:
		reloading = RELOAD_DURATION[weapon]
	return {"origin": eye_position(), "direction": direction_of_shot, "weapon": weapon, "shots": shots,
		"silenced": (weapon == M4A1S and m4_silenced) or weapon == PISTOL}

func _recover_accuracy(dt: float) -> void:
	if fire_inaccuracy == 0.0:
		return
	var recovery_time := 0.27
	if weapon == RIFLE:
		var burst_weight := clampf((accuracy_recovery_shots - 2) / 3.0, 0.0, 1.0)
		var standing := lerpf(RIFLE_SINGLE_RECOVERY, 0.506, burst_weight)
		var crouching := lerpf(0.305, 0.420, burst_weight)
		recovery_time = lerpf(standing, crouching, _stance)
	elif weapon == M4A1S:
		var burst_weight := clampf((accuracy_recovery_shots - 2) / 3.0, 0.0, 1.0)
		var standing := lerpf(M4_SINGLE_RECOVERY, 0.455, burst_weight)
		var crouching := lerpf(0.280, 0.380, burst_weight)
		recovery_time = lerpf(standing, crouching, _stance)
	fire_inaccuracy *= pow(FIRE_RECOVERY_FRACTION, dt / recovery_time)
	if fire_inaccuracy <= SHOT_PENALTY[weapon] * FIRE_RECOVERY_FRACTION:
		streak = 0
	if fire_inaccuracy <= MIN_FIRE_INACCURACY:
		fire_inaccuracy = 0.0
		accuracy_recovery_shots = 0

func _update_stance(ducking: bool, airborne: bool, dt: float) -> void:
	if is_instance_valid(_avatar):
		_avatar.rotation.y = yaw
	var target := 1.0 if ducking else 0.0
	if _stance == target:
		return
	if not ducking:
		var grow := (STAND_HEIGHT - DUCK_HEIGHT) * _stance
		var rise := grow * 0.5 if airborne else grow
		if test_move(global_transform, Vector3.UP * rise, null, safe_margin):
			return
		if airborne and test_move(global_transform, Vector3.DOWN * rise, null, safe_margin):
			return
	var next := target if airborne else move_toward(_stance, target, dt * (7.0 if ducking else 5.0))
	if airborne:
		# Keep the hull center on its ballistic path while the feet tuck or extend.
		global_position.y += (next - _stance) * (STAND_HEIGHT - DUCK_HEIGHT) * 0.5
	_stance = next
	_apply_stance()

func move_player(input_direction: Vector2, speed_scale: float, jump_speed: float, dt: float) -> void:
	var wish := Vector3(input_direction.x, 0, input_direction.y).rotated(Vector3.UP, yaw)
	var magnitude := minf(wish.length(), 1.0)
	wish = wish.normalized()
	var previous_lateral := Vector3(velocity.x, 0, velocity.z)
	var lateral := previous_lateral
	var acceleration_step := dt
	if jump_speed > 0.0:
		velocity.y = jump_speed
		grounded = false
	elif grounded:
		var speed := lateral.length()
		acceleration_step = ground_friction_step(speed, dt)
		var next_speed := maxf(0.0, speed - maxf(speed, STOP_SPEED) * FRICTION * acceleration_step)
		if magnitude == 0.0 and next_speed < GROUND_STOP_EPSILON:
			next_speed = 0.0
		if speed > 0.0:
			lateral *= next_speed / speed
		velocity.y = -0.2
	if not grounded:
		velocity.y -= GRAVITY * dt * 0.5
	var run_wish := active_run_speed_u() * UNIT * magnitude
	var desired := run_wish * speed_scale
	# Air strafes add speed along the input direction. Preserve accumulated momentum.
	var target_along_wish := desired if grounded else minf(desired, AIR_WISH_SPEED)
	# A crouched player still needs enough ground acceleration to overcome stop friction.
	var acceleration := ACCEL * run_wish if grounded else AIR_ACCEL * desired
	var available := target_along_wish - lateral.dot(wish)
	if available > 0.0:
		lateral += wish * minf(available, acceleration * acceleration_step)
	var integrate_ground := grounded
	# Ground displacement follows the average speed before and after acceleration.
	var travel := previous_lateral.lerp(lateral, 0.5) if integrate_ground else lateral
	velocity.x = travel.x
	velocity.z = travel.z
	# Replay may restore a different floor state than move_and_slide last observed.
	floor_snap_length = 0.19 if integrate_ground else 0.0
	move_and_slide()
	# In air a zero-length snap checks only the collision margin for landing.
	if velocity.y <= 0.0 and not is_on_floor():
		apply_floor_snap()
	if integrate_ground:
		var min_floor_normal := cos(floor_max_angle)
		for index in get_slide_collision_count():
			var normal := get_slide_collision(index).get_normal()
			if normal.y < min_floor_normal:
				var wall := Vector3(normal.x, 0, normal.z).normalized()
				if lateral.dot(wall) < 0.0:
					lateral = lateral.slide(wall)
		velocity.x = lateral.x
		velocity.z = lateral.z
	grounded = is_on_floor()
	if grounded:
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * dt * 0.5
	accuracy_speed = Vector2(velocity.x, velocity.z).length()

static func ground_friction_step(speed: float, dt: float) -> float:
	if speed <= STOP_SPEED:
		return dt
	# Match the reference velocity loss per 64 Hz interval even when the interval is split.
	var reference_retained := 1.0 - FRICTION / GROUND_REFERENCE_HZ
	return (1.0 - pow(reference_retained, dt * GROUND_REFERENCE_HZ)) / FRICTION

func _can_equip(slot: int) -> bool:
	if (slot >= PISTOL and slot <= KNIFE) or slot == AWP or slot == M4A1S:
		return true
	if slot == FLASH:
		return grenades[0] > 0
	if slot == SMOKE:
		return grenades[1] > 0
	if slot == C4:
		return has_c4
	return false


func spread_degrees() -> float:
	if weapon == AWP:
		var run_u := active_run_speed_u()
		var run_speed_awp := run_u * UNIT
		var ratio_awp := accuracy_speed / run_speed_awp
		var excess_awp := maxf(ratio_awp - ACCURATE_SPEED_RATIO, 0.0)
		if zoom_level > 0:
			var settle_pen := (scope_settle / AWP_SCOPE_SETTLE) * 1.8 if scope_settle > 0.0 else 0.0
			if grounded and accuracy_speed <= run_speed_awp * ACCURATE_SPEED_RATIO + SPEED_ROUNDOFF:
				return settle_pen
			var move_norm := minf(excess_awp / (1.0 - ACCURATE_SPEED_RATIO), 1.0)
			var air_pen := 8.5 if not grounded else 0.0
			return settle_pen + pow(move_norm, 0.75) * 6.2 + air_pen
		# CS2 authentic AWP unscoped (noscope) spread: wide hipfire cone!
		var base_noscope := lerpf(4.6, 2.5, _stance)
		var move_unscoped := minf(excess_awp / (1.0 - ACCURATE_SPEED_RATIO), 1.0) * 4.8
		var air_unscoped := 7.5 if not grounded else 0.0
		return base_noscope + move_unscoped + air_unscoped + fire_inaccuracy * 0.4
	if not is_gun(weapon):
		return 0.0
	var run_speed := float(RUN_SPEED[weapon]) * UNIT
	if weapon == M4A1S:
		var stationary_m4 := grounded and accuracy_speed <= run_speed * ACCURATE_SPEED_RATIO + SPEED_ROUNDOFF
		if m4_silenced and stationary_m4:
			return 0.0
		if not m4_silenced and stationary_m4:
			return M4_UNSILENCED_STAND_SPREAD + fire_inaccuracy * 0.45
		var ratio_m4 := accuracy_speed / run_speed
		var excess_m4 := maxf(ratio_m4 - ACCURATE_SPEED_RATIO, 0.0)
		var moving_m4 := minf(excess_m4 / (RIFLE_MAX_SPREAD_SPEED_RATIO - ACCURATE_SPEED_RATIO), 1.0)
		var airborne_m4 := (4.2 if m4_silenced else 6.0) if not grounded else 0.0
		var base_m4 := float(BASE_SPREAD[M4A1S]) * (1.0 if m4_silenced else 1.55)
		var move_scale := M4_MOVEMENT_SPREAD * (1.0 if m4_silenced else 1.45)
		var stationary_cone_m4 := tan(deg_to_rad(base_m4 + fire_inaccuracy))
		var movement_cone_m4 := pow(moving_m4, RIFLE_MOVEMENT_CURVE) * move_scale
		return rad_to_deg(atan(stationary_cone_m4 + movement_cone_m4)) + airborne_m4
	if grounded and accuracy_speed <= run_speed * ACCURATE_SPEED_RATIO + SPEED_ROUNDOFF:
		return 0.0
	var ratio := accuracy_speed / run_speed
	var excess_speed := maxf(ratio - ACCURATE_SPEED_RATIO, 0.0)
	var airborne := 5.0 if not grounded else 0.0
	if weapon == RIFLE:
		var moving := minf(excess_speed / (RIFLE_MAX_SPREAD_SPEED_RATIO - ACCURATE_SPEED_RATIO), 1.0)
		var stationary_cone := tan(deg_to_rad(BASE_SPREAD[weapon] + fire_inaccuracy))
		var movement_cone := pow(moving, RIFLE_MOVEMENT_CURVE) * RIFLE_MOVEMENT_SPREAD
		return rad_to_deg(atan(stationary_cone + movement_cone)) + airborne
	var moving := minf(excess_speed / (1.0 - ACCURATE_SPEED_RATIO), 1.0)
	return BASE_SPREAD[weapon] + pow(moving, 1.5) * 4.6 + airborne + fire_inaccuracy

func state() -> Dictionary:
	return {"position": global_position, "velocity": velocity, "yaw": yaw, "pitch": pitch,
		"stance": _stance, "grounded": grounded, "weapon": weapon, "primary_weapon": primary_weapon,
		"zoom_level": zoom_level, "scope_settle": scope_settle, "bolt_rescope": _bolt_rescope,
		"m4_silenced": m4_silenced, "silencer_timer": silencer_timer, "silencer_target": _silencer_target,
		"rounds": rounds.duplicate(), "grenades": grenades.duplicate(), "has_c4": has_c4,
		"fire_inaccuracy": fire_inaccuracy, "accuracy_recovery_shots": accuracy_recovery_shots,
		"cooldown": cooldown, "reloading": reloading, "streak": streak,
		"shots": shots, "recoil": recoil, "rifle_recoil": _rifle_recoil.state(), "m4_recoil": _m4_recoil.state(),
		"fire_held": _fire_held, "fire_alt_held": _fire_alt_held, "knife_rapid": _knife_rapid}

func proxy_state() -> Array:
	return [global_position, yaw, pitch, _stance, weapon, shots, alive, team,
		rounds[weapon] if is_gun(weapon) else 0, reloading > 0.0,
		grenades[0], grenades[1], has_c4, zoom_level, m4_silenced]

func present_proxy(pose: Array) -> void:
	if pose.is_empty():
		return
	if global_position != pose[0]:
		global_position = pose[0]
	if yaw == pose[1] and pitch == pose[2] and _stance == pose[3]:
		return
	yaw = pose[1]
	pitch = pose[2]
	if _stance != pose[3]:
		_stance = pose[3]
		_apply_stance()
	else:
		_show_avatar_weapon()


func restore_proxy(data: Array, keep_pose := false) -> void:
	if data.size() < 8:
		return
	var old_shots := shots
	var previous_weapon := weapon
	var previous_silencer := m4_silenced
	if not keep_pose:
		global_position = data[0]
		yaw = data[1]
		pitch = data[2]
		_stance = data[3]
	weapon = data[4]
	shots = data[5]
	if alive != bool(data[6]):
		set_alive(bool(data[6]))
	team = int(data[7])
	if data.size() >= 10 and is_gun(weapon):
		rounds[weapon] = int(data[8])
		reloading = 1.0 if bool(data[9]) else 0.0
	if data.size() >= 13:
		grenades[0] = int(data[10])
		grenades[1] = int(data[11])
		has_c4 = bool(data[12])
	zoom_level = int(data[13]) if data.size() >= 14 else 0
	m4_silenced = bool(data[14]) if data.size() >= 15 else true
	if not keep_pose:
		_apply_stance()
	elif previous_weapon != weapon or previous_silencer != m4_silenced:
		_show_avatar_weapon()
	if alive and weapon == KNIFE and shots > old_shots:
		_swing_avatar_knife()

func restore(data: Dictionary) -> void:
	var old_shots := shots
	global_position = data["position"]
	velocity = data["velocity"]
	yaw = data["yaw"]
	pitch = data["pitch"]
	_stance = data["stance"]
	grounded = data["grounded"]
	weapon = data["weapon"]
	primary_weapon = int(data.get("primary_weapon", primary_weapon))
	zoom_level = int(data.get("zoom_level", 0))
	scope_settle = float(data.get("scope_settle", 0.0))
	_bolt_rescope = int(data.get("bolt_rescope", 0))
	m4_silenced = bool(data.get("m4_silenced", true))
	silencer_timer = float(data.get("silencer_timer", 0.0))
	_silencer_target = bool(data.get("silencer_target", m4_silenced))
	rounds = data["rounds"].duplicate()
	if data.has("grenades"):
		grenades = PackedInt32Array(data["grenades"])
	has_c4 = bool(data.get("has_c4", has_c4))
	fire_inaccuracy = data.get("fire_inaccuracy", 0.0)
	accuracy_recovery_shots = data.get("accuracy_recovery_shots", data["streak"])
	cooldown = data["cooldown"]
	reloading = data["reloading"]
	streak = data["streak"]
	shots = data["shots"]
	recoil = data["recoil"]
	_rifle_recoil.restore(data.get("rifle_recoil", {}), recoil if weapon == RIFLE else Vector2.ZERO)
	_m4_recoil.restore(data.get("m4_recoil", {}), recoil if weapon == M4A1S else Vector2.ZERO)
	_fire_held = data["fire_held"]
	_fire_alt_held = bool(data.get("fire_alt_held", false))
	_knife_rapid = float(data.get("knife_rapid", 0.0))
	accuracy_speed = Vector2(velocity.x, velocity.z).length()
	_apply_stance()
	_show_avatar_weapon()
	if weapon == KNIFE and shots > old_shots:
		_swing_avatar_knife()
