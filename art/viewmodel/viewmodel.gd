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
const KNIFE_DEPLOY := 0.90
const SWING := 0.36
const STAB_SWING := 0.72
const FR_FLICK_DUR := 0.40
const INSPECT_RELEASE := 0.14
const INSPECT_TIME := [3.4, 3.0, 3.8, 1.8, 1.8, 2.0, 3.2, 3.2]
enum KnifeAttack { SLASH_FOREHAND, SLASH_BACKHAND, STAB_FRONT, STAB_BACK }
const BASE_POS := [
	Vector3(0.122, -0.106, -0.300),
	Vector3(0.116, -0.131, -0.276),
	Vector3(0.088, -0.088, -0.222),
	Vector3(0.116, -0.129, -0.272),
	Vector3(0.116, -0.129, -0.272),
	Vector3(0.02, -0.13, -0.33),
	Vector3(0.137, -0.204, -0.352),
	Vector3(0.123, -0.164, -0.285),
]
const BASE_ROT := [
	Vector3(0.032, 0.13, -0.035),
	Vector3(0.032, 0.102, -0.046),
	Vector3.ZERO,
	Vector3(0.06, -0.12, 0.04),
	Vector3(0.06, -0.12, 0.04),
	Vector3(0.46, 0.04, 0.0),
	Vector3(0.064, 0.094, -0.045),
	Vector3(0.037, 0.110, -0.038),
]
const ELBOW_FIRE := Vector3(0.28, -0.31, -0.065)
const ELBOW_SUPPORT := Vector3(-0.205, -0.342, -0.095)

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
var _m4_silenced := true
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
var _knife_q := {}


func _ready() -> void:
	_rack_grip["index"] = Vector2(0.88, 1.1)
	_rack_grip["middle"] = Vector2(0.80, 0.92)
	_rack_grip["thumb"] = Vector2(0.55, 0.58)
	get_viewport().size_changed.connect(_update_framing)
	_update_framing()
	# The rig's material supplies its own fill, without lighting nearby walls.
	weapons = VmWeapons.build_all()
	for weapon in weapons:
		weapon.visible = false
		add_child(weapon)
	_init_knife_quats()


func _update_framing() -> void:
	var frame := get_viewport().get_visible_rect().size
	_knife_frame_shift = 0.130 * maxf(0.0, 16.0 / 9.0 - frame.aspect()) if frame.y > 0.0 else 0.0


func deploy_duration(index: int) -> float:
	if index == TrialFighter.KNIFE:
		return KNIFE_DEPLOY
	if index == TrialFighter.AWP:
		return 0.55
	if index == TrialFighter.M4A1S:
		return 0.36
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
	if weapon == TrialFighter.M4A1S:
		_flash = 0.036 if _m4_silenced else 0.048
		_trigger = 0.09
		_cycle = 0.06
		_alt = -_alt
		if _m4_silenced:
			_kick += Vector3(0.0, 0.008, 0.036)
			_kick_rot += Vector3(-0.065, 0.012 * _alt, 0.012 * _alt)
		else:
			_kick += Vector3(0.0, 0.013, 0.056)
			_kick_rot += Vector3(-0.11, 0.022 * _alt, 0.022 * _alt)
		return
	if weapon == TrialFighter.FLASH or weapon == TrialFighter.SMOKE or weapon == TrialFighter.C4:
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


func inspect() -> bool:
	if _weapon < 0 or _slash > 0.0 or _trigger > 0.0:
		return false
	if _weapon == TrialFighter.KNIFE:
		# CS2 Karambit allows instant F re-spin right out of FR-flick or late inspect!
		if _state != "idle" and not (_state == "inspect" and _t > 0.25) and not (_state == "deploy" and _t > 0.30):
			return false
		_fr_flick = 0.0
		_inspect_release = 0.0
		_inspect_looping = false
		_inspect_catch_t = 0.0
		_inspect_spin_angle = 0.0
		_state = "inspect"
		_t = 0.0
		_dur = INSPECT_TIME[_weapon]
		return true
	if _state != "idle" or _inspect_release > 0.0:
		return false
	_state = "inspect"
	_t = 0.0
	_dur = INSPECT_TIME[_weapon]
	return true


