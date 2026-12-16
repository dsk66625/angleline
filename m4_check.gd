extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://m4_check.gd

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

	_check_cs2_m4_specs()
	await _check_hotkeys_and_options()
	await _check_movement_and_spread()
	await _check_silencer_toggle_cancel_and_tracers()
	await _check_recoil_and_reload()
	await _check_raycast_and_snapshots()
	_check_models_and_audio()
	await _check_faction_weapon_assignment()

	game.queue_free()
	await process_frame
	await process_frame
	for problem in errors:
		push_error("M4_CHECK: " + problem)
	print("M4_CHECK errors=", errors.size())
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


func _check_cs2_m4_specs() -> void:
	_expect(Fighter.CAPACITY[Fighter.M4A1S] == 20, "M4A1-S capacity must be 20")
	_expect(is_equal_approx(float(Fighter.FIRE_CYCLE[Fighter.M4A1S]), 0.10), "M4A1-S fire cycle must be 0.10 s (600 RPM)")
	_expect(is_equal_approx(float(Fighter.RELOAD_DURATION[Fighter.M4A1S]), 3.07), "M4A1-S reload must be 3.07 s")
	_expect(is_equal_approx(float(Fighter.DEPLOY_TIME[Fighter.M4A1S]), 1.13), "M4A1-S deploy must be 1.13 s")
	_expect(is_equal_approx(float(Fighter.RUN_SPEED[Fighter.M4A1S]), 225.0), "M4A1-S run speed must be 225 u/s")
	_expect(Fighter.is_gun(Fighter.M4A1S) and Fighter.is_primary(Fighter.M4A1S), "M4A1-S must be recognized as primary gun")

	# Official CS2 M4A1-S armored damages (38 base, 70% armor pen, 3.475x head mult, 0.94 range mod).
	_expect(DuelMatch.damage_for(Fighter.M4A1S, Fighter.HIT_HEAD, 0.0) == 92, "M4A1-S armored headshot must be 92 (non-1-tap helmet)")
	_expect(DuelMatch.damage_for(Fighter.M4A1S, Fighter.HIT_STOMACH, 0.0) == 33, "M4A1-S armored stomach must be 33")
	_expect(DuelMatch.damage_for(Fighter.M4A1S, Fighter.HIT_BODY, 0.0) == 26, "M4A1-S armored chest must be 26")
	_expect(DuelMatch.damage_for(Fighter.M4A1S, Fighter.HIT_LEG, 0.0) == 28, "M4A1-S leg must be 28")
	var head_20m := DuelMatch.damage_for(Fighter.M4A1S, Fighter.HIT_HEAD, 20.0)
	var body_20m := DuelMatch.damage_for(Fighter.M4A1S, Fighter.HIT_BODY, 20.0)
	_expect(head_20m < 92 and head_20m >= 80, "M4A1-S 20m headshot falloff out of range: %d" % head_20m)
	_expect(body_20m < 26 and body_20m >= 22, "M4A1-S 20m chest falloff out of range: %d" % body_20m)
	print("M4_SPECS cap=20 rpm=600 reload=3.07s deploy=1.13s speed=225 dmg=92/33/26/28 dmg20m=%d/%d" % [head_20m, body_20m])


