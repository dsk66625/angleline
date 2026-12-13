class_name VmRig
extends Node3D

## CS2-style viewmodel animation module. Pure presentation: durations are fitted
## to fighter.gd (switch 0.22 s, reload 1.55 s pistol / 2.10 s rifle, knife cycle
## 0.4 s with a 0.26 s visual slash); no gameplay state is written here.
## States deploy / idle / reload / inspect, plus additive fire kick, trigger
## finger, bolt/slide cycle, slash, look sway, airborne easing and breath.
## Reloads are choreographed with the support hand: release -> mag catch -> drop
## -> fetch spare -> seat -> rack (charging handle / slide) -> regrip.

const DEPLOY := 0.22
const KNIFE_DEPLOY := 0.85
const SWING := 0.36
const STAB_SWING := 0.72
const FR_FLICK_DUR := 0.42
const INSPECT_RELEASE := 0.14
const INSPECT_TIME := [3.4, 3.0, 3.0, 1.8, 1.8, 2.0, 3.2]
enum KnifeAttack { SLASH_FOREHAND, SLASH_BACKHAND, STAB_FRONT, STAB_BACK }
const BASE_POS := [
	Vector3(0.16, -0.075, -0.42),
	Vector3(0.15, -0.10, -0.52),
	Vector3(0.118, -0.092, -0.268),
	Vector3(0.13, -0.095, -0.32),
	Vector3(0.13, -0.095, -0.32),
	Vector3(0.02, -0.13, -0.33),
	Vector3(0.168, -0.128, -0.525),
]
const BASE_ROT := [
	Vector3(-0.02, 0.10, 0.02),
	Vector3(-0.02, 0.10, 0.02),
	Vector3(0.03, -0.05, 0.04),
	Vector3(0.06, -0.12, 0.04),
	Vector3(0.06, -0.12, 0.04),
	Vector3(0.46, 0.04, 0.0),
	Vector3(-0.015, 0.08, 0.015),
]
const ELBOW_FIRE := Vector3(0.28, -0.31, -0.065)
const ELBOW_SUPPORT := Vector3(-0.34, -0.36, -0.30)

var weapons: Array[Node3D] = []
var _weapon := -1
var _state := "idle"
var _t := 0.0
var _dur := 0.0
var _inspect_phase := 0.0
var _inspect_release := 0.0
var _seat_offset := Vector3.ZERO
var _seat_rotation := Vector3.ZERO
var _rack_offset := Vector3.ZERO
var _rack_rotation := Vector3.ZERO
var _knife_frame_shift := 0.0
var _flash := 0.0
var _slash := 0.0
var _knife_atk_kind: int = KnifeAttack.SLASH_FOREHAND
var _knife_atk_dur := SWING
var _knife_combo := 0
var _knife_combo_timer := 0.0
var _knife_backstab_ready := false
var _knife_backstab_blend := 0.0
var _inspect_held := false
var _inspect_looping := false
var _inspect_spin_angle := 0.0
var _inspect_catch_t := 0.0
var _inspect_catch_start := 0.0
var _inspect_catch_target := 0.0
var _fr_flick := 0.0
var _trigger := 0.0
var _cycle := 0.0
var _awp_bolt := 0.0
var _kick := Vector3.ZERO
var _kick_rot := Vector3.ZERO
var _sway := Vector2.ZERO
var _air := 0.0
var _clock := 0.0
var _alt := 1.0
var _r := {}
var _open_hand := VmHands.pose_open()
var _mag_grip: Dictionary = VmHands.fist_pose()["pose"]
var _rack_grip := VmHands.pose_open()
var _fire_live := false
var _sup_live := false


func _ready() -> void:
	_rack_grip["index"] = Vector2(0.88, 1.1)
	_rack_grip["middle"] = Vector2(0.80, 0.92)
	_rack_grip["thumb"] = Vector2(0.55, 0.58)
	get_viewport().size_changed.connect(_update_framing)
	_update_framing()
	# Short-range fill light: only the viewmodel is inside its radius, so the
	# gun and hands get form without touching the map's lighting.
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.22, -0.02, -0.30)
	fill.omni_range = 1.15
	fill.light_energy = 0.34
	fill.light_color = Color("#fff2df")
	add_child(fill)
	# Crisp cool specular rim light inside the viewmodel sphere so the curved
	# Karambit hollow-grind steel catches bright CS2-like reflections during spins.
	var rim := OmniLight3D.new()
	rim.position = Vector3(-0.14, 0.22, -0.28)
	rim.omni_range = 1.0
	rim.light_energy = 0.28
	rim.light_color = Color("#dceeff")
	add_child(rim)
	weapons = VmWeapons.build_all()
	for weapon in weapons:
		weapon.visible = false
		add_child(weapon)


func _update_framing() -> void:
	var frame := get_viewport().get_visible_rect().size
	_knife_frame_shift = 0.16 * maxf(0.0, 16.0 / 9.0 - frame.aspect()) if frame.y > 0.0 else 0.0


func deploy_duration(index: int) -> float:
	if index == TrialFighter.KNIFE:
		return KNIFE_DEPLOY
	if index == TrialFighter.AWP:
		return 0.55
	return DEPLOY


func set_inspect_held(held: bool) -> void:
	_inspect_held = held


func set_knife_backstab_ready(ready: bool) -> void:
	_knife_backstab_ready = ready


