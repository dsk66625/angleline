extends SceneTree
## Three independent instances verify Dust2 multi-player free-side LAN rooms:
## map sync via auth, 2v1 T vs CT free side selection, distinct Dust2 team spawns,
## movement sync, spectator switch via M+3, live in-room map switch Dust2 -> D/01, and clean exit.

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
		game.hud._nickname.text = "沙漠房主"
		if not _press_button("开房"):
			return
		if not _press_button("加入 T 阵营"):
			return
		print("DUST2_NET_LISTENING port=", port)
		if not await _wait_for(func(): return game.duel.team_count(0) == 2 and game.duel.team_count(1) == 1, "Dust2 2v1 teams", 12000):
			return
		if not _press_button(game.hud._start_match_button.text):
			return
	else:
		# Guests leave local selector on D/01; host's Dust2 choice must sync via auth!
		game.hud._address.text = "127.0.0.1"
		game.hud._nickname.text = "沙漠CT1" if role == "guest1" else "沙漠T2"
		if not _press_button("加入"):
			return
		if not await _wait_for(func(): return game.link.in_room and game.duel.phase == "waiting", "Dust2 room join", 10000):
			return
		if not _check(game.world.get_script().get_global_name() == &"Dust2World" and game.duel.map_id == "DUST2",
				"guest did not synchronize to Dust2World"):
			return
		var side_btn := "加入 CT 阵营" if role == "guest1" else "加入 T 阵营"
		if not _press_button(side_btn):
			return

	if not await _wait_for(func(): return game.duel.phase == "freeze" and game.duel.round_number == 1, "Dust2 freeze", 12000):
		return
	if not _check(game.world.get_script().get_global_name() == &"Dust2World" and game.duel.map_id == "DUST2",
			"wrong map during Dust2 freeze"):
		return
	if not _check(game.hud._round_label.text.begins_with("Dust2"), "HUD missing Dust2 banner"):
		return
	# Verify both T players spawned at two distinct Dust2 T Spawn slots!
	if role == "host":
		for pid: int in game.remote_fighters.keys():
			if game.remote_fighters[pid].team == 0:
				if not _check(game.local_player.position.distance_to(game.remote_fighters[pid].position) >= 1.5,
						"Dust2 T players overlapped at spawn"):
					return
	print("DUST2_NET_JOINED role=", role, " map=", game.duel.map_id)

	if not await _wait_for(func(): return game.duel.phase == "live", "Dust2 live", 10000):
		return
	var start: Vector3 = game.local_player.position
	_key(KEY_W, true)
	await _ticks(80)
	_key(KEY_W, false)
	if not _check(game.local_player.position.distance_to(start) > 1.2, "Dust2 local movement failed"):
		return

	# Guest2 switches to Spectator via M+3 while match continues cleanly as 1v1!
	if role == "guest2":
		_tap_key(KEY_M)
		await _ticks(4)
		_tap_key(KEY_3)
		if not await _wait_for(func(): return game._is_spectating(), "guest2 spectator mode", 8000):
			return
		print("DUST2_SPEC_SWITCH role=guest2 spectating=1")

	if role == "host":
		if not await _wait_for(func(): return game.duel.team_count(-1) == 1 and game.duel.phase == "live",
				"host observed guest2 switch to spec without aborting 1v1", 10000):
			return
		# Return to warmup and switch map in-room from Dust2 -> D/01 without kicking guests!
		_tap_key(KEY_ESCAPE)
		await _ticks(4)
		if not _press_button("返回热身"):
			return
		await _ticks(8)
		game.hud._room_map_opt.select(0)
		game.hud._room_map_opt.item_selected.emit(0)

	# All 3 processes must hot-swap to DuelWorld (D/01) while staying in the same room!
	if not await _wait_for(func(): return game.world.get_script().get_global_name() == &"DuelWorld" and game.duel.map_id == "D01",
			"in-room map switch Dust2->D01", 10000):
		return
	print("DUST2_HOT_MAP_SWAP role=", role, " map=D01")

	if role == "host":
		await _ticks(36)
		if not _press_button("离开房间"):
			return
	if not await _wait_for(func(): return not game.link.active and game.remote_fighters.is_empty(),
			"Dust2 LAN departure", 10000):
		return
	print("DUST2_NETWORK_CHECK PASS role=", role, " map=DUST2->D01 synced=1")
	quit(0)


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
		push_error("DUST2_NETWORK_CHECK FAIL role=%s: %s (phase=%s map=%s)" % [role, message, game.duel.phase, game.duel.map_id])
		quit(1)
	return ok