func _check_hotkeys_and_options() -> void:
	# B + 3 equips M4A1-S & closes primary modal.
	_tap_key(KEY_B)
	await _ticks(2)
	_expect(game.hud.is_weapon_modal_open(), "B did not open primary weapon modal")
	_tap_key(KEY_3)
	await _ticks(4)
	await process_frame
	_expect(not game.hud.is_weapon_modal_open(), "3 did not close primary weapon modal")
	_expect(player.primary_weapon == Fighter.M4A1S and player.weapon == Fighter.M4A1S, "B+3 did not equip M4A1-S")
	_expect(player.m4_silenced, "M4A1-S must spawn with silencer attached")
	_expect(game.hud.crosshair.visible, "HUD crosshair must stay visible for M4A1-S")
	_expect(game.hud.ammo_label.text.contains("M4A1-S（消音）") and game.hud.ammo_label.text.contains("20 / 20"),
		"M4A1-S ammo label incorrect: " + game.hud.ammo_label.text)

	# Q quick-switch between M4A1-S and USP-S, Key 1 equips active primary, Key 8 directly equips M4A1-S.
	_tap_key(KEY_2)
	await _ticks(3)
	_expect(player.weapon == Fighter.PISTOL, "Key 2 did not switch to USP-S")
	_tap_key(KEY_Q)
	await _ticks(3)
	_expect(player.weapon == Fighter.M4A1S, "Q quick-switch did not return to M4A1-S")
	_tap_key(KEY_B)
	await _ticks(2)
	_tap_key(KEY_1)
	await _ticks(3)
	_expect(player.primary_weapon == Fighter.RIFLE and player.weapon == Fighter.RIFLE, "B+1 did not restore AK-47")
	_tap_key(KEY_8)
	await _ticks(3)
	_expect(player.primary_weapon == Fighter.M4A1S and player.weapon == Fighter.M4A1S, "Key 8 shortcut did not equip M4A1-S")

	# Changing unrelated settings (e.g. volume/resolution) must NOT clobber B/Key-8 M4A1-S selection!
	game.options["volume"] = 55
	game._apply_options()
	await _ticks(2)
	_expect(player.primary_weapon == Fighter.M4A1S and player.weapon == Fighter.M4A1S,
		"Changing unrelated settings clobbered active M4A1-S selection")

	# Settings default primary option index 2 -> M4A1-S.
	game.options["primary"] = 2
	game._apply_options()
	_expect(player.primary_weapon == Fighter.M4A1S, "Default primary option 2 did not select M4A1-S")
	game.hud.load_values(game.options)
	_expect(game.hud._primary_opt.selected == 2, "Settings OptionButton did not select M4A1-S (index 2)")
	print("M4_HOTKEYS modal_B3=ok quick_Q=ok key8=ok settings_opt=2")


func _check_movement_and_spread() -> void:
	# Wait out 1.13s M4A1-S deploy.
	await _ticks(150)
	_expect(player.cooldown <= 0.001, "M4A1-S deploy cooldown did not finish in 1.13 s")

	var run_spread_sil := 0.0
	for case in [
		{"name": "run", "walk": false, "crouch": false, "expected": 225.0},
		{"name": "walk", "walk": true, "crouch": false, "expected": 117.0},
		{"name": "crouch", "walk": false, "crouch": true, "expected": 76.5},
	]:
		player.global_position = Vector3(-4.0, 0.01, 8.0)
		player.velocity = Vector3.ZERO
		player.grounded = false
		game.aim = Vector2.ZERO
		player.m4_silenced = true
		_key(KEY_SHIFT, bool(case["walk"]))
		_key(KEY_CTRL, bool(case["crouch"]))
		await _ticks(64)
		_key(KEY_D, true)
		await _ticks(128)
		var speed := player.accuracy_speed / Fighter.UNIT
		var expected: float = case["expected"]
		_expect(absf(speed - expected) < 0.06,
			"M4A1-S %s expected %.2f u/s, got %.3f" % [case["name"], expected, speed])
		var sp := player.spread_degrees()
		if case["name"] == "crouch":
			_expect(sp == 0.0, "M4A1-S silenced crouch-move (76.5 u/s) must be 0.0 deg, got %.3f" % sp)
		elif case["name"] == "run":
			run_spread_sil = sp
			_expect(sp > 3.0 and sp < 10.0, "M4A1-S silenced running spread out of range: %.3f" % sp)
		_key(KEY_D, false)
		_key(KEY_SHIFT, false)
		_key(KEY_CTRL, false)
	await _ticks(48)
	_expect(player.spread_degrees() == 0.0, "M4A1-S silenced stationary spread must be 0.0 deg")

	# Compare unsilenced stationary & running spread (both strictly worse than silenced!).
	player.m4_silenced = false
	var stand_unsil := player.spread_degrees()
	_expect(stand_unsil >= 0.30, "M4A1-S unsilenced stationary spread must reflect accuracy penalty: %.3f" % stand_unsil)
	_key(KEY_D, true)
	await _ticks(128)
	var run_spread_unsil := player.spread_degrees()
	_key(KEY_D, false)
	await _ticks(48)
	_expect(run_spread_unsil > run_spread_sil + 1.0,
		"M4A1-S unsilenced run spread (%.3f) must exceed silenced (%.3f)" % [run_spread_unsil, run_spread_sil])
	player.m4_silenced = true
	print("M4_SPEED_SPREAD run=225/117/76.5 sil_run_deg=%.2f unsil_stand_deg=%.2f unsil_run_deg=%.2f" % [
		run_spread_sil, stand_unsil, run_spread_unsil])