## Classic CS2 Karambit F-R spin cancel / reverse finger-ring flick!
func knife_fr_flick() -> bool:
	if _weapon != TrialFighter.KNIFE or _slash > 0.0:
		return false
	if _state == "inspect" or _state == "deploy" or _fr_flick > 0.0 or _inspect_looping:
		_state = "idle"
		_inspect_looping = false
		_inspect_catch_t = 0.0
		_inspect_release = 0.0
		_fr_flick = FR_FLICK_DUR
		return true
	return false


func notify_attack(weapon: int, alt := false, backstab := false) -> void:
	if weapon != _weapon:
		_deploy(weapon)
	_cancel_inspect()
	if weapon == TrialFighter.KNIFE:
		_fr_flick = 0.0
		if alt:
			_knife_atk_kind = KnifeAttack.STAB_BACK if backstab else KnifeAttack.STAB_FRONT
			_knife_atk_dur = STAB_SWING
			_slash = STAB_SWING
			_knife_combo = 0
			_knife_combo_timer = 0.0
		else:
			if _knife_combo == 1 and _knife_combo_timer > 0.0:
				_knife_atk_kind = KnifeAttack.SLASH_BACKHAND
				_knife_combo = 0
			else:
				_knife_atk_kind = KnifeAttack.SLASH_FOREHAND
				_knife_combo = 1
			_knife_combo_timer = 1.15
			_knife_atk_dur = SWING
			_slash = SWING
		return
	if weapon == TrialFighter.AWP:
		_flash = 0.055
		_trigger = 0.12
		_awp_bolt = 1.15
		_kick += Vector3(0.0, 0.024, 0.095)
		_kick_rot += Vector3(-0.20, 0.02, 0.03)
		return
	if weapon >= TrialFighter.FLASH:
		_kick += Vector3(0.0, 0.03, -0.08)
		_kick_rot += Vector3(0.35, 0.0, 0.0)
		return
	_flash = 0.042 if weapon == TrialFighter.RIFLE else 0.030
	_trigger = 0.10
	_cycle = 0.07
	_alt = -_alt
	if weapon == TrialFighter.RIFLE:
		_kick += Vector3(0.0, 0.012, 0.055)
		_kick_rot += Vector3(-0.10, 0.02 * _alt, 0.02 * _alt)
	else:
		_kick += Vector3(0.0, 0.010, 0.040)
		_kick_rot += Vector3(-0.16, 0.0, 0.01 * _alt)


func inspect() -> void:
	if _weapon < 0 or _slash > 0.0 or _trigger > 0.0:
		return
	if _weapon == TrialFighter.KNIFE:
		# CS2 Karambit allows instant F re-spin right out of FR-flick or late inspect!
		if _state != "idle" and not (_state == "inspect" and _t > 0.25) and not (_state == "deploy" and _t > 0.30):
			return
		_fr_flick = 0.0
		_inspect_release = 0.0
		_inspect_looping = false
		_inspect_catch_t = 0.0
		_inspect_spin_angle = 0.0
		_state = "inspect"
		_t = 0.0
		_dur = INSPECT_TIME[_weapon]
		return
	if _state != "idle" or _inspect_release > 0.0:
		return
	_state = "inspect"
	_t = 0.0
	_dur = INSPECT_TIME[_weapon]


func firing() -> bool:
	var flash: Node3D = _r.get("flash")
	return flash != null and flash.visible


func _cancel_inspect() -> void:
	if _state == "inspect":
		_inspect_phase = clampf(_t / _dur, 0.0, 1.0)
		_inspect_release = INSPECT_RELEASE
		_inspect_looping = false
		_inspect_catch_t = 0.0
		_state = "idle"


func _deploy(index: int) -> void:
	if _weapon >= 0:
		_reset_parts()
	_weapon = index
	_state = "deploy"
	_t = 0.0
	_dur = deploy_duration(index)
	_slash = 0.0
	_knife_combo = 0
	_knife_combo_timer = 0.0
	_knife_backstab_blend = 0.0
	_inspect_release = 0.0
	_inspect_looping = false
	_inspect_catch_t = 0.0
	_inspect_spin_angle = 0.0
	_fr_flick = 0.0
	_flash = 0.0
	_trigger = 0.0
	_cycle = 0.0
	_awp_bolt = 0.0
	_kick = Vector3.ZERO
	_kick_rot = Vector3.ZERO
	var root := weapons[index]
	_r = {
		"mag": root.get_node_or_null("Mag"),
		"spare": root.get_node_or_null("HandSupport/MagSpare"),
		"flash": root.get_node_or_null("Flash"),
		"slide": root.get_node_or_null("Slide"),
		"handle": root.get_node_or_null("Handle"),
		"knife": root.get_node_or_null("Knife"),
		"fire": root.get_meta("handfire_rig") if root.has_meta("handfire_rig") else null,
		"support": root.get_meta("handsupport_rig") if root.has_meta("handsupport_rig") else null,
	}
	_reset_parts()
	if _r["spare"] != null:
		_solve_reload_contacts()
	for i in weapons.size():
		weapons[i].visible = i == index