func firing() -> bool:
	var flash: Node3D = _r.get("flash")
	var flash_raw: Node3D = _r.get("flash_raw")
	return (flash != null and flash.visible) or (flash_raw != null and flash_raw.visible)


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
		"flash_raw": root.get_node_or_null("FlashUnsilenced"),
		"silencer": root.get_node_or_null("Silencer"),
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
	var flash_raw: Node3D = _r.get("flash_raw")
	if flash_raw:
		flash_raw.hide()
	var silencer: Node3D = _r.get("silencer")
	if silencer:
		silencer.position = silencer.get_meta("home", silencer.position)
		silencer.rotation = Vector3.ZERO
		silencer.visible = _m4_silenced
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
	var rifle := _weapon == TrialFighter.RIFLE or _weapon == TrialFighter.AWP or _weapon == TrialFighter.M4A1S
	var part: Node3D = _r["handle"] if rifle else _r["slide"]
	var mesh: MeshInstance3D = part.get_child(0)
	var bounds := mesh.get_aabb()
	var grip_point := bounds.get_center()
	var side_frac := -0.42 if _weapon == TrialFighter.M4A1S else (0.45 if rifle else -0.45)
	grip_point.x += bounds.size.x * side_frac
	if not rifle:
		grip_point.z += bounds.size.z * 0.34
	var hand: Dictionary = _r["support"]
	VmHands.curl_all(hand, _rack_grip)
	var index: Node3D = hand["nodes"]["index"][1]
	var pad := support.to_local(index.to_global(Vector3.FORWARD * VmHands.LEN["index"].y * 0.65))
	VmHands.curl_all(hand, hand["rest_pose"])
	# Solve the approach from the actual cuff-to-pad vector. In particular
	# the slide must stay above the supporting wrist as it travels rearward.
	var from_pad: Vector3 = home.basis * (hand["forearm"].position - pad)
	var approach := Vector3(-0.108, -0.063, 0.026)
	if _weapon == TrialFighter.RIFLE:
		approach = Vector3(-0.109, 0.054, 0.024)
	elif _weapon == TrialFighter.M4A1S:
		approach = Vector3(-0.105, -0.059, 0.033)
	elif _weapon == TrialFighter.AWP:
		approach = Vector3(-0.034, -0.115, 0.010)
	_rack_rotation = Basis(Quaternion(from_pad.normalized(), approach.normalized())).get_euler()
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
	_m4_silenced = player.m4_silenced
	if player.weapon != _weapon:
		_deploy(player.weapon)
	if player.reloading > 0.0 and _state != "reload":
		_cancel_inspect()
		_state = "reload"
	elif player.weapon == TrialFighter.M4A1S and player.silencer_timer > 0.0 and _state != "silencer":
		_cancel_inspect()
		_state = "silencer"
	if _state == "reload":
		if player.reloading <= 0.0:
			_state = "idle"
			_reset_parts()
	elif _state == "silencer":
		if player.weapon != TrialFighter.M4A1S or player.silencer_timer <= 0.0:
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
	var knife_q := Quaternion.IDENTITY
	var inspect_phase := -1.0
	var inspect_weight := 1.0
	if _weapon == TrialFighter.KNIFE:
		pos.x -= _knife_frame_shift
	if _state == "deploy":
		var p := clampf(_t / _dur, 0.0, 1.0)
		if _weapon == TrialFighter.KNIFE:
			var kdep := _knife_deploy_pose(p)
			pos += kdep[0]
			# Extend the wrist during the ring spin. Otherwise the tip sweeps
			# within 12 mm of the camera and grows beyond the edge of the frame.
			var extension := smoothstep(0.07, 0.30, p) * (1.0 - smoothstep(0.37, 0.64, p))
			pos += Vector3(-0.027, -0.021, -0.166) * extension
			knife_q = kdep[1] * knife_q
		else:
			var left := pow(1.0 - p, 2.0)
			pos += Vector3(0.0, -0.30 * left, 0.08 * left)
			rot += Vector3(-0.75 * left, 0.20 * left, 0.28 * left)
		_deploy_hands(p)
	elif _state == "reload":
		var u := clampf(1.0 - player.reloading / TrialFighter.RELOAD_DURATION[_weapon], 0.0, 1.0)
		var tilt := sin(PI * clampf(u / 0.90, 0.0, 1.0))
		var lift := smoothstep(0.08, 0.32, u) * (1.0 - smoothstep(0.67, 0.89, u))
		# Extend the arms for the magazine handoff; keep the stock close to
		# the shoulder at rest. Only the presentation moves, never the camera.
		var reach := smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.90, 1.0, u))
		var center := Vector3(0.125, -0.073, -0.445) if _weapon != TrialFighter.PISTOL else Vector3(0.125, -0.067, -0.386)
		pos = pos.lerp(center, reach)
		pos += Vector3(0.02, -0.022, 0.02) * tilt + Vector3(0.0, 0.074, -0.092) * lift
		rot += Vector3(-0.12 * tilt, 0.30 * tilt, -0.38 * tilt)
		_reload_hands(u)
	elif _state == "silencer":
		var su := player.silencer_progress()
		var spose := _silencer_pose(su)
		pos += spose[0]
		rot += spose[1]
		_silencer_hands(su, player.silencer_target_attached())
	elif _state == "inspect":
		inspect_phase = clampf(_t / _dur, 0.0, 1.0)
	if _weapon == TrialFighter.M4A1S and _state != "silencer":
		var sil_node: Node3D = _r.get("silencer")
		if sil_node != null:
			sil_node.visible = _m4_silenced
			sil_node.position = sil_node.get_meta("home", sil_node.position)
			sil_node.rotation = Vector3.ZERO
	if _inspect_release > 0.0:
		_inspect_release = maxf(0.0, _inspect_release - dt)
		inspect_weight = smoothstep(0.0, INSPECT_RELEASE, _inspect_release)
		inspect_phase = _inspect_phase
	if inspect_phase >= 0.0:
		if _weapon == TrialFighter.KNIFE:
			var kpose := _knife_inspect_pose_q(inspect_phase)
			pos += (kpose[0] as Vector3) * inspect_weight
			knife_q = Quaternion.IDENTITY.slerp(kpose[1], inspect_weight) * knife_q
		else:
			var pose := _inspect_pose(_weapon, inspect_phase)
			pos += pose[0] * inspect_weight
			rot += pose[1] * inspect_weight
		_inspect_hands(inspect_phase, inspect_weight)
	if _fr_flick > 0.0 and _weapon == TrialFighter.KNIFE:
		var fu := clampf(1.0 - _fr_flick / FR_FLICK_DUR, 0.0, 1.0)
		var fp := _knife_fr_flick_pose_q(fu)
		pos += fp[0]
		knife_q = (fp[1] as Quaternion) * knife_q
		_knife_fr_flick_hands(fu)
	if _knife_backstab_blend > 0.001 and _weapon == TrialFighter.KNIFE:
		# CS2 raised overhead-claw backstab-ready stance (matches CS2 high-cocked stab windup).
		pos += Vector3(0.028, 0.092, -0.028) * _knife_backstab_blend
		knife_q = Quaternion.IDENTITY.slerp(_knife_q["backstab_ready"], _knife_backstab_blend) * knife_q
	if _slash > 0.0:
		var s := clampf(1.0 - _slash / maxf(_knife_atk_dur, 0.01), 0.0, 1.0)
		var atk_pose := _knife_attack_pose_q(_knife_atk_kind, s)
		pos += atk_pose[0]
		knife_q = (atk_pose[1] as Quaternion) * knife_q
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
	var sup_live := _state == "reload" or _state == "silencer" or (pistol_inspect and inspect_weight > 0.0)
	if fire_live != _fire_live:
		_fire_live = fire_live
		if _r.get("fire") != null:
			VmHands.set_live(_r["fire"], fire_live)
	if sup_live != _sup_live:
		_sup_live = sup_live
		if _r.get("support") != null:
			VmHands.set_live(_r["support"], sup_live)
	root.position = pos
	if _weapon == TrialFighter.KNIFE:
		root.basis = Basis(Quaternion.from_euler(rot) * knife_q)
	else:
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
	var flash_raw: Node3D = _r.get("flash_raw")
	if _weapon == TrialFighter.M4A1S:
		if flash:
			flash.visible = show_flash and _m4_silenced
		if flash_raw:
			flash_raw.visible = show_flash and not _m4_silenced
	else:
		if flash:
			flash.visible = show_flash
		if flash_raw:
			flash_raw.visible = false
	if animate_fire_parts:
		_fire_parts()