func _check_silencer_toggle_cancel_and_tracers() -> void:
	player.global_position = Vector3(0.0, 0.02, 6.0)
	player.velocity = Vector3.ZERO
	player.cooldown = 0.0
	player.reloading = 0.0
	player.m4_silenced = true
	player.silencer_timer = 0.0
	player.rounds[Fighter.M4A1S] = 20
	game.aim = Vector2.ZERO
	await _ticks(6)

	# 1. Silenced shot: consumes round, uses small Flash, spawns ZERO bullet tracers!
	for t in game._tracer_pool:
		t.hide()
	var prev_tracer_idx := game._tracer_next
	_mouse_click(MOUSE_BUTTON_LEFT)
	await _ticks(2)
	await process_frame
	_expect(player.rounds[Fighter.M4A1S] == 19, "Silenced M4A1-S shot did not consume round")
	_expect(game._tracer_next == prev_tracer_idx, "Silenced M4A1-S shot must NOT spawn bullet tracers")
	await _ticks(16)

	# 2. RMB starts 2.70s detach; firing & manual reload blocked mid-toggle; HUD shows '拆消音'.
	_mouse_click(MOUSE_BUTTON_RIGHT)
	await _ticks(4)
	await process_frame
	_expect(player.silencer_timer > 2.55 and not player.silencer_target_attached(),
		"RMB did not start 2.70s silencer detach (timer=%.2f)" % player.silencer_timer)
	_expect(game._viewmodel._state == "silencer", "Viewmodel did not enter silencer animation state")
	_expect(game.hud.ammo_label.text.contains("拆消音"), "HUD did not indicate detaching silencer: " + game.hud.ammo_label.text)
	_mouse_click(MOUSE_BUTTON_LEFT)
	_tap_key(KEY_R)
	await _ticks(4)
	_expect(player.rounds[Fighter.M4A1S] == 19 and player.reloading == 0.0,
		"Firing or reload bypassed active silencer detach animation")

	# 3. Q-Q weapon-switch cancel mid-detach must preserve m4_silenced == true!
	_tap_key(KEY_Q)
	await _ticks(4)
	_tap_key(KEY_Q)
	await _ticks(4)
	_expect(player.weapon == Fighter.M4A1S and player.m4_silenced and player.silencer_timer == 0.0,
		"Q-Q cancel failed to abort silencer detach cleanly")
	await _ticks(150) # Wait out deploy cooldown

	# 4. Complete full 2.70s RMB detach -> m4_silenced becomes false, viewmodel silencer hides, unsilenced shot spawns tracer!
	_mouse_click(MOUSE_BUTTON_RIGHT)
	await _ticks(2)
	_expect(player.silencer_timer > 2.60, "Second RMB did not start silencer detach")
	await _ticks(352) # 2.70 * 128 = 345.6 ticks
	await process_frame
	_expect(not player.m4_silenced and player.silencer_timer == 0.0, "Full 2.70s detach did not remove silencer")
	var sil_node: Node3D = game._viewmodel.weapons[Fighter.M4A1S].get_node("Silencer")
	_expect(not sil_node.visible, "Viewmodel Silencer node stayed visible after detach")
	_expect(game.hud.ammo_label.text.contains("M4A1-S（无消音）"),
		"HUD did not switch to unsilenced label: " + game.hud.ammo_label.text)

	prev_tracer_idx = game._tracer_next
	_mouse_click(MOUSE_BUTTON_LEFT)
	await _ticks(2)
	await process_frame
	_expect(player.rounds[Fighter.M4A1S] == 18, "Unsilenced M4A1-S shot failed")
	_expect(game._tracer_next != prev_tracer_idx, "Unsilenced M4A1-S shot MUST spawn visible bullet tracer")
	await _ticks(18)

	# 5. Complete full 2.70s RMB re-attach -> m4_silenced returns to true, viewmodel silencer visible!
	_mouse_click(MOUSE_BUTTON_RIGHT)
	await _ticks(2)
	_expect(player.silencer_timer > 2.60 and player.silencer_target_attached(), "RMB did not start silencer re-attach")
	await _ticks(352)
	await process_frame
	_expect(player.m4_silenced and sil_node.visible, "Re-attach did not restore M4A1-S silencer")
	print("M4_SILENCER detach=2.70s qq_cancel=ok sil_tracer=0 unsil_tracer=1 reattach=ok")


