extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://utility_bomb_check.gd
## Comprehensive QA driver for v0.16.0:
##   1. Flashbang & Smoke Grenade utility (audio, viewmodels, overhand/underhand throws,
##      bounce physics, 1.55s flash LOS/angle/wall/smoke blind math, 19-puff smoke bloom/LOS/density/expiry).
##   2. Multiplayer Room Bot-fill (+T/-T/+CT/-CT, fill 5v5, clear Bots, negative IDs, difficulty).
##   3. Dust2 dedicated Bomb Mode (C4 assignment, G-drop with cooldown, teammate pickup,
##      outside-site plant rejection, T-Bot & Human A/B planting, T-wiped-after-plant rule,
##      CT-Bot autonomous defuse, C4 explosion + blast radius kill, round-timer expiry,
##      and smoke/flash Bot suppression).

const Game = preload("res://main.gd")
const Fighter = preload("res://fighter.gd")
const Dust2 = preload("res://dust2_world.gd")
const DuelMatch = preload("res://duel_match.gd")
const Utility = preload("res://utility_system.gd")
const VmWeapons = preload("res://art/viewmodel/weapons.gd")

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
	game._smoke = "--utility-bomb-check"
	root.add_child(game)
	await physics_frame
	await physics_frame

	_check_assets_and_audio()
	await _check_grenades_and_occlusion()
	await _check_bot_fill_and_bomb_mode()

	game.queue_free()
	await process_frame
	await process_frame

	for err in errors:
		push_error("UTILITY_BOMB_CHECK: " + err)
	print("UTILITY_BOMB_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _check_assets_and_audio() -> void:
	# Verify all 9 offline-rendered utility/C4 WAVs @ 48 kHz stereo 16-bit PCM.
	var expected_sfx := [
		"flash_bang", "flash_ring", "smoke_pop", "nade_bounce",
		"c4_beep", "c4_plant", "c4_defuse", "c4_defused", "c4_explode",
	]
	for key: String in expected_sfx:
		var wav: AudioStreamWAV = game.utility.sounds.get(key, null)
		_expect(wav != null and wav.mix_rate == 48000 and wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.data.size() > 64 and wav.data.decode_u32(wav.data.size() - 4) == 0,
			"invalid utility WAV: " + key)

	# Verify VmWeapons builds all 8 slots (PISTOL..M4A1S).
	var weapons: Array[Node3D] = VmWeapons.build_all()
	_expect(weapons.size() == 8, "VmWeapons expected 8 weapon models, got %d" % weapons.size())
	for slot in [Fighter.FLASH, Fighter.SMOKE, Fighter.C4, Fighter.AWP, Fighter.M4A1S]:
		_expect(weapons[slot] is Node3D and weapons[slot].get_child_count() > 0,
			"VmWeapons missing geometry for slot %d" % slot)
	for node in weapons:
		node.free()
	print("UTILITY_ASSETS sfx=", expected_sfx.size(), " viewmodel_slots=8")


func _check_grenades_and_occlusion() -> void:
	# Enter Dust2 free-roam to test real world bounces, walls, smoke & flash!
	game._set_practice_map("DUST2", 0)
	game._resume(false)
	await _ticks(4)

	# 1. Overhand vs underhand throw velocities + ammo decrement + rifle auto-fallback.
	var p := game.local_player
	p.respawn(Dust2.SPAWNS[0], 0.0)
	p.grenades = PackedInt32Array([1, 1])
	# Equip Flash and wait out the 0.50s draw delay before throwing.
	for _eq in 68:
		p.step({"weapon": Fighter.FLASH, "yaw": 0.0, "pitch": 0.15}, Game.TICK)
	var over := p.step({"weapon": Fighter.FLASH, "yaw": 0.0, "pitch": 0.15, "fire": true, "fire_pressed": true}, Game.TICK)
	_expect(over.has("throw") and int(over["throw"]) == 0, "overhand flash throw did not trigger")
	_expect(p.grenades[0] == 0 and p.weapon == Fighter.RIFLE, "flash did not decrement or fallback to rifle")
	var over_speed: float = (over["velocity"] as Vector3).length() if over.has("velocity") else 0.0
	# Attempting to re-equip empty Flash slot must stay on RIFLE.
	p.step({"weapon": Fighter.FLASH, "yaw": 0.0, "pitch": 0.0}, Game.TICK)
	_expect(p.weapon == Fighter.RIFLE, "empty flash slot was erroneously equipped")

	p.grenades = PackedInt32Array([1, 1])
	# Wait out throw cooldown + draw delay before underhand lob.
	for _eq in 72:
		p.step({"weapon": Fighter.FLASH, "yaw": 0.0, "pitch": 0.15}, Game.TICK)
	var under := p.step({"weapon": Fighter.FLASH, "yaw": 0.0, "pitch": 0.15, "fire_alt": true}, Game.TICK)
	_expect(under.has("throw") and int(under["throw"]) == 0, "underhand flash lob did not trigger")
	var under_speed: float = (under["velocity"] as Vector3).length() if under.has("velocity") else 0.0
	_expect(over_speed > under_speed * 1.55,
		"expected overhand (%.2f) > 1.55 * underhand (%.2f)" % [over_speed, under_speed])

	# 2. Flashbang wall bounce + 1.55s fuse detonation + CS2 blind math!
	game.utility.clear_all()
	var space := game.get_world_3d().direct_space_state
	var mid_open := Dust2.source_to_world(-416.0, 1200.0, -90.0) + Vector3.UP * 1.2
	# Throw east into Mid wall so it bounces before detonating at 198 ticks.
	game.utility.spawn_grenade(Utility.KIND_FLASH, 0, mid_open, Vector3(14.0, 2.0, 0.0))
	var saw_bounce := false
	var flash_pos := Vector3.ZERO
	var saw_flash := false
	for _t in 220:
		var evs := game.utility.step_authoritative(space)
		for ev in evs:
			if ev["type"] == "bounce":
				saw_bounce = true
			elif ev["type"] == "flash":
				saw_flash = true
				flash_pos = ev["pos"]
		if saw_flash:
			break
	_expect(saw_bounce, "flashbang did not bounce off Dust2 wall")
	_expect(saw_flash, "flashbang did not detonate within fuse window")

	# Direct look, peripheral look, turned away, wall-blocked, smoke-blocked.
	var eye_a := Dust2.source_to_world(-416.0, 1100.0, -90.0) + Vector3.UP * Fighter.STAND_EYE
	var flash_open := Dust2.source_to_world(-416.0, 1320.0, -90.0) + Vector3.UP * 1.6
	var to_flash := (flash_open - eye_a).normalized()
	var right_dir := to_flash.cross(Vector3.UP).normalized()
	var b_direct := game.utility.compute_flash_blind(space, flash_open, eye_a, to_flash)
	var b_periph := game.utility.compute_flash_blind(space, flash_open, eye_a, (to_flash * 0.25 + right_dir * 0.97).normalized())
	var b_away := game.utility.compute_flash_blind(space, flash_open, eye_a, -to_flash)
	_expect(float(b_direct["full"]) >= 2.0, "direct flash blind too short: %s" % b_direct)
	_expect(float(b_periph["full"]) > 0.2 and float(b_periph["full"]) < float(b_direct["full"]),
		"peripheral flash blind out of range: %s" % b_periph)
	_expect(float(b_away["full"]) == 0.0 and float(b_away["fade"]) > 0.1,
		"turned-away flash should only have brief fade: %s" % b_away)

	# Wall occlusion: behind Long Doors solid wall -> 0 blind.
	var eye_behind_wall := Dust2.source_to_world(430.0, 420.0, 48.0)
	var flash_other_side := Dust2.source_to_world(630.0, 420.0, 48.0)
	var b_wall := game.utility.compute_flash_blind(space, flash_other_side, eye_behind_wall, (flash_other_side - eye_behind_wall).normalized())
	_expect(float(b_wall["total"]) == 0.0, "wall failed to block flashbang: %s" % b_wall)

	# 3. Smoke grenade bounce + rest pop + 19-puff MultiMesh + LOS/flash block + inside density + expiry.
	game.utility.clear_all()
	var smoke_drop := Dust2.source_to_world(-416.0, 1210.0, -90.0) + Vector3.UP * 1.0
	game.utility.spawn_grenade(Utility.KIND_SMOKE, 0, smoke_drop, Vector3(0.0, -1.5, 0.0))
	var saw_smoke := false
	var smoke_center := Vector3.ZERO
	for _t in 360:
		var evs := game.utility.step_authoritative(space)
		for ev in evs:
			if ev["type"] == "smoke":
				saw_smoke = true
				smoke_center = ev["pos"]
		if saw_smoke:
			break
	_expect(saw_smoke and game.utility.smokes.size() == 1, "smoke grenade did not bloom into cloud")
	# Step 60 ticks so smoke finishes blooming to full cover.
	for _t in 60:
		game.utility.step_authoritative(space)
	var smoke_id := int(game.utility.smokes[0]["id"])
	var smoke_inst: MultiMeshInstance3D = game.utility._smoke_nodes[smoke_id]["node"]
	_expect(smoke_inst.multimesh.instance_count == Utility.SMOKE_PUFFS.size(), "smoke MultiMesh puff count mismatch")
	_expect(game.utility.ray_blocked_by_smoke(eye_a, flash_open), "smoke cloud did not block LOS across center")
	_expect(not game.utility.ray_blocked_by_smoke(Dust2.SPAWNS[0], Dust2.SPAWNS[0] + Vector3(0, 0, -2)),
		"smoke falsely blocked distant sightline")
	_expect(game.utility.smoke_density_at(smoke_center) >= 0.85, "camera inside smoke density too low")
	_expect(game.utility.smoke_density_at(Dust2.SPAWNS[0]) == 0.0, "smoke density non-zero far away")
	# Smoke must also block flashbang!
	var b_smoke := game.utility.compute_flash_blind(space, flash_open, eye_a, to_flash)
	_expect(float(b_smoke["total"]) == 0.0, "smoke cloud failed to block flashbang: %s" % b_smoke)

	# Verify smoke expires cleanly after SMOKE_TOTAL_TICKS.
	game.utility.smokes[0]["ticks"] = Utility.SMOKE_TOTAL_TICKS - 2
	game.utility.step_authoritative(space)
	game.utility.step_authoritative(space)
	_expect(game.utility.smokes.is_empty() and game.utility._smoke_nodes.is_empty(),
		"smoke did not dissipate cleanly on expiry")
	print("UTILITY_GRENADES over=%.1f under=%.1f flash_direct=%.2fs smoke_puffs=19 occluded=1" % [
		over_speed, under_speed, float(b_direct["full"])])


func _check_bot_fill_and_bomb_mode() -> void:
	# Open a simulated Host Dust2 Bomb room (no UDP socket needed for deterministic single-process check).
	game.link.is_host = true
	game.link.in_room = true
	game.link.local_id = 1
	game.link.local_name = "爆破房主"
	game.link.room_map_id = "DUST2"
	game.link.room_game_mode = "bomb"
	game.duel_map_id = "DUST2"
	game.duel_game_mode = "bomb"
	game._on_room_opened()
	await _ticks(4)

	_expect(game.duel.is_bomb_mode() and game.duel.map_id == "DUST2", "failed to open Dust2 bomb room")
	game._select_local_team(DuelMatch.TEAM_A)

	# 1. Room Bot-fill controls: +T, +CT, fill_5v5, clear_bots, difficulty!
	game._handle_bot_fill(DuelMatch.TEAM_A, 1)
	game._handle_bot_fill(DuelMatch.TEAM_B, 1)
	_expect(game.duel.bot_count() == 2 and game.duel.team_count(0) == 2 and game.duel.team_count(1) == 1,
		"per-side +T/+CT bot fill failed")
	for bid: int in game.duel.bot_ids():
		_expect(bid < 0 and game.remote_fighters.has(bid), "bot peer ID must be negative and spawned")
	game._handle_bot_fill(-1, 5)
	_expect(game.duel.team_count(0) == 5 and game.duel.team_count(1) == 5 and game.duel.bot_count() == 9,
		"fill 5v5 failed: %d vs %d (bots=%d)" % [game.duel.team_count(0), game.duel.team_count(1), game.duel.bot_count()])
	game._handle_bot_fill(DuelMatch.TEAM_B, -1)
	_expect(game.duel.team_count(1) == 4 and game.duel.bot_count() == 8, "-CT bot removal failed")
	game._handle_bot_fill(-1, 0)
	_expect(game.duel.bot_count() == 0 and game.remote_fighters.is_empty(), "clear bots left stale bots")

	# Set up 2v1 Bomb Match: Host (T) + 1 T Bot vs 1 CT Bot on Standard difficulty.
	game._set_room_bot_diff(1)
	game._handle_bot_fill(DuelMatch.TEAM_A, 1)
	game._handle_bot_fill(DuelMatch.TEAM_B, 1)
	var t_bot_id := 0
	var ct_bot_id := 0
	for bid: int in game.duel.bot_ids():
		if int(game.duel.player_info(bid)["team"]) == DuelMatch.TEAM_A:
			t_bot_id = bid
		else:
			ct_bot_id = bid
	_expect(t_bot_id < 0 and ct_bot_id < 0, "expected both T and CT room bots")
	game._start_team_match()
	# Fast-forward freeze time -> live!
	game.duel._ticks_left = 2
	await _ticks(6)
	_expect(game.duel.phase == "live" and game.duel.round_number == 1, "round 1 did not enter live")
	_expect(game.duel.bomb["state"] == "carried" and int(game.duel.bomb["carrier_id"]) == 1 and game.local_player.has_c4,
		"human T did not receive C4 at round 1 start")
	_expect(int(game.duel.bomb["round_ticks"]) > 14000, "round clock did not initialize to 1:55")

	# 2. Voluntary G-drop with cooldown + T Bot auto-pickup!
	var t_bot: TrialFighter = game.remote_fighters[t_bot_id]
	var ct_bot: TrialFighter = game.remote_fighters[ct_bot_id]
	# Keep CT Bot far away in Deep Pit during drop/plant check so no firefight interrupts.
	ct_bot.respawn(Dust2.source_to_world(1430.0, 240.0, -182.0), 0.0)
	t_bot.respawn(Dust2.SPAWNS[0] + Vector3(6.0, 0.0, 0.0), 0.0)
	game._drop_c4_pressed = true
	await _ticks(12)
	_expect(game.duel.bomb["state"] == "dropped" and not game.local_player.has_c4,
		"G-drop failed or dropper immediately re-picked up C4")
	var drop_pos: Vector3 = game.duel.bomb["pos"]
	# Move T Bot onto dropped C4 -> must auto-pickup!
	t_bot.global_position = drop_pos
	await _ticks(4)
	_expect(game.duel.bomb["state"] == "carried" and int(game.duel.bomb["carrier_id"]) == t_bot_id and t_bot.has_c4,
		"T Bot did not pick up dropped C4")

	# 3. T Bot autonomous C4 planting at A Site!
	t_bot.respawn(Dust2.SITE_A_ANCHOR, 0.0)
	game.local_player.respawn(Dust2.SPAWNS[0], 0.0)
	var planted_by_bot := false
	for _t in 520:
		await physics_frame
		if game.duel.bomb["state"] == "planted":
			planted_by_bot = true
			break
	_expect(planted_by_bot and game.duel.bomb["site"] == "A" and not t_bot.has_c4,
		"T Bot failed to autonomously plant C4 at A Site (state=%s ticks=%d)" % [game.duel.bomb["state"], int(game.duel.bomb["plant_ticks"])])
	var beep_slow := game.utility.tick_visuals(1.05, game.duel.bomb)
	_expect(game.utility._c4_prop.visible and beep_slow, "world C4 prop not visible or 40s beep cadence missed")
	var fast_bomb := game.duel.bomb.duplicate()
	fast_bomb["fuse_ticks"] = 256 # 2.0 s remaining -> ~0.18s cadence
	game.utility._c4_beep_timer = 0.0
	game.utility.tick_visuals(0.01, fast_bomb)
	_expect(game.utility._c4_beep_timer < 0.25, "C4 beep cadence did not accelerate near detonation")

	# 4. CS2 Rule: Eliminating ALL Ts AFTER plant MUST keep round live for CT defuse!
	var lethal := [
		{"attacker_id": ct_bot_id, "victim_id": 1, "damage": 100, "weapon": Fighter.RIFLE, "hitgroup": Fighter.HIT_HEAD},
		{"attacker_id": ct_bot_id, "victim_id": t_bot_id, "damage": 100, "weapon": Fighter.RIFLE, "hitgroup": Fighter.HIT_HEAD},
	]
	game.duel.resolve_team_hits(lethal)
	game.local_player.set_alive(false)
	t_bot.set_alive(false)
	await _ticks(6)
	_expect(game.duel.phase == "live" and game.duel.alive_count(DuelMatch.TEAM_A) == 0,
		"eliminating all Ts after C4 plant wrongly ended the round")

	# 5. CT Bot autonomous defusing!
	ct_bot.respawn(game.duel.bomb["pos"] + Vector3(0.8, 0.02, 0.0), 0.0)
	var defused_by_bot := false
	for _t in 760:
		await physics_frame
		if game.duel.phase == "intermission" and game.duel.bomb["win_reason"] == "defused":
			defused_by_bot = true
			break
	_expect(defused_by_bot and game.duel.winner == DuelMatch.TEAM_B and game.duel.score == [0, 1],
		"CT Bot failed to autonomously defuse C4 (phase=%s reason=%s)" % [game.duel.phase, game.duel.bomb["win_reason"]])
	print("BOMB_BOT_CYCLE plant_by_tbot=1 t_wiped_live=1 defuse_by_ctbot=1 score=", game.duel.score)

	# 6. Round 2: Outside-site plant rejection + Human C4 plant at B Site + Explosion blast kill!
	game.duel._ticks_left = 1
	await _ticks(4)
	game.duel._ticks_left = 1
	await _ticks(4)
	_expect(game.duel.phase == "live" and game.duel.round_number == 2, "round 2 did not enter live")
	# Ensure Host carries C4 for human plant test.
	if int(game.duel.bomb["carrier_id"]) != 1:
		game.duel.bomb["carrier_id"] = 1
		game._sync_c4_possession()
	ct_bot.respawn(Dust2.source_to_world(1430.0, 240.0, -182.0), 0.0)
	t_bot.respawn(Dust2.SPAWNS[0] + Vector3(2.0, 0.0, 0.0), 0.0)
	# At T Spawn holding E must NOT start planting!
	var ev_e := InputEventKey.new()
	ev_e.physical_keycode = KEY_E
	ev_e.keycode = KEY_E
	ev_e.pressed = true
	Input.parse_input_event(ev_e)
	Input.flush_buffered_events()
	await _ticks(20)
	_expect(int(game.duel.bomb["plant_ticks"]) == 0, "allowed planting outside A/B bombsite")
	# Move Host to B Site -> holding E plants C4 in 410 ticks!
	game.local_player.respawn(Dust2.SITE_B_ANCHOR, 0.0)
	var planted_b := false
	for _t in 460:
		await physics_frame
		if game.duel.bomb["state"] == "planted":
			planted_b = true
			break
	ev_e.pressed = false
	Input.parse_input_event(ev_e)
	Input.flush_buffered_events()
	_expect(planted_b and game.duel.bomb["site"] == "B", "human C4 plant at B Site failed")

	# Place CT Bot inside blast radius (8 m from B C4), fast-forward fuse -> explosion kills CT Bot!
	ct_bot.respawn(game.duel.bomb["pos"] + Vector3(6.0, 0.02, 0.0), 0.0)
	game.duel.bomb["fuse_ticks"] = 3
	await _ticks(8)
	_expect(game.duel.phase == "intermission" and game.duel.bomb["win_reason"] == "exploded" and game.duel.score == [1, 1],
		"C4 explosion did not award round to T (phase=%s reason=%s)" % [game.duel.phase, game.duel.bomb["win_reason"]])
	_expect(not ct_bot.alive, "C4 blast within 26 m did not kill CT Bot")

	# 7. Round 3: Round timer expiry -> CT wins with reason "time"!
	game.duel._ticks_left = 1
	await _ticks(4)
	game.duel._ticks_left = 1
	await _ticks(4)
	_expect(game.duel.phase == "live" and game.duel.round_number == 3, "round 3 did not enter live")
	game.duel.bomb["round_ticks"] = 2
	await _ticks(6)
	_expect(game.duel.phase == "intermission" and game.duel.bomb["win_reason"] == "time" and game.duel.score == [1, 2],
		"round timer expiry did not award CT win (reason=%s)" % game.duel.bomb["win_reason"])

	# 8. Smoke & Flash Bot suppression check!
	game.duel._ticks_left = 1
	await _ticks(4)
	game.duel._ticks_left = 1
	await _ticks(4)
	_expect(game.duel.phase == "live" and game.duel.round_number == 4, "round 4 did not enter live")
	var pos_a := Dust2.source_to_world(-416.0, 1080.0, -90.0)
	var pos_b := Dust2.source_to_world(-416.0, 1340.0, -90.0)
	game.local_player.respawn(pos_a, 0.0)
	ct_bot.respawn(pos_b, PI)
	var ct_ctrl = game._bot_controllers[ct_bot_id]
	# Inject active smoke right between them -> Bot MUST NOT shoot!
	game.utility.smokes.append({"id": 999, "pos": (pos_a + pos_b) * 0.5 + Vector3.UP * 1.3, "ticks": 100})
	var fired_through_smoke := false
	for _t in 32:
		var cmd: Dictionary = ct_ctrl.command_team(ct_bot, [game.local_player], {
			"team": DuelMatch.TEAM_B, "game_mode": "bomb", "bomb": game.duel.bomb,
			"smoke_check": game.utility.ray_blocked_by_smoke, "flashed": false, "is_carrier": false, "site_at": "",
		}, Game.TICK)
		if bool(cmd.get("fire", false)):
			fired_through_smoke = true
			break
	_expect(not fired_through_smoke, "Bot fired through dense tactical smoke cloud")
	game.utility.clear_all()
	# Flash-blinded Bot MUST NOT shoot even with clear LOS!
	var fired_while_flashed := false
	for _t in 32:
		var cmd: Dictionary = ct_ctrl.command_team(ct_bot, [game.local_player], {
			"team": DuelMatch.TEAM_B, "game_mode": "bomb", "bomb": game.duel.bomb,
			"smoke_check": game.utility.ray_blocked_by_smoke, "flashed": true, "is_carrier": false, "site_at": "",
		}, Game.TICK)
		if bool(cmd.get("fire", false)):
			fired_while_flashed = true
			break
	_expect(not fired_while_flashed, "Bot fired while flash-blinded")

	# Clean close!
	game.link.is_host = false
	game.link.in_room = false
	game.link.local_id = 0
	game._on_room_closed()
	await _ticks(4)
	_expect(game.remote_fighters.is_empty() and game.utility.projectiles.is_empty() and game.utility.smokes.is_empty(),
		"room close did not clean bots or utility")
	print("BOMB_MODE_RULES human_b_plant=1 explode_kill=1 timer_ct_win=1 smoke_flash_ai_block=1")
