extends SceneTree
## Four independent instances test multi-player free-side LAN gameplay over ENet UDP.
## Covers: legacy protocol rejection, asymmetric 2v1 side selection, distinct spawns,
## warmup, friendly fire OFF, partial elimination + live teammate spectating, mid-round
## late joiner spectating & next-round spawn, M-key mid-match side switch (2v1 -> 2v2),
## mid-match player leave (2v2 -> 1v2), match finish (1:5), rematch, and host departure.

var game: Node
var role := ""
var port: int
var probe_joined := false
var reload_events := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			role = argument.trim_prefix("--role=")
		elif argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	game = load("res://main.tscn").instantiate()
	game._smoke = "--mp-network-check"
	root.add_child(game)
	await physics_frame
	if not _check(_in_range(), "started outside the practice range"):
		return
	if role == "host" and not await _check_pistol_input_gaps():
		return
	if not _press_button("对战与陪练"):
		return
	game.hud._port.value = port
	game.link.shot_received.connect(func(event: Dictionary):
		if event.get("utility_event") == "weapon_action":
			var id := int(event["peer_id"])
			if not reload_events.has(id):
				reload_events[id] = []
			reload_events[id].append(int(event["cue"])))

	match role:
		"host":
			await _run_host()
		"guest1":
			await _run_guest1()
		"guest2":
			await _run_guest2()
		"late":
			await _run_late()
		_:
			_check(false, "unknown role " + role)