func _check_recoil_and_reload() -> void:
	# Measure 20-round full-auto spray silenced vs unsilenced + compare against AK-47 peak pitch!
	var sim := Fighter.new()
	root.add_child(sim)
	sim.respawn(Vector3(0, 0.02, 6), 0.0)
	for _i in 32:
		sim.step({}, DT)

	# Silenced 20-shot full-auto spray.
	sim.primary_weapon = Fighter.M4A1S
	sim.step({"weapon": Fighter.M4A1S}, DT)
	for _i in 150:
		sim.step({"weapon": Fighter.M4A1S}, DT)
	var sil_peak_y := 0.0
	var sil_min_x := 0.0
	var sil_max_x := 0.0
	var sil_shots := 0
	var ticks_to_empty := 0
	for t in 260:
		var ev := sim.step({"weapon": Fighter.M4A1S, "fire": true, "fire_pressed": t == 0}, DT)
		if ev.has("weapon"):
			sil_shots += 1
			sil_peak_y = maxf(sil_peak_y, sim.recoil.y)
			sil_min_x = minf(sil_min_x, sim.recoil.x)
			sil_max_x = maxf(sil_max_x, sim.recoil.x)
			if sim.rounds[Fighter.M4A1S] == 0:
				ticks_to_empty = t + 1
				break
	_expect(sil_shots == 20, "M4A1-S magazine must fire 20 rounds, got %d" % sil_shots)
	_expect(absf(float(ticks_to_empty) * DT - 1.90) < 0.06,
		"M4A1-S 20-round 600 RPM dump should take ~1.90 s, got %.3f s" % (float(ticks_to_empty) * DT))
	_expect(absf(sim.reloading - 3.07) < 0.03, "M4A1-S empty mag did not trigger 3.07 s auto-reload")
	_expect(sil_peak_y >= 4.2 and sil_peak_y <= 6.8, "M4A1-S silenced vertical recoil peak out of range: %.2f" % sil_peak_y)
	_expect(sil_max_x > 0.5 and sil_min_x < -0.5, "M4A1-S spray must sweep left and right: [%.2f, %.2f]" % [sil_min_x, sil_max_x])

	# Finish 3.07s reload and verify refill to 20.
	for _i in 400:
		sim.step({"weapon": Fighter.M4A1S}, DT)
	_expect(sim.reloading == 0.0 and sim.rounds[Fighter.M4A1S] == 20, "M4A1-S reload did not refill to 20")

	# Unsilenced 20-shot spray must kick harder (>= 1.25x silenced peak pitch).
	sim.m4_silenced = false
	var unsil_peak_y := 0.0
	for t in 260:
		var ev := sim.step({"weapon": Fighter.M4A1S, "fire": true, "fire_pressed": t == 0}, DT)
		if ev.has("weapon"):
			unsil_peak_y = maxf(unsil_peak_y, sim.recoil.y)
			if sim.rounds[Fighter.M4A1S] == 0:
				break
	_expect(unsil_peak_y > sil_peak_y * 1.25,
		"Unsilenced recoil peak (%.2f) must be >1.25x silenced peak (%.2f)" % [unsil_peak_y, sil_peak_y])

	# AK-47 20-shot peak pitch must exceed M4A1-S silenced peak pitch (proving M4A1-S is steadier).
	sim.reset_equipment()
	sim.step({"weapon": Fighter.RIFLE}, DT)
	for _i in 135:
		sim.step({"weapon": Fighter.RIFLE}, DT)
	var ak_peak_y := 0.0
	var ak_shots := 0
	for t in 260:
		var ev := sim.step({"weapon": Fighter.RIFLE, "fire": true, "fire_pressed": t == 0}, DT)
		if ev.has("weapon"):
			ak_shots += 1
			ak_peak_y = maxf(ak_peak_y, sim.recoil.y)
			if ak_shots >= 20:
				break
	_expect(ak_peak_y > sil_peak_y + 1.5,
		"M4A1-S silenced peak (%.2f) must be noticeably steadier than AK-47 (%.2f)" % [sil_peak_y, ak_peak_y])

	sim.queue_free()
	await process_frame
	print("M4_RECOIL sil_peak=%.2fdeg unsil_peak=%.2fdeg ak_peak=%.2fdeg dump=%.2fs reload=3.07s" % [
		sil_peak_y, unsil_peak_y, ak_peak_y, float(ticks_to_empty) * DT])


