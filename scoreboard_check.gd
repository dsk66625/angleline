extends SceneTree
## godot --headless --path . --fixed-fps 128 --script res://scoreboard_check.gd

const HUD = preload("res://trial_hud.gd")
const Match = preload("res://duel_match.gd")
const NAME := "甲乙丙丁戊己庚辛壬癸春夏秋冬风雨"
var hud: HUD
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	if not condition and message not in errors:
		errors.append(message)


func _roster(a: int, b: int) -> Dictionary:
	var room := Match.new()
	room.open_room("DUST2", 13, "bomb")
	for i in TrialLink.MAX_PLAYERS:
		var side := Match.TEAM_A if i < a else (Match.TEAM_B if i < a + b else Match.TEAM_SPEC)
		room.add_player(i + 1, NAME, side)
	return room.state()


func _run() -> void:
	hud = HUD.new()
	root.add_child(hud)
	hud.fit_render_size(Vector2i(1024, 768))
	hud.set_room(true, false, true, "127.0.0.1", 7575, "DUST2", 16)
	hud.show_menu(false)
	if "--bench-scoreboard" in OS.get_cmdline_user_args():
		await _measure_updates()
		hud.free()
		quit()
		return
	_check_ranking()
	_check_visibility()
	_check_damage_feedback()
	await _check_layout()
	hud.set_room(false, false, false, "", 7575)
	hud.set_scoreboard_visible(true)
	_expect(not hud._scoreboard.visible and hud._sb_pending.is_empty(), "stale Tab state after leaving room")
	hud.set_room(true, false, true, "127.0.0.1", 7575, "D01", 2)
	hud.set_scoreboard_visible(true)
	_expect(not hud._scoreboard.visible, "previous roster shown before first snapshot")
	hud.free()
	for problem in errors:
		push_error(problem)
	print("SCOREBOARD_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _check_ranking() -> void:
	var state := _roster(6, 10)
	state["phase"] = "live"
	state["round"] = 24
	state["score"] = [11, 12]
	var players: Dictionary = state["players"]
	players[1]["kills"] = 10
	players[1]["damage"] = 999
	players[1]["deaths"] = 7
	players[2]["kills"] = 10
	players[2]["damage"] = 1042
	players[2]["deaths"] = 3
	players[2]["assists"] = 4
	players[2]["hp"] = 17
	players[2]["ping_ms"] = 21
	players[3]["kills"] = 11
	players[3]["alive"] = false
	players[4]["assists"] = 1
	players[5]["deaths"] = 2
	players[7]["hp"] = 32
	players[7]["ping_ms"] = -1
	players[-1] = players[16]
	players[-1]["id"] = -1
	players.erase(16)
	var table: Control = hud._sb_table
	hud.set_duel_state(state, 2, false)
	_expect(table.teams[0].is_empty(), "ranked rows rebuilt with Tab closed")
	hud.set_scoreboard_visible(true)
	var allies: Array = table.teams[0]
	var enemies: Array = table.teams[1]
	var ids: Array = allies.map(func(row: Dictionary) -> int: return row["id"])
	_expect(ids == [3, 2, 1, 4, 6, 5], "ranking order changed: %s" % [ids])
	_expect(table.scores == [11, 12] and table.sides == ["T", "CT"], "score or sides not synchronized")
	_expect(allies[1]["stats"] == [10, 4, 3, 1042] and allies[1]["status"] == "17 HP", "K/A/D or friendly HP lost")
	_expect(allies[0]["status"] == "阵亡" and enemies[0]["status"] == "存活" and not table.accessibility_name.contains("32 HP"), "enemy HP exposed")
	_expect(allies[1]["ping"] == "21" and allies[2]["ping"] == "房主" and enemies[-1]["ping"] == "BOT"
		and enemies[0]["ping"] == "—" and enemies[1]["ping"] == "—", "RTT or peer role labels incorrect")
	for tick in 128:
		state["bomb"]["round_ticks"] = 10000 - tick
		hud.set_duel_state(state.duplicate(true), 2, false)
	_expect(is_same(allies, table.teams[0]), "clock-only network ticks rebuilt Tab rows")
	hud.set_scoreboard_visible(false)
	players[2]["ping_ms"] = 121
	players[2]["kills"] = 12
	hud.set_duel_state(state, 2, false)
	_expect(is_same(allies, table.teams[0]), "hidden scoreboard rebuilt for new statistics")
	hud.set_scoreboard_visible(true)
	_expect(table.teams[0][0]["id"] == 2 and table.teams[0][0]["ping"] == "121", "Tab did not refresh on reopen")
	players[2]["team"] = Match.TEAM_B
	hud.set_duel_state(state, 2, false)
	_expect(table.teams[1][1]["status"] == "32 HP" and table.teams[0][1]["status"] == "存活", "team change did not switch HP visibility")
	players[2]["team"] = Match.TEAM_SPEC
	hud.set_duel_state(state, 2, false)
	_expect(table.spectators.size() == 1 and table.spectators[0].begins_with("我") and table.teams[0][1]["status"] == "100 HP", "free spectator state missing")
	state["map"] = "D01"
	state["game_mode"] = "elim"
	hud.set_duel_state(state, 2, false)
	_expect(table.sides == ["A", "B"] and table.arena.contains("D/01"), "map transition did not update labels")
	hud.set_duel_state(state, 42, false)
	_expect(not table.accessibility_name.contains(" HP"), "unknown seat exposed player health")
	print("SCOREBOARD_DATA roster=16 hidden_HP=verified switch=verified ticks_without_rebuild=128")


func _check_visibility() -> void:
	for action in [hud.set_team_modal_open, hud.set_weapon_modal_open, hud.show_menu]:
		action.call(true)
		hud.set_scoreboard_visible(true)
		_expect(not hud._scoreboard.visible, "Tab obscures modal")
		action.call(false)
		hud.set_scoreboard_visible(true)
		_expect(hud._scoreboard.visible, "Tab did not reopen")


func _check_damage_feedback() -> void:
	var room := Match.new()
	room.open_room("D01")
	for i in 4:
		room.add_player(i + 1, "玩家%d" % (i + 1), i % 2)
	room.start_team_match()
	for tick in Match.FREEZE_TICKS:
		room.advance_team()
	hud.set_duel_state(room.state(), 2, false)
	room.set_player_team(2, Match.TEAM_SPEC)
	hud.set_duel_state(room.state(), 2, false)
	_expect(not hud._damage_edge.visible, "switching to spectator triggered a false hit")
	hud.set_duel_state(room.state(), 3, false)
	room.resolve_team_hits([{"attacker_id": 4, "victim_id": 3, "damage": 31, "weapon": 1, "hitgroup": 1}])
	hud.set_duel_state(room.state(), 3, false)
	_expect(hud._damage_edge.visible, "a real hit did not flash")
	room.set_player_team(3, Match.TEAM_B)
	hud.set_duel_state(room.state(), 3, false)
	_expect(not hud._damage_edge.visible, "damage flash crossed a team change")


func _check_layout() -> void:
	var table: Control = hud._sb_table
	var count := 0
	for split: Vector2i in [Vector2i(8, 8), Vector2i(15, 1), Vector2i(0, 16), Vector2i(0, 0), Vector2i(5, 5)]:
		var state := _roster(split.x, split.y)
		hud.set_duel_state(state, 2, false)
		for resolution: Vector2i in [Vector2i(640, 360), Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
			hud.fit_render_size(resolution)
			await process_frame
			await process_frame
			var viewport_size := hud._root.size
			var rect := table.get_rect()
			rect.position += hud._scoreboard.position
			_expect(Rect2(Vector2.ZERO, viewport_size).encloses(rect) and rect.size == table.custom_minimum_size,
				"board outside viewport %s %s %s" % [split, resolution, rect])
			_expect(rect.size.y <= 490 and table.row_height >= 22, "height budget exceeded %s" % split)
			_expect(rect.position.x >= 239 and rect.end.x <= viewport_size.x - 15, "board edge touches radar or window")
			_expect(table.NAME_X + table.NAME_WIDTH + 5 < table._columns[0] - table.width_of("100 HP", 14) / 2, "status overlaps name")
			for rows: Array in table.teams:
				for row: Dictionary in rows:
					_expect(table.width_of(row["name"], 15) <= table.NAME_WIDTH and row["name"].begins_with(NAME), "16-character name clipped or overlapping")
			for tag: String in table.spectators:
				_expect(table.width_of(tag, 13) <= 286.0, "spectator name overflow")
			count += 1
	hud.set_scoreboard_visible(false)
	hud.set_radar_mode(TacticalRadar.MODE_HIDDEN)
	hud.fit_render_size(Vector2i(1024, 768))
	hud.set_scoreboard_visible(true)
	await process_frame
	await process_frame
	_expect(hud._scoreboard.offset_left == 0 and table.size.x == 800, "hidden radar left an unnecessary margin")
	hud.set_radar_mode(TacticalRadar.MODE_ROTATE)
	await process_frame
	await process_frame
	_expect(table.position.x + hud._scoreboard.position.x >= 239, "N during Tab obscures the newly enabled radar")
	print("SCOREBOARD_LAYOUT cases=", count, " splits=8v8,15v1,0v16,16spec,5v5+6spec")


# Optional paired CPU check against v0.24.0. Only time synchronous HUD updates,
# excluding network transport, the render pass and the rest of the simulation.
func _measure_updates() -> void:
	var room := Match.new()
	room.open_room("DUST2", 13, "bomb")
	var names := ["夜航", "Delta", "观海", "Cedar", "双鱼", "Kite", "中路队长", "Mars"]
	for side in 2:
		for i in 4:
			var index := i + side * 4
			room.add_player(index + 1, names[index], side)
			room.add_bot(side)
	var state := room.state()
	state["phase"] = "live"
	state["round"] = 12
	state["score"] = [4, 7]
	for pid: int in state["players"]:
		var entry: Dictionary = state["players"][pid]
		entry["kills"] = absi(pid)
		entry["assists"] = 1
		entry["deaths"] = 3
		entry["damage"] = absi(pid) * 96
		entry["ping_ms"] = pid * 3
	hud.set_duel_state(state, 2, false)
	for tab_open in [false, true]:
		hud.set_scoreboard_visible(tab_open)
		for health_change in [false, true]:
			var times: Array[int] = []
			var total := 0
			for tick in 288:
				# Drain deferred UI work and use a fresh snapshot as on a guest.
				await process_frame
				state["bomb"]["round_ticks"] = 14000 - tick
				if health_change:
					state["players"][3]["hp"] = 100 - (tick % 100)
				var snapshot := state.duplicate(true)
				var start := Time.get_ticks_usec()
				hud.set_duel_state(snapshot, 2, false)
				var elapsed := Time.get_ticks_usec() - start
				if tick >= 32:
					times.append(elapsed)
					total += elapsed
			times.sort()
			print("SCOREBOARD_CPU tab=%d hp_change=%d n=%d mean_us=%.2f p95_us=%d" % [
				int(tab_open), int(health_change), times.size(), float(total) / times.size(), times[243]])
