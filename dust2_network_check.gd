extends SceneTree
## Three independent instances verify Dust2 Bomb Mode + Utility + Room Bot-fill over ENet UDP:
##   - Room authentication syncs map=DUST2 and game_mode=bomb automatically
##   - Host adds a Room Bot (+CT), verified visible on both human Guests (negative peer ID)
##   - Host throws a Smoke Grenade over UDP, verified synced as active smoke cloud on Guests
##   - Host removes Room Bot mid-match cleanly, plants C4 at A Site
##   - Guest2 switches to Spectator via M+3 during live Bomb round
##   - Guest1 (CT) sends real KEY_E defuse input over ENet UDP -> C4 defused (0:1 CT win)
##   - Guest2 returns to T, equips C4 with 6 and holds LMB through a B plant without firing
##   - Host returns to warmup, hot-swaps Dust2 Bomb -> D/01 Elim, and closes room cleanly.

const Dust2 = preload("res://dust2_world.gd")

var game: Node
var role := ""
var port: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			role = argument.trim_prefix("--role=")
		elif argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	game = load("res://main.tscn").instantiate()
	game._smoke = "--dust2-network-check"
	root.add_child(game)
	await physics_frame
	game.hud._duel_tab.pressed.emit()
	game.hud._port.value = port

	if role == "host":
		game.hud.duel_map.select(1)
		game.hud.duel_map.item_selected.emit(1)
		game.hud.duel_mode.select(1)
		game.hud.duel_mode.item_selected.emit(1)
		game.hud._nickname.text = "沙漠房主"
		if not _press_button("开房"):
			return
		if not _press_button("加入 T 阵营"):
			return
		if not _press_button("+CT"):
			return
		if not _check(game.duel.bot_count() == 1 and game.duel.is_bomb_mode(),
				"host failed to add CT room bot or enable bomb mode"):
			return
		print("DUST2_NET_LISTENING port=", port)
		if not await _wait_for(func(): return game.duel.team_count(0) == 2 and game.duel.team_count(1) == 2,
				"Dust2 2v2 teams with CT Bot", 12000):
			return
		if not _press_button(game.hud._start_match_button.text):
			return
	else:
		# Guests leave local selectors on D/01 Elim; host's Dust2 + Bomb Mode must sync via auth!
		game.hud._address.text = "127.0.0.1"
		game.hud._nickname.text = "沙漠CT1" if role == "guest1" else "沙漠T2"
		if not _press_button("加入"):
			return
		if not await _wait_for(func(): return game.link.in_room and game.duel.phase == "waiting", "Dust2 room join", 10000):
			return
		if not _check(game.world.get_script().get_global_name() == &"Dust2World" and game.duel.map_id == "DUST2"
				and game.duel.is_bomb_mode(), "guest did not synchronize to Dust2 Bomb Mode"):
			return
		if not await _wait_for(func(): return game.duel.bot_count() == 1, "guest observe room bot", 8000):
			return
		var side_btn := "加入 CT 阵营" if role == "guest1" else "加入 T 阵营"
		if not _press_button(side_btn):
			return

	if not await _wait_for(func(): return game.duel.phase == "freeze" and game.duel.round_number == 1, "Dust2 freeze", 12000):
		return
	if not _check(game.world.get_script().get_global_name() == &"Dust2World" and game.duel.is_bomb_mode(),
			"wrong map or mode during Dust2 freeze"):
		return
	if not _check(game.hud._round_label.text.begins_with("Dust2") and "爆破" in game.hud._round_label.text,
			"HUD missing Dust2 Bomb banner: " + game.hud._round_label.text):
		return
	# Verify both T players spawned at two distinct Dust2 T Spawn slots & CT Bot exists!
	if role == "host":
		for pid: int in game.remote_fighters.keys():
			if game.remote_fighters[pid].team == 0:
				if not _check(game.local_player.position.distance_to(game.remote_fighters[pid].position) >= 1.5,
						"Dust2 T players overlapped at spawn"):
					return
	else:
		var has_bot_proxy := false
		for pid: int in game.remote_fighters.keys():
			if pid < 0:
				has_bot_proxy = true
		if not _check(has_bot_proxy, "guest missing negative-ID Room Bot proxy"):
			return
	print("DUST2_NET_JOINED role=", role, " map=", game.duel.map_id, " mode=", game.duel.game_mode, " bots=", game.duel.bot_count())

	if not await _wait_for(func(): return game.duel.phase == "live", "Dust2 live", 10000):
		return

	if role == "host":
		# 1. Remove Room Bot cleanly mid-round after Guests verified seeing it (2v2 -> 2v1).
		await _ticks(16)
		game._handle_bot_fill(-1, 0)
		if not _check(game.duel.bot_count() == 0 and game.duel.phase == "live", "clearing room bot disrupted live round"):
			return
		# 2. Throw Smoke Grenade straight down so it blooms fast and syncs to Guests over UDP!
		game.aim = Vector2(0.0, -1.1)
		_tap_key(KEY_5)
		await _ticks(70)
		_click()
		if not await _wait_for(func(): return game.utility.smokes.size() >= 1, "host smoke bloom", 10000):
			return
		# 3. Plant C4 at A Site!
		game.local_player.respawn(Dust2.SITE_A_ANCHOR, 0.0)
		_key(KEY_E, true)
		var planted_ok := await _wait_for(func(): return game.duel.bomb.get("state", "") == "planted", "host A site plant", 10000)
		_key(KEY_E, false)
		if not planted_ok:
			return
		if not _check(game.duel.bomb.get("site", "") == "A", "wrong bomb site after plant"):
			return
		print("DUST2_BOMB_PLANTED role=host site=A smokes=", game.utility.smokes.size())
		# Place Guest1 (CT) beside planted C4 so Guest1 can send real KEY_E defuse over UDP!
		var g1_id := _peer_by_name("沙漠CT1")
		if not _check(g1_id > 0 and game.remote_fighters.has(g1_id), "missing Guest1 CT fighter"):
			return
		game.remote_fighters[g1_id].respawn(game.duel.bomb["pos"] + Vector3(0.75, 0.02, 0.0), 0.0)
		game._snapshot_dirty = true
		if not await _wait_for(func():
				return game.duel.phase == "intermission" and game.duel.bomb.get("win_reason", "") == "defused",
				"CT UDP defuse completion", 14000):
			return
		if not _check(game.duel.score == [0, 1], "CT defuse did not award score [0, 1]"):
			return
		print("DUST2_BOMB_DEFUSED role=host score=[0, 1]")
	elif role == "guest1":
		# Verify synced smoke cloud & planted C4 over UDP!
		if not await _wait_for(func(): return game.utility.smokes.size() >= 1, "guest1 synced smoke cloud", 14000):
			return
		if not await _wait_for(func(): return game.duel.bomb.get("state", "") == "planted" and game.duel.bomb.get("site", "") == "A",
				"guest1 synced planted C4", 14000):
			return
		# Wait until reconciled near C4, then hold real KEY_E over ENet UDP to defuse!
		if not await _wait_for(func(): return game.local_player.global_position.distance_to(game.duel.bomb["pos"]) < 1.8,
				"guest1 positioned at planted C4", 10000):
			return
		_key(KEY_E, true)
		var defused_ok := await _wait_for(func():
				return game.duel.phase == "intermission" and game.duel.bomb.get("win_reason", "") == "defused",
				"guest1 defuse round win", 14000)
		_key(KEY_E, false)
		if not defused_ok:
			return
		print("DUST2_BOMB_DEFUSED role=guest1 smokes=", game.utility.smokes.size())
	else:
		# Guest2 verifies synced smoke + planted C4, then switches to Spectator via M+3!
		if not await _wait_for(func(): return game.utility.smokes.size() >= 1 and game.duel.bomb.get("state", "") == "planted",
				"guest2 synced smoke & planted C4", 16000):
			return
		_tap_key(KEY_M)
		await _ticks(4)
		_tap_key(KEY_3)
		if not await _wait_for(func(): return game._is_spectating(), "guest2 spectator mode", 8000):
			return
		print("DUST2_SPEC_SWITCH role=guest2 spectating=1")
		if not await _wait_for(func(): return game.duel.phase == "intermission" and game.duel.score == [0, 1],
				"guest2 observe CT defuse win", 14000):
			return

	if not await _guest_plant():
		return

	if role == "host":
		# Return to warmup and hot-swap Dust2 Bomb -> D/01 Elim without kicking guests!
		_tap_key(KEY_ESCAPE)
		await _ticks(4)
		if not _press_button("返回热身"):
			return
		await _ticks(8)
		game.hud._room_map_opt.select(0)
		game.hud._room_map_opt.item_selected.emit(0)

	# All 3 processes must hot-swap to DuelWorld (D/01) & game_mode == "elim"!
	if not await _wait_for(func():
			return (game.world.get_script().get_global_name() == &"DuelWorld"
				and game.duel.map_id == "D01" and game.duel.game_mode == "elim"),
			"in-room map switch Dust2 Bomb -> D01 Elim", 10000):
		return
	print("DUST2_HOT_MAP_SWAP role=", role, " map=D01 mode=elim")

	if role == "host":
		await _ticks(36)
		if not _press_button("离开房间"):
			return
	if not await _wait_for(func(): return not game.link.active and game.remote_fighters.is_empty(),
			"Dust2 LAN departure", 10000):
		return
	print("DUST2_NETWORK_CHECK PASS role=", role, " bomb=1 smoke=1 bot_sync=1 guest_plant=1 swap=DUST2->D01")
	quit(0)


