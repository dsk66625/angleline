extends SceneTree
## --headless --fixed-fps 128 --script res://room_bot_check.gd
## Optional: -- --bot-stress (all spawn slots), -- --bot-scan (acquisition
## workload only), -- --bot-scrim [--full] (three rounds in the real host).

const Fighter = preload("res://fighter.gd")
const Dust2 = preload("res://dust2_world.gd")
const Bot = preload("res://duel_bot.gd")
const Match = preload("res://duel_match.gd")
const DT := 1.0 / 128.0

var actor := Fighter.new()
var target := Fighter.new()
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if not ok and message not in errors:
		errors.append(message)
		push_error(message)

func _run() -> void:
	print("ROOM_BOT_ENV version=", ProjectSettings.get_setting("application/config/version"),
		" tps=", Engine.physics_ticks_per_second)
	_expect(Engine.physics_ticks_per_second == 128, "Expected the game's 128 Hz physics settings")
	if "--bot-scrim" in OS.get_cmdline_user_args():
		actor.free()
		target.free()
		await _scrim()
		print("ROOM_BOT_CHECK errors=", errors.size())
		quit(0 if errors.is_empty() else 1)
		return
	root.add_child(Dust2.new())
	root.add_child(actor)
	root.add_child(target)
	await physics_frame
	await physics_frame
	if "--bot-scan" in OS.get_cmdline_user_args():
		_scan()
	elif "--bot-stress" in OS.get_cmdline_user_args():
		_stress()
	else:
		_cycle("A", Dust2.SITE_B_ANCHOR)
		_cycle("B", Dust2.SITE_A_ANCHOR)
		_cycle("B", Dust2.source_to_world(320, 2380, 97), Dust2.source_to_world(-1660, 1105, 40))
		_cycle("A", Dust2.source_to_world(-1082, 1440, -107), Dust2.source_to_world(1430, 1020, 0))
		_cycle("B", Dust2.SPAWNS[1], Dust2.source_to_world(-416, 1440, -120))
		_util()
		_visibility()
		_support()
		_follow_sound()
	print("ROOM_BOT_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _to_src(pos: Vector3) -> Vector3:
	return Vector3(pos.x / Dust2.U + Dust2.OX, -pos.z / Dust2.U + Dust2.OY, pos.y / Dust2.U + Dust2.OZ).round()


func _spawn(f: Fighter, id: int, side: int, pos: Vector3) -> void:
	f.peer_id = id
	f.team = side
	f.primary_weapon = Fighter.default_primary_for_team(side)
	f.set_alive(true)
	f.respawn(pos, Dust2.SPAWN_YAW[side])
	for tick in 8:
		f.step({}, DT)


# Real movement on the map and the authoritative pickup, plant, death and
# defuse rules. Isolate navigation by starting the CT retake only on plant.
func _cycle(site: String, ct_start: Vector3, drop := Vector3.INF) -> void:
	var duel := Match.new()
	duel.open_room("DUST2", 5, "bomb")
	var tid := int(duel.add_bot(0)["id"])
	var ctid := int(duel.add_bot(1)["id"])
	duel.start_team_match()
	for tick in Match.FREEZE_TICKS:
		duel.advance_team()
	_spawn(actor, tid, 0, Dust2.SPAWNS[0])
	_spawn(target, ctid, 1, ct_start)
	var t := Bot.new(1, "DUST2")
	var ct := Bot.new(1, "DUST2")
	t.begin_team_round(1 if site == "A" else 2, 0, 1)
	ct.begin_team_round(1, 1, 3)
	if drop.is_finite():
		_expect(duel.drop_bomb(tid, drop), "Cannot stage dropped C4")
	var fighters := {tid: actor, ctid: target}
	var ctx := {"game_mode": "bomb", "bomb": duel.bomb}
	var pickup := 0
	var plant := 0
	var defuse := 0
	var finished := 0
	for tick in 128 * 90:
		var attacking := plant == 0
		var f := actor if attacking else target
		var ctrl := t if attacking else ct
		f.has_c4 = int(duel.bomb["carrier_id"]) == f.peer_id
		ctx["site_at"] = Dust2.bomb_site_at(f.position)
		ctx["is_carrier"] = f.has_c4
		var cmd := ctrl.command_team(f, [], ctx, DT)
		f.step(cmd, DT)
		var action := {"site": ctx["site_at"], "use": cmd.use}
		var events := duel.step_bomb(fighters, {f.peer_id: action})
		for event in events:
			match event["type"]:
				"picked_up":
					pickup = tick + 1
				"planted":
					plant = tick + 1
					_expect(event["site"] == site, "Wrong plant site, expected " + site)
					duel.resolve_team_hits([{"attacker_id": ctid, "victim_id": tid, "weapon": Fighter.RIFLE,
						"hitgroup": Fighter.HIT_HEAD, "damage": 100}])
					actor.set_alive(false)
					fighters.erase(tid)
				"defuse_start":
					defuse = tick + 1
				"defused":
					finished = tick + 1
		if duel.phase != "live" or (attacking and tick > 128 * 49):
			break
	_expect(not drop.is_finite() or pickup > 0, "Missed pickup at " + str(_to_src(drop)))
	_expect(plant >= Match.PLANT_TICKS, "No plant at %s, stalled at %s" % [site, _to_src(actor.position)])
	_expect(defuse > plant and finished - defuse + 1 == Match.DEFUSE_TICKS and duel.score == [0, 1],
		"No successful defuse at %s from %s, stalled at %s" % [site, _to_src(ct_start), _to_src(target.position)])
	var retake_seconds := (defuse - plant) * DT if defuse > 0 else 0.0
	var defuse_seconds := (finished - defuse + 1) * DT if finished > 0 else 0.0
	print("ROOM_OBJECTIVE site=%s pickup_s=%.2f plant_s=%.2f retake_s=%.2f defuse_s=%.2f score=%s" %
		[site, pickup * DT, plant * DT, retake_seconds, defuse_seconds, duel.score])


func _stress() -> void:
	var routes := 0
	for side in 2:
		for site in ["A", "B"]:
			for idx in Dust2.TEAM_SPAWNS[side].size():
				_spawn(actor, -1, side, Dust2.TEAM_SPAWNS[side][idx])
				var bot := Bot.new(1, "DUST2")
				bot.begin_team_round(1 if site == "A" else 2, side, 1)
				var goal := Dust2.SITE_A_ANCHOR if site == "A" else Dust2.SITE_B_ANCHOR
				var bomb := {"state": "carried" if side == 0 else "planted", "site": site, "pos": goal}
				var ctx := {"game_mode": "bomb", "bomb": bomb, "is_carrier": side == 0}
				var arrived := false
				for tick in 128 * 40:
					ctx["site_at"] = Dust2.bomb_site_at(actor.position)
					var cmd := bot.command_team(actor, [], ctx, DT)
					actor.step(cmd, DT)
					if cmd.use:
						arrived = true
						break
				_expect(arrived, "Blocked %d #%d towards %s at %s" % [side, idx, site, _to_src(actor.position)])
				routes += int(arrived)
			print("ROOM_SPAWNS team=", side, " site=", site, " completed=", routes)
	# The same non-stress driver is also used against older embedded PCKs.
	var bot_script: Script = Bot
	for site in ["A", "B"]:
		var posts: Array = bot_script.get_script_constant_map()["SITE_POSTS"][site]
		for i in posts.size():
			var post: Vector4 = posts[i]
			var pos := Dust2.source_to_world(post.x, post.y, post.z)
			_spawn(actor, -1, 1, Dust2.TEAM_SPAWNS[1][i])
			var bot := Bot.new(1, "DUST2")
			bot.begin_team_round(1 if (i % 2 == 1) == (site == "A") else 2, 1, i)
			var ctx := {"game_mode": "bomb", "bomb": {"state": "carried"}}
			for tick in 128 * 34:
				actor.step(bot.command_team(actor, [], ctx, DT), DT)
				if actor.position.distance_to(pos) < 0.85:
					break
			_expect(actor.position.distance_to(pos) < 0.85,
				"Guard blocked %s slot %d at %s" % [site, i, _to_src(actor.position)])
		print("ROOM_POSTS site=", site, " posts=", posts.size())
	for side in 2:
		for idx in 5:
			var bot := Bot.new(1, "DUST2")
			_spawn(actor, -1, side, Dust2.SPAWNS[side])
			bot.begin_team_round(1, side, idx)
			for tick in 128 * 60:
				actor.step(bot.command_team(actor, [], {}, DT), DT)
				if actor.position.distance_to(Dust2.SPAWNS[1 - side]) < 1.1:
					break
			_expect(actor.position.distance_to(Dust2.SPAWNS[1 - side]) < 1.1,
				"Blocked flank team %d route %d at %s" % [side, idx, _to_src(actor.position)])
		print("ROOM_FLANKS team=", side, " routes=5")

func _util() -> void:
	var bot := Bot.new(2, "DUST2")
	bot.begin_team_round(1, 0, 0)
	_spawn(actor, -1, 0, Dust2.source_to_world(1430, 1100, 1))
	_spawn(target, -2, 1, Dust2.source_to_world(1430, 1800, 1))
	bot._util_cooldown = 0.0
	var throws := 0
	var guns := 0
	var swaps := 0
	var selected := -1
	for i in 128 * 6:
		var cmd := bot.command_team(actor, [target], {}, DT)
		if cmd.weapon != actor.weapon:
			swaps += 1
			selected = i
		var shot := actor.step(cmd, DT)
		if shot.has("throw"):
			throws += 1
			_expect(shot["weapon"] == Fighter.FLASH and (i - selected + 1) * DT >= Fighter.DEPLOY_TIME[Fighter.FLASH],
				"Bot bypassed grenade deployment")
		elif shot.has("direction"):
			guns += 1
	_expect(swaps == 1 and throws == 1 and guns > 0, "Bot is cycling weapons instead of throwing and firing")
	print("ROOM_UTILITY throws=", throws, " guns=", guns, " swaps=", swaps)


func _visibility() -> void:
	var bot := Bot.new(2, "DUST2")
	bot.begin_team_round(1, 0, 1)
	_spawn(actor, -1, 0, Dust2.source_to_world(1430, 1500, 1))
	_spawn(target, -2, 1, Dust2.source_to_world(1430, 1760, 1))
	for tick in 64:
		var cmd := bot.command_team(actor, [target], {}, DT)
		if cmd.fire:
			break
		actor.step(cmd, DT)
	_expect(bot._contact > 0.0, "Bot never acquired a visible opponent")
	var blind := {"smoke_check": func(_a: Vector3, _b: Vector3) -> bool: return true}
	var rear := Fighter.new()
	root.add_child(rear)
	_spawn(rear, -3, 1, Dust2.source_to_world(1430, 1310, 1))
	for ctx in [blind, {"flashed": true}, {}]:
		for tick in 24:
			var cmd := bot.command_team(actor, [rear] if ctx.is_empty() else [target], ctx, DT)
			_expect(not cmd.fire and not cmd.fire_pressed and bot._contact == 0.0,
				"Bot tracked through smoke, while blinded or behind its back")
	rear.free()
	print("ROOM_VISIBILITY checked=smoke,blind,rear")


func _support() -> void:
	# Whole room, including a human teammate. Only a single CT bot can initiate
	# a defuse. Once a human has started, all bots cover them instead.
	_spawn(target, 1, 1, Dust2.SITE_A_ANCHOR)
	var allies := [target]
	var controllers := []
	for i in 15:
		var f := Fighter.new()
		root.add_child(f)
		_spawn(f, -(i + 1), 1, Dust2.SITE_A_ANCHOR + Vector3.RIGHT * (0.04 * i))
		allies.append(f)
		var ctrl := Bot.new(1, "DUST2")
		ctrl.begin_team_round(1, 1, i + 1)
		controllers.append(ctrl)
	var bomb := {"state": "planted", "site": "A", "pos": Dust2.SITE_A_ANCHOR, "defuser_id": 0}
	var ctx := {"game_mode": "bomb", "bomb": bomb, "allies": allies}
	for holder in [0, -6, 1]:
		bomb["defuser_id"] = holder
		var owners := []
		for i in controllers.size():
			var f: Fighter = allies[i + 1]
			if controllers[i].command_team(f, [], ctx, DT)["use"]:
				owners.append(f.peer_id)
		var expected := [] if holder == 1 else [-1 if holder == 0 else holder]
		_expect(owners == expected, "Conflicting defusers with holder %d: %s" % [holder, owners])
	for i in 15:
		allies[i + 1].peer_id = -2 * (i + 1)
		controllers[i].begin_team_round(1, 1, 2 * (i + 1))
	bomb["state"] = "carried"
	bomb["defuser_id"] = 0
	var covering_a := 0
	for i in 15:
		controllers[i].command_team(allies[i + 1], [], ctx, DT)
		covering_a += int(controllers[i]._target_site == "A")
	_expect(covering_a in [7, 8], "Alternating team joins sent all defenders to one site")
	for i in 15:
		allies[i + 1].free()
	print("ROOM_SUPPORT slots=16 checked=solo_defuser,human_priority def_a=", covering_a, " def_b=", 15 - covering_a)


func _follow_sound() -> void:
	var bot := Bot.new(1, "DUST2")
	bot.begin_team_round(1, 0, 1)
	_spawn(actor, -1, 0, Dust2.source_to_world(-1980, 2100, 5))
	var bomb := {"state": "planted", "site": "B", "pos": Dust2.SITE_B_ANCHOR, "defuse_ticks": 1}
	var ctx := {"game_mode": "bomb", "bomb": bomb}
	var d := actor.position.distance_to(Dust2.SITE_B_ANCHOR)
	for tick in 128 * 2:
		var cmd := bot.command_team(actor, [], ctx, DT)
		actor.step(cmd, DT)
		# Fake tap, with no visual information. Investigate the device but do not prefire.
		bomb["defuse_ticks"] = 0
	_expect(actor.shots == 0 and actor.position.distance_to(Dust2.SITE_B_ANCHOR) < d - 4.0,
		"Nearby guard ignored a defuse tap or shot at an unseen target")
	print("ROOM_DEFUSE_TAP shots=", actor.shots, " approach_m=%.2f" % (d - actor.position.distance_to(Dust2.SITE_B_ANCHOR)))


func _scan() -> void:
	var bot := Bot.new(2, "DUST2")
	bot.begin_team_round(1, 1, 1)
	actor.respawn(Dust2.SPAWNS[1], PI * 0.5)
	var enemies := []
	for i in 8:
		var enemy := Fighter.new()
		root.add_child(enemy)
		enemy.respawn(Dust2.TEAM_SPAWNS[0][i], 0.0)
		enemies.append(enemy)
	var st := Time.get_ticks_usec()
	var fired := false
	for i in 8192:
		var cmd := bot.command_team(actor, enemies, {}, DT)
		fired = fired or cmd.fire or cmd.fire_pressed
	print("ROOM_SCAN opponents=8 calls=8192 total_us=", Time.get_ticks_usec() - st)
	_expect(not fired, "Bot shot through spawn walls")


func _scrim() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.link.is_host = true
	game.link.in_room = true
	game.link.local_id = 1
	game.link.local_name = "observer"
	game.link.room_map_id = "DUST2"
	game.link.room_game_mode = "bomb"
	game._on_room_opened()
	await physics_frame
	game._handle_bot_fill(-1, 5)
	if "--full" in OS.get_cmdline_user_args():
		for i in 5:
			game._handle_bot_fill(i % 2, 1)
	game._start_team_match()
	await physics_frame
	var total_ticks := 0
	var started := Time.get_ticks_usec()
	for r in 3:
		var previous := ""
		var ticks := 0
		for tick in 128 * 160:
			game._world_tick += 1
			game._physics_team({})
			ticks += 1
			var state := str(game.duel.bomb["state"])
			if state != previous or ("--verbose-bots" in OS.get_cmdline_user_args() and ticks % 1280 == 0):
				previous = state
				var positions := []
				for id in game._bot_controllers:
					var f = game.remote_fighters[id]
					if f.alive:
						positions.append("%s%s%s" % [id, "*" if f.has_c4 else "", _to_src(f.position)])
				print("ROOM_EVENT round=", r + 1, " time=", ticks * DT, " c4=", state, " positions=", positions)
			if game.duel.phase in ["intermission", "finished"] and game.duel.round_number == r + 1:
				break
		total_ticks += ticks
		print("ROOM_SCRIM round=", r + 1, " time=", ticks * DT, " reason=", game.duel.bomb["win_reason"],
			" score=", game.duel.score, " alive=", game.duel.alive_count(0), "/", game.duel.alive_count(1))
		_expect(game.duel.phase in ["intermission", "finished"], "Bot scrim failed to finish")
	print("ROOM_SCRIM_BENCH bots=", game.duel.bot_count(), " ticks=", total_ticks,
		" avg_us=", float(Time.get_ticks_usec() - started) / total_ticks)
	game.link.is_host = false
	game.link.in_room = false
	game.link.local_id = 0
	game._on_room_closed()
	await physics_frame
	game.queue_free()
	await physics_frame