## Trigger finger pull plus reciprocating charging handle / slide.
func _fire_parts() -> void:
	var pull := sin(PI * clampf(1.0 - _trigger / 0.10, 0.0, 1.0)) if _trigger > 0.0 else 0.0
	var fire = _r.get("fire")
	if fire != null and _weapon != TrialFighter.KNIFE:
		var rest: Vector2 = fire["rest_pose"]["index"]
		VmHands.curl(fire, "index", rest.x + 0.10 * pull, rest.y + 0.35 * pull)
	if _weapon == TrialFighter.M4A1S:
		return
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


func _init_knife_quats() -> void:
	var knife_root := weapons[TrialFighter.KNIFE]
	var idle: Basis = knife_root.get_meta("idle_triad", Basis.IDENTITY)
	_knife_q = {
		"idle": Quaternion.IDENTITY,
		# Draw start (CS2 step_1119_shot_1 -> shot_2): upright open hand from bottom-right; forearm
		# stays cleanly lower-right (-tu = (+0.64, -0.58, +0.50)) while blade whips UP-LEFT over fingers!
		"draw_up": _triad_quat(idle, Vector3(-0.42, -0.82, -0.38), Vector3(-0.64, 0.58, -0.50)),
		"draw_catch": _triad_quat(idle, Vector3(0.74, 0.44, -0.50), Vector3(-0.56, 0.36, -0.75)),
		# Inspect Phase 1-2 (CS2 Playside/Upright Hang, step_1147.png): upright fist, thumb UP on right,
		# curled fingers on left, blade hanging down-left (~7:00).
		"inspect_upright": _triad_quat(idle, Vector3(-0.56, -0.76, -0.32), Vector3(-0.62, 0.64, -0.45)),
		"inspect_upright_tilt": _triad_quat(idle, Vector3(-0.64, -0.70, -0.32), Vector3(-0.56, 0.72, -0.41)),
		# Inspect Phase 3 (CS2 Open-Palm Backside Showcase, step_1156_shot_5.png): palm directly toward
		# camera, thumb UP on right, handle cradled in open fingers, blade pointing LEFT (~8:30).
		"inspect_palm": _triad_quat(idle, Vector3(-0.90, -0.42, -0.10), Vector3(-0.40, 0.90, -0.18)),
		"inspect_palm_tilt": _triad_quat(idle, Vector3(-0.92, -0.36, -0.15), Vector3(-0.36, 0.91, -0.22)),
		# Slash 1 (CS2 step_1285_shot_4.png): forearm stays WIDE RIGHT & LOW (-tu = (+0.88, -0.42, +0.18),
		# mathematically orthogonal to tf so forearm NEVER lifts into the camera lens!), blade flashes UP!
		"slash1_wind": _triad_quat(idle, Vector3(0.86, 0.34, -0.38), Vector3(-0.48, 0.42, -0.77)),
		"slash1_peak": _triad_quat(idle, Vector3(0.42, 0.78, -0.46), Vector3(-0.88, 0.42, -0.22)),
		"slash1_follow": _triad_quat(idle, Vector3(0.30, 0.64, -0.71), Vector3(-0.84, 0.50, -0.18)),
		# Slash 2 (CS2 step_1297_shot_1.png): forearm enters cleanly from bottom-left-center
		# (-tu = (-0.54, -0.68, +0.48)), curled fingers face camera, blade points UP-LEFT (~10:30)
		# and whips powerfully left-to-right!
		"slash2_wind": _triad_quat(idle, Vector3(-0.82, 0.46, -0.34), Vector3(0.54, 0.68, -0.48)),
		"slash2_peak": _triad_quat(idle, Vector3(-0.62, 0.66, -0.42), Vector3(0.52, 0.66, -0.54)),
		"slash2_follow": _triad_quat(idle, Vector3(0.66, 0.56, -0.50), Vector3(-0.34, 0.58, -0.74)),
		# Heavy Stab & Backstab-Ready (CS2 step_1306_shot_1..3): high upper-right overhead wind-up ->
		# diagonal forward-down lunge -> upright thrust end -> pronate to idle.
		"backstab_ready": _triad_quat(idle, Vector3(-0.56, -0.62, -0.55), Vector3(-0.66, 0.72, -0.20)),
		"stab_wind": _triad_quat(idle, Vector3(-0.58, -0.56, -0.59), Vector3(-0.66, 0.74, -0.14)),
		"stab_lunge": _triad_quat(idle, Vector3(-0.44, -0.82, -0.36), Vector3(-0.62, 0.56, -0.55)),
		"stab_end": _triad_quat(idle, Vector3(0.24, 0.82, -0.52), Vector3(-0.78, 0.44, -0.44)),
		"stab_back_rip": _triad_quat(idle, Vector3(-0.52, -0.80, -0.30), Vector3(-0.70, 0.54, -0.46)),
	}