func _run_host() -> void:
	game.hud._nickname.text = "房主A"
	if not _press_button("开房"):
		return
	if not _check(game.link.active and game.link.in_room and game.duel.mode == "team" and game.duel.phase == "waiting",
			"failed to open multiplayer room"):
		return
	if not _check(game.hud._start_match_button.disabled, "start button enabled with 0v0"):
		return
	if not _press_button("加入 A 阵营"):
		return
	if not _check(game.duel.team_count(0) == 1 and game.hud._start_match_button.disabled,
			"host join Team A failed or start enabled with 1v0"):
		return
	print("DUEL_LISTENING port=", port)

	# Wait for asymmetric 2v1 (host + guest2 on A, guest1 on B).
	if not await _wait_for(func(): return game.duel.team_count(0) == 2 and game.duel.team_count(1) == 1,
			"2v1 lobby teams", 12000):
		return
	var g2_id := _peer_by_name("橙方A2")
	var g1_id := _peer_by_name("蓝方B1")
	if not _check(g2_id > 0 and g1_id > 0, "missing expected guest nicknames"):
		return
	var g2_fighter: Node3D = game.remote_fighters[g2_id]
	if not _check(game.local_player.position.distance_to(g2_fighter.position) >= 1.2,
			"Team A players overlapped at spawn"):
		return
	if not _check(not game.hud._start_match_button.disabled and "2 vs 1" in game.hud._start_match_button.text,
			"start button missing 2 vs 1 label"):
		return
	if not _press_button(game.hud._start_match_button.text):
		return
	if not await _wait_for(func(): return game.duel.phase == "freeze" and game.duel.round_number == 1, "round 1 freeze"):
		return
	if not await _check_network_freeze():
		return
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 1, "round 1 live"):
		return
	print("DUEL_JOINED role=host teams=2v1")

	# Friendly fire OFF check: shoot teammate guest2 at point-blank spawn!
	g2_fighter = game.remote_fighters[g2_id]
	_aim_at(g2_fighter, 1.05)
	_click()
	await _ticks(24)
	if not _check(int(game.duel.player_info(g2_id).get("hp", 0)) == 100, "friendly fire damaged teammate"):
		return
	print("DUEL_FRIENDLY_FIRE_OFF verified=1")
	_tap_key(KEY_R)
	await _ticks(340)
	if not _check(game._mechanism.stream == game.WeaponAudio.RELOAD[game.Fighter.RIFLE][2],
			"host did not rack the AK"):
		return
	if not await _wait_for(func(): return _heard_reload(g2_id), "guest reload on host", 3500):
		return
	print("DUEL_RELOAD host=local guest2=spatial")

	# Move to clear east lane so guest1 kills host while guest2 stays alive.
	if not await _strafe_to_lane(KEY_D):
		return
	if not await _wait_for(func(): return not game.local_player.alive, "host eliminated by guest1", 12000):
		return
	# Round MUST remain live because teammate guest2 is still alive!
	if not _check(game.duel.phase == "live", "round ended while teammate was still alive"):
		return
	if not await _wait_for(func(): return game._is_spectating() and game._spectate_id == g2_id and "橙方A2" in game.hud._spec_label.text,
			"dead host did not spectate living teammate guest2", 2000):
		return
	print("DUEL_SPECTATE role=host watching=橙方A2 round_still_live=1")

	# Wait for Round 1 to finish (guest2 kills guest1 after late joiner enters).
	if not await _wait_for(func(): return game.duel.phase == "intermission", "round 1 intermission", 15000):
		return
	if not _check(game.duel.score == [1, 0] and game.duel.winner == 0, "Team A did not win round 1"):
		return

	# Round 2: after guest2 switched to Team B and late joined Team A -> 2 vs 2!
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 2, "round 2 live", 12000):
		return
	if not _check(game.duel.team_count(0) == 2 and game.duel.team_count(1) == 2,
			"round 2 did not become 2v2 after late join and side swap"):
		return
	# Verify guest2's avatar updated to Team B color!
	var g2_avatar_color: Color = game.remote_fighters[g2_id].avatar_color
	if not _check(g2_avatar_color.is_equal_approx(game.DuelMatch.team_color(1)), "guest2 avatar color did not update to Team B"):
		return
	print("DUEL_DYNAMIC_TEAMS round=2 teams=2v2 swap_color=1")

	# Wait for late joiner to leave mid-round -> match MUST continue smoothly as 1 vs 2!
	if not await _wait_for(func(): return game.duel.players.size() == 3, "late player mid-match leave", 10000):
		return
	if not _check(game.duel.phase == "live" and game.duel.team_count(0) == 1 and game.duel.team_count(1) == 2,
			"mid-match departure aborted round instead of continuing 1v2"):
		return
	print("DUEL_MIDMATCH_LEAVE survived=1 teams=1v2")

	# Play out Rounds 2..6 (Team B wins 5 straight -> 1:5 finished).
	for round_no in range(2, 7):
		if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == round_no,
				"round %d live" % round_no, 12000):
			return
		if not await _strafe_to_lane(KEY_D):
			return
		if not await _wait_for(func(): return game.duel.phase in ["intermission", "finished"],
				"round %d finish" % round_no, 12000):
			return
		print("DUEL_ROUND role=host round=", round_no, " score=", game.duel.score, " phase=", game.duel.phase)

	if not _check(game.duel.phase == "finished" and game.duel.score == [1, 5] and game.duel.winner == 1,
			"expected 1:5 Team B victory"):
		return
	await _ticks(24)
	_tap_key(KEY_ESCAPE)
	await _ticks(12)
	if not _press_button("再来一局"):
		return
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 1 and game.duel.score == [0, 0],
			"rematch round 1 live", 12000):
		return
	if not _check(int(game.duel.player_info(1).get("kills", -1)) == 0 and int(game.duel.player_info(1).get("deaths", -1)) == 0,
			"rematch did not reset K/D"):
		return
	await _ticks(36)
	_tap_key(KEY_ESCAPE)
	await _ticks(6)
	if not _press_button("离开房间"):
		return
	if not await _wait_for(func(): return not game.link.active and _in_range(), "host departure"):
		return
	print("DUEL_NETWORK_CHECK PASS role=host final=1:5 rematch=1 dynamic_teams=2v1->2v2->1v2")
	quit(0)


