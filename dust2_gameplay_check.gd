extends SceneTree
## godot --headless --path . --fixed-fps 128 --script res://dust2_gameplay_check.gd
## Validates Dust2 free-roam switching, all 8 F3 callout teleports, F2 reset,
## Dust2 single-player Bot match flow, and all 4 Dust2 Bot CT->T patrol routes.

const Main = preload("res://main.gd")
const Dust2 = preload("res://dust2_world.gd")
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


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	game._input(ev)


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	game._smoke = "--dust2-gameplay-check"
	root.add_child(game)
	game.set_physics_process(false)
	await physics_frame

	await _check_free_roam()
	await _check_bot_match()
	await _check_bot_patrols()

	print("DUST2_GAMEPLAY_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _check_free_roam() -> void:
	var hud := game.hud
	_expect(hud.practice_map.selected == 0 and game.world.get_script() == Main.Arena, "Startup must default to practice range")
	# Switch to Dust2 free-roam via menu selector.
	hud.practice_map.select(1)
	hud.practice_map.item_selected.emit(1)
	await physics_frame
	_expect(game.world is Dust2 and game.practice_map_id == "DUST2", "Selecting Dust2 practice did not load Dust2World")
	_expect(hud.dust2_spot.visible and hud.dust2_spot.item_count == Dust2.TELEPORTS.size(), "Dust2 callout selector missing")
	_expect(game.local_player.position.distance_to(Dust2.TELEPORTS[0]["pos"]) < 0.05, "Dust2 free-roam did not spawn at T Spawn")
	_expect("Dust2 自由跑图" in hud.status_label.text, "HUD missing Dust2 free-roam status")

	# Resume play and cycle all 8 callouts via F3, then move & reset via F2.
	game._resume(false)
	for i in range(1, Dust2.TELEPORTS.size()):
		_key(KEY_F3)
		await physics_frame
		var expected: Dictionary = Dust2.TELEPORTS[i]
		_expect(game.dust2_spot_index == i, "F3 did not advance spot to %d" % i)
		_expect(game.local_player.position.distance_to(expected["pos"]) < 0.05, "F3 teleport %d (%s) wrong position" % [i, expected["name"]])
		_expect(expected["name"] in hud.status_label.text, "HUD missing callout name %s" % expected["name"])

	# Move away, fire 1 shot, press F2 -> must reset to current Dust2 callout with full magazine.
	var anchor: Vector3 = Dust2.TELEPORTS[game.dust2_spot_index]["pos"]
	game.local_player.global_position = anchor + Vector3(1.5, 0.0, 0.0)
	game.local_player.rounds[Fighter.RIFLE] = 17
	_key(KEY_F2)
	await physics_frame
	_expect(game.local_player.position.distance_to(anchor) < 0.05 and game.local_player.rounds[Fighter.RIFLE] == 30,
		"F2 in Dust2 free-roam did not reset player to active callout and refill ammo")

	# Return to menu and switch back to Range.
	_key(KEY_ESCAPE)
	await physics_frame
	hud.practice_map.select(0)
	hud.practice_map.item_selected.emit(0)
	await physics_frame
	_expect(game.world.get_script() == Main.Arena and not get_nodes_in_group("practice_target").is_empty(),
		"Switching back from Dust2 to Range failed")
	print("DUST2_FREE_ROAM teleports=", Dust2.TELEPORTS.size(), " reset=1 roundtrip=1")


func _check_bot_match() -> void:
	var hud := game.hud
	hud._duel_tab.pressed.emit()
	hud.duel_map.select(1)
	hud.duel_map.item_selected.emit(1)
	await physics_frame
	_expect("Dust2" in hud._lan_title.text and "Dust2" in hud._bot_title.text, "Selecting Dust2 did not update duel tab labels")
	hud.bot_difficulty.select(1)
	hud.bot_start.pressed.emit()
	await physics_frame
	_expect(game.bot != null and game.bot.map_id == "DUST2" and game.world is Dust2, "Bot match failed to load Dust2")
	_expect(game.duel.map_id == "DUST2" and game.duel.phase == "freeze", "Dust2 bot match did not start in freeze")
	_expect(hud._round_label.text.begins_with("Dust2"), "Dust2 round HUD missing Dust2 title: " + hud._round_label.text)
	_expect(game.local_player.position.distance_to(Dust2.SPAWNS[0]) < 0.05, "Dust2 local player not at T Spawn")
	_expect(game.remote_player.position.distance_to(Dust2.SPAWNS[1]) < 0.05, "Dust2 bot not at CT Spawn")

	# Advance through freeze phase.
	for _i in Main.DuelMatch.FREEZE_TICKS:
		await physics_frame
		game._physics_process(DT)
	_expect(game.duel.phase == "live", "Dust2 bot round did not enter live phase")

	# Stage clean headshot KO against Dust2 Bot in flat Lower Mid and verify scoring & killfeed.
	game.local_player.respawn(Dust2.source_to_world(-416, 1340, -120) + Vector3.UP * 0.04, 0.0)
	game.remote_player.respawn(Dust2.source_to_world(-416, 1520, -120) + Vector3.UP * 0.04, PI)
	for _i in 32:
		await physics_frame
		game.local_player.step({}, DT)
		game.remote_player.step({}, DT)
	var d := game.remote_player.eye_position() - game.local_player.eye_position()
	game.aim = Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._input(click)
	await physics_frame
	game._physics_process(DT)
	_expect(game.duel.hp[1] == 0 and game.duel.score == [1, 0], "Dust2 bot headshot KO failed: hp=%s score=%s" % [game.duel.hp, game.duel.score])

	# Exit back to range.
	_key(KEY_ESCAPE)
	await physics_frame
	hud.bot_stop.pressed.emit()
	await physics_frame
	_expect(game.bot == null and game.world.get_script() == Main.Arena, "Exiting Dust2 bot match did not restore Range")
	print("DUST2_BOT_MATCH freeze=1 live=1 ko=1 exit=1")


func _check_bot_patrols() -> void:
	game.hud.duel_map.select(1)
	game.hud.duel_map.item_selected.emit(1)
	game._start_bot_duel(1)
	for _i in Main.DuelMatch.FREEZE_TICKS:
		await physics_frame
		game._physics_process(DT)
	# Hide local player far below the map so patrols run full length uninterrupted.
	game.local_player.global_position = Vector3(0, -40, 0)
	var actor := game.remote_player
	for route in Bot.DUST2_ROUTES.size():
		actor.respawn(Dust2.SPAWNS[1], Dust2.SPAWN_YAW[1])
		game.bot.begin_round(route + 1)
		var reached_t := false
		var ticks := 0
		# Dust2 CT->T patrol (including A Site/Short full loop) takes ~25-43 s at 215 u/s; allow 55 s budget.
		while ticks < 128 * 55:
			await physics_frame
			actor.step(game.bot.command(actor, game.local_player, DT), DT)
			ticks += 1
			if Vector2(actor.position.x - Dust2.SPAWNS[0].x, actor.position.z - Dust2.SPAWNS[0].z).length() < 1.2:
				reached_t = true
				break
		_expect(reached_t and actor.shots == 0, "Dust2 bot patrol route %d stalled at %s (ticks=%d)" % [route, actor.position, ticks])
		print("DUST2_BOT_PATROL route=%d reached_t=%s ticks=%d" % [route, reached_t, ticks])
	game._stop_bot_duel()