func _reset_parts() -> void:
	for node_key in ["mag", "slide", "handle"]:
		var node: Node3D = _r.get(node_key)
		if node:
			node.position = node.get_meta("home", node.position)
			node.rotation = Vector3.ZERO
			node.visible = true
	var spare: Node3D = _r.get("spare")
	if spare:
		spare.visible = false
	var flash: Node3D = _r.get("flash")
	if flash:
		flash.hide()
	var knife: Node3D = _r.get("knife")
	if knife:
		_spin_knife(0.0)
	_rest_hands()
	for key in ["fire", "support"]:
		if _r.get(key) != null:
			VmHands.set_live(_r[key], false)
	_fire_live = false
	_sup_live = false


func _solve_reload_contacts() -> void:
	var mag: Node3D = _r["mag"]
	var spare: Node3D = _r["spare"]
	var support: Node3D = spare.get_parent()
	var home: Transform3D = support.get_meta("home")
	# Keep the wrist's handedness, including rigs authored with a mirrored basis.
	if home.basis.determinant() * spare.basis.determinant() < 0.0:
		spare.basis.x = -spare.basis.x
	# The copies share mesh and pivot. Solve palm * grip == installed magazine.
	var wrist := mag.transform * spare.transform.affine_inverse()
	_seat_offset = wrist.origin - home.origin
	_seat_rotation = (wrist.basis * home.basis.orthonormalized().inverse()).get_euler()

	# Place the index pad on the moving mesh using its actual posed finger chain.
	var rifle := _weapon == TrialFighter.RIFLE or _weapon == TrialFighter.AWP
	var part: Node3D = _r["handle"] if rifle else _r["slide"]
	var mesh: MeshInstance3D = part.get_child(0)
	var bounds := mesh.get_aabb()
	var grip_point := bounds.get_center()
	grip_point.x += bounds.size.x * (0.45 if rifle else -0.45)
	if not rifle:
		grip_point.z += bounds.size.z * 0.34
	var hand: Dictionary = _r["support"]
	VmHands.curl_all(hand, _rack_grip)
	var index: Node3D = hand["nodes"]["index"][1]
	var pad := support.to_local(index.to_global(Vector3.FORWARD * VmHands.LEN["index"].y * 0.65))
	VmHands.curl_all(hand, hand["rest_pose"])
	_rack_rotation = Vector3(-0.5, 0, 0.6) if rifle else Vector3(-0.7, 0, 0.4)
	var basis := Basis.from_euler(_rack_rotation) * home.basis
	_rack_offset = part.transform * (mesh.transform * grip_point) - basis * pad - home.origin


func _rest_hands() -> void:
	for key in ["fire", "support"]:
		var rig = _r.get(key)
		if rig == null:
			continue
		var home: Transform3D = rig["root"].get_meta("home")
		rig["root"].transform = home
		VmHands.curl_all(rig, rig["rest_pose"])


