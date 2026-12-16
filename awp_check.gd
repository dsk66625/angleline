extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://awp_check.gd

const Game = preload("res://main.gd")
const PLAY_SCENE = preload("res://main.tscn")
const Fighter = preload("res://fighter.gd")
const DuelMatch = preload("res://duel_match.gd")
const DT := 1.0 / 128.0

var game: Game
var player: TrialFighter
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = PLAY_SCENE.instantiate()
	root.add_child(game)
	game._resume(false)
	player = game.local_player
	await _ticks(4)

	_check_cs2_weapon_specs()
	await _check_weapon_modal_and_hotkeys()
	await _check_awp_movement_and_spread()
	await _check_awp_zoom_bolt_and_reload()
	await _check_cs2_hitgroup_and_knife_ballistics()
	_check_awp_models_and_audio()

	game.queue_free()
	await process_frame
	await process_frame
	for problem in errors:
		push_error("AWP_CHECK: " + problem)
	print("AWP_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _expect(ok: bool, message: String) -> void:
	if not ok and message not in errors:
		errors.append(message)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap_key(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _mouse_click(btn: MouseButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = btn
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


func _check_cs2_weapon_specs() -> void:
	# Official CS2 weapon constants across ALL combat slots.
	_expect(Fighter.CAPACITY[Fighter.PISTOL] == 12, "USP-S capacity must be 12")
	_expect(Fighter.CAPACITY[Fighter.RIFLE] == 30, "AK-47 capacity must be 30")
	_expect(Fighter.CAPACITY[Fighter.AWP] == 5, "AWP capacity must be 5")
	_expect(is_equal_approx(float(Fighter.FIRE_CYCLE[Fighter.PISTOL]), 0.17), "USP-S fire cycle must be 0.17 s")
	_expect(is_equal_approx(float(Fighter.FIRE_CYCLE[Fighter.RIFLE]), 0.10), "AK-47 fire cycle must be 0.10 s")
	_expect(is_equal_approx(float(Fighter.FIRE_CYCLE[Fighter.AWP]), 1.455), "AWP fire cycle must be 1.455 s")
	_expect(is_equal_approx(float(Fighter.RELOAD_DURATION[Fighter.PISTOL]), 2.20), "USP-S reload must be 2.20 s")
	_expect(is_equal_approx(float(Fighter.RELOAD_DURATION[Fighter.RIFLE]), 2.43), "AK-47 reload must be 2.43 s")
	_expect(is_equal_approx(float(Fighter.RELOAD_DURATION[Fighter.AWP]), 3.67), "AWP reload must be 3.67 s")
	_expect(is_equal_approx(float(Fighter.DEPLOY_TIME[Fighter.PISTOL]), 1.00), "USP-S deploy must be 1.00 s")
	_expect(is_equal_approx(float(Fighter.DEPLOY_TIME[Fighter.RIFLE]), 1.00), "AK-47 deploy must be 1.00 s")
	_expect(is_equal_approx(float(Fighter.DEPLOY_TIME[Fighter.KNIFE]), 1.00), "Knife deploy must be 1.00 s")
	_expect(is_equal_approx(float(Fighter.DEPLOY_TIME[Fighter.AWP]), 1.25), "AWP deploy must be 1.25 s")
	_expect(is_equal_approx(float(Fighter.RUN_SPEED[Fighter.AWP]), 200.0), "AWP unscoped run speed must be 200 u/s")
	_expect(is_equal_approx(Fighter.AWP_SCOPED_SPEED, 100.0), "AWP scoped run speed must be 100 u/s")

	# Official CS2 armored damages (0 m point-blank + range falloff).
	_expect(DuelMatch.damage_for(Fighter.AWP, Fighter.HIT_HEAD, 0.0) == 448, "AWP armored headshot must be 448")
	_expect(DuelMatch.damage_for(Fighter.AWP, Fighter.HIT_STOMACH, 0.0) == 140, "AWP armored stomach must be 140")
	_expect(DuelMatch.damage_for(Fighter.AWP, Fighter.HIT_BODY, 0.0) == 112, "AWP armored chest must be 112")
	_expect(DuelMatch.damage_for(Fighter.AWP, Fighter.HIT_LEG, 0.0) == 86, "AWP close leg must be 86")
	_expect(DuelMatch.damage_for(Fighter.AWP, Fighter.HIT_LEG, 10.0) == 85, "AWP 10 m leg must be 85")
	_expect(DuelMatch.damage_for(Fighter.AWP, Fighter.HIT_BODY, 65.0) >= 105, "AWP 65 m chest must still 1-hit kill")

	_expect(DuelMatch.damage_for(Fighter.RIFLE, Fighter.HIT_HEAD, 0.0) == 111, "AK-47 armored headshot must be 111")
	_expect(DuelMatch.damage_for(Fighter.RIFLE, Fighter.HIT_STOMACH, 0.0) == 34, "AK-47 armored stomach must be 34")
	_expect(DuelMatch.damage_for(Fighter.RIFLE, Fighter.HIT_BODY, 0.0) == 27, "AK-47 armored chest must be 27")
	_expect(DuelMatch.damage_for(Fighter.RIFLE, Fighter.HIT_LEG, 0.0) == 27, "AK-47 leg must be 27")
	_expect(DuelMatch.damage_for(Fighter.RIFLE, Fighter.HIT_HEAD, 65.0) >= 100, "AK-47 65 m headshot must 1-tap helmet")

	_expect(DuelMatch.damage_for(Fighter.PISTOL, Fighter.HIT_HEAD, 0.0) == 70, "USP-S armored headshot must be 70")
	_expect(DuelMatch.damage_for(Fighter.PISTOL, Fighter.HIT_STOMACH, 0.0) == 22, "USP-S armored stomach must be 22")
	_expect(DuelMatch.damage_for(Fighter.PISTOL, Fighter.HIT_BODY, 0.0) == 17, "USP-S armored chest must be 17")
	_expect(DuelMatch.damage_for(Fighter.PISTOL, Fighter.HIT_LEG, 0.0) == 26, "USP-S leg must be 26")

	_expect(DuelMatch.damage_for(Fighter.KNIFE, Fighter.HIT_BODY, 0.0, false, false, false) == 34, "Knife first slash must be 34")
	_expect(DuelMatch.damage_for(Fighter.KNIFE, Fighter.HIT_BODY, 0.0, false, false, true) == 21, "Knife rapid slash must be 21")
	_expect(DuelMatch.damage_for(Fighter.KNIFE, Fighter.HIT_BODY, 0.0, true, false, false) == 55, "Knife RMB front stab must be 55")
	_expect(DuelMatch.damage_for(Fighter.KNIFE, Fighter.HIT_BODY, 0.0, true, true, false) == 153, "Knife RMB backstab must be 153")

	# Exact CS2 4:3 FOV -> 16:9 KeepHeight vFOV & trig zoom sensitivity scaling.
	var v0 := Fighter.vertical_fov_for_zoom(0)
	var v1 := Fighter.vertical_fov_for_zoom(1)
	var v2 := Fighter.vertical_fov_for_zoom(2)
	_expect(absf(v0 - 73.7398) < 0.02, "Unscoped vFOV mismatch: %.4f" % v0)
	_expect(absf(v1 - 30.5214) < 0.05, "1x scope vFOV mismatch: %.4f" % v1)
	_expect(absf(v2 - 7.5082) < 0.05, "2x scope vFOV mismatch: %.4f" % v2)
	var s1 := Fighter.zoom_sensitivity_scale(1)
	var s2 := Fighter.zoom_sensitivity_scale(2)
	_expect(absf(s1 - 0.3640) < 0.01 and absf(s2 - 0.0875) < 0.01,
		"CS2 zoom sensitivity ratio mismatch: s1=%.4f s2=%.4f" % [s1, s2])
	print("CS2_SPECS awp=448/140/112/86 ak=111/34/27/27 usp=70/22/17/26 knife=34/21/55/153")


func _check_weapon_modal_and_hotkeys() -> void:
	# Default primary is AK-47 with visible HUD crosshair.
	_expect(player.weapon == Fighter.RIFLE and player.primary_weapon == Fighter.RIFLE, "Default primary must be AK-47")
	await process_frame
	_expect(game.hud.crosshair.visible, "Crosshair should be visible on AK-47")

	# B opens Primary Weapon Modal; pressing 2 equips AWP & closes modal.
	_tap_key(KEY_B)
	await _ticks(2)
	_expect(game.hud.is_weapon_modal_open(), "B did not open primary weapon modal")
	_tap_key(KEY_2)
	await _ticks(4)
	await process_frame
	_expect(not game.hud.is_weapon_modal_open(), "2 did not close primary weapon modal")
	_expect(player.primary_weapon == Fighter.AWP and player.weapon == Fighter.AWP, "B+2 did not equip AWP")
	_expect(not game.hud.crosshair.visible, "HUD crosshair must hide when holding unscoped AWP")
	_expect(game.hud.ammo_label.text.contains("AWP") and game.hud.ammo_label.text.contains("05 / 05"),
		"AWP ammo label incorrect: " + game.hud.ammo_label.text)

	# Q quick-switch swaps to previous weapon (AK/Pistol) and back to AWP!
	_tap_key(KEY_2) # Switch to USP-S
	await _ticks(3)
	await process_frame
	_expect(player.weapon == Fighter.PISTOL and game.hud.crosshair.visible, "Key 2 did not restore USP-S crosshair")
	_tap_key(KEY_Q)
	await _ticks(3)
	_expect(player.weapon == Fighter.AWP, "Q quick-switch did not return to AWP")
	_tap_key(KEY_Q)
	await _ticks(3)
	_expect(player.weapon == Fighter.PISTOL, "Second Q did not return to USP-S")

	# Key 1 equips active primary (AWP); B+1 switches back to AK-47; Key 7 jumps straight to AWP.
	_tap_key(KEY_1)
	await _ticks(3)
	_expect(player.weapon == Fighter.AWP, "Key 1 must equip selected primary weapon (AWP)")
	_tap_key(KEY_B)
	await _ticks(2)
	_tap_key(KEY_1)
	await _ticks(3)
	_expect(player.primary_weapon == Fighter.RIFLE and player.weapon == Fighter.RIFLE, "B+1 did not restore AK-47")
	_tap_key(KEY_7)
	await _ticks(3)
	_expect(player.primary_weapon == Fighter.AWP and player.weapon == Fighter.AWP, "Key 7 shortcut did not equip AWP")
	print("AWP_HOTKEYS modal_B=ok quick_Q=ok key7=ok crosshair_hidden=1")


func _check_awp_movement_and_spread() -> void:
	# Wait out 1.25s AWP deploy.
	await _ticks(164)
	_expect(player.cooldown <= 0.001, "AWP deploy cooldown did not finish in 1.25 s")

	# Unscoped speeds: 200 run, 104 walk, 68 crouch.
	for case in [
		{"name": "unscoped_run", "zoom": 0, "walk": false, "crouch": false, "expected": 200.0},
		{"name": "unscoped_walk", "zoom": 0, "walk": true, "crouch": false, "expected": 104.0},
		{"name": "unscoped_crouch", "zoom": 0, "walk": false, "crouch": true, "expected": 68.0},
		{"name": "scoped_run", "zoom": 1, "walk": false, "crouch": false, "expected": 100.0},
		{"name": "scoped_walk", "zoom": 1, "walk": true, "crouch": false, "expected": 52.0},
		{"name": "scoped_crouch", "zoom": 1, "walk": false, "crouch": true, "expected": 34.0},
	]:
		player.global_position = Vector3(-4.0, 0.01, 8.0)
		player.velocity = Vector3.ZERO
		player.grounded = false
		game.aim = Vector2.ZERO
		player.zoom_level = int(case["zoom"])
		player.scope_settle = 0.0
		_key(KEY_SHIFT, bool(case["walk"]))
		_key(KEY_CTRL, bool(case["crouch"]))
		await _ticks(64)
		_key(KEY_D, true)
		await _ticks(128)
		var speed := player.accuracy_speed / Fighter.UNIT
		var expected: float = case["expected"]
		_expect(absf(speed - expected) < 0.05,
			"AWP %s expected %.2f u/s, got %.3f" % [case["name"], expected, speed])
		var sp := player.spread_degrees()
		if case["name"] == "scoped_crouch":
			_expect(sp == 0.0, "CS2 AWP crouch-scoped (34 u/s) must be 0.0 deg pinpoint, got %.3f" % sp)
		elif case["name"] == "scoped_run":
			_expect(sp > 4.5, "AWP moving scoped must have wide spread (>4.5 deg), got %.3f" % sp)
			await process_frame
			_expect(game.hud._scope_reticle.blur_norm > 0.5, "Moving scoped AWP must blur scope lines")
		elif case["name"] == "unscoped_run":
			_expect(sp > 7.0, "AWP moving noscope must have wide hipfire spread, got %.3f" % sp)
		_key(KEY_D, false)
		_key(KEY_SHIFT, false)
		_key(KEY_CTRL, false)
	await _ticks(48)
	player.zoom_level = 0
	var stand_noscope := player.spread_degrees()
	_expect(stand_noscope >= 4.0, "Stationary AWP noscope must stay inaccurate (>=4.0 deg), got %.3f" % stand_noscope)
	print("AWP_SPEED_SPREAD unscoped=200/104/68 scoped=100/52/34 crouch_scoped_deg=0.0 noscope_deg=%.2f" % stand_noscope)


func _check_awp_zoom_bolt_and_reload() -> void:
	player.global_position = Vector3(-4.0, 0.01, 8.0)
	player.velocity = Vector3.ZERO
	player.zoom_level = 0
	player.cooldown = 0.0
	player.reloading = 0.0
	player.rounds[Fighter.AWP] = 5
	await _ticks(20)

	# Dual-stage RMB zoom: 0 -> 1 -> 2 -> 0.
	_mouse_click(MOUSE_BUTTON_RIGHT)
	await _ticks(2)
	await process_frame
	_expect(player.zoom_level == 1, "First RMB did not enter 1x zoom")
	_expect(absf(game.camera.fov - Fighter.vertical_fov_for_zoom(1)) < 0.05, "Camera FOV did not switch to 1x scope")
	_expect(not game._viewmodel.visible and game.hud._scope_mask.visible, "1x scope must hide viewmodel and show scope overlay")
	_expect(player.spread_degrees() > 0.5, "Scope settle blur should exist immediately after zooming")
	await _ticks(36) # > 0.22s settle
	await process_frame
	_expect(player.spread_degrees() == 0.0 and game.hud._scope_reticle.blur_norm == 0.0,
		"Settled stationary 1x scope must be 0.0 deg & razor sharp")

	_mouse_click(MOUSE_BUTTON_RIGHT)
	await _ticks(2)
	await process_frame
	_expect(player.zoom_level == 2 and absf(game.camera.fov - Fighter.vertical_fov_for_zoom(2)) < 0.05,
		"Second RMB did not enter 2x zoom (10 deg 4:3)")

	# Fire from 2x zoom: must immediately unscope, wait 1.455s bolt cycle, then auto-rescope to 2x!
	await _ticks(36)
	_mouse_click(MOUSE_BUTTON_LEFT)
	await _ticks(2)
	await process_frame
	_expect(player.rounds[Fighter.AWP] == 4, "AWP shot did not consume round")
	_expect(player.zoom_level == 0 and game._viewmodel.visible and not game.hud._scope_mask.visible,
		"AWP did not unscope immediately after firing")
	_expect(player.cooldown > 1.35 and player.cooldown <= 1.46, "AWP bolt cooldown wrong: %.3f" % player.cooldown)
	# Attempt rapid shot mid-bolt must be rejected.
	_mouse_click(MOUSE_BUTTON_LEFT)
	await _ticks(2)
	_expect(player.rounds[Fighter.AWP] == 4, "AWP bypassed 1.455s bolt-action cooldown")
	# Wait out bolt cycle (1.455s = 186.24 ticks -> wait 190 ticks).
	await _ticks(190)
	await process_frame
	_expect(player.zoom_level == 2 and game.hud._scope_mask.visible,
		"AWP did not auto-rescope back to 2x after bolt completion")

	# Q quick-switch after firing must cancel auto-rescope and enforce 1.25s deploy on return!
	_mouse_click(MOUSE_BUTTON_LEFT)
	await _ticks(4)
	_expect(player.rounds[Fighter.AWP] == 3 and player.zoom_level == 0, "Second AWP shot failed")
	_tap_key(KEY_Q)
	await _ticks(4)
	_expect(player.weapon != Fighter.AWP, "Q did not quick-switch away from AWP")
	_tap_key(KEY_Q)
	await _ticks(4)
	_expect(player.weapon == Fighter.AWP and player.cooldown > 1.15,
		"Switching back to AWP must enforce 1.25 s deploy lock (cooldown=%.2f)" % player.cooldown)
	await _ticks(190)
	_expect(player.zoom_level == 0, "Q quick-switch failed to cancel post-shot auto-rescope")

	# Final 5th round must trigger 3.67 s auto-reload and NOT rescope!
	player.rounds[Fighter.AWP] = 1
	player.zoom_level = 1
	player.cooldown = 0.0
	_mouse_click(MOUSE_BUTTON_LEFT)
	await _ticks(2)
	_expect(player.rounds[Fighter.AWP] == 0 and absf(player.reloading - 3.67) < 0.03 and player.zoom_level == 0,
		"AWP 5th round did not start 3.67 s auto-reload")
	await _ticks(475) # 3.67 * 128 = 469.76 ticks
	_expect(player.reloading == 0.0 and player.rounds[Fighter.AWP] == 5 and player.zoom_level == 0,
		"AWP auto-reload did not refill 5 rounds cleanly")
	print("AWP_CYCLE zoom=0->1->2 bolt=1.455s rescope=ok quick_Q_cancel=ok reload=3.67s")


func _check_cs2_hitgroup_and_knife_ballistics() -> void:
	# Spawn a dummy enemy fighter to verify real raycast AWP leg/body/head & Knife RMB front/backstab!
	var victim := Fighter.new()
	victim.peer_id = 99
	victim.team = 1
	game.add_child(victim)
	victim.respawn(Vector3(0.0, 0.01, -4.0), 0.0) # Facing -Z!
	for _i in 24:
		await physics_frame
		victim.step({}, DT)
	var h := Fighter.STAND_HEIGHT
	var origin_10m := victim.global_position + Vector3(0.0, 0.0, 10.4)

	# AWP Head (448 scaled at ~10m -> >= 440), Chest (~111), Stomach (~139), Leg (~85 -> leaves 15 HP!), plus empty-air miss!
	var hit_head := game._cast({"origin": Vector3(0.0, h * 0.89, 6.4), "direction": Vector3.FORWARD, "weapon": Fighter.AWP, "shots": 1}, player)
	var hit_body := game._cast({"origin": Vector3(0.0, h * 0.65, 6.4), "direction": Vector3.FORWARD, "weapon": Fighter.AWP, "shots": 2}, player)
	var hit_stom := game._cast({"origin": Vector3(0.0, h * 0.46, 6.4), "direction": Vector3.FORWARD, "weapon": Fighter.AWP, "shots": 3}, player)
	var hit_leg := game._cast({"origin": Vector3(0.13, h * 0.21, 6.4), "direction": Vector3.FORWARD, "weapon": Fighter.AWP, "shots": 4}, player)
	var miss_air := game._cast({"origin": Vector3(0.28, h * 0.89, 6.4), "direction": Vector3.FORWARD, "weapon": Fighter.AWP, "shots": 5}, player)
	_expect(hit_head.hitgroup == Fighter.HIT_HEAD and hit_head.damage >= 440, "AWP cast head wrong: %s" % hit_head)
	_expect(hit_body.hitgroup == Fighter.HIT_BODY and hit_body.damage >= 110, "AWP cast chest wrong: %s" % hit_body)
	_expect(hit_stom.hitgroup == Fighter.HIT_STOMACH and hit_stom.damage >= 137, "AWP cast stomach wrong: %s" % hit_stom)
	_expect(hit_leg.hitgroup == Fighter.HIT_LEG and hit_leg.damage == 85, "AWP 10m cast leg must be 85 (leaves 15 HP): %s" % hit_leg)
	_expect(miss_air.hitgroup == Fighter.HIT_NONE and miss_air.damage == 0, "AWP shot beside head must MISS CS2 capsule: %s" % miss_air)

	# Knife RMB Backstab (victim faces -Z, attacker attacks along -Z from behind at z=-3.2 -> 153!).
	var stab_back := game._cast({"origin": victim.global_position + Vector3(0.0, h * 0.65, 0.8),
		"direction": Vector3.FORWARD, "range": Fighter.KNIFE_STAB_REACH, "weapon": Fighter.KNIFE, "alt": true, "shots": 5}, player)
	# Knife RMB Front stab (attacker in front at z=-4.8 attacking +Z -> 55!).
	var stab_front := game._cast({"origin": victim.global_position + Vector3(0.0, h * 0.65, -0.8),
		"direction": Vector3.BACK, "range": Fighter.KNIFE_STAB_REACH, "weapon": Fighter.KNIFE, "alt": true, "shots": 6}, player)
	_expect(stab_back.damage == 153, "Knife RMB backstab must deal 153 armored damage: %s" % stab_back)
	_expect(stab_front.damage == 55, "Knife RMB front stab must deal 55 armored damage: %s" % stab_front)

	victim.queue_free()
	await process_frame
	print("CS2_CAST awp_10m=%d/%d/%d/%d knife_stab=%d/%d" % [
		hit_head.damage, hit_stom.damage, hit_body.damage, hit_leg.damage, stab_front.damage, stab_back.damage])


func _check_awp_models_and_audio() -> void:
	# 1st-person AWP viewmodel parts.
	var awp_vm: Node3D = game._viewmodel.weapons[Fighter.AWP]
	_expect(awp_vm != null and awp_vm.get_node_or_null("Mag") != null and awp_vm.get_node_or_null("Handle") != null
		and awp_vm.get_node_or_null("Flash") != null and awp_vm.get_node_or_null("HandSupport/MagSpare") != null,
		"1st-person AWP viewmodel missing Mag/Handle/Flash/MagSpare")

	# 3rd-person avatar AWP mesh.
	var av := VmAvatar.new(Color("#67b4c2"), Vector2(Fighter.STAND_HEIGHT, Fighter.DUCK_HEIGHT), func() -> float: return 0.0)
	game.add_child(av)
	av.sync_pose(0.0, 0.0, 0.0, Fighter.AWP)
	var awp_3p: Node3D = av.get_node_or_null("Aim/Awp")
	_expect(awp_3p != null and awp_3p.visible, "3rd-person Aim/Awp missing or hidden when equipping AWP")
	av.free()

	# 48 kHz stereo PCM16 AWP SFX bank (3 distinct fire variants + zoom + bolt).
	var fires: Array = game._awp_sounds.get("fire", [])
	_expect(fires.size() == 3, "AWP must have 3 fire variants")
	var digests := {}
	for entry in [fires[0], fires[1], fires[2], game._awp_sounds.get("zoom"), game._awp_sounds.get("bolt")]:
		var wav: AudioStreamWAV = entry
		_expect(wav != null and wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == 48000,
			"AWP audio stream must be 48 kHz stereo PCM16")
		if wav != null:
			var peak := 0
			for off in range(0, wav.data.size(), 2):
				peak = maxi(peak, absi(wav.data.decode_s16(off)))
			_expect(peak > 3000 and peak < 32500, "AWP SFX peak out of range: %d" % peak)
			_expect(wav.data.decode_u32(wav.data.size() - 4) == 0, "AWP SFX tail must finish at zero")
			var h := HashingContext.new()
			h.start(HashingContext.HASH_SHA256)
			h.update(wav.data)
			digests[h.finish().hex_encode()] = true
	_expect(digests.size() == 5, "AWP SFX bank must contain 5 distinct audio streams")
	_expect(game._awp_audio.size() == 4, "Expected 4 dedicated local AWP audio voices")
	# 48 kHz stereo PCM16 CS2 Karambit SFX bank (8 distinct streams + 3 voices).
	var knife_keys := ["deploy", "slash_1", "slash_2", "stab", "spin", "hit_wall", "hit_flesh", "hit_backstab"]
	var k_digests := {}
	for k in knife_keys:
		var kwav: AudioStreamWAV = game._knife_sounds.get(k)
		_expect(kwav != null and kwav.stereo and kwav.format == AudioStreamWAV.FORMAT_16_BITS and kwav.mix_rate == 48000,
			"Karambit SFX '%s' must be 48 kHz stereo PCM16" % k)
		if kwav != null:
			var kpeak := 0
			for off in range(0, kwav.data.size(), 2):
				kpeak = maxi(kpeak, absi(kwav.data.decode_s16(off)))
			_expect(kpeak > 1500 and kpeak < 32500, "Karambit SFX '%s' peak out of range: %d" % [k, kpeak])
			_expect(kwav.data.decode_u32(kwav.data.size() - 4) == 0, "Karambit SFX '%s' tail must finish at zero" % k)
			var kh := HashingContext.new()
			kh.start(HashingContext.HASH_SHA256)
			kh.update(kwav.data)
			k_digests[kh.finish().hex_encode()] = true
	_expect(k_digests.size() == 8, "Karambit SFX bank must contain 8 distinct audio streams")
	_expect(game._knife_audio.size() == 3, "Expected 3 dedicated local Karambit audio voices")
	print("AWP_ASSETS vm_parts=4 avatar_3p=ok sfx_48khz_stereo=5 karambit_sfx_48khz_stereo=8")