func _check_raycast_and_snapshots() -> void:
	var victim := Fighter.new()
	victim.peer_id = 98
	victim.team = 1
	game.add_child(victim)
	victim.respawn(Vector3(0.0, 0.01, -4.0), 0.0)
	for _i in 24:
		await physics_frame
		victim.step({}, DT)
	var h := Fighter.STAND_HEIGHT
	var hit_head := game._cast({"origin": Vector3(0.0, h * 0.89, -3.2), "direction": Vector3.FORWARD, "weapon": Fighter.M4A1S, "shots": 1, "silenced": true}, player)
	var hit_stom := game._cast({"origin": Vector3(0.0, h * 0.46, -3.2), "direction": Vector3.FORWARD, "weapon": Fighter.M4A1S, "shots": 2, "silenced": true}, player)
	var hit_body := game._cast({"origin": Vector3(0.0, h * 0.65, -3.2), "direction": Vector3.FORWARD, "weapon": Fighter.M4A1S, "shots": 3, "silenced": true}, player)
	var hit_leg := game._cast({"origin": Vector3(0.13, h * 0.21, -3.2), "direction": Vector3.FORWARD, "weapon": Fighter.M4A1S, "shots": 4, "silenced": true}, player)
	var miss_air := game._cast({"origin": Vector3(0.28, h * 0.89, -3.2), "direction": Vector3.FORWARD, "weapon": Fighter.M4A1S, "shots": 5, "silenced": true}, player)
	_expect(hit_head.hitgroup == Fighter.HIT_HEAD and hit_head.damage == 92, "M4A1-S point-blank head wrong: %s" % hit_head)
	_expect(hit_stom.hitgroup == Fighter.HIT_STOMACH and hit_stom.damage == 33, "M4A1-S point-blank stomach wrong: %s" % hit_stom)
	_expect(hit_body.hitgroup == Fighter.HIT_BODY and hit_body.damage == 26, "M4A1-S point-blank chest wrong: %s" % hit_body)
	_expect(hit_leg.hitgroup == Fighter.HIT_LEG and hit_leg.damage == 28, "M4A1-S point-blank leg wrong: %s" % hit_leg)
	_expect(miss_air.hitgroup == Fighter.HIT_NONE and miss_air.damage == 0, "M4A1-S air beside head must miss: %s" % miss_air)

	# Full state & proxy_state round-trip for M4A1-S silencer state.
	player.m4_silenced = false
	var snap := player.state()
	var proxy := player.proxy_state()
	var clone := Fighter.new()
	game.add_child(clone)
	clone.restore(snap)
	_expect(clone.weapon == Fighter.M4A1S and not clone.m4_silenced, "state/restore lost M4A1-S unsilenced state")
	clone.m4_silenced = true
	clone.restore_proxy(proxy)
	_expect(clone.weapon == Fighter.M4A1S and not clone.m4_silenced, "proxy_state/restore_proxy lost M4A1-S unsilenced state")
	player.m4_silenced = true
	clone.queue_free()
	victim.queue_free()
	await process_frame
	print("M4_CAST close=%d/%d/%d/%d snapshot_roundtrip=ok" % [
		hit_head.damage, hit_stom.damage, hit_body.damage, hit_leg.damage])