func tick(dt: float, player: TrialFighter, look_delta: Vector2) -> void:
	_clock += dt
	if player.weapon != _weapon:
		_deploy(player.weapon)
	if player.reloading > 0.0 and _state != "reload":
		_cancel_inspect()
		_state = "reload"
	if _state == "reload":
		if player.reloading <= 0.0:
			_state = "idle"
			_reset_parts()
	elif _state != "idle":
		if _weapon == TrialFighter.KNIFE and _state == "inspect":
			_tick_knife_inspect_clock(dt)
		else:
			_t += dt
			if _t >= _dur:
				_state = "idle"
				if _weapon == TrialFighter.KNIFE:
					_spin_knife(0.0)
				_rest_hands()
	var animate_fire_parts := _trigger > 0.0 or _cycle > 0.0 or _awp_bolt > 0.0
	var show_flash := _flash > 0.0
	_flash = maxf(_flash - dt, 0.0)
	_trigger = maxf(_trigger - dt, 0.0)
	_cycle = maxf(_cycle - dt, 0.0)
	_awp_bolt = maxf(_awp_bolt - dt, 0.0) if player.weapon == TrialFighter.AWP else 0.0
	_slash = maxf(_slash - dt, 0.0) if player.weapon == TrialFighter.KNIFE else 0.0
	_knife_combo_timer = maxf(_knife_combo_timer - dt, 0.0) if player.weapon == TrialFighter.KNIFE else 0.0
	var was_fr := _fr_flick > 0.0
	_fr_flick = maxf(_fr_flick - dt, 0.0) if player.weapon == TrialFighter.KNIFE else 0.0
	if was_fr and _fr_flick == 0.0 and _weapon == TrialFighter.KNIFE:
		_spin_knife(0.0)
		_rest_hands()
	var want_backstab := player.weapon == TrialFighter.KNIFE and _knife_backstab_ready and _state == "idle" and _slash == 0.0 and _fr_flick == 0.0
	_knife_backstab_blend = lerpf(_knife_backstab_blend, 1.0 if want_backstab else 0.0, 1.0 - exp(-12.0 * dt))
	var damp := 1.0 - exp(-14.0 * dt)
	_kick = _kick.lerp(Vector3.ZERO, damp)
	_kick_rot = _kick_rot.lerp(Vector3.ZERO, damp)
	var sway_target := Vector2(clampf(-look_delta.x * 6.0, -0.03, 0.03), clampf(look_delta.y * 6.0, -0.03, 0.03))
	_sway = _sway.lerp(sway_target, 1.0 - exp(-10.0 * dt))
	if _weapon < 0:
		return
	var root := weapons[_weapon]
	var pos: Vector3 = BASE_POS[_weapon]
	var rot: Vector3 = BASE_ROT[_weapon]
	var inspect_phase := -1.0
	var inspect_weight := 1.0
	if _weapon == TrialFighter.KNIFE:
		pos.x -= _knife_frame_shift
	if _state == "deploy":
		var p := clampf(_t / _dur, 0.0, 1.0)
		if _weapon == TrialFighter.KNIFE:
			var kdep := _knife_deploy_pose(p)
			pos += kdep[0]
			rot += kdep[1]
		else:
			var left := pow(1.0 - p, 2.0)
			pos += Vector3(0.0, -0.30 * left, 0.08 * left)
			rot += Vector3(-0.75 * left, 0.20 * left, 0.28 * left)
		_deploy_hands(p)
	elif _state == "reload":
		var u := clampf(1.0 - player.reloading / TrialFighter.RELOAD_DURATION[_weapon], 0.0, 1.0)
		var tilt := sin(PI * clampf(u / 0.90, 0.0, 1.0))
		var lift := smoothstep(0.08, 0.32, u) * (1.0 - smoothstep(0.67, 0.89, u))
		pos += Vector3(0.02, -0.022, 0.02) * tilt + Vector3(0.0, 0.074, -0.092) * lift
		rot += Vector3(-0.12 * tilt, 0.30 * tilt, -0.38 * tilt)
		_reload_hands(u)
	elif _state == "inspect":
		inspect_phase = clampf(_t / _dur, 0.0, 1.0)
	if _inspect_release > 0.0:
		_inspect_release = maxf(0.0, _inspect_release - dt)
		inspect_weight = smoothstep(0.0, INSPECT_RELEASE, _inspect_release)
		inspect_phase = _inspect_phase
	if inspect_phase >= 0.0:
		var pose := _inspect_pose(_weapon, inspect_phase)
		pos += pose[0] * inspect_weight
		rot += pose[1] * inspect_weight
		_inspect_hands(inspect_phase, inspect_weight)
	if _fr_flick > 0.0 and _weapon == TrialFighter.KNIFE:
		var fu := clampf(1.0 - _fr_flick / FR_FLICK_DUR, 0.0, 1.0)
		var fp := _knife_fr_flick_pose(fu)
		pos += fp[0]
		rot += fp[1]
		_knife_fr_flick_hands(fu)
	if _knife_backstab_blend > 0.001 and _weapon == TrialFighter.KNIFE:
		# CS2 iconic raised reverse-grip backstab-ready stance (blade proudly cocked & visible!).
		pos += Vector3(-0.032, 0.072, -0.055) * _knife_backstab_blend
		rot += Vector3(0.24, -0.26, -0.10) * _knife_backstab_blend
	if _slash > 0.0:
		var s := clampf(1.0 - _slash / maxf(_knife_atk_dur, 0.01), 0.0, 1.0)
		var atk_pose := _knife_attack_pose(_knife_atk_kind, s)
		pos += atk_pose[0]
		rot += atk_pose[1]
	if _awp_bolt > 0.0 and _weapon == TrialFighter.AWP and _state == "idle":
		var u_bolt := clampf(1.0 - _awp_bolt / 1.15, 0.0, 1.0)
		var tilt_bolt := sin(PI * clampf((u_bolt - 0.16) / 0.72, 0.0, 1.0)) if u_bolt > 0.16 and u_bolt < 0.88 else 0.0
		pos += Vector3(0.012, -0.010, 0.018) * tilt_bolt
		rot += Vector3(0.04, 0.10, 0.22) * tilt_bolt
	pos += _kick
	rot += _kick_rot
	pos += Vector3(_sway.x, _sway.y, 0.0)
	rot += Vector3(_sway.y * 1.2, -_sway.x * 1.2, 0.0)
	# Airborne offset eases in/out instead of snapping on the landing frame.
	_air = lerpf(_air, 0.0 if player.grounded else 1.0, 1.0 - exp(-16.0 * dt))
	pos += Vector3(0.0, 0.014 * _air, 0.0)
	rot += Vector3(0.02 * _air, 0.0, 0.0)
	pos += Vector3(0.0, sin(_clock * 1.6) * 0.0035, 0.0)
	rot += Vector3(0.0, 0.0, sin(_clock * 1.1) * 0.006)
	var fire_live := _trigger > 0.0 or (_weapon == TrialFighter.KNIFE and (_state != "idle" or _inspect_release > 0.0 or _fr_flick > 0.0))
	var pistol_inspect := _weapon == TrialFighter.PISTOL and inspect_phase >= 0.0
	var sup_live := _state == "reload" or (pistol_inspect and inspect_weight > 0.0)
	if fire_live != _fire_live:
		_fire_live = fire_live
		if _r.get("fire") != null:
			VmHands.set_live(_r["fire"], fire_live)
	if sup_live != _sup_live:
		_sup_live = sup_live
		if _r.get("support") != null:
			VmHands.set_live(_r["support"], sup_live)
	root.position = pos
	root.rotation = rot
	if _weapon == TrialFighter.KNIFE:
		_knife_support_hand(root, inspect_phase, inspect_weight)
	if pistol_inspect:
		_pistol_inspect_hand(root, inspect_phase, inspect_weight)
	if _weapon != TrialFighter.KNIFE:
		if _r.get("fire") != null:
			VmHands.aim_forearm(_r["fire"], to_global(ELBOW_FIRE))
		if _r.get("support") != null:
			VmHands.aim_forearm(_r["support"], to_global(ELBOW_SUPPORT))
	var flash: Node3D = _r["flash"]
	if flash:
		flash.visible = show_flash
	if animate_fire_parts:
		_fire_parts()