func _triad_quat(idle: Basis, target_fwd: Vector3, target_up: Vector3) -> Quaternion:
	var tf := target_fwd.normalized()
	var tu := (target_up - tf * target_up.dot(tf)).normalized()
	var tn := tf.cross(tu).normalized()
	return (Basis(tf, tu, tn) * idle.transposed()).get_rotation_quaternion()


func _keys_q(u: float, keys: Array) -> Array:
	for i in range(1, keys.size()):
		if u <= keys[i][0]:
			var span: float = keys[i][0] - keys[i - 1][0]
			var p := _ease((u - keys[i - 1][0]) / span) if span > 0.0 else 1.0
			var pos: Vector3 = (keys[i - 1][1] as Vector3).lerp(keys[i][1], p)
			var q: Quaternion = (keys[i - 1][2] as Quaternion).slerp(keys[i][2], p)
			return [pos, q]
	return [Vector3.ZERO, Quaternion.IDENTITY]


func _tick_knife_inspect_clock(dt: float) -> void:
	if _inspect_looping:
		if _inspect_held:
			_inspect_spin_angle += TAU * 1.75 * dt
			_t = _dur * 0.22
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
		_t = lerpf(_dur * 0.84, _dur, _inspect_catch_t)
		return
	_t += dt
	if _inspect_held and _t >= _dur * 0.22:
		_inspect_looping = true
		_inspect_spin_angle = TAU * 1.0
		_inspect_catch_t = 0.0
		return
	if _t >= _dur:
		_state = "idle"
		_spin_knife(0.0)
		_rest_hands()