func _guest_plant() -> bool:
	# The T rotation assigns the second round's C4 to guest2 after rejoining during intermission.
	var carrier_id := _peer_by_name("沙漠T2")
	if not _check(carrier_id > 0, "cannot find guest2 for round 2"):
		return false
	if role == "guest2":
		_tap_key(KEY_M)
		await _ticks(4)
		_tap_key(KEY_1)
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 2,
			"round 2 live", 10000):
		return false
	var carrier: TrialFighter = game._fighter_for_peer(carrier_id)
	if not _check(carrier != null and carrier.alive and carrier.has_c4 and game.duel.bomb.carrier_id == carrier_id,
			"guest2 not holding round 2 C4"):
		return false
	if role == "host":
		# Move only the starting position. Equipment, interaction, movement lock and shot all use ENet input.
		carrier.respawn(Dust2.SITE_B_ANCHOR, 0.0)
		game._snapshot_dirty = true
	elif role == "guest2":
		if not await _wait_for(func(): return carrier.grounded and Dust2.bomb_site_at(carrier.global_position) == "B",
				"guest2 reached B site"):
			return false
		_tap_key(KEY_6)
		if not await _wait_for(func(): return carrier.weapon == TrialFighter.C4 and carrier.cooldown <= 0.00001,
				"guest2 equipped C4"):
			return false
		_left_button(true)

	if not await _wait_for_plant_start(carrier_id):
		return false
	# Repeated commands must bridge a short packet gap but never a real button release.
	if role == "guest2":
		await _ticks(24)
		_left_button(false)
	if not await _wait_for(func():
			var bomb: Dictionary = game.duel.bomb
			return bomb.state == "carried" and bomb.planter_id == 0 and bomb.plant_ticks == 0,
			"releasing left button cancelled guest2 plant", 3000):
		return false
	if role == "guest2":
		await _ticks(32)
		_left_button(true)
	if not await _wait_for_plant_start(carrier_id):
		return false
	var anchor := carrier.global_position
	if role == "guest2":
		_key(KEY_W, true)
		_key(KEY_SPACE, true)
		await _ticks(32)
		_key(KEY_SPACE, false)
		_key(KEY_W, false)
	if not await _wait_for(func(): return game.duel.bomb.state == "planted", "guest2 completed plant"):
		return false
	if not _check(game.duel.bomb.site == "B" and game.duel.bomb.pos.distance_to(anchor) < 0.08
			and not carrier.has_c4 and game.duel.score == [0, 1], "B plant location, possession or score mismatch"):
		return false
	# A held planting click must not fire the fallback rifle. A new click still must.
	await _ticks(12)
	if not _check(carrier.shots == 0, "planting click fired the fallback rifle"):
		return false
	if role == "guest2":
		_left_button(false)
		await _ticks(12)
		if not await _wait_for(func(): return carrier.weapon == carrier.primary_weapon and carrier.cooldown <= 0.00001,
				"guest2 returned to rifle"):
			return false
		_click()
	if not await _wait_for(func(): return carrier.shots == 1, "new click after plant"):
		return false
	print("DUST2_GUEST_PLANT role=", role, " site=B cancel=1 held_lmb=1 movement_locked=1 fresh_shots=1")
	if role == "host":
		await _ticks(36) # Let both guests observe the rifle shot before switching maps.
	return true