## Trigger finger pull plus reciprocating charging handle / slide.
func _fire_parts() -> void:
	var pull := sin(PI * clampf(1.0 - _trigger / 0.10, 0.0, 1.0)) if _trigger > 0.0 else 0.0
	var fire = _r.get("fire")
	if fire != null and _weapon != TrialFighter.KNIFE:
		var rest: Vector2 = fire["rest_pose"]["index"]
		VmHands.curl(fire, "index", rest.x + 0.10 * pull, rest.y + 0.35 * pull)
	if _weapon == TrialFighter.AWP:
		var handle_awp: Node3D = _r.get("handle")
		if handle_awp != null and _state != "reload":
			var u_b := clampf(1.0 - _awp_bolt / 1.15, 0.0, 1.0) if _awp_bolt > 0.0 else 0.0
			var lift := smoothstep(0.18, 0.30, u_b) * (1.0 - smoothstep(0.74, 0.86, u_b))
			var back := sin(PI * clampf((u_b - 0.28) / 0.48, 0.0, 1.0)) if (u_b > 0.28 and u_b < 0.76) else 0.0
			handle_awp.position = (handle_awp.get_meta("home") as Vector3) + Vector3(0.0, 0.0, 0.062 * back)
			handle_awp.rotation = Vector3(0.0, 0.0, 0.78 * lift)
		return
	var recip := sin(PI * clampf(1.0 - _cycle / 0.07, 0.0, 1.0)) if _cycle > 0.0 else 0.0
	var rifle := _weapon == TrialFighter.RIFLE
	var part: Node3D = _r["handle"] if rifle else _r["slide"]
	if part:
		var start: Vector3 = part.position if _state == "reload" else part.get_meta("home")
		var travel := 0.024 if rifle else 0.036
		part.position = start + Vector3(0, 0, travel * recip)


func _tick_knife_inspect_clock(dt: float) -> void:
	if _inspect_looping:
		if _inspect_held:
			_inspect_spin_angle += TAU * 1.65 * dt
			_t = _dur * 0.34
			return
		# Smoothly decelerate to next full revolution and snap-catch into idle.
		if _inspect_catch_t <= 0.0:
			_inspect_catch_start = _inspect_spin_angle
			var turns := ceilf(_inspect_spin_angle / TAU + 0.25)
			_inspect_catch_target = turns * TAU
			_inspect_catch_t = 0.0001
		_inspect_catch_t += dt / 0.42
		if _inspect_catch_t >= 1.0:
			_inspect_looping = false
			_inspect_catch_t = 0.0
			_state = "idle"
			_spin_knife(0.0)
			_rest_hands()
			return
		_t = lerpf(_dur * 0.62, _dur, _inspect_catch_t)
		return
	_t += dt
	if _inspect_held and _t >= _dur * 0.34:
		_inspect_looping = true
		_inspect_spin_angle = TAU * 0.95
		_inspect_catch_t = 0.0
		return
	if _t >= _dur:
		_state = "idle"
		_spin_knife(0.0)
		_rest_hands()


func _knife_deploy_pose(p: float) -> Array:
	return _keys(p, [
		[0.00, Vector3(0.11, -0.21, 0.045), Vector3(-0.46, 0.34, 0.38)],
		[0.24, Vector3(-0.015, 0.015, -0.055), Vector3(-0.10, 0.20, 0.14)],
		[0.54, Vector3(-0.025, 0.032, -0.072), Vector3(0.06, 0.16, -0.08)],
		[0.78, Vector3(0.008, -0.012, -0.012), Vector3(-0.06, -0.03, 0.06)],
		[1.00, Vector3.ZERO, Vector3.ZERO]])


func _knife_attack_pose(kind: int, s: float) -> Array:
	match kind:
		KnifeAttack.SLASH_FOREHAND:
			return _keys(s, [
				[0.00, Vector3.ZERO, Vector3.ZERO],
				[0.15, Vector3(0.055, 0.030, -0.015), Vector3(0.10, -0.22, -0.18)],
				[0.42, Vector3(-0.225, -0.025, -0.075), Vector3(-0.22, 0.58, 0.48)],
				[0.62, Vector3(-0.250, -0.052, -0.045), Vector3(-0.18, 0.50, 0.34)],
				[1.00, Vector3.ZERO, Vector3.ZERO]])
		KnifeAttack.SLASH_BACKHAND:
			return _keys(s, [
				[0.00, Vector3.ZERO, Vector3.ZERO],
				[0.20, Vector3(-0.185, -0.062, -0.040), Vector3(-0.22, 0.44, 0.56)],
				[0.48, Vector3(0.062, 0.058, -0.088), Vector3(0.18, -0.46, -0.28)],
				[0.68, Vector3(0.082, 0.042, -0.045), Vector3(0.12, -0.28, -0.18)],
				[1.00, Vector3.ZERO, Vector3.ZERO]])
		KnifeAttack.STAB_FRONT:
			return _keys(s, [
				[0.00, Vector3.ZERO, Vector3.ZERO],
				[0.18, Vector3(0.075, 0.082, 0.015), Vector3(0.32, -0.36, -0.18)],
				[0.38, Vector3(-0.120, 0.025, -0.145), Vector3(-0.20, -0.24, 0.22)],
				[0.54, Vector3(-0.155, -0.025, -0.115), Vector3(-0.26, -0.12, 0.26)],
				[0.76, Vector3(-0.038, -0.022, -0.020), Vector3(-0.08, -0.04, 0.08)],
				[1.00, Vector3.ZERO, Vector3.ZERO]])
		_: # STAB_BACK (CS2 lethal reverse-grip downward rip — full blade plunging visibly!)
			return _keys(s, [
				[0.00, Vector3.ZERO, Vector3.ZERO],
				[0.14, Vector3(0.025, 0.118, -0.035), Vector3(0.44, -0.34, -0.16)],
				[0.34, Vector3(-0.125, -0.038, -0.155), Vector3(-0.24, -0.22, -0.18)],
				[0.52, Vector3(-0.155, -0.072, -0.115), Vector3(-0.30, -0.10, -0.10)],
				[1.00, Vector3.ZERO, Vector3.ZERO]])