func _knife_deploy_pose(p: float) -> Array:
	return _keys_q(p, [
		[0.00, Vector3(0.085, -0.165, 0.045), _knife_q["draw_up"]],
		[0.24, Vector3(0.032, 0.015, -0.022), _knife_q["draw_up"]],
		[0.54, Vector3(0.018, 0.022, -0.032), _knife_q["draw_catch"]],
		[0.80, Vector3(0.006, -0.008, -0.006), _knife_q["idle"]],
		[1.00, Vector3.ZERO, _knife_q["idle"]]])


func _knife_attack_pose_q(kind: int, s: float) -> Array:
	match kind:
		KnifeAttack.SLASH_FOREHAND:
			return _keys_q(s, [
				[0.00, Vector3.ZERO, _knife_q["idle"]],
				[0.16, Vector3(0.052, 0.022, -0.015), _knife_q["slash1_wind"]],
				[0.40, Vector3(-0.085, 0.012, -0.068), _knife_q["slash1_peak"]],
				[0.64, Vector3(-0.185, -0.072, -0.048), _knife_q["slash1_follow"]],
				[1.00, Vector3.ZERO, _knife_q["idle"]]])
		KnifeAttack.SLASH_BACKHAND:
			return _keys_q(s, [
				[0.00, Vector3.ZERO, _knife_q["idle"]],
				[0.20, Vector3(-0.135, -0.032, -0.045), _knife_q["slash2_wind"]],
				[0.44, Vector3(-0.052, 0.012, -0.062), _knife_q["slash2_peak"]],
				[0.70, Vector3(0.095, -0.028, -0.026), _knife_q["slash2_follow"]],
				[1.00, Vector3.ZERO, _knife_q["idle"]]])
		KnifeAttack.STAB_FRONT:
			return _keys_q(s, [
				[0.00, Vector3.ZERO, _knife_q["idle"]],
				[0.22, Vector3(0.095, 0.145, -0.022), _knife_q["stab_wind"]],
				[0.42, Vector3(-0.038, 0.025, -0.105), _knife_q["stab_lunge"]],
				[0.64, Vector3(0.018, 0.022, -0.045), _knife_q["stab_end"]],
				[1.00, Vector3.ZERO, _knife_q["idle"]]])
		_: # STAB_BACK (CS2 overhead reverse-grip downward rip)
			return _keys_q(s, [
				[0.00, Vector3.ZERO, _knife_q["idle"]],
				[0.16, Vector3(0.068, 0.142, -0.022), _knife_q["stab_wind"]],
				[0.38, Vector3(-0.068, -0.015, -0.118), _knife_q["stab_back_rip"]],
				[0.62, Vector3(0.012, 0.014, -0.045), _knife_q["stab_end"]],
				[1.00, Vector3.ZERO, _knife_q["idle"]]])


func _knife_inspect_pose_q(u: float) -> Array:
	if _inspect_looping:
		var wobble := sin(_inspect_spin_angle) * 0.008
		var exit_w := 1.0 - _ease(_inspect_catch_t) if _inspect_catch_t > 0.0 else 1.0
		return [
			Vector3(0.006, 0.034 + wobble, -0.026) * exit_w,
			_knife_q["idle"].slerp(_knife_q["inspect_upright"], exit_w),
		]
	# Authentic 4-phase CS2 Karambit Inspect (matched to 4K CS2 Mirage frames):
	# 0.00..0.24 Spin-Up into Upright Grip -> 0.24..0.54 Held Upright Playside Hang (~7:00)
	# -> 0.54..0.64 Wrist Supination into Open Palm -> 0.64..0.86 Held Backside Open-Palm (~8:30)
	# -> 0.86..1.00 Return Flip to Dorsal-Up Idle.
	return _keys_q(u, [
		[0.00, Vector3.ZERO, _knife_q["idle"]],
		[0.12, Vector3(0.014, 0.034, -0.028), _knife_q["inspect_upright"]],
		[0.24, Vector3(0.004, 0.050, -0.022), _knife_q["inspect_upright"]],
		[0.54, Vector3(0.000, 0.046, -0.026), _knife_q["inspect_upright_tilt"]],
		[0.64, Vector3(0.014, 0.052, -0.016), _knife_q["inspect_palm"]],
		[0.86, Vector3(0.010, 0.048, -0.020), _knife_q["inspect_palm_tilt"]],
		[0.93, Vector3(0.014, 0.036, -0.016), _knife_q["draw_catch"]],
		[1.00, Vector3.ZERO, _knife_q["idle"]]])