func _check_models_and_audio() -> void:
	var m4_vm: Node3D = game._viewmodel.weapons[Fighter.M4A1S]
	_expect(m4_vm != null and m4_vm.get_node_or_null("Mag") != null and m4_vm.get_node_or_null("Handle") != null
		and m4_vm.get_node_or_null("Silencer") != null and m4_vm.get_node_or_null("Flash") != null
		and m4_vm.get_node_or_null("FlashUnsilenced") != null and m4_vm.get_node_or_null("HandSupport/MagSpare") != null,
		"1st-person M4A1-S viewmodel missing required animated nodes")

	# 3rd-person avatar M4A1-S mesh & silencer toggle visibility.
	var av := VmAvatar.new(Color("#67b4c2"), Vector2(Fighter.STAND_HEIGHT, Fighter.DUCK_HEIGHT), func() -> float: return 0.0)
	game.add_child(av)
	av.sync_pose(0.0, 0.0, 0.0, Fighter.M4A1S, true)
	var m4_3p: Node3D = av.get_node_or_null("Aim/M4")
	var sil_3p: Node3D = av.get_node_or_null("Aim/M4/Silencer")
	_expect(m4_3p != null and m4_3p.visible and sil_3p != null and sil_3p.visible,
		"3rd-person Aim/M4 or Silencer missing/hidden when silenced")
	av.sync_pose(0.0, 0.0, 0.0, Fighter.M4A1S, false)
	_expect(m4_3p.visible and not sil_3p.visible, "3rd-person M4 Silencer did not hide when detached")
	av.free()

	# 48 kHz stereo PCM16 M4A1-S SFX bank (3 silenced + 3 unsilenced + detach + attach = 8 distinct streams).
	var sil_fires: Array = game._m4_sounds.get("fire_silenced", [])
	var raw_fires: Array = game._m4_sounds.get("fire_unsilenced", [])
	_expect(sil_fires.size() == 3 and raw_fires.size() == 3, "M4A1-S must have 3 silenced and 3 unsilenced fire variants")
	var all_wavs := []
	all_wavs.append_array(sil_fires)
	all_wavs.append_array(raw_fires)
	all_wavs.append(game._m4_sounds.get("silencer_detach"))
	all_wavs.append(game._m4_sounds.get("silencer_attach"))
	var digests := {}
	var sil_peak := 0
	var raw_peak := 0
	for idx in all_wavs.size():
		var wav: AudioStreamWAV = all_wavs[idx]
		_expect(wav != null and wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == 48000,
			"M4A1-S audio stream #%d must be 48 kHz stereo PCM16" % idx)
		if wav != null:
			var peak := 0
			for off in range(0, wav.data.size(), 2):
				peak = maxi(peak, absi(wav.data.decode_s16(off)))
			_expect(peak > 1500 and peak < 32500, "M4A1-S SFX #%d peak out of range: %d" % [idx, peak])
			_expect(wav.data.decode_u32(wav.data.size() - 4) == 0, "M4A1-S SFX #%d tail must finish at zero" % idx)
			if idx == 0:
				sil_peak = peak
			elif idx == 3:
				raw_peak = peak
			var h := HashingContext.new()
			h.start(HashingContext.HASH_SHA256)
			h.update(wav.data)
			digests[h.finish().hex_encode()] = true
	_expect(digests.size() == 8, "M4A1-S SFX bank must contain 8 distinct audio streams")
	_expect(raw_peak > sil_peak, "Unsilenced M4A1-S shot peak (%d) should exceed silenced peak (%d)" % [raw_peak, sil_peak])
	_expect(game._m4_audio.size() == 6, "Expected 6 dedicated local M4A1-S audio voices")
	print("M4_ASSETS vm_parts=6 avatar_3p_sil=ok sfx_48khz_stereo=8 peaks=%d/%d" % [sil_peak, raw_peak])


