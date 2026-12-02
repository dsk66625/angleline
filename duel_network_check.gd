extends SceneTree
## Two independent instances run this test over ENet. See tools/check_duel.py.

var game: Node
var slot: int
var port: int
var probe_joined := false
var last_headshot: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			slot = ["host", "guest", "extra"].find(argument.trim_prefix("--role="))
		elif argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	# Resolve the scene at runtime so the identical driver also tests a released PCK.
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.link.shot_received.connect(func(event: Dictionary) -> void:
		if event.get("hitgroup", 0) == game.local_player.HIT_HEAD:
			last_headshot = event)
	if not _check(_in_range(), "started outside the practice range"):
		return
	if slot == 0 and not await _check_pistol_input_gaps():
		return
	if not _press_button("对战与陪练"):
		return
	game.hud._port.value = port
	if slot == 2:
		await _probe_capacity()
		return
	if slot == 0:
		if not _press_button("开房"):
			return
		if not _check(game.link.active and not game.link.remote_ready, "failed to open room"):
			return
		print("DUEL_LISTENING port=", port)
	else:
		game.hud._address.text = "127.0.0.1"
		if not await _check_previous_protocol():
			return
		if not _press_button("加入"):
			return
	if not await _wait_for(func(): return game.link.remote_ready and game.duel.phase == "freeze", "first freeze"):
		return
	if not await _check_network_freeze():
		return
	if not await _wait_for(func(): return _live(1), "first live round"):
		return
	print("DUEL_JOINED role=", slot)
	for round_no in range(1, 7):
		if not await _play_round(round_no):
			return
	await _ticks(40)
	_tap_key(KEY_ESCAPE)
	if slot == 0:
		await _ticks(28)
		if not _press_button("再来一局"):
			return
	elif not _check(not game.hud._rematch_button.is_visible_in_tree(), "guest can start a rematch"):
		return
	if not await _wait_for(func(): return _live(1), "rematch"):
		return
	if not _check(_fresh_round([0, 0]), "rematch did not reset the score, health or spawn"):
		return
	await _ticks(55)
	if slot == 1:
		_tap_key(KEY_ESCAPE)
		if not _press_button("离开房间"):
			return
	if not await _wait_for(func(): return not game.link.remote_ready and _in_range(), "guest departure"):
		return
	if not _check(game.link.active == (slot == 0), "unexpected room state after guest departure"):
		return
	await _ticks(64)
	if slot == 1:
		if not _press_button("加入"):
			return
	if not await _wait_for(func(): return game.link.remote_ready and _live(1), "rejoin"):
		return
	if not _check(_fresh_round([0, 0]), "rejoining carried state from the previous match"):
		return
	await _ticks(55)
	if slot == 0:
		_tap_key(KEY_ESCAPE)
		if not _press_button("离开房间"):
			return
	if not await _wait_for(func(): return not game.link.active and _in_range(), "host departure"):
		return
	print("DUEL_NETWORK_CHECK PASS role=", slot, " final=5:1 rematch=1 rejoin=1 practice=1")
	quit(0)


func _check_previous_protocol() -> bool:
	# Accept the host's reply on the probe side. Only the real host can reject
	# this join, even though the probe has sent the v0.12.0 handshake.
	var api: SceneMultiplayer = game.multiplayer
	var send_legacy := func(id: int) -> void:
		api.send_auth(id, "Angleline/D01/1".to_ascii_buffer())
	var mark_joined := func() -> void: probe_joined = true
	var real_check := api.auth_callback
	api.peer_authenticating.disconnect(game.link._send_protocol)
	api.peer_authenticating.connect(send_legacy)
	api.auth_callback = func(id: int, _data: PackedByteArray) -> void: api.complete_auth(id)
	game.link.peer_arrived.connect(mark_joined)
	if not _press_button("加入") or not _check(game.link.active, "legacy probe did not connect"):
		return false
	if not await _wait_for(func(): return not game.link.active or probe_joined, "previous protocol rejection"):
		return false
	api.peer_authenticating.disconnect(send_legacy)
	api.peer_authenticating.connect(game.link._send_protocol)
	api.auth_callback = real_check
	game.link.peer_arrived.disconnect(mark_joined)
	if not _check(not probe_joined and _in_range(), "host admitted the v0.12.0 protocol"):
		return false
	print("DUEL_PROTOCOL_CHECK PASS incompatible=v0.12.0 game_started=0")
	return true