func _knife_fr_flick_pose_q(u: float) -> Array:
	return _keys_q(u, [
		[0.00, Vector3(0.012, 0.058, -0.024), _knife_q["inspect_upright"]],
		[0.45, Vector3(0.016, 0.032, -0.018), _knife_q["draw_catch"]],
		[0.78, Vector3(0.006, -0.008, -0.006), _knife_q["idle"]],
		[1.00, Vector3.ZERO, _knife_q["idle"]]])


func _knife_fr_flick_hands(u: float) -> void:
	var knife: Node3D = _r.get("knife")
	var fire = _r.get("fire")
	# Crisp CS2 F+R reverse-flick (-1 full turn) returning into catch.
	var spin := -TAU * (1.0 - _ease(clampf(u / 0.78, 0.0, 1.0)))
	if u > 0.78:
		spin = 0.14 * sin(PI * (u - 0.78) / 0.22)
	if knife:
		_spin_knife(spin)
	if fire != null:
		var open_w := smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.56, 0.80, u))
		var closed: Dictionary = fire["rest_pose"]
		var opened: Dictionary = _karambit_open_pose(closed)
		VmHands.blend(fire, closed, opened, open_w)


func _karambit_open_pose(closed: Dictionary) -> Dictionary:
	var opened: Dictionary = closed.duplicate()
	opened["thumb"] = Vector2(-0.10, 0.36)
	opened["middle"] = Vector2(0.18, 0.20)
	opened["ring"] = Vector2(0.22, 0.24)
	opened["pinky"] = Vector2(0.26, 0.28)
	return opened


func _karambit_cradle_pose(closed: Dictionary) -> Dictionary:
	var cradle: Dictionary = closed.duplicate()
	cradle["thumb"] = Vector2(-0.08, 0.34)
	cradle["middle"] = Vector2(0.32, 0.40)
	cradle["ring"] = Vector2(0.38, 0.46)
	cradle["pinky"] = Vector2(0.44, 0.52)
	return cradle


func _deploy_hands(p: float) -> void:
	if _weapon == TrialFighter.KNIFE:
		var knife: Node3D = _r.get("knife")
		if knife:
			# Authentic CS2 Karambit pull-out (step_1119_shot_1 -> shot_2 -> idle):
			# Starts hanging straight down below open fingers (+0.95 turn), whips briskly up-left
			# over the hand into 0.0 with a tactile catch bounce!
			var angle := 0.0
			if p < 0.74:
				var u := _ease(clampf((p - 0.04) / 0.70, 0.0, 1.0))
				angle = TAU * 0.96 * (1.0 - u)
			else:
				var c := clampf((p - 0.74) / 0.26, 0.0, 1.0)
				angle = -0.18 * sin(PI * c) * (1.0 - c * 0.5)
			_spin_knife(angle)
		var fire = _r.get("fire")
		if fire != null:
			var catch_w := smoothstep(0.56, 0.80, p)
			var closed: Dictionary = fire["rest_pose"]
			VmHands.blend(fire, _karambit_open_pose(closed), closed, catch_w)


func _reload_hands(u: float) -> void:
	var rifle := _weapon == TrialFighter.RIFLE or _weapon == TrialFighter.AWP or _weapon == TrialFighter.M4A1S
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

	var release_pos := Vector3(0, -0.045, 0.156) if _weapon == TrialFighter.M4A1S else (Vector3(0, -0.034, 0.184) if rifle else Vector3(-0.020, -0.08, 0.06))
	var pocket := Vector3(-0.06, -0.34, 0.18) if rifle else Vector3(-0.05, -0.33, 0.04)
	var travel := 0.065 if _weapon == TrialFighter.M4A1S else (0.07 if rifle else 0.055)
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


func _silencer_pose(u: float) -> Array:
	var lift := smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.84, 1.0, u))
	var settle := sin(PI * clampf((u - 0.18) / 0.64, 0.0, 1.0)) * 0.008
	return [
		Vector3(-0.002, 0.076 + settle, -0.102) * lift,
		Vector3(0.06, 0.36, -0.22) * lift,
	]