func _check_faction_weapon_assignment() -> void:
	# 1. Solo Bot Duel: Local (Team A / T) defaults to AK-47, AI Bot (Team B / CT) defaults to M4A1-S,
	#    while local player can still freely override via B menu / hotkeys.
	game.options["primary"] = 2 # Player's practice preference = M4A1-S
	game._apply_options()
	game._start_bot_duel(1)
	await _ticks(4)
	_expect(game.local_player.primary_weapon == Fighter.RIFLE and game.local_player.weapon == Fighter.RIFLE,
		"Solo duel Team A player must default to AK-47 regardless of practice option")
	_expect(game.remote_player.primary_weapon == Fighter.M4A1S and game.remote_player.weapon == Fighter.M4A1S and game.remote_player.m4_silenced,
		"Solo duel Team B AI bot must default to silenced M4A1-S")
	var bot_m4_3p: Node3D = game.remote_player._avatar.get_node_or_null("Aim/M4")
	var bot_sil_3p: Node3D = game.remote_player._avatar.get_node_or_null("Aim/M4/Silencer")
	_expect(bot_m4_3p != null and bot_m4_3p.visible and bot_sil_3p != null and bot_sil_3p.visible,
		"Solo CT bot 3rd-person avatar did not show silenced M4A1-S")
	# Local player can still freely switch to M4A1-S or AWP during duel!
	game._select_primary_weapon(Fighter.M4A1S, true)
	await _ticks(3)
	_expect(game.local_player.weapon == Fighter.M4A1S, "Solo duel player must remain free to pick M4A1-S")
	game._stop_bot_duel()
	await process_frame
	# Returning to practice restores player's configured default primary (M4A1-S).
	_expect(game.local_player.primary_weapon == Fighter.M4A1S,
		"Departing duel did not restore configured practice primary weapon")

	# 2. Multiplayer Team Room: T/CT humans & Room Bots receive faction defaults, side-switch auto-swaps,
	#    and B-menu overrides persist across rounds on the same team.
	game.link.is_host = true
	game.link.in_room = true
	game.link.local_id = 1
	game.link.room_map_id = "DUST2"
	game.link.room_game_mode = "bomb"
	game.duel_map_id = "DUST2"
	game.duel_game_mode = "bomb"
	game._on_room_opened()
	game._apply_team_choice(1, DuelMatch.TEAM_B) # Join CT -> default M4A1-S
	_expect(game.local_player.primary_weapon == Fighter.M4A1S and game.local_player.weapon == Fighter.M4A1S,
		"Joining CT team did not assign default M4A1-S")
	game._apply_team_choice(1, DuelMatch.TEAM_A) # Switch to T -> auto-switch AK-47
	_expect(game.local_player.primary_weapon == Fighter.RIFLE and game.local_player.weapon == Fighter.RIFLE,
		"Switching to T team did not auto-switch default primary to AK-47")
	game._apply_team_choice(1, DuelMatch.TEAM_B) # Back to CT -> auto-switch M4A1-S
	_expect(game.local_player.primary_weapon == Fighter.M4A1S and game.local_player.weapon == Fighter.M4A1S,
		"Switching back to CT team did not auto-switch default primary to M4A1-S")
	# Free B-menu override on CT (pick AWP) must survive round start on the same team!
	game._select_primary_weapon(Fighter.AWP, true)
	# Add 1 T Bot (AK-47) and 1 CT Bot (M4A1-S) and start match.
	game._handle_bot_fill(DuelMatch.TEAM_A, 1)
	game._handle_bot_fill(DuelMatch.TEAM_B, 1)
	game._start_team_match()
	await _ticks(4)
	_expect(game.local_player.primary_weapon == Fighter.AWP and game.local_player.weapon == Fighter.AWP,
		"Free B-menu AWP override on CT did not persist into live match round")
	var t_bot: TrialFighter = null
	var ct_bot: TrialFighter = null
	for bid: int in game._bot_controllers.keys():
		var bf: TrialFighter = game.remote_fighters.get(bid, null)
		if bf != null and bf.team == DuelMatch.TEAM_A:
			t_bot = bf
		elif bf != null and bf.team == DuelMatch.TEAM_B:
			ct_bot = bf
	_expect(t_bot != null and t_bot.primary_weapon == Fighter.RIFLE and t_bot.weapon == Fighter.RIFLE,
		"T Room Bot did not spawn with AK-47")
	_expect(ct_bot != null and ct_bot.primary_weapon == Fighter.M4A1S and ct_bot.weapon == Fighter.M4A1S and ct_bot.m4_silenced,
		"CT Room Bot did not spawn with silenced M4A1-S")
	# Verify CT Room Bot AI keeps M4A1-S equipped when stepping command_team!
	if ct_bot != null:
		var ct_bid := ct_bot.peer_id
		var cmd: Dictionary = game._bot_controllers[ct_bid].command_team(ct_bot, [], {"team": DuelMatch.TEAM_B, "game_mode": "bomb"}, DT)
		_expect(int(cmd.get("weapon", -1)) == Fighter.M4A1S,
			"CT Room Bot AI tried to leave M4A1-S (cmd.weapon=%s)" % str(cmd.get("weapon", -1)))

	# Clean up simulated room cleanly.
	game._handle_bot_fill(-1, 0)
	game.link.is_host = false
	game.link.in_room = false
	game.link.local_id = 0
	game._on_room_closed()
	await process_frame
	print("M4_FACTIONS solo_ct_bot=M4A1S team_T=AK47 team_CT=M4A1S side_switch=ok free_B_override=ok room_bots=T:AK/CT:M4")
