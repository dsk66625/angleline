extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://radar_check.gd
## Comprehensive headless verifier for v0.17.0 Tactical Minimap / Radar:
##   1. 256x256 floorplan baking for Range, D/01, and Dust2 (fast scanline fill, non-blank, red A/B sites).
##   2. World-to-radar projection math for Rotate mode (4 cardinal facings) and Overview mode.
##   3. Live callout_at() accuracy across Dust2, D/01, and Practice Range.
##   4. Fair CS2 Fog-of-War: wall occlusion, front LOS spotting, 1.8s last-known fade,
##      smoke occlusion, flash blindness, teammate shared intel, free spectator all-visibility,
##      and T vs CT C4 visibility (carried, dropped behind wall vs LOS, planted).
##   5. Hotkey N mode toggle (Rotate <-> Overview) and Hidden mode.

const Game = preload("res://main.gd")
const Dust2 = preload("res://dust2_world.gd")
const Duel = preload("res://duel_world.gd")
const RangeWorld = preload("res://world.gd")
const DuelMatch = preload("res://duel_match.gd")
const Radar = preload("res://radar_hud.gd")

var game: Game
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, msg: String) -> void:
	if not ok and msg not in errors:
		errors.append(msg)


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	game._smoke = "--radar-check"
	root.add_child(game)
	await physics_frame
	await physics_frame

	_check_floorplans_and_math()
	_check_callouts()
	await _check_fog_of_war_and_hotkeys()

	game.queue_free()
	await process_frame
	await process_frame

	for err in errors:
		push_error("RADAR_CHECK: " + err)
	print("RADAR_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _check_floorplans_and_math() -> void:
	var r: TacticalRadar = game.hud.radar
	var t0 := Time.get_ticks_msec()
	for id: String in ["RANGE", "D01", "DUST2"]:
		var tex := r.ensure_map_texture(id)
		_expect(tex != null and tex.get_width() == Radar.TEX_SIZE and tex.get_height() == Radar.TEX_SIZE,
			"invalid baked texture size for " + id)
		var img := tex.get_image()
		var opaque_px := 0
		var red_px := 0
		for y in range(0, Radar.TEX_SIZE, 2):
			for x in range(0, Radar.TEX_SIZE, 2):
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					opaque_px += 1
					if c.r > 0.50 and c.r > c.g * 1.4 and c.r > c.b * 1.4:
						red_px += 1
		_expect(opaque_px > 1200, "baked floorplan too sparse for %s: %d" % [id, opaque_px])
		if id == "DUST2":
			_expect(red_px >= 15, "Dust2 radar missing painted red bombsite pixels: %d" % red_px)
	var bake_ms := Time.get_ticks_msec() - t0
	_expect(bake_ms < 2500, "radar texture baking too slow: %d ms" % bake_ms)

	# Verify Rotate-mode projection for all 4 cardinal facings:
	# Target directly ahead MUST map strictly UP (ry < half, rx == half); target to RIGHT maps strictly RIGHT!
	var half := float(Radar.RADAR_SIZE) * 0.5
	var origin := Vector3(10.0, 0.0, -5.0)
	for yaw in [0.0, -PI * 0.5, PI * 0.5, PI]:
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var p_ahead := r.project_world(origin + fwd * 10.0, origin, yaw, false, "DUST2")
		var p_right := r.project_world(origin + right * 10.0, origin, yaw, false, "DUST2")
		_expect(absf(p_ahead.x - half) < 0.05 and p_ahead.y < half - 20.0,
			"rotate-mode ahead failed for yaw=%.2f: %s" % [yaw, p_ahead])
		_expect(absf(p_right.y - half) < 0.05 and p_right.x > half + 20.0,
			"rotate-mode right failed for yaw=%.2f: %s" % [yaw, p_right])

	# Verify Overview-mode Dust2 layout orientation (B top-left, A top-right, T Spawn bottom).
	var p_b := r.project_world(Dust2.SITE_B_ANCHOR, Vector3.ZERO, 0.0, true, "DUST2")
	var p_a := r.project_world(Dust2.SITE_A_ANCHOR, Vector3.ZERO, 0.0, true, "DUST2")
	var p_t := r.project_world(Dust2.SPAWNS[0], Vector3.ZERO, 0.0, true, "DUST2")
	_expect(p_b.x < half and p_b.y < half, "Dust2 overview B Site not top-left: %s" % p_b)
	_expect(p_a.x > half and p_a.y < half, "Dust2 overview A Site not top-right: %s" % p_a)
	_expect(p_t.y > half, "Dust2 overview T Spawn not bottom: %s" % p_t)
	print("RADAR_BAKED textures=3 ms=", bake_ms, " math=ok")


func _check_callouts() -> void:
	_expect(Dust2.callout_at(Dust2.SITE_A_ANCHOR) == "A 包点", "Dust2 A Site callout mismatch")
	_expect(Dust2.callout_at(Dust2.SITE_B_ANCHOR) == "B 包点", "Dust2 B Site callout mismatch")
	_expect(Dust2.callout_at(Dust2.SPAWNS[0]) == "T 出生点", "Dust2 T Spawn callout mismatch")
	_expect(Dust2.callout_at(Dust2.SPAWNS[1]) == "CT 出生点", "Dust2 CT Spawn callout mismatch")
	_expect(Dust2.callout_at(Dust2.source_to_world(1430.0, 260.0, -182.0)) == "A 坑", "Dust2 Pit callout mismatch")
	_expect(Dust2.callout_at(Dust2.source_to_world(-417.0, -450.0, 8.0)) == "暗道", "Dust2 Suicide callout mismatch")
	_expect(Dust2.callout_at(Dust2.source_to_world(-416.0, 1624.0, -120.0)) == "中门", "Dust2 Mid Doors callout mismatch")
	_expect(Dust2.callout_at(Dust2.source_to_world(-1780.0, 1150.0, 40.0)) == "上 B 洞", "Dust2 Upper Tunnels callout mismatch")
	_expect(Duel.callout_at(Duel.SPAWNS[0]) == "A 阵营出生点", "D/01 A Spawn callout mismatch")
	_expect(Duel.callout_at(Duel.SPAWNS[1]) == "B 阵营出生点", "D/01 B Spawn callout mismatch")
	_expect(Duel.callout_at(Vector3.ZERO) == "中廊中心台", "D/01 Mid Table callout mismatch")
	_expect(RangeWorld.callout_at(Vector3(9.0, 0.5, 0.0)) == "KZ 跳台区", "Range KZ callout mismatch")
	_expect(RangeWorld.callout_at(Vector3(0.0, 0.0, -18.0)) == "靶场靶区", "Range Targets callout mismatch")
	print("RADAR_CALLOUTS verified=13")


func _check_fog_of_war_and_hotkeys() -> void:
	# Open a simulated Dust2 Bomb Room: Host (T) + 1 T Bot vs 1 CT Bot.
	game.link.is_host = true
	game.link.in_room = true
	game.link.local_id = 1
	game.link.local_name = "雷达测试"
	game.link.room_map_id = "DUST2"
	game.link.room_game_mode = "bomb"
	game.duel_map_id = "DUST2"
	game.duel_game_mode = "bomb"
	game._on_room_opened()
	game._select_local_team(DuelMatch.TEAM_A)
	game._handle_bot_fill(DuelMatch.TEAM_A, 1)
	game._handle_bot_fill(DuelMatch.TEAM_B, 1)
	var t_bot_id := 0
	var ct_bot_id := 0
	for bid: int in game.duel.bot_ids():
		if int(game.duel.player_info(bid)["team"]) == DuelMatch.TEAM_A:
			t_bot_id = bid
		else:
			ct_bot_id = bid
	game._start_team_match()
	game.duel.phase = "live"
	game.set_physics_process(false)
	game._resume(false)
	await _ticks(2)

	var t_bot: TrialFighter = game.remote_fighters[t_bot_id]
	var ct_bot: TrialFighter = game.remote_fighters[ct_bot_id]

	# 1. Wall occlusion: Host & T Bot in T Spawn, CT Bot behind Long Doors solid wall -> NOT spotted!
	game.local_player.respawn(Dust2.SPAWNS[0], 0.0)
	t_bot.respawn(Dust2.SPAWNS[0] + Vector3(-2.0, 0.0, 0.0), 0.0)
	ct_bot.respawn(Dust2.SPAWNS[1], PI * 0.5)
	game.aim = Vector2(0.0, 0.0)
	game._radar_spotted.clear()
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	_expect(game.hud.radar._state["enemies"].is_empty(), "CT behind walls was falsely revealed on radar")

	# 2. Clear front LOS in Dust2 Mid -> CT IS spotted!
	var pos_t := Dust2.source_to_world(-416.0, 1080.0, -90.0)
	var pos_ct := Dust2.source_to_world(-416.0, 1340.0, -90.0)
	game.local_player.respawn(pos_t, 0.0) # Facing North (-Z) straight toward CT!
	game.aim = Vector2(0.0, 0.0)
	ct_bot.respawn(pos_ct, PI)
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	var spotted_now: Array = game.hud.radar._state["enemies"]
	_expect(spotted_now.size() == 1 and bool(spotted_now[0]["seen"]), "CT in direct open Mid LOS was not spotted")

	# 3. Smoke cloud blocks LOS -> enemy transitions to last-known fading state (seen=false), then fades out after 1.85s!
	game.utility.smokes.append({"id": 701, "pos": (pos_t + pos_ct) * 0.5 + Vector3.UP * 1.3, "ticks": 80})
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	var fading: Array = game.hud.radar._state["enemies"]
	_expect(fading.size() == 1 and not bool(fading[0]["seen"]), "dense smoke did not break live radar spotting")
	# Decay 2.0 seconds -> must completely vanish from radar!
	game._update_radar_spotting(2.0, false)
	game._update_radar_hud()
	_expect(game.hud.radar._state["enemies"].is_empty(), "last-known enemy marker failed to decay after 2.0s")
	game.utility.clear_all()

	# 4. Teammate shared radar intel: Host hidden at T Spawn, living T Bot sees CT in Mid -> Host radar sees CT!
	game.local_player.respawn(Dust2.SPAWNS[0], 0.0)
	t_bot.respawn(pos_t, 0.0)
	ct_bot.respawn(pos_ct, PI)
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	var shared: Array = game.hud.radar._state["enemies"]
	_expect(shared.size() == 1 and bool(shared[0]["seen"]), "teammate LOS did not share spotted enemy to local radar")

	# 5. Flash blindness suppresses local solo spotting!
	t_bot.set_alive(false)
	game.local_player.respawn(pos_t, 0.0)
	game._radar_spotted.clear()
	game.hud.trigger_flash_blind(2.0, 1.0)
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	_expect(game.hud.radar._state["enemies"].is_empty(), "fully flash-blinded player still spotted enemy on radar")
	game.hud.clear_flash_and_smoke()
	t_bot.set_alive(true)

	# 6. Bomb visibility rules: CT does NOT see hidden dropped C4 behind wall, DOES see dropped C4 in LOS & planted C4!
	game.local_player.team = DuelMatch.TEAM_B
	game.duel.players[1]["team"] = DuelMatch.TEAM_B
	game.local_player.respawn(Dust2.SPAWNS[1], PI * 0.5)
	game.duel.bomb["state"] = "dropped"
	game.duel.bomb["pos"] = Dust2.SPAWNS[0]
	game._radar_c4_spotted = false
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	_expect(game.hud.radar._state["bomb"].is_empty(), "CT saw hidden dropped C4 through walls")
	# Move CT into LOS of dropped C4 -> now visible!
	game.local_player.respawn(Dust2.SPAWNS[0] + Vector3(2.0, 0.0, 0.0), PI * 0.5)
	game._update_radar_spotting(Game.TICK, true)
	game._update_radar_hud()
	_expect(not game.hud.radar._state["bomb"].is_empty() and not bool(game.hud.radar._state["bomb"]["planted"]),
		"CT failed to see dropped C4 in clear LOS")
	# Planted C4 is ALWAYS visible to CT even across the map!
	game.local_player.respawn(Dust2.SPAWNS[1], 0.0)
	game.duel.bomb["state"] = "planted"
	game.duel.bomb["pos"] = Dust2.SITE_A_ANCHOR
	game._update_radar_hud()
	_expect(not game.hud.radar._state["bomb"].is_empty() and bool(game.hud.radar._state["bomb"]["planted"]),
		"CT did not see planted C4 on radar")

	# 7. Free Spectator sees ALL living players across both teams!
	game.local_player.team = DuelMatch.TEAM_SPEC
	game.local_player.set_alive(false)
	game.duel.players[1]["team"] = DuelMatch.TEAM_SPEC
	game.duel.players[1]["alive"] = false
	game._spectate_id = 0
	game._update_radar_hud()
	_expect(game.hud.radar._state["friendlies"].size() == 2,
		"free spectator did not see both T and CT bots on radar: %d" % game.hud.radar._state["friendlies"].size())

	# 8. Hotkey N cycles Rotate <-> Overview and Hidden mode hides radar!
	game.hud.set_radar_mode(Radar.MODE_ROTATE)
	for expected_mode in [Radar.MODE_OVERVIEW, Radar.MODE_ROTATE]:
		var ev_down := InputEventKey.new()
		ev_down.physical_keycode = KEY_N
		ev_down.keycode = KEY_N
		ev_down.pressed = true
		Input.parse_input_event(ev_down)
		var ev_up := InputEventKey.new()
		ev_up.physical_keycode = KEY_N
		ev_up.keycode = KEY_N
		ev_up.pressed = false
		Input.parse_input_event(ev_up)
		Input.flush_buffered_events()
		_expect(game.hud.radar.radar_mode == expected_mode, "N key did not toggle to mode %d" % expected_mode)
	game.hud.set_radar_mode(Radar.MODE_HIDDEN)
	_expect(not game.hud.radar.visible, "MODE_HIDDEN did not hide radar")
	game.hud.set_radar_mode(Radar.MODE_ROTATE)

	# Clean close
	game.link.is_host = false
	game.link.in_room = false
	game.link.local_id = 0
	game._on_room_closed()
	await process_frame
	print("RADAR_FOG_OF_WAR wall=1 los=1 smoke=1 decay=1 shared_team=1 flash=1 c4=1 spec=1 hotkey_n=1")