func _silencer_hands(u: float, attaching: bool) -> void:
	var sil: Node3D = _r.get("silencer")
	var support = _r.get("support")
	if sil == null or support == null:
		return
	var sil_home: Vector3 = sil.get_meta("home")
	# Detach plays forward 0 -> 1; Attach plays the exact reverse choreography 1 -> 0!
	var p := (1.0 - u) if attaching else u
	var dir := 1.0 if attaching else -1.0
	var twist_u := clampf((p - 0.18) / 0.50, 0.0, 1.0)
	var turns := 3.0
	var step_idx := floorf(twist_u * turns)
	var step_frac := clampf(twist_u * turns - step_idx, 0.0, 1.0)
	var turn_angle := (step_idx + _ease(step_frac)) * PI * dir
	var wrist_twist := sin(PI * step_frac) * 0.65 * dir if (p > 0.18 and p < 0.68) else 0.0
	var slide_z := -0.078 * _ease(twist_u)
	var stow_u := clampf((p - 0.68) / 0.18, 0.0, 1.0)
	var stow_e := _ease(stow_u)
	sil.visible = p < 0.82
	sil.position = sil_home + Vector3(0.0, 0.0, slide_z) + Vector3(-0.065, -0.26, 0.12) * stow_e
	sil.rotation = Vector3(-0.35 * stow_e, 0.25 * stow_e, turn_angle)

	var reach_off := Vector3(-0.006, 0.006, -0.345 + slide_z)
	var stow_off := Vector3(-0.075, -0.29, -0.14)
	var move := _keys(p, [
		[0.00, Vector3.ZERO, Vector3.ZERO],
		[0.18, Vector3(-0.006, 0.006, -0.345), Vector3(0.08, -0.12, 0.15)],
		[0.68, reach_off, Vector3(0.08, -0.12, 0.15)],
		[0.82, stow_off, Vector3(0.45, 0.25, -0.35)],
		[1.00, Vector3.ZERO, Vector3.ZERO]])
	var carry := smoothstep(0.08, 0.18, p) * (1.0 - smoothstep(0.84, 0.96, p))
	_place_hand(support, move[0], move[1] + Vector3(0.0, 0.0, wrist_twist), carry)
	var rest: Dictionary = support["rest_pose"]
	if p < 0.16:
		VmHands.blend(support, rest, _open_hand, smoothstep(0.0, 0.16, p))
	elif p < 0.68:
		# Grip tightly during each half-turn twist, relax slightly between re-grips!
		var regrip := 1.0 - 0.35 * sin(PI * clampf((step_frac - 0.72) / 0.28, 0.0, 1.0)) if step_frac > 0.72 else 1.0
		VmHands.blend(support, _open_hand, _mag_grip, regrip)
	elif p < 0.84:
		VmHands.blend(support, _mag_grip, _open_hand, smoothstep(0.76, 0.84, p))
	else:
		VmHands.blend(support, _open_hand, rest, smoothstep(0.84, 1.0, p))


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
	var cradle := 0.0
	if _inspect_looping:
		if _inspect_catch_t > 0.0:
			spin = lerpf(_inspect_catch_start, _inspect_catch_target, _ease(_inspect_catch_t))
			open = 1.0 - smoothstep(0.45, 0.90, _inspect_catch_t)
		else:
			spin = _inspect_spin_angle
			open = 1.0
	else:
		# Authentic CS2 Karambit Inspect finger & ring choreography:
		# 0.00..0.24: Fingers open wide & 1 crisp full vertical spin (+TAU) around index finger into upright catch!
		# 0.24..0.54: Closed upright grip holding Playside down-left (~7:00) with thumb extended UP on right!
		# 0.54..0.86: Wrist supinates palm-to-camera & fingers relax open into CS2 cradle showing full handle & Backside!
		# 0.86..1.00: Brief finger-open flip back around to dorsal-up Idle grip!
		var spin_open := smoothstep(0.02, 0.08, u) * (1.0 - smoothstep(0.21, 0.27, u))
		var return_open := smoothstep(0.87, 0.91, u) * (1.0 - smoothstep(0.95, 0.99, u))
		open = maxf(spin_open, return_open)
		cradle = smoothstep(0.55, 0.64, u) * (1.0 - smoothstep(0.84, 0.90, u))
		if u < 0.04:
			spin = -0.22 * _ease(u / 0.04)
		elif u < 0.24:
			spin = -0.22 + (TAU + 0.22) * _ease((u - 0.04) / 0.20)
		elif u < 0.29:
			spin = 0.12 * sin(PI * (u - 0.24) / 0.05)
		elif u > 0.88 and u < 0.98:
			spin = -0.35 * sin(PI * (u - 0.88) / 0.10)
		else:
			spin = 0.0
	if knife:
		_spin_knife(wrapf(spin, -PI, PI) * weight)
	if fire != null:
		var closed: Dictionary = fire["rest_pose"]
		var target := closed.duplicate()
		if open >= cradle and open > 0.001:
			VmHands.blend(fire, closed, _karambit_open_pose(closed), open * weight)
		elif cradle > 0.001:
			VmHands.blend(fire, closed, _karambit_cradle_pose(closed), cradle * weight)
		else:
			# During upright Playside hold (0.24..0.54), keep thumb raised straight UP on right just like CS2!
			var hold_thumb := smoothstep(0.20, 0.28, u) * (1.0 - smoothstep(0.52, 0.60, u))
			target["thumb"] = Vector2(-0.08, 0.34)
			VmHands.blend(fire, closed, target, hold_thumb * weight)