func _run_guest1() -> void:
	game.hud._address.text = "127.0.0.1"
	game.hud._nickname.text = "蓝方B1"
	for protocol in [6, 7]:
		if not await _check_previous_protocol(protocol):
			return
	if not _press_button("加入"):
		return
	if not await _wait_for(func(): return game.link.in_room and game.duel.phase == "waiting", "guest1 room join"):
		return
	if not _check(not game.hud._start_match_button.is_visible_in_tree(), "guest should not see start match button"):
		return
	if not _press_button("加入 B 阵营"):
		return
	if not await _wait_for(func(): return game.duel.phase == "freeze" and game.duel.round_number == 1, "round 1 freeze", 12000):
		return
	if not await _check_network_freeze():
		return
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 1, "round 1 live"):
		return
	if not _check(game.local_player.primary_weapon == game.local_player.M4A1S and game.local_player.weapon == game.local_player.M4A1S,
			"Team B guest1 did not spawn with default M4A1-S"):
		return
	print("DUEL_JOINED role=guest1 team=B weapon=M4A1S")

	# Round 1: strafe into east lane (from B spawn facing +Z, KEY_A moves +X!).
	if not await _strafe_to_lane(KEY_A):
		return
	# Wait for host to reach east lane, then kill host (leave guest2 alive!).
	if not await _wait_for(func(): return game.remote_fighters.has(1) and game.remote_fighters[1].position.x > 4.45,
			"host in east lane", 12000):
		return
	var host_fighter: Node3D = game.remote_fighters[1]
	var g2_id := _peer_by_name("橙方A2")
	if not _check(reload_events.get(1, []) == [0, 1, 2] and reload_events.get(g2_id, []) == [0, 1, 2],
			"missing, duplicated or reordered host/guest reload cues on third peer"):
		return
	print("DUEL_RELOAD guest1=received host=3 guest2=3")
	for _attempt in 10:
		if not bool(game.duel.player_info(1).get("alive", true)):
			break
		_aim_at(host_fighter, 1.62)
		_click()
		await _ticks(36)
	if not await _wait_for(func(): return not bool(game.duel.player_info(1).get("alive", true)), "host headshot KO"):
		return
	# Now wait for guest2 to eliminate guest1 to end Round 1.
	if not await _wait_for(func(): return game.duel.phase == "intermission", "round 1 end", 15000):
		return

	# Rounds 2..6: Team B eliminates solo host in east lane to reach 1:5!
	for round_no in range(2, 7):
		if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == round_no,
				"round %d live" % round_no, 12000):
			return
		if not await _strafe_to_lane(KEY_A):
			return
		if not await _wait_for(func(): return game.remote_fighters.has(1) and game.remote_fighters[1].position.x > 4.45,
				"host in lane r%d" % round_no, 12000):
			return
		host_fighter = game.remote_fighters[1]
		for _attempt in 10:
			if game.duel.phase != "live":
				break
			_aim_at(host_fighter, 1.62)
			_click()
			await _ticks(36)
		if not await _wait_for(func(): return game.duel.phase in ["intermission", "finished"], "round %d end" % round_no, 12000):
			return

	if not _check(game.duel.phase == "finished" and game.duel.score == [1, 5], "guest1 final score mismatch"):
		return
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 1 and game.duel.score == [0, 0],
			"guest1 rematch", 12000):
		return
	if not await _wait_for(func(): return not game.link.active and _in_range(), "guest1 host departure", 12000):
		return
	print("DUEL_NETWORK_CHECK PASS role=guest1 final=1:5 rematch=1")
	quit(0)