func _wait_for_plant_start(carrier_id: int) -> bool:
	# Distinguish an input that never arrived from one repeatedly interrupted by prediction.
	var deadline := Time.get_ticks_msec() + 8000
	var peak := 0
	var resets := 0
	var previous := 0
	while Time.get_ticks_msec() < deadline:
		var progress := int(game.duel.bomb.plant_ticks) if game.duel.bomb.planter_id == carrier_id else 0
		if progress >= 64:
			return true
		if progress < previous:
			resets += 1
		previous = progress
		peak = maxi(peak, progress)
		await physics_frame
	return _check(false, "guest2 left-button plant interrupted: peak_ticks=%d resets=%d" % [peak, resets])


func _peer_by_name(target_name: String) -> int:
	for pid: int in game.duel.players.keys():
		if str(game.duel.players[pid].get("name", "")) == target_name:
			return pid
	return 0


func _press_button(caption: String) -> bool:
	for button in game.hud.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return _check(false, "missing button " + caption)


func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _tap_key(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _click() -> void:
	_left_button(true)
	_left_button(false)


func _left_button(pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _wait_for(predicate: Callable, context: String, timeout_ms: int = 8000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return _check(false, "timed out waiting for " + context)
		await physics_frame
	return true


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("DUST2_NETWORK_CHECK FAIL role=%s: %s (phase=%s map=%s mode=%s bomb=%s)" % [
			role, message, game.duel.phase, game.duel.map_id, game.duel.game_mode, game.duel.bomb.get("state", "")])
		quit(1)
	return ok
