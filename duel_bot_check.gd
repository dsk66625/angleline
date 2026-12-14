extends SceneTree
## godot --headless --path . --fixed-fps 128 --script res://duel_bot_check.gd

const Main = preload("res://main.gd")
const Arena = preload("res://duel_world.gd")
const Fighter = preload("res://fighter.gd")
const Bot = preload("res://duel_bot.gd")
const DT := 1.0 / 128.0

var game: Main
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if not ok and message not in errors:
		errors.append(message)
		push_error(message)

func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	# Run the regular simulation once per physics frame, between the LOS and shot samples.
	game.set_physics_process(false)
	await physics_frame
	var hud := game.hud
	_expect(hud.bot_difficulty.selected == 1, "Default difficulty must be standard")
	for level in 3:
		hud._duel_tab.pressed.emit()
		_expect(hud.bot_start.is_visible_in_tree() and not hud.bot_start.disabled, "Missing enabled start button")
		_expect(hud.bot_difficulty.get_item_text(level) == ["入门", "标准", "困难"][level], "Wrong difficulty label")
		hud.bot_difficulty.select(level)
		hud.bot_start.pressed.emit()
		_expect(game.bot != null and game.world is Arena and game.active_play, "Menu failed to enter D/01")
		_expect(_offline(), "Bot opened a network peer")
		if game.bot == null or game.remote_player == null:
			break
		_expect(game.bot.difficulty == level, "Menu did not apply the selected difficulty")
		await _check_pause()
		await _wait_for_live()
		var rounds_to_play := 5 if level == 2 else 1
		var routes := []
		for index in rounds_to_play:
			routes.append(game.bot.route_index)
			if not await _live_round(level):
				break
			_expect(game.duel.score == [0, index + 1], "KO score is wrong")
			if index + 1 < rounds_to_play:
				await _next_round()
		if level == 2:
			for route in 4:
				_expect(route in routes, "Full match missed route %d" % route)
			_expect(game.duel.phase == "finished" and game.duel.score == [0, 5], "First-to-five match did not finish")
			if game.duel.phase == "finished":
				await _check_frozen(32)
				_open_menu()
				_expect(hud.bot_rematch.is_visible_in_tree() and not hud.bot_rematch.disabled, "No rematch in finish menu")
				hud.bot_rematch.pressed.emit()
				_expect(game.duel.round_number == 1 and game.duel.score == [0, 0] and game.duel.hp == [100, 100], "Rematch failed to reset scores and HP")
				_expect(game.active_play and game.world is Arena and _offline(), "Rematch did not return to local duel")
				await _wait_for_live()
				await _player_attack()
		_open_menu()
		_expect(hud.bot_stop.is_visible_in_tree() and not hud.bot_stop.disabled, "Esc menu missing exit training button")
		hud.bot_stop.pressed.emit()
		await physics_frame
		_expect(game.bot == null and game.remote_player == null and game.world.get_script() == Main.Arena and game.duel.phase == "offline", "Exit did not restore range")
		_expect(game._opponent_audio.is_empty() and _offline() and game.local_player.global_position.distance_to(Main.SPAWN[0]) < 0.1, "Exit left opponent sound, network or spawn state")
	if errors.is_empty():
		await _check_patrols()
		_check_mode_switch()
	print("DUEL_BOT_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _offline() -> bool:
	return not game.link.active and not game.link.remote_ready and game.link._peer == null and not (game.multiplayer.multiplayer_peer is ENetMultiplayerPeer)

func _check_mode_switch() -> void:
	var probe := PacketPeerUDP.new()
	var result := probe.bind(0, "127.0.0.1")
	_expect(result == OK, "Could not allocate a port for the mode switch check")
	if result != OK:
		return
	var port := probe.get_local_port()
	probe.close()
	game.hud.host_requested.emit(port)
	_expect(game.link.active and game.link.is_host and not game.hud._bot_section.visible, "Leaving training did not restore LAN hosting")
	game.hud.bot_requested.emit(1)
	_expect(game.bot == null and game.link.active, "Training replaced an active LAN room")
	game.hud.leave_requested.emit()
	_expect(_offline() and game.hud._bot_section.visible, "Leaving the LAN room did not restore training")
	game.hud.bot_requested.emit(1)
	game.hud.host_requested.emit(port)
	game.hud.join_requested.emit("127.0.0.1", port)
	_expect(game.bot != null and _offline(), "LAN hosting or joining replaced an active training match")
	game.hud.bot_exit_requested.emit()
	print("BOT_MODE_SWITCH training_to_lan_to_training=true")

func _esc() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	game._input(key)

func _open_menu() -> void:
	if game.active_play:
		_esc()

func _tick() -> void:
	await physics_frame
	game._physics_process(DT)

func _check_pause() -> void:
	_open_menu()
	_expect(not game.active_play and game.hud.bot_stop.is_visible_in_tree() and "单人 AI 陪练" in game.hud._bot_title.text, "Esc failed to display active bot mode")
	var state := game.duel.state()
	await _check_frozen(32)
	_expect(game.duel.state() == state, "Esc pause changed match state")
	_esc()
	_expect(game.active_play, "Esc failed to resume")

func _check_patrols() -> void:
	game._start_bot_duel(1)
	await _wait_for_live()
	# The floor occludes this stationary fixture. Every route must cross the map
	# without interrupting the navigation test to fight at an early sightline.
	game.local_player.position = Vector3(0, -9, 0)
	var actor := game.remote_player
	for route in Bot.ROUTES.size():
		actor.respawn(Arena.SPAWNS[1], Arena.SPAWN_YAW[1])
		game.bot.begin_round(route + 1)
		var crossed := false
		var cleared_duct := false
		var landed_on_deck := false
		var ticks := 0
		while ticks < 128 * 20:
			await physics_frame
			actor.step(game.bot.command(actor, game.local_player, DT), DT)
			ticks += 1
			var p := actor.position
			if p.x > 9.5 and absf(p.z + 6.8) < 0.5 and actor.eye < Fighter.STAND_EYE:
				cleared_duct = true
			if p.x < -9.5 and p.z > -4.8 and p.z < -0.2 and actor.grounded and p.y > 1.0:
				landed_on_deck = true
			if p.distance_to(Arena.SPAWNS[0]) < 0.35:
				crossed = true
				break
		_expect(crossed and actor.shots == 0, "Blocked patrol or blind fire on route %d" % route)
		if route == 1:
			_expect(cleared_duct, "Low corridor skipped the crouch duct")
		if route == 2:
			_expect(landed_on_deck, "Ramp route missed the deck beyond the gap")
		print("BOT_PATROL route=%d crossed=%s ticks=%d duct=%s far_deck=%s" % [
			route, crossed, ticks, cleared_duct, landed_on_deck])
	await _check_sidearm_and_reload()
	game._stop_bot_duel()

func _check_sidearm_and_reload() -> void:
	var actor := game.remote_player
	var primary := actor.primary_weapon
	_expect(primary == Fighter.M4A1S, "CT/B solo bot must default to M4A1-S")
	actor.respawn(Arena.SPAWNS[1], Arena.SPAWN_YAW[1])
	game.bot.begin_round(1)
	actor.rounds[primary] = 6
	game.local_player.respawn(Vector3(0, 0.02, -16.2), 0.0)
	await physics_frame
	var exposed := game.bot.command(actor, game.local_player, DT)
	_expect(not exposed.reload and not exposed.fire, "Bot treated its blind side as safe cover")
	game.local_player.respawn(Arena.SPAWNS[0], Arena.SPAWN_YAW[0])
	await physics_frame
	var covered := game.bot.command(actor, game.local_player, DT)
	_expect(covered.reload and not covered.fire, "Low magazine did not trigger a covered reload")
	# Stage a nearly empty magazine and a nearby exposed player. Only Fighter.step
	# may change the weapon, ammo and reload clock after this setup.
	actor.rounds[primary] = 1
	game.local_player.respawn(Vector3(0, 0.02, -10.5), 0.0)
	for tick in 256:
		await physics_frame
		actor.step(game.bot.command(actor, game.local_player, DT), DT)
		if actor.rounds[Fighter.PISTOL] < Fighter.CAPACITY[Fighter.PISTOL]:
			break
	_expect(actor.rounds[primary] == 0 and actor.weapon == Fighter.PISTOL and actor.shots >= 2,
		"Bot did not switch to the pistol and fire after emptying the rifle up close")
	var sidearm_ammo := actor.rounds[Fighter.PISTOL]
	game.local_player.position = Vector3(0, -9, 0)
	var prior_shots := actor.shots
	var ticks := 0
	while ticks < 512 and actor.rounds[primary] == 0:
		await physics_frame
		actor.step(game.bot.command(actor, game.local_player, DT), DT)
		ticks += 1
	_expect(actor.weapon == primary and actor.rounds[primary] == Fighter.CAPACITY[primary]
		and ticks >= ceili(Fighter.RELOAD_DURATION[primary] / DT), "Incorrect rifle reload behind cover")
	_expect(actor.shots == prior_shots, "Bot kept firing after losing sight")
	print("BOT_EQUIPMENT primary=", primary, " pistol_ammo=", sidearm_ammo, " rifle_ammo=", actor.rounds[primary],
		" reload_ticks=", ticks, " hidden_shots=", actor.shots - prior_shots)

func _visible() -> bool:
	var actor := game.remote_player
	var player := game.local_player
	var space := game.get_world_3d().direct_space_state
	for target in [player.eye_position(), player.global_position.lerp(player.eye_position(), 0.72)]:
		var ray := PhysicsRayQueryParameters3D.create(actor.eye_position(), target, 1)
		if space.intersect_ray(ray).is_empty():
			return true
	return false

func _live_round(level: int) -> bool:
	var actor := game.remote_player
	var start: Vector3 = Arena.SPAWNS[1]
	var round_no := game.duel.round_number
	var route := game.bot.route_index
	var blocked := 0
	var fired := 0
	var hits := 0
	var heard_steps := false
	var peak := 0.0
	var first_speed := -1.0
	var departure := 0.0
	var consecutive_visible := 0
	for i in 128 * 35:
		if game.duel.phase != "live":
			break
		await physics_frame
		var los := _visible()
		if i == 0:
			_expect(not los, "Spawn screen must block both sightlines")
		var old_shots := actor.shots
		var old_hp: int = game.duel.hp[0]
		game._physics_process(DT)
		if game._step_next[1] > 0:
			heard_steps = true
		if los:
			consecutive_visible += 1
		else:
			consecutive_visible = 0
			blocked += 1
		if i < 320:
			departure = maxf(departure, start.distance_to(actor.global_position))
		if fired == 0:
			peak = maxf(peak, actor.accuracy_speed)
		if actor.shots > old_shots:
			_expect(los, "Bot fired through cover")
			_expect(consecutive_visible * DT + DT >= float(Bot.REACTION[level]), "Bot fired before its reaction delay")
			if fired == 0:
				first_speed = actor.accuracy_speed / Fighter.UNIT
			fired += 1
			var limit := float(Fighter.RUN_SPEED[actor.weapon]) * Fighter.UNIT * Fighter.ACCURATE_SPEED_RATIO
			_expect(actor.grounded and actor.accuracy_speed <= limit + Fighter.SPEED_ROUNDOFF and actor.last_fire == 0.0, "Shot outside counter-strafe accuracy window")
		if game.duel.hp[0] < old_hp:
			hits += 1
			_expect(actor.shots > old_shots, "HP changed without a real shot")
			_expect(game.hud._damage_edge.visible, "Bot hit did not trigger the damage flash")
	_expect(departure > 4.5, "Route %d failed to leave spawn cover in 2.5 s" % route)
	_expect(heard_steps, "Bot did not produce spatial footsteps")
	_expect(blocked > 0, "Round did not exercise an obstructed sightline")
	_expect(peak > Fighter.RUN_SPEED[actor.primary_weapon] * Fighter.UNIT * Fighter.ACCURATE_SPEED_RATIO and first_speed >= 0, "Bot did not run, then brake before firing")
	_expect(fired >= hits and hits > 0 and game.duel.hp[0] == 0, "Route %d failed to defeat player from spawn" % route)
	_expect(game.hud._killfeed.visible and game.hud._kill_label.text.begins_with("对手"), "Missing bot kill feed")
	print("BOT_ROUND level=%d round=%d route=%d departure_2.5s=%.2fm blocked=%d shots=%d hits=%d first_shot=%.1fu/s phase=%s" % [level, round_no, route, departure, blocked, fired, hits, first_speed, game.duel.phase])
	return game.duel.phase in ["intermission", "finished"]

func _check_frozen(ticks: int) -> void:
	var actor := game.remote_player
	var state := actor.state()
	for i in ticks:
		await _tick()
		_expect(actor.state() == state, "Bot moved, turned or fired during a locked phase or pause")

func _next_round() -> void:
	_expect(game.duel.phase == "intermission", "KO must enter intermission")
	var previous := game.duel.round_number
	await _check_frozen(32)
	await _wait_for_live()
	_expect(game.duel.round_number == previous + 1 and game.duel.hp == [100, 100], "Round did not respawn with full health")

func _wait_for_live() -> void:
	for tick in Main.DuelMatch.INTERMISSION_TICKS:
		if game.duel.phase != "intermission":
			break
		await _tick()
	_expect(game.duel.phase == "freeze", "Round did not begin with a preparation period")
	var epoch := game.duel.epoch
	var start := game.remote_player.position
	for tick in Main.DuelMatch.FREEZE_TICKS:
		_expect(game.duel.phase == "freeze", "Bot preparation ended early")
		await _tick()
		_expect(game.remote_player.position.distance_to(start) < 0.025 and game.remote_player.shots == 0,
			"Bot left spawn, jumped or fired during preparation")
	_expect(game.duel.phase == "live" and game.duel.epoch == epoch and game.remote_player.grounded,
		"Bot round did not unlock in place after 192 ticks")

func _player_attack() -> void:
	# Only stage the test player on the B side of MID / 01, about four meters away.
	game.local_player.respawn(Vector3(0, 0.02, -10.5), 0.0)
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true
	for i in 192:
		if game.duel.phase != "live":
			break
		await physics_frame
		var target := game.remote_player.eye_position()
		var d := target - game.local_player.eye_position()
		game.aim = Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length())) - game.local_player.recoil * (PI / 180.0)
		if game.local_player.grounded:
			game._input(left)
		game._physics_process(DT)
	_expect(game.local_player.shots == 1 and game.duel.hp[1] == 0 and game.duel.score == [1, 0],
		"A live rifle headshot did not defeat a full-health bot")
	_expect(game._hit_audio.stream == Main.HIT_HEAD_SOUND and game.hud.hit_label.text.begins_with("爆头  -11")
		and game.hud._kill_label.text == "我方  [AK-47 · 爆头]  对手", "Missing bot headshot feedback: " + game.hud.hit_label.text)
	print("BOT_PLAYER shots=", game.local_player.shots, " score=", game.duel.score, " hp=", game.duel.hp)