func _knife_fr_flick_pose(u: float) -> Array:
	return _keys(u, [
		[0.00, Vector3(-0.045, 0.045, -0.052), Vector3(0.14, 0.24, 0.08)],
		[0.42, Vector3(-0.015, 0.022, -0.038), Vector3(-0.12, 0.08, -0.18)],
		[0.74, Vector3(0.010, -0.014, -0.008), Vector3(-0.08, -0.04, 0.08)],
		[1.00, Vector3.ZERO, Vector3.ZERO]])


func _knife_fr_flick_hands(u: float) -> void:
	var knife: Node3D = _r.get("knife")
	var fire = _r.get("fire")
	# Crisp reverse-flick (-1 full turn) with slight catch bounce.
	var spin := -TAU * (1.0 - _ease(clampf(u / 0.78, 0.0, 1.0)))
	if u > 0.78:
		spin = 0.16 * sin(PI * (u - 0.78) / 0.22)
	if knife:
		_spin_knife(spin)
	if fire != null:
		var open_w := smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.58, 0.80, u))
		var closed: Dictionary = fire["rest_pose"]
		var opened: Dictionary = _karambit_open_pose(closed)
		VmHands.blend(fire, closed, opened, open_w)


func _karambit_open_pose(closed: Dictionary) -> Dictionary:
	var opened: Dictionary = closed.duplicate()
	opened["thumb"] = Vector2(-0.12, 0.44)
	opened["middle"] = Vector2(0.24, 0.28)
	opened["ring"] = Vector2(0.26, 0.30)
	opened["pinky"] = Vector2(0.28, 0.32)
	return opened


func _deploy_hands(p: float) -> void:
	if _weapon == TrialFighter.KNIFE:
		var knife: Node3D = _r.get("knife")
		if knife:
			# Authentic CS2 Karambit pull-out: brisk 420-deg forward ring spin + tactile catch overshoot!
			var angle := 0.0
			if p < 0.74:
				var u := _ease(clampf((p - 0.04) / 0.70, 0.0, 1.0))
				angle = TAU * 1.17 * (1.0 - u)
			else:
				var c := clampf((p - 0.74) / 0.26, 0.0, 1.0)
				angle = -0.22 * sin(PI * c) * (1.0 - c * 0.5)
			_spin_knife(angle)
		var fire = _r.get("fire")
		if fire != null:
			var catch_w := smoothstep(0.58, 0.82, p)
			var closed: Dictionary = fire["rest_pose"]
			VmHands.blend(fire, _karambit_open_pose(closed), closed, catch_w)


func _reload_hands(u: float) -> void:
	var rifle := _weapon == TrialFighter.RIFLE or _weapon == TrialFighter.AWP
	var drop_start := 0.18 if rifle else 0.12
	var dropped := 0.34 if rifle else 0.30
	var fetch := 0.46 if rifle else 0.44
	var seat := 0.72 if rifle else 0.74
	var rack := 0.84 if rifle else 0.86
	var mag: Node3D = _r["mag"]
	var spare: Node3D = _r["spare"]
	var support: Dictionary = _r["support"]
	var drop := smoothstep(drop_start, dropped, u) if u < seat else 0.0
	mag.visible = u < dropped or u >= seat
	mag.position = (mag.get_meta("home") as Vector3) + Vector3(0, -0.30, 0.02) * drop
	mag.rotation = Vector3(0.45, 0.0, 0.18) * drop
	spare.visible = u >= fetch and u < seat

	var release_pos := Vector3(0, -0.020, 0.280) if rifle else Vector3(-0.020, -0.08, 0.06)
	var pocket := Vector3(-0.06, -0.34, 0.18) if rifle else Vector3(-0.05, -0.33, 0.04)
	var travel := 0.07 if rifle else 0.055
	var stroke := sin(PI * clampf((u - rack) / 0.08, 0.0, 1.0)) ** 2
	var rack_travel := Vector3(0, 0, travel * stroke)
	var move := _keys(u, [
		[0.0, Vector3.ZERO, Vector3.ZERO],
		[drop_start, release_pos, Vector3(0.2, 0.0, 0.0)],
		[fetch, pocket, Vector3(0.5, 0.3, -0.4)],
		[0.60, _seat_offset + Vector3(0.0, -0.10, 0.0), _seat_rotation],
		[seat, _seat_offset, _seat_rotation],
		[rack, _rack_offset, _rack_rotation],
		[rack + 0.08, _rack_offset, _rack_rotation],
		[1.0, Vector3.ZERO, Vector3.ZERO]])
	var carrying := smoothstep(drop_start, fetch, u) * (1.0 - smoothstep(seat, rack, u))
	_place_hand(support, move[0] + rack_travel, move[1], carrying)
	var rest: Dictionary = support["rest_pose"]
	if u < drop_start:
		VmHands.blend(support, rest, _open_hand, smoothstep(0.0, drop_start, u))
	elif u < seat:
		VmHands.blend(support, _open_hand, _mag_grip, smoothstep(fetch - 0.04, fetch + 0.05, u))
	elif u < seat + 0.045:
		VmHands.blend(support, _mag_grip, _open_hand, smoothstep(seat, seat + 0.045, u))
	elif u < rack + 0.08:
		VmHands.blend(support, _open_hand, _rack_grip, smoothstep(seat + 0.045, rack, u))
	else:
		VmHands.blend(support, _rack_grip, rest, smoothstep(rack + 0.08, 1.0, u))
	var part: Node3D = _r["handle"] if rifle else _r["slide"]
	part.position = (part.get_meta("home") as Vector3) + rack_travel