func _check_pistol_input_gaps() -> bool:
	# Compare client prediction with the real host input fallback on exact missing ticks.
	var host_inputs: Node = load("res://main.gd").new()
	var predicted: CharacterBody3D = load("res://fighter.gd").new()
	var authoritative: CharacterBody3D = load("res://fighter.gd").new()
	host_inputs.remote_player = authoritative
	for actor in [predicted, authoritative]:
		game.add_child(actor)
		actor.weapon = actor.PISTOL
	var client_shots := []
	var host_shots := []
	for tick in 93:
		await physics_frame
		var held := tick < 89 or tick == 92
		var command := {"seq": tick, "fire": held, "fire_pressed": tick == 0 or tick == 92}
		predicted.step(command, game.TICK)
		# Drop a single command at 28, then 26 commands at 54..79, while fire stays held.
		if tick != 28 and (tick < 54 or tick >= 80):
			host_inputs._remote_queue.append(command)
		authoritative.step(host_inputs._next_remote_command(), game.TICK)
		if tick in [29, 80, 92]:
			client_shots.append(predicted.shots)
			host_shots.append(authoritative.shots)
	predicted.free()
	authoritative.free()
	host_inputs.free()
	print("DUEL_PISTOL_GAPS client=", client_shots, " host=", host_shots)
	return _check(client_shots == [1, 1, 2] and host_shots == client_shots,
			"pistol changed trigger state during a missing input or failed to fire after release")


func _probe_capacity() -> void:
	game.link.peer_arrived.connect(func(): probe_joined = true)
	game.hud._address.text = "127.0.0.1"
	if not _press_button("加入"):
		return
	if not _check(game.link.active, "third instance did not attempt a connection"):
		return
	var started := Time.get_ticks_msec()
	while game.link.active and Time.get_ticks_msec() - started < 8500:
		if not _check(not probe_joined and _in_range(), "third player joined a full room"):
			return
		await physics_frame
	if not _check(not probe_joined and not game.link.active and _in_range(),
			"full room admitted a third player or left them waiting"):
		return
	if not _check("超时" in game.hud._connection.text and game.hud._connect_form.is_visible_in_tree(),
			"missing timeout feedback or retry controls"):
		return
	print("DUEL_CAPACITY_CHECK PASS rejected_ms=", Time.get_ticks_msec() - started, " retry_available=1")
	quit(0)


func _check_network_freeze() -> bool:
	var start: Vector3 = game.local_player.position
	var yaw: float = game.aim.x
	var epoch: int = game.duel.epoch
	_tap_key(KEY_3)
	var turn := InputEventMouseMotion.new()
	turn.screen_relative = Vector2(160, 0)
	Input.parse_input_event(turn)
	Input.flush_buffered_events()
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	for tick in 48:
		_click()
		await physics_frame
		if not _check(game.duel.phase == "freeze" and game.local_player.shots == 0 and
				Vector2(game.local_player.position.x, game.local_player.position.z).distance_to(Vector2(start.x, start.z)) < 0.001 and
				game.local_player.position.y <= start.y + 0.001, "frozen input moved, jumped or attacked"):
			return false
	_key(KEY_W, false)
	_key(KEY_SPACE, false)
	if not _check(game.local_player.weapon == game.local_player.KNIFE and game.remote_player.weapon == game.local_player.KNIFE
			and absf(wrapf(game.local_player.yaw - yaw, -PI, PI)) > 0.02, "freeze blocked turning or network weapon switch"):
		return false
	turn = InputEventMouseMotion.new()
	turn.screen_relative = Vector2(-160, 0)
	Input.parse_input_event(turn)
	Input.flush_buffered_events()
	print("DUEL_FREEZE role=", slot, " epoch=", epoch, " locked=1 turn=1 remote_switch=1")
	return true


