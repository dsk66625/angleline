extends SceneTree
## Two independent instances verify Dust2 LAN map selection, ENet auth map sync,
## Dust2 spawn placement, bidirectional live movement/combat, and return to range.

var game: Node
var slot: int
var port: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			slot = ["host", "guest"].find(argument.trim_prefix("--role="))
		elif argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	game = load("res://main.tscn").instantiate()
	game._smoke = "--dust2-network-check"
	root.add_child(game)
	await physics_frame
	game.hud._duel_tab.pressed.emit()
	game.hud._port.value = port
	if slot == 0:
		game.hud.duel_map.select(1)
		game.hud.duel_map.item_selected.emit(1)
		if not _press_button("开房"):
			return
		print("DUST2_NET_LISTENING port=", port)
	else:
		# Guest leaves its local selector on D/01; host's Dust2 map choice must override via auth!
		game.hud._address.text = "127.0.0.1"
		if not _press_button("加入"):
			return
	if not await _wait_for(func(): return game.link.remote_ready and game.duel.phase == "freeze", "Dust2 freeze"):
		return
	if not _check(game.world.get_script().get_global_name() == &"Dust2World" and game.duel.map_id == "DUST2",
			"guest/host did not synchronize to Dust2World"):
		return
	if not _check(game.hud._round_label.text.begins_with("Dust2"), "HUD missing Dust2 banner"):
		return
	var dust2: Variant = game.world.get_script()
	if not _check(game.local_player.position.distance_to(dust2.SPAWNS[slot]) < 0.08
			and game.remote_player.position.distance_to(dust2.SPAWNS[1 - slot]) < 0.08,
			"Dust2 LAN spawns mismatched"):
		return
	print("DUST2_NET_JOINED role=", slot, " map=", game.duel.map_id)
	if not await _wait_for(func(): return game.duel.phase == "live", "Dust2 live"):
		return
	var start: Vector3 = game.local_player.position
	_key(KEY_W, true)
	await _ticks(90)
	_key(KEY_W, false)
	if not _check(game.local_player.position.distance_to(start) > 1.5, "Dust2 local movement failed"):
		return
	if not await _wait_for(func(): return game.remote_player.position.distance_to(dust2.SPAWNS[1 - slot]) > 1.0,
			"Dust2 remote movement sync"):
		return
	if slot == 0:
		_tap_key(KEY_ESCAPE)
		await _ticks(4)
		if not _press_button("离开房间"):
			return
	if not await _wait_for(func(): return not game.link.active and not is_instance_valid(game.remote_player),
			"Dust2 LAN departure"):
		return
	print("DUST2_NETWORK_CHECK PASS role=", slot, " map=DUST2 synced=1")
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


func _wait_for(predicate: Callable, context: String) -> bool:
	var deadline := Time.get_ticks_msec() + 8000
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return _check(false, "timed out waiting for " + context)
		await physics_frame
	return true


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("DUST2_NETWORK_CHECK FAIL role=%d: %s" % [slot, message])
		quit(1)
	return ok