func _place_hand(rig: Dictionary, off: Vector3, rot: Vector3, carrying: float) -> void:
	var home: Transform3D = rig["root"].get_meta("home")
	# The wrapped rest pose shears the wrist toward the grip. Relax that shear
	# as the hand takes a rigid magazine; otherwise the carried mesh deforms.
	var straight := home.basis.orthonormalized()
	var wrist := Basis(home.basis.x.lerp(straight.x, carrying),
		home.basis.y.lerp(straight.y, carrying), home.basis.z.lerp(straight.z, carrying))
	rig["root"].transform = Transform3D(Basis.from_euler(rot) * wrist, home.origin + off)


## Twirl the karambit around the index-finger ring axis (meta from build_knife).
func _spin_knife(angle: float) -> void:
	var knife: Node3D = _r.get("knife")
	if knife:
		var ring_axis: Vector3 = knife.get_meta("spin_axis", Vector3.RIGHT)
		knife.transform.basis = Basis(ring_axis.normalized(), angle)


func _inspect_hands(u: float, weight := 1.0) -> void:
	if _weapon != TrialFighter.KNIFE:
		return
	var knife: Node3D = _r.get("knife")
	var fire = _r.get("fire")
	var spin := 0.0
	var open := 0.0
	if _inspect_looping:
		if _inspect_catch_t > 0.0:
			spin = lerpf(_inspect_catch_start, _inspect_catch_target, _ease(_inspect_catch_t))
			open = 1.0 - smoothstep(0.45, 0.90, _inspect_catch_t)
		else:
			spin = _inspect_spin_angle
			open = 1.0
	else:
		# Authentic CS2 Karambit Inspect:
		# 0.00..0.10 pre-flick windup -> 0.10..0.56 fast double-turn ring spin ->
		# 0.56..0.84 showcase catch & light-rolling display -> 0.84..1.00 return to grip.
		open = smoothstep(0.06, 0.14, u) * (1.0 - smoothstep(0.52, 0.64, u))
		if u < 0.10:
			spin = -0.36 * _ease(u / 0.10)
		elif u < 0.56:
			spin = -0.36 + (TAU * 2.0 + 0.36) * _ease((u - 0.10) / 0.46)
		elif u < 0.66:
			var b := (u - 0.56) / 0.10
			spin = 0.18 * sin(PI * b)
		else:
			spin = 0.0
	if knife:
		_spin_knife(wrapf(spin, -PI, PI) * weight)
	if fire != null:
		var closed: Dictionary = fire["rest_pose"]
		var opened: Dictionary = _karambit_open_pose(closed)
		VmHands.blend(fire, closed, opened, open * weight)


func _knife_support_hand(weapon: Node3D, inspect_phase: float, inspect_weight: float) -> void:
	var hand = _r.get("support")
	if hand == null:
		return
	var wrist: Node3D = hand["root"]
	var home: Transform3D = wrist.get_meta("home")
	# Keep the left guard hand balanced in camera-left frame while counter-balancing
	# deploy, inspect, backstab-ready stance, and every slash/stab strike.
	var subtle_pos := Vector3(_sway.x, _sway.y + 0.014 * _air + sin(_clock * 1.6 + 0.6) * 0.0038, 0.0)
	var subtle_rot := Vector3(_sway.y * 1.2 + 0.02 * _air, -_sway.x * 1.2, sin(_clock * 1.1 + 0.4) * 0.007)
	var base := Transform3D(Basis.from_euler(BASE_ROT[TrialFighter.KNIFE] + subtle_rot), BASE_POS[TrialFighter.KNIFE] + subtle_pos)
	var idle_rig := base * home
	idle_rig.origin.x += _knife_frame_shift * 0.45
	var offset := Vector3.ZERO
	var tilt := Vector3.ZERO
	if _state == "deploy":
		var left := pow(1.0 - clampf(_t / _dur, 0.0, 1.0), 2.0)
		offset += Vector3(-0.06, -0.20, 0.06) * left
		tilt += Vector3(-0.35, 0.0, 0.25) * left
	if inspect_phase >= 0.0:
		var reach := 1.0 if (_inspect_looping and _inspect_catch_t <= 0.0) else (smoothstep(0.0, 0.14, inspect_phase) * (1.0 - smoothstep(0.84, 1.0, inspect_phase)))
		reach *= inspect_weight
		offset += Vector3(-0.055, -0.065, -0.015) * reach
		tilt += Vector3(-0.14, -0.15, 0.14) * reach
	if _knife_backstab_blend > 0.001:
		offset += Vector3(-0.042, -0.036, 0.025) * _knife_backstab_blend
		tilt += Vector3(-0.16, 0.12, 0.14) * _knife_backstab_blend
	if _slash > 0.0:
		var s := clampf(1.0 - _slash / maxf(_knife_atk_dur, 0.01), 0.0, 1.0)
		var arc := sin(PI * s) ** 2
		if _knife_atk_kind == KnifeAttack.STAB_FRONT or _knife_atk_kind == KnifeAttack.STAB_BACK:
			offset += Vector3(-0.095, -0.085, 0.065) * arc
			tilt += Vector3(-0.28, -0.14, 0.22) * arc
		elif _knife_atk_kind == KnifeAttack.SLASH_BACKHAND:
			offset += Vector3(-0.035, -0.060, 0.035) * arc
			tilt += Vector3(-0.12, 0.14, 0.10) * arc
		else:
			offset += Vector3(-0.075, -0.075, 0.050) * arc
			tilt += Vector3(-0.22, -0.10, 0.18) * arc
	var target_rig := Transform3D(Basis.from_euler(tilt) * idle_rig.basis, idle_rig.origin + offset)
	wrist.transform = weapon.transform.affine_inverse() * target_rig