func _play_round(round_no: int) -> bool:
	if not await _wait_for(func(): return _live(round_no), "start of round %d" % round_no):
		return false
	var score: Array = [maxi(0, round_no - 2), mini(1, round_no - 1)]
	if not _check(_fresh_round(score), "round %d did not reset both players" % round_no):
		return false
	var winner := 1 if round_no == 1 else 0
	var other := 1 - slot
	var side_key := KEY_D if slot == 0 else KEY_A
	var use_rifle := round_no % 2 == 0
	var health_after_hit := 60 if use_rifle else 66
	_tap_key(KEY_1 if use_rifle else KEY_2)
	await _ticks(34)
	_click()  # At spawn the D/01 mid screen blocks the other player.
	await _ticks(24)
	var ammo_ok: bool = game.local_player.rounds[1] == 29 if use_rifle else game.local_player.rounds[0] == 12
	if not _check(ammo_ok and _state().hp == [100, 100], "spawn cover or opening shot failed"):
		return false
	# Strafe into the same clear lane on both machines. Inputs go through _input,
	# built-in prediction, ENet, host raycasts, and the ordinary snapshot path.
	_key(side_key, true)
	if not await _wait_for(func(): return game.local_player.position.x >= 4.53, "local strafe"):
		return false
	_key(side_key, false)
	if not await _wait_for(func(): return game.remote_player.position.x > 4.45 and game.local_player.accuracy_speed < 0.01, "remote movement"):
		return false
	if round_no == 1:
		if not await _wait_for(_opponent_step_audible, "opponent step at the running player's position"):
			return false
		print("DUEL_SPATIAL_STEP role=", slot, " remote_3d=1")
	var attempt := 0
	while int(_state().hp[other]) == 100 and attempt < 12:
		_aim_at_opponent()
		_click()
		await _ticks(36)
		attempt += 1
	if not await _wait_for(func(): return int(_state().hp[slot]) < 100, "reciprocal body hit"):
		return false
	if not _check(_state().hp == [health_after_hit, health_after_hit] and
		game.hud._health_label.text == "生命  %d" % health_after_hit, "wrong first-hit damage or health HUD"):
		return false
	_tap_key(KEY_F2)
	await _ticks(12)
	if not _check(game.local_player.position.x > 4.45 and int(_state().hp[slot]) == health_after_hit, "F2 refilled health or teleported a player"):
		return false
	if slot == winner:
		# Allow the other process to verify both hits before the knockout.
		await _ticks(48)
		for shot in 2:
			_aim_at_opponent(1.62 if round_no == 2 else 1.05)
			_click()
			await _ticks(36)
			if _state().phase != "live":
				break
	if not await _wait_for(func(): return _state().phase in ["intermission", "finished"], "round result"):
		return false
	score[winner] += 1
	var result := _state()
	if not _check(result.score == score and result.winner == winner and int(result.hp[1 - winner]) == 0,
			"wrong authoritative round result"):
		return false
	if not _check(result.kills.size() == 1 and result.kills[0].slot == winner, "wrong killer in snapshot"):
		return false
	if round_no == 2:
		var kill: Dictionary = result.kills[0]
		if not _check(kill.weapon == game.local_player.RIFLE and kill.hitgroup == game.local_player.HIT_HEAD
				and kill.damage == 100, "missing authoritative rifle headshot"):
			return false
		if slot == 1:
			if not await _wait_for(func(): return last_headshot.get("epoch", -1) == result.epoch, "reliable headshot event"):
				return false
			if not _check(last_headshot.slot == winner and last_headshot.damage == 100, "reliable shot data disagrees with snapshot"):
				return false
		print("DUEL_HEADSHOT role=", slot, " killer=", kill.slot, " hitgroup=", kill.hitgroup, " damage=", kill.damage)
	var final_round := round_no == 6
	if not _check(result.phase == ("finished" if final_round else "intermission"), "unexpected round phase"):
		return false
	var score_text := "我方  %d    —    %d  对手" % [score[slot], score[other]]
	if not _check(game.hud._score_label.text == score_text and game.hud._round_result.is_visible_in_tree(),
			"wrong score or missing result on HUD"):
		return false
	_click()
	await _ticks(12)
	if not _check(_state().hp == result.hp and _state().score == score, "post-knockout damage or duplicate score"):
		return false
	print("DUEL_ROUND role=", slot, " round=", round_no, " score=", score, " hp=", result.hp)
	return true


func _state() -> Dictionary:
	return game.duel.state()


func _live(round_no: int) -> bool:
	var state := _state()
	return state.phase == "live" and state.round == round_no and is_instance_valid(game.remote_player)


func _opponent_step_audible() -> bool:
	for voice: AudioStreamPlayer3D in game._opponent_audio:
		var index: int = game.MOTION_SOUNDS.find(voice.stream)
		if index >= 0 and index < game.LAND_SOUND and voice.global_position.x > 1.5:
			return true
	return false


func _in_range() -> bool:
	return not is_instance_valid(game.remote_player) and not get_nodes_in_group("practice_target").is_empty()


func _press_button(caption: String) -> bool:
	for button in game.hud.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return _check(false, "missing active menu button " + caption)


func _fresh_round(score: Array) -> bool:
	var spawn_z := 14.5 if slot == 0 else -14.5
	var state := _state()
	return (get_nodes_in_group("practice_target").is_empty() and game.world.get_script().get_global_name() == &"DuelWorld"
		and state.score == score and state.hp == [100, 100] and game.active_play
		and absf(game.local_player.position.z - spawn_z) < 0.05 and absf(game.local_player.position.x) < 0.05
		and absf(game.remote_player.position.z + spawn_z) < 0.05 and game.local_player.rounds[0] == 13)


func _aim_at_opponent(height: float = 1.05) -> void:
	var delta: Vector3 = game.remote_player.position + Vector3.UP * height - game.local_player.eye_position()
	var desired := Vector2(atan2(-delta.x, -delta.z), atan2(delta.y, Vector2(delta.x, delta.z).length()))
	var change := Vector2(wrapf(desired.x - game.aim.x, -PI, PI), desired.y - game.aim.y)
	var event := InputEventMouseMotion.new()
	event.screen_relative = -change / deg_to_rad(0.022)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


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


func _click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _wait_for(predicate: Callable, context: String) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return _check(false, "timed out waiting for " + context)
		await physics_frame
	return true


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("DUEL_NETWORK_CHECK FAIL role=%d: %s, state=%s local=%s" % [
			slot, message, _state(), game.local_player.position])
		quit(1)
	return ok