func _run_guest2() -> void:
	game.hud._address.text = "127.0.0.1"
	game.hud._nickname.text = "橙方A2"
	if not _press_button("加入"):
		return
	if not await _wait_for(func(): return game.link.in_room and game.duel.phase == "waiting", "guest2 room join"):
		return
	if not _press_button("加入 A 阵营"):
		return
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 1, "round 1 live", 12000):
		return
	if not _check(game.local_player.primary_weapon == game.local_player.RIFLE and game.local_player.weapon == game.local_player.RIFLE,
			"Team A guest2 did not spawn with default AK-47"):
		return
	print("DUEL_JOINED role=guest2 team=A weapon=AK47")
	_aim_at(game.remote_fighters[1], 1.05)
	_click()
	await _ticks(24)
	_tap_key(KEY_R)
	await _ticks(340)
	if not _check(game._mechanism.stream == game.WeaponAudio.RELOAD[game.Fighter.RIFLE][2]
			and not reload_events.has(game.link.local_id) and reload_events.get(1, []) == [0, 1, 2]
			and _heard_reload(1), "predicted reload echoed or nearby host reload missing"):
		return
	print("DUEL_RELOAD guest2=predicted echo=0 host=spatial")

	# Wait until host is dead AND late player has joined mid-round into Team A!
	if not await _wait_for(func():
			return (not bool(game.duel.player_info(1).get("alive", true))
				and game.duel.players.size() == 4
				and game.duel.team_count(0) == 3),
			"host dead & late joined mid-round", 16000):
		return
	if not await _strafe_to_lane(KEY_D):
		return
	var g1_id := _peer_by_name("蓝方B1")
	var g1_fighter: Node3D = game.remote_fighters[g1_id]
	for _attempt in 10:
		if game.duel.phase != "live":
			break
		_aim_at(g1_fighter, 1.62)
		_click()
		await _ticks(36)
	if not await _wait_for(func(): return game.duel.phase == "intermission", "guest2 won round 1", 12000):
		return

	# Use M quick-select modal + hotkey 2 to switch from Team A to Team B!
	_tap_key(KEY_M)
	await _ticks(4)
	if not _check(game.hud.is_team_modal_open(), "M key did not open quick team modal"):
		return
	_tap_key(KEY_2)
	await _ticks(8)
	if not await _wait_for(func(): return int(game.duel.player_info(game.link.local_id).get("team", -1)) == 1,
			"guest2 switch to Team B via M+2"):
		return
	print("DUEL_SIDE_SWITCH role=guest2 via=M+2 new_team=B")

	# Wait for Round 2..6 + rematch + host departure.
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 2, "guest2 round 2 live", 12000):
		return
	if not _check(game.local_player.position.z < -10.0, "guest2 did not spawn on Team B side after side switch"):
		return
	if not _check(game.local_player.primary_weapon == game.local_player.M4A1S and game.local_player.weapon == game.local_player.M4A1S,
			"guest2 did not switch default primary to M4A1-S after changing to Team B"):
		return
	if not await _wait_for(func(): return game.duel.phase == "finished" and game.duel.score == [1, 5], "guest2 match finish", 30000):
		return
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 1 and game.duel.score == [0, 0],
			"guest2 rematch", 12000):
		return
	if not await _wait_for(func(): return not game.link.active and _in_range(), "guest2 host departure", 12000):
		return
	print("DUEL_NETWORK_CHECK PASS role=guest2 side_switch=1 rematch=1")
	quit(0)


func _run_late() -> void:
	game.hud._address.text = "127.0.0.1"
	game.hud._nickname.text = "迟到者"
	if not _press_button("加入"):
		return
	if not await _wait_for(func(): return game.link.in_room and game.duel.phase == "live" and game.duel.round_number == 1,
			"late join during live round 1", 12000):
		return
	if not _press_button("加入 A 阵营"):
		return
	if not await _wait_for(func(): return int(game.duel.player_info(game.link.local_id).get("team", -1)) == 0,
			"late assigned to Team A"):
		return
	# Joined during live round -> must sit out Round 1 as dead/spectator!
	if not _check(not game.local_player.alive and game._is_spectating(),
			"mid-round late joiner should spectate until next round"):
		return
	print("DUEL_LATE_JOIN mid_round_spec=1")

	# Round 2 -> must spawn ALIVE on Team A!
	if not await _wait_for(func(): return game.duel.phase == "live" and game.duel.round_number == 2, "late round 2 live", 15000):
		return
	if not _check(game.local_player.alive and game.local_player.position.z > 10.0,
			"late joiner did not spawn alive on Team A in round 2"):
		return
	await _ticks(24)
	# Leave mid-round to verify remaining 3 players keep playing cleanly!
	_tap_key(KEY_ESCAPE)
	await _ticks(4)
	if not _press_button("离开房间"):
		return
	if not await _wait_for(func(): return not game.link.active and _in_range(), "late return to practice"):
		return
	print("DUEL_NETWORK_CHECK PASS role=late mid_join=1 next_round_spawn=1 mid_leave=1")
	quit(0)


func _heard_reload(pid: int) -> bool:
	var heard := []
	for v: AudioStreamPlayer3D in game._opponent_audio:
		if v.get_meta("emitter", 0) == pid:
			heard.append(game.WeaponAudio.RELOAD[game.Fighter.RIFLE].find(v.stream))
	heard.sort()
	return heard == [0, 1, 2]


func _peer_by_name(target_name: String) -> int:
	for pid: int in game.duel.players.keys():
		if str(game.duel.players[pid].get("name", "")) == target_name:
			return pid
	return 0