func _pistol_inspect_hand(weapon: Node3D, u: float, weight: float) -> void:
	var hand: Dictionary = _r["support"]
	var wrist: Node3D = hand["root"]
	# An interrupt overlays the outgoing pose on the current reload or grip.
	if _state != "reload":
		wrist.transform = wrist.get_meta("home")
		VmHands.curl_all(hand, hand["rest_pose"])
	var reach := smoothstep(0.02, 0.22, u) * (1.0 - smoothstep(0.76, 0.98, u)) * weight
	var low_left := weapon.transform.affine_inverse() * Vector3(-0.09, -0.22, -0.40)
	wrist.position = wrist.position.lerp(low_left, reach)
	wrist.basis = Basis.from_euler(Vector3(-0.24, 0.10, -0.20) * reach) * wrist.basis
	var opening := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.88, 1.0, u)) * weight
	for finger in hand["nodes"]:
		var nodes: Array = hand["nodes"][finger]
		var current := Vector2(-nodes[0].rotation.x, -nodes[1].rotation.x)
		var relaxed: Vector2 = _open_hand[finger] + Vector2(0.16, 0.18)
		var curl := current.lerp(relaxed, opening)
		VmHands.curl(hand, finger, curl.x, curl.y)


func _inspect_pose(weapon: int, u: float) -> Array:
	if weapon == TrialFighter.KNIFE:
		if _inspect_looping:
			var wobble := sin(_inspect_spin_angle) * 0.009
			var exit_w := 1.0 - _ease(_inspect_catch_t) if _inspect_catch_t > 0.0 else 1.0
			return [
				Vector3(-0.055, 0.058 + wobble, -0.062) * exit_w,
				Vector3(0.18 + wobble * 4.0, 0.34, 0.12) * exit_w,
			]
		return _keys(u, [
			[0.00, Vector3.ZERO, Vector3.ZERO],
			[0.12, Vector3(-0.055, 0.058, -0.062), Vector3(0.18, 0.34, 0.12)],
			[0.56, Vector3(-0.058, 0.062, -0.064), Vector3(0.20, 0.38, 0.10)],
			[0.72, Vector3(-0.068, 0.052, -0.052), Vector3(0.14, -0.44, 0.26)],
			[0.86, Vector3(-0.048, 0.044, -0.044), Vector3(0.10, -0.18, 0.14)],
			[1.00, Vector3.ZERO, Vector3.ZERO]])
	if weapon == TrialFighter.RIFLE:
		return _keys(u, [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.22, Vector3(0.02, 0.06, -0.06), Vector3(-0.15, 0.55, -0.60)],
			[0.50, Vector3(0.0, 0.08, -0.04), Vector3(-0.10, 0.75, -0.75)],
			[0.72, Vector3(-0.02, 0.05, -0.05), Vector3(0.10, -0.50, 0.50)],
			[1.0, Vector3.ZERO, Vector3.ZERO]])
	return _keys(u, [
		[0.0, Vector3.ZERO, Vector3.ZERO],
		[0.25, Vector3(-0.025, 0.035, -0.055), Vector3(-0.10, 0.64, -0.26)],
		[0.50, Vector3(-0.030, 0.045, -0.055), Vector3(-0.16, 0.80, -0.33)],
		[0.75, Vector3(-0.010, 0.035, -0.045), Vector3(0.06, 0.50, 0.20)],
		[1.0, Vector3.ZERO, Vector3.ZERO]])


func _keys(u: float, keys: Array) -> Array:
	for i in range(1, keys.size()):
		if u <= keys[i][0]:
			var span: float = keys[i][0] - keys[i - 1][0]
			var p := _ease((u - keys[i - 1][0]) / span) if span > 0.0 else 1.0
			var pos: Vector3 = (keys[i - 1][1] as Vector3).lerp(keys[i][1], p)
			var rot: Vector3 = (keys[i - 1][2] as Vector3).lerp(keys[i][2], p)
			return [pos, rot]
	return [Vector3.ZERO, Vector3.ZERO]


func _ease(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)