func _knife_support_hand(weapon: Node3D, inspect_phase: float, inspect_weight: float) -> void:
	var hand = _r.get("support")
	if hand == null:
		return
	var wrist: Node3D = hand["root"]
	var home: Transform3D = wrist.get_meta("home")
	# Keep CS2's left martial-arts guard hand anchored in lower-left frame; drop it cleanly
	# out of frame during Inspect (matching CS2 step_1147/step_1156) and heavy attacks!
	var subtle_pos := Vector3(_sway.x, _sway.y + 0.014 * _air + sin(_clock * 1.6 + 0.6) * 0.0038, 0.0)
	var subtle_rot := Vector3(_sway.y * 1.2 + 0.02 * _air, -_sway.x * 1.2, sin(_clock * 1.1 + 0.4) * 0.007)
	var base := Transform3D(Basis.from_euler(BASE_ROT[TrialFighter.KNIFE] + subtle_rot), BASE_POS[TrialFighter.KNIFE] + subtle_pos)
	var idle_rig := base * home
	idle_rig.origin.x -= _knife_frame_shift * 0.85
	var offset := Vector3.ZERO
	var tilt := Vector3.ZERO
	if _state == "deploy":
		var left := pow(1.0 - clampf(_t / _dur, 0.0, 1.0), 2.0)
		offset += Vector3(-0.07, -0.22, 0.06) * left
		tilt += Vector3(-0.35, 0.0, 0.25) * left
	if inspect_phase >= 0.0:
		var reach := 1.0 if (_inspect_looping and _inspect_catch_t <= 0.0) else (smoothstep(0.0, 0.10, inspect_phase) * (1.0 - smoothstep(0.88, 1.0, inspect_phase)))
		reach *= inspect_weight
		offset += Vector3(-0.08, -0.21, 0.05) * reach
		tilt += Vector3(-0.28, -0.10, 0.22) * reach
	if _fr_flick > 0.0:
		var fu := clampf(1.0 - _fr_flick / FR_FLICK_DUR, 0.0, 1.0)
		var fdrop := 1.0 - smoothstep(0.35, 0.95, fu)
		offset += Vector3(-0.08, -0.21, 0.05) * fdrop
		tilt += Vector3(-0.28, -0.10, 0.22) * fdrop
	if _knife_backstab_blend > 0.001:
		offset += Vector3(-0.038, -0.052, 0.025) * _knife_backstab_blend
		tilt += Vector3(-0.16, 0.12, 0.14) * _knife_backstab_blend
	if _slash > 0.0:
		var s := clampf(1.0 - _slash / maxf(_knife_atk_dur, 0.01), 0.0, 1.0)
		var arc := sin(PI * s) ** 2
		if _knife_atk_kind == KnifeAttack.STAB_FRONT or _knife_atk_kind == KnifeAttack.STAB_BACK:
			offset += Vector3(-0.065, -0.115, 0.055) * arc
			tilt += Vector3(-0.28, -0.12, 0.20) * arc
		elif _knife_atk_kind == KnifeAttack.SLASH_BACKHAND:
			offset += Vector3(-0.055, -0.125, 0.045) * arc
			tilt += Vector3(-0.20, 0.10, 0.14) * arc
		else:
			offset += Vector3(-0.075, -0.135, 0.050) * arc
			tilt += Vector3(-0.24, -0.10, 0.18) * arc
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
	var low_left := weapon.transform.affine_inverse() * Vector3(-0.09, -0.315, -0.365)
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
	if TrialFighter.is_primary(weapon):
		return _keys(u, [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.22, Vector3(0.004, 0.087, -0.135), Vector3(-0.15, 0.72, -0.44)],
			[0.50, Vector3(-0.058, 0.091, -0.115), Vector3(-0.105, 1.05, -0.26)],
			[0.72, Vector3(0.008, 0.057, -0.118), Vector3(0.025, 0.23, 0.82)],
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