func _face_yaw(target_yaw: float) -> void:
	var change := Vector2(wrapf(target_yaw - game.aim.x, -PI, PI), -game.aim.y)
	var event := InputEventMouseMotion.new()
	event.screen_relative = -change / deg_to_rad(0.022)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _strafe_to_lane(side_key: Key) -> bool:
	_face_yaw(0.0 if side_key == KEY_D else PI)
	await _ticks(2)
	_key(side_key, true)
	var ok := await _wait_for(func(): return game.local_player.position.x >= 4.53, "strafe to east lane", 8000)
	_key(side_key, false)
	if not ok:
		return false
	return await _wait_for(func(): return game.local_player.accuracy_speed < 0.05, "counter-strafe settle", 4000)


func _check_previous_protocol(protocol: int) -> bool:
	var api: SceneMultiplayer = game.multiplayer
	var send_legacy := func(id: int) -> void:
		api.send_auth(id, ("Angleline/MP/%d|旧版玩家" % protocol).to_utf8_buffer())
	var mark_joined := func() -> void: probe_joined = true
	var real_check := api.auth_callback
	api.peer_authenticating.disconnect(game.link._send_protocol)
	api.peer_authenticating.connect(send_legacy)
	api.auth_callback = func(id: int, _data: PackedByteArray) -> void: api.complete_auth(id)
	game.link.room_opened.connect(mark_joined)
	if not _press_button("加入") or not _check(game.link.active, "legacy probe did not connect"):
		return false
	if not await _wait_for(func(): return not game.link.active or probe_joined, "previous protocol rejection"):
		return false
	api.peer_authenticating.disconnect(send_legacy)
	api.peer_authenticating.connect(game.link._send_protocol)
	api.auth_callback = real_check
	game.link.room_opened.disconnect(mark_joined)
	if not _check(not probe_joined and _in_range(), "host admitted MP/%d" % protocol):
		return false
	print("DUEL_PROTOCOL_CHECK PASS incompatible=MP/", protocol, " game_started=0")
	return true


func _check_pistol_input_gaps() -> bool:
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


func _check_network_freeze() -> bool:
	var start: Vector3 = game.local_player.position
	var yaw: float = game.aim.x
	_tap_key(KEY_3)
	var turn := InputEventMouseMotion.new()
	turn.screen_relative = Vector2(140, 0)
	Input.parse_input_event(turn)
	Input.flush_buffered_events()
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	for _tick in 48:
		_click()
		await physics_frame
		if not _check(game.duel.phase == "freeze" and game.local_player.shots == 0 and
				Vector2(game.local_player.position.x, game.local_player.position.z).distance_to(Vector2(start.x, start.z)) < 0.001 and
				game.local_player.position.y <= start.y + 0.001, "frozen input moved, jumped or attacked"):
			return false
	_key(KEY_W, false)
	_key(KEY_SPACE, false)
	if not _check(game.local_player.weapon == game.local_player.KNIFE
			and absf(wrapf(game.local_player.yaw - yaw, -PI, PI)) > 0.02, "freeze blocked turning or weapon switch"):
		return false
	_tap_key(KEY_1)
	turn = InputEventMouseMotion.new()
	turn.screen_relative = Vector2(-140, 0)
	Input.parse_input_event(turn)
	Input.flush_buffered_events()
	return true


func _in_range() -> bool:
	return game.remote_fighters.is_empty() and not is_instance_valid(game.remote_player) and not get_nodes_in_group("practice_target").is_empty()


func _press_button(caption: String) -> bool:
	for button in game.hud.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return _check(false, "missing active menu button " + caption)


func _aim_at(target: Node3D, height: float = 1.05) -> void:
	var delta: Vector3 = target.position + Vector3.UP * height - game.local_player.eye_position()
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


func _wait_for(predicate: Callable, context: String, timeout_ms: int = 8000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return _check(false, "timed out waiting for " + context)
		await physics_frame
	return true


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("DUEL_NETWORK_CHECK FAIL role=%s: %s, phase=%s round=%d score=%s players=%d local=%s" % [
			role, message, game.duel.phase, game.duel.round_number, game.duel.score, game.duel.players.size(), game.local_player.position])
		quit(1)
	return ok
