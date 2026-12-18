extends RefCounted

signal changed

const TEAM_SPEC := -1
const TEAM_A := 0
const TEAM_B := 1
const MAX_HP := 100
const ASSIST_DAMAGE := 40
const WIN_SCORE := 5
const VALID_WIN_SCORES := [5, 8, 13]
const VALID_GAME_MODES := ["elim", "bomb"]
# Official CS2 weapon ballistics (Kevlar + Helmet, legs unarmored):
# Slots: [0=USP-S, 1=AK-47, 2=Knife, 3=Flash, 4=Smoke, 5=C4, 6=AWP, 7=M4A1-S]
const WEAPON_BASE_DAMAGE := [35.0, 36.0, 40.0, 0.0, 0.0, 0.0, 115.0, 38.0]
const WEAPON_ARMOR_PEN := [0.505, 0.775, 0.85, 0.0, 0.0, 0.0, 0.975, 0.70]
const WEAPON_RANGE_MOD := [0.91, 0.98, 1.0, 1.0, 1.0, 1.0, 0.99, 0.94]
# CS2 M4A1-S uses a dedicated 3.475x headshot multiplier (92 armored headshot, non-1-tap helmet).
const WEAPON_HEAD_MULT := [4.0, 4.0, 1.0, 0.0, 0.0, 0.0, 4.0, 3.475]
const HITGROUP_MULT := {
	TrialFighter.HIT_HEAD: 4.0,
	TrialFighter.HIT_BODY: 1.0,
	TrialFighter.HIT_STOMACH: 1.25,
	TrialFighter.HIT_LEG: 0.75,
}
const DAMAGE_BY_GROUP := {
	TrialFighter.HIT_BODY: [17, 27, 34, 0, 0, 0, 112, 26],
	TrialFighter.HIT_STOMACH: [22, 34, 34, 0, 0, 0, 140, 33],
	TrialFighter.HIT_HEAD: [70, 111, 34, 0, 0, 0, 448, 92],
	TrialFighter.HIT_LEG: [26, 27, 34, 0, 0, 0, 86, 28],
}
const FREEZE_TICKS := 192
const INTERMISSION_TICKS := 256
const WARMUP_RESPAWN_TICKS := 256
const ROUND_TIME_TICKS := 115 * 128 # 1:55 CS2 standard bomb round timer
const PLANT_TICKS := 410            # 3.20 s at 128 Hz
const DEFUSE_TICKS := 640           # 5.00 s at 128 Hz
const C4_FUSE_TICKS := 40 * 128     # 40.0 s bomb fuse
const C4_INTERACT_RADIUS := 2.2
const C4_PICKUP_RADIUS := 1.15
const C4_BLAST_RADIUS := 26.0
const MAX_KILLFEED := 6
const BOT_CALLSIGNS := [
	"阿尔法", "布拉沃", "查理", "德尔塔", "艾科", "福克斯", "高尔夫", "霍特尔",
	"印第安", "朱丽叶", "凯洛", "利马", "迈克", "诺文伯", "奥斯卡", "帕帕",
]

var mode := "bot"
var game_mode := "elim" # "elim" | "bomb" (Dust2 only)
var phase := "offline"
var map_id := "D01"
var win_score := WIN_SCORE
var bot_difficulty := 1
var epoch := 0
var round_number := 0
var score := [0, 0]
var hp := [MAX_HP, MAX_HP]
var winner := -1
var remaining := 0
var _ticks_left := 0
var players: Dictionary = {}
# Host-only. Publish damage at round end so Tab cannot reveal an opponent's remaining HP.
var _round_damage: Dictionary = {}
var _contributors: Dictionary = {} # victim id -> attacker id -> actual HP removed
var kills: Array = []
var bomb: Dictionary = {}
var _kill_seq := 0
var _name_counter := 1
var _next_bot_id := -1
var _bomb_sync_div := 0
var _drop_ignore_peer := 0
var _drop_ignore_ticks := 0


func _init() -> void:
	_clear_bomb()


static func is_bot_id(peer_id: int) -> bool:
	return peer_id < 0


static func damage_for(weapon: int, hitgroup: int, distance_m: float = 0.0,
		alt_attack: bool = false, backstab: bool = false, rapid_slash: bool = false) -> int:
	if hitgroup == TrialFighter.HIT_NONE or weapon < 0 or weapon >= WEAPON_BASE_DAMAGE.size():
		return 0
	if weapon == TrialFighter.KNIFE:
		if alt_attack:
			return 153 if backstab else 55
		return 21 if rapid_slash else 34
	var mult := float(WEAPON_HEAD_MULT[weapon]) if hitgroup == TrialFighter.HIT_HEAD else float(HITGROUP_MULT.get(hitgroup, 0.0))
	var base := float(WEAPON_BASE_DAMAGE[weapon])
	if mult <= 0.0 or base <= 0.0:
		return 0
	var armored := hitgroup != TrialFighter.HIT_LEG
	var pen := float(WEAPON_ARMOR_PEN[weapon]) if armored else 1.0
	var dist_u := maxf(0.0, distance_m) / TrialFighter.UNIT
	var falloff := pow(float(WEAPON_RANGE_MOD[weapon]), dist_u / 500.0)
	return maxi(1, int(floor(base * mult * pen * falloff + 0.000001)))


static func team_label(team: int, arena_id: String = "D01") -> String:
	if team == TEAM_A:
		return "T 阵营" if arena_id == "DUST2" else "A 阵营"
	if team == TEAM_B:
		return "CT 阵营" if arena_id == "DUST2" else "B 阵营"
	return "观战"


static func team_short(team: int, arena_id: String = "D01") -> String:
	if team == TEAM_A:
		return "T" if arena_id == "DUST2" else "A"
	if team == TEAM_B:
		return "CT" if arena_id == "DUST2" else "B"
	return "观战"


static func team_color(team: int) -> Color:
	if team == TEAM_A:
		return Color("#d1944c")
	if team == TEAM_B:
		return Color("#67b4c2")
	return Color("#adbfbe")


static func format_clock(ticks: int) -> String:
	var sec := maxi(0, ceili(float(ticks) / 128.0))
	return "%d:%02d" % [sec / 60, sec % 60]


func _clear_bomb() -> void:
	bomb = {
		"state": "none",
		"carrier_id": 0,
		"pos": Vector3.ZERO,
		"site": "",
		"fuse_ticks": 0,
		"planter_id": 0,
		"plant_ticks": 0,
		"defuser_id": 0,
		"defuse_ticks": 0,
		"round_ticks": 0,
		"win_reason": "",
	}
	_bomb_sync_div = 0
	_drop_ignore_peer = 0
	_drop_ignore_ticks = 0


func is_bomb_mode() -> bool:
	return mode == "team" and map_id == "DUST2" and game_mode == "bomb"


# --- Single-player 1v1 Bot API (preserved for full compatibility) ---
func begin(next_map_id: String = "D01") -> void:
	mode = "bot"
	game_mode = "elim"
	map_id = next_map_id if next_map_id in ["D01", "DUST2"] else "D01"
	win_score = WIN_SCORE
	players.clear()
	_clear_round_damage()
	score = [0, 0]
	round_number = 0
	_kill_seq = 0
	_clear_bomb()
	_begin_round()


func close() -> void:
	mode = "bot"
	game_mode = "elim"
	phase = "offline"
	map_id = "D01"
	win_score = WIN_SCORE
	round_number = 0
	epoch = 0
	score = [0, 0]
	hp = [MAX_HP, MAX_HP]
	winner = -1
	remaining = 0
	_ticks_left = 0
	players.clear()
	_clear_round_damage()
	kills.clear()
	_clear_bomb()
	_kill_seq = 0
	_name_counter = 1
	_next_bot_id = -1
	changed.emit()


func _begin_round() -> void:
	phase = "freeze"
	round_number += 1
	epoch += 1
	hp = [MAX_HP, MAX_HP]
	winner = -1
	kills.clear()
	_ticks_left = FREEZE_TICKS
	remaining = ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	changed.emit()


# Both shots from the same host physics step count, including a double knockout.
func resolve_hits(host_shot: Dictionary, guest_shot: Dictionary) -> void:
	if phase != "live":
		return
	var hits := [host_shot, guest_shot]
	var damaged := false
	for attacker in hits.size():
		var hit: Dictionary = hits[attacker]
		var damage := int(hit.get("damage", 0))
		if damage <= 0:
			continue
		var victim := 1 - attacker
		hp[victim] = maxi(0, hp[victim] - damage)
		damaged = true
		if hp[victim] == 0:
			_kill_seq += 1
			kills.append({"seq": _kill_seq, "slot": attacker, "weapon": hit["weapon"],
				"hitgroup": hit["hitgroup"], "damage": damage})
	if not damaged:
		return
	if hp[0] == 0 or hp[1] == 0:
		if hp[0] != hp[1]:
			winner = 0 if hp[0] > 0 else 1
			score[winner] += 1
		if winner >= 0 and score[winner] >= win_score:
			phase = "finished"
		else:
			phase = "intermission"
			_ticks_left = INTERMISSION_TICKS
			remaining = ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	changed.emit()


func advance() -> bool:
	if phase != "intermission" and phase != "freeze":
		return false
	_ticks_left -= 1
	if _ticks_left == 0:
		if phase == "freeze":
			phase = "live"
			remaining = 0
			changed.emit()
			return false
		_begin_round()
		return true
	var seconds := ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	if remaining != seconds:
		remaining = seconds
		changed.emit()
	return false


# --- Multi-player Free-Side Team & Dust2 Bomb Mode API ---
func open_room(next_map_id: String = "D01", next_win_score: int = WIN_SCORE, next_game_mode: String = "elim", next_bot_diff: int = 1) -> void:
	mode = "team"
	map_id = next_map_id if next_map_id in ["D01", "DUST2"] else "D01"
	game_mode = next_game_mode if (map_id == "DUST2" and next_game_mode in VALID_GAME_MODES) else "elim"
	win_score = next_win_score if next_win_score in VALID_WIN_SCORES else WIN_SCORE
	bot_difficulty = clampi(next_bot_diff, 0, 2)
	phase = "waiting"
	round_number = 0
	epoch += 1
	score = [0, 0]
	hp = [MAX_HP, MAX_HP]
	winner = -1
	remaining = 0
	_ticks_left = 0
	players.clear()
	_clear_round_damage()
	kills.clear()
	_clear_bomb()
	_kill_seq = 0
	_name_counter = 1
	_next_bot_id = -1
	changed.emit()


func set_win_score(next_win_score: int) -> void:
	if next_win_score in VALID_WIN_SCORES and win_score != next_win_score:
		win_score = next_win_score
		changed.emit()


func set_game_mode(next_game_mode: String) -> void:
	var resolved := next_game_mode if (map_id == "DUST2" and next_game_mode in VALID_GAME_MODES) else "elim"
	if game_mode != resolved:
		game_mode = resolved
		if phase == "waiting":
			_clear_bomb()
		changed.emit()


func set_bot_difficulty(level: int) -> void:
	var resolved := clampi(level, 0, 2)
	if bot_difficulty != resolved:
		bot_difficulty = resolved
		for entry: Dictionary in players.values():
			if bool(entry.get("is_bot", false)):
				entry["bot_diff"] = resolved
		changed.emit()


func _unique_name(peer_id: int, raw_name: String) -> String:
	var base := TrialLink.sanitize_name(raw_name)
	if base.is_empty():
		if peer_id == TrialLink.HOST_ID:
			base = "房主"
		else:
			_name_counter += 1
			base = "玩家 %d" % _name_counter
	var existing := {}
	for entry: Dictionary in players.values():
		existing[entry["name"]] = true
	if not existing.has(base):
		return base
	var suffix := 2
	while existing.has("%s (%d)" % [base, suffix]):
		suffix += 1
	return "%s (%d)" % [base, suffix]


func _unique_bot_name() -> String:
	var existing := {}
	for entry: Dictionary in players.values():
		existing[entry["name"]] = true
	for callsign: String in BOT_CALLSIGNS:
		var candidate: String = "[Bot] " + callsign
		if not existing.has(candidate):
			return candidate
	var idx := 1
	while existing.has("[Bot] %d" % idx):
		idx += 1
	return "[Bot] %d" % idx


func _free_spawn_index(team: int, ignore_peer: int = 0) -> int:
	var used := {}
	for id: int in players.keys():
		if id == ignore_peer:
			continue
		var entry: Dictionary = players[id]
		if int(entry["team"]) == team and bool(entry["alive"]):
			used[int(entry["spawn_index"])] = true
	for idx in 16:
		if not used.has(idx):
			return idx
	return 0


func add_player(peer_id: int, raw_name: String = "", initial_team: int = TEAM_SPEC) -> Dictionary:
	var resolved_name := _unique_name(peer_id, raw_name)
	var entry := {
		"id": peer_id,
		"name": resolved_name,
		"team": TEAM_SPEC,
		"is_bot": false,
		"bot_diff": bot_difficulty,
		"alive": false,
		"hp": 0,
		"kills": 0,
		"assists": 0,
		"damage": 0,
		"deaths": 0,
		"spawn_index": 0,
		"respawn_ticks": 0,
	}
	players[peer_id] = entry
	if initial_team in [TEAM_A, TEAM_B]:
		set_player_team(peer_id, initial_team)
	else:
		changed.emit()
	return players[peer_id]


func add_bot(team: int, difficulty: int = -1) -> Dictionary:
	if mode != "team" or team not in [TEAM_A, TEAM_B]:
		return {}
	if players.size() >= TrialLink.MAX_PLAYERS:
		return {}
	var diff := bot_difficulty if difficulty < 0 else clampi(difficulty, 0, 2)
	var bot_id := _next_bot_id
	_next_bot_id -= 1
	var entry := {
		"id": bot_id,
		"name": _unique_bot_name(),
		"team": TEAM_SPEC,
		"is_bot": true,
		"bot_diff": diff,
		"alive": false,
		"hp": 0,
		"kills": 0,
		"assists": 0,
		"damage": 0,
		"deaths": 0,
		"spawn_index": 0,
		"respawn_ticks": 0,
	}
	players[bot_id] = entry
	set_player_team(bot_id, team)
	return players[bot_id]


func remove_bot(team: int = -99) -> Dictionary:
	var candidate := 0
	for pid: int in players.keys():
		if not is_bot_id(pid):
			continue
		if team != -99 and int(players[pid]["team"]) != team:
			continue
		# Pick the most recently added bot (most negative ID).
		if candidate == 0 or pid < candidate:
			candidate = pid
	if candidate == 0:
		return {"removed_id": 0, "round_ended": false, "returned_to_waiting": false}
	var res := remove_player(candidate)
	res["removed_id"] = candidate
	return res


func bot_ids(team: int = -99) -> Array[int]:
	var ids: Array[int] = []
	for pid: int in players.keys():
		if is_bot_id(pid) and (team == -99 or int(players[pid]["team"]) == team):
			ids.append(pid)
	ids.sort()
	return ids


func bot_count(team: int = -99) -> int:
	return bot_ids(team).size()


func human_count() -> int:
	var n := 0
	for pid: int in players.keys():
		if not is_bot_id(pid):
			n += 1
	return n


func _cancel_bomb_action(peer_id: int) -> void:
	if int(bomb.get("planter_id", 0)) == peer_id:
		bomb["planter_id"] = 0
		bomb["plant_ticks"] = 0
	if int(bomb.get("defuser_id", 0)) == peer_id:
		bomb["defuser_id"] = 0
		bomb["defuse_ticks"] = 0


func _leave_side(peer_id: int) -> void:
	_cancel_bomb_action(peer_id)
	_contributors.erase(peer_id)
	for by_attacker: Dictionary in _contributors.values():
		by_attacker.erase(peer_id)


func remove_player(peer_id: int) -> Dictionary:
	var result := {"round_ended": false, "returned_to_waiting": false}
	if not players.has(peer_id):
		return result
	_leave_side(peer_id)
	_round_damage.erase(peer_id)
	players.erase(peer_id)
	if phase in ["freeze", "live", "intermission"]:
		if not can_start_match():
			enter_waiting()
			result["returned_to_waiting"] = true
			return result
		if phase == "freeze" and is_bomb_mode() and int(bomb["carrier_id"]) == peer_id:
			_assign_bomb_carrier()
		if phase == "live":
			result["round_ended"] = _check_team_elimination()
	changed.emit()
	return result


func set_player_team(peer_id: int, next_team: int) -> Dictionary:
	var result := {"changed": false, "needs_spawn": false, "round_ended": false, "returned_to_waiting": false}
	if not players.has(peer_id) or next_team not in [TEAM_SPEC, TEAM_A, TEAM_B]:
		return result
	var entry: Dictionary = players[peer_id]
	if int(entry["team"]) == next_team:
		return result
	_leave_side(peer_id)
	entry["team"] = next_team
	entry["respawn_ticks"] = 0
	result["changed"] = true
	if phase == "waiting" or phase == "freeze":
		if next_team in [TEAM_A, TEAM_B]:
			entry["alive"] = true
			entry["hp"] = MAX_HP
			entry["spawn_index"] = _free_spawn_index(next_team, peer_id)
			result["needs_spawn"] = true
		else:
			entry["alive"] = false
			entry["hp"] = 0
		if phase == "freeze":
			if not can_start_match():
				enter_waiting()
				result["returned_to_waiting"] = true
				return result
			if is_bomb_mode() and bomb.get("state", "none") == "carried" and int(bomb.get("carrier_id", 0)) == peer_id and next_team != TEAM_A:
				_assign_bomb_carrier()
	elif phase == "live":
		entry["alive"] = false
		entry["hp"] = 0
		if not can_start_match():
			enter_waiting()
			result["returned_to_waiting"] = true
			return result
		result["round_ended"] = _check_team_elimination()
	else:
		entry["alive"] = false
		entry["hp"] = 0
		if phase == "intermission" and not can_start_match():
			enter_waiting()
			result["returned_to_waiting"] = true
			return result
	changed.emit()
	return result


func team_members(team: int) -> Array[int]:
	var humans: Array[int] = []
	var bots: Array[int] = []
	for id: int in players.keys():
		if int(players[id]["team"]) != team:
			continue
		if is_bot_id(id):
			bots.append(id)
		else:
			humans.append(id)
	humans.sort()
	bots.sort()
	bots.reverse() # -1, -2, -3 in creation order
	var out: Array[int] = []
	out.append_array(humans)
	out.append_array(bots)
	return out


func team_count(team: int) -> int:
	var count := 0
	for entry: Dictionary in players.values():
		if int(entry["team"]) == team:
			count += 1
	return count


func alive_count(team: int) -> int:
	var count := 0
	for entry: Dictionary in players.values():
		if int(entry["team"]) == team and bool(entry["alive"]):
			count += 1
	return count


func can_start_match() -> bool:
	return mode == "team" and team_count(TEAM_A) >= 1 and team_count(TEAM_B) >= 1


func _clear_round_damage() -> void:
	_round_damage.clear()
	_contributors.clear()


func _reset_match_stats() -> void:
	_clear_round_damage()
	for entry: Dictionary in players.values():
		entry["kills"] = 0
		entry["assists"] = 0
		entry["damage"] = 0
		entry["deaths"] = 0


func start_team_match() -> bool:
	if not can_start_match():
		return false
	score = [0, 0]
	round_number = 0
	kills.clear()
	_reset_match_stats()
	_begin_team_round()
	return true


func enter_waiting(next_map_id: String = "", next_game_mode: String = "") -> void:
	if next_map_id in ["D01", "DUST2"]:
		map_id = next_map_id
	if not next_game_mode.is_empty() and next_game_mode in VALID_GAME_MODES:
		game_mode = next_game_mode if map_id == "DUST2" else "elim"
	elif map_id != "DUST2":
		game_mode = "elim"
	phase = "waiting"
	round_number = 0
	epoch += 1
	score = [0, 0]
	winner = -1
	remaining = 0
	_ticks_left = 0
	kills.clear()
	_reset_match_stats()
	_clear_bomb()
	_assign_team_spawns(true)
	changed.emit()


func _assign_team_spawns(for_warmup: bool) -> void:
	for team in [TEAM_A, TEAM_B]:
		var members := team_members(team)
		var shift := 0 if (for_warmup or round_number <= 1 or members.is_empty()) else (round_number - 1) % members.size()
		for i in members.size():
			var pid: int = members[(i + shift) % members.size()]
			var entry: Dictionary = players[pid]
			entry["alive"] = true
			entry["hp"] = MAX_HP
			entry["spawn_index"] = i % 16
			entry["respawn_ticks"] = 0
	for pid: int in team_members(TEAM_SPEC):
		var entry: Dictionary = players[pid]
		entry["alive"] = false
		entry["hp"] = 0
		entry["respawn_ticks"] = 0


func _assign_bomb_carrier() -> void:
	var t_members := team_members(TEAM_A)
	var living_humans: Array[int] = []
	var living_all: Array[int] = []
	for pid in t_members:
		if bool(players[pid].get("alive", false)):
			living_all.append(pid)
			if not is_bot_id(pid):
				living_humans.append(pid)
	var pool := living_humans if not living_humans.is_empty() else living_all
	if pool.is_empty():
		bomb["state"] = "none"
		bomb["carrier_id"] = 0
		return
	var carrier := pool[(round_number - 1) % pool.size()]
	bomb["state"] = "carried"
	bomb["carrier_id"] = carrier
	bomb["pos"] = Vector3.ZERO
	bomb["site"] = ""
	bomb["planter_id"] = 0
	bomb["plant_ticks"] = 0


func _begin_team_round() -> void:
	phase = "freeze"
	round_number += 1
	epoch += 1
	winner = -1
	kills.clear()
	_ticks_left = FREEZE_TICKS
	remaining = ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	_assign_team_spawns(false)
	_clear_bomb()
	if is_bomb_mode():
		bomb["round_ticks"] = ROUND_TIME_TICKS
		_assign_bomb_carrier()
	changed.emit()


func drop_bomb(carrier_id: int, at_pos: Vector3, cooldown_ticks: int = 0) -> bool:
	if not is_bomb_mode() or bomb.get("state", "none") != "carried":
		return false
	if int(bomb.get("carrier_id", 0)) != carrier_id:
		return false
	bomb["state"] = "dropped"
	bomb["carrier_id"] = 0
	bomb["pos"] = at_pos
	bomb["planter_id"] = 0
	bomb["plant_ticks"] = 0
	_drop_ignore_peer = carrier_id if cooldown_ticks > 0 else 0
	_drop_ignore_ticks = cooldown_ticks
	changed.emit()
	return true


func try_pickup_bomb(peer_id: int, at_pos: Vector3) -> bool:
	if not is_bomb_mode() or bomb.get("state", "none") != "dropped":
		return false
	if _drop_ignore_ticks > 0 and peer_id == _drop_ignore_peer:
		return false
	if not players.has(peer_id):
		return false
	var entry: Dictionary = players[peer_id]
	if int(entry["team"]) != TEAM_A or not bool(entry["alive"]):
		return false
	if at_pos.distance_to(bomb["pos"]) > C4_PICKUP_RADIUS:
		return false
	bomb["state"] = "carried"
	bomb["carrier_id"] = peer_id
	bomb["pos"] = Vector3.ZERO
	_drop_ignore_peer = 0
	_drop_ignore_ticks = 0
	changed.emit()
	return true


func step_bomb(fighters: Dictionary, actions: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if phase != "live" or not is_bomb_mode():
		return events
	var bstate: String = bomb["state"]
	var dirty := false

	if _drop_ignore_ticks > 0:
		_drop_ignore_ticks -= 1
		if _drop_ignore_ticks == 0:
			_drop_ignore_peer = 0

	# 1. Dropped C4 pickup check for living Ts.
	if bstate == "dropped":
		for pid: int in team_members(TEAM_A):
			var fighter: TrialFighter = fighters.get(pid, null)
			if fighter != null and fighter.alive and try_pickup_bomb(pid, fighter.global_position):
				events.append({"type": "picked_up", "peer_id": pid, "pos": fighter.global_position})
				bstate = "carried"
				break

	# 2. Carried C4: drop or plant inside A/B bomb site!
	if bstate == "carried":
		var carrier_id := int(bomb["carrier_id"])
		var carrier: TrialFighter = fighters.get(carrier_id, null)
		var act: Dictionary = actions.get(carrier_id, {})
		if carrier == null or not carrier.alive:
			if drop_bomb(carrier_id, bomb["pos"]):
				events.append({"type": "dropped", "peer_id": carrier_id, "pos": bomb["pos"]})
				bstate = "dropped"
		elif bool(act.get("drop_c4", false)):
			var drop_pos := carrier.global_position
			if drop_bomb(carrier_id, drop_pos, 128):
				events.append({"type": "dropped", "peer_id": carrier_id, "pos": drop_pos})
				bstate = "dropped"
		else:
			var site: String = act.get("site", "")
			var wants_plant: bool = carrier.grounded and not site.is_empty() and (bool(act.get("use", false)) or (carrier.weapon == TrialFighter.C4 and bool(act.get("fire", false))))
			if wants_plant:
				if int(bomb["planter_id"]) != carrier_id:
					bomb["planter_id"] = carrier_id
					bomb["plant_ticks"] = 0
					events.append({"type": "plant_start", "peer_id": carrier_id, "site": site, "pos": carrier.global_position})
					dirty = true
				bomb["plant_ticks"] = int(bomb["plant_ticks"]) + 1
				_bomb_sync_div += 1
				if _bomb_sync_div % 8 == 0:
					dirty = true
				if int(bomb["plant_ticks"]) >= PLANT_TICKS:
					bomb["state"] = "planted"
					bomb["carrier_id"] = 0
					bomb["planter_id"] = 0
					bomb["plant_ticks"] = 0
					bomb["pos"] = carrier.global_position
					bomb["site"] = site
					bomb["fuse_ticks"] = C4_FUSE_TICKS
					events.append({"type": "planted", "peer_id": carrier_id, "site": site, "pos": bomb["pos"]})
					# The plant used this step. Give the full fuse and start CT use next tick.
					changed.emit()
					return events
			elif int(bomb["planter_id"]) != 0:
				bomb["planter_id"] = 0
				bomb["plant_ticks"] = 0
				dirty = true

	# 3. Round clock (ticks down only while C4 is NOT yet planted).
	if bstate != "planted":
		var prev_sec := ceili(float(int(bomb["round_ticks"])) / 128.0)
		bomb["round_ticks"] = maxi(0, int(bomb["round_ticks"]) - 1)
		var next_sec := ceili(float(int(bomb["round_ticks"])) / 128.0)
		if next_sec != prev_sec:
			dirty = true
		if int(bomb["round_ticks"]) <= 0:
			events.append({"type": "time_up"})
			_finish_team_round(TEAM_B, "time")
			changed.emit()
			return events

	# 4. Planted C4: CT defuse check + 40 s fuse countdown!
	if bstate == "planted":
		var current_defuser := int(bomb["defuser_id"])
		var active_defuser := 0
		# Prefer keeping existing defuser if still valid.
		var ct_ids := team_members(TEAM_B)
		if current_defuser != 0 and current_defuser in ct_ids:
			ct_ids.erase(current_defuser)
			ct_ids.push_front(current_defuser)
		for pid in ct_ids:
			var fighter: TrialFighter = fighters.get(pid, null)
			var act: Dictionary = actions.get(pid, {})
			if fighter != null and fighter.alive and fighter.grounded and bool(act.get("use", false)):
				if fighter.global_position.distance_to(bomb["pos"]) <= C4_INTERACT_RADIUS:
					active_defuser = pid
					break
		if active_defuser != 0:
			if current_defuser != active_defuser:
				bomb["defuser_id"] = active_defuser
				bomb["defuse_ticks"] = 0
				events.append({"type": "defuse_start", "peer_id": active_defuser, "pos": bomb["pos"]})
				dirty = true
			bomb["defuse_ticks"] = int(bomb["defuse_ticks"]) + 1
			_bomb_sync_div += 1
			if _bomb_sync_div % 8 == 0:
				dirty = true
			if int(bomb["defuse_ticks"]) >= DEFUSE_TICKS:
				bomb["state"] = "defused"
				bomb["defuser_id"] = 0
				bomb["defuse_ticks"] = 0
				events.append({"type": "defused", "peer_id": active_defuser, "site": bomb["site"], "pos": bomb["pos"]})
				_finish_team_round(TEAM_B, "defused")
				changed.emit()
				return events
		elif current_defuser != 0:
			bomb["defuser_id"] = 0
			bomb["defuse_ticks"] = 0
			dirty = true

		var prev_fuse_sec := ceili(float(int(bomb["fuse_ticks"])) / 128.0)
		bomb["fuse_ticks"] = maxi(0, int(bomb["fuse_ticks"]) - 1)
		var next_fuse_sec := ceili(float(int(bomb["fuse_ticks"])) / 128.0)
		if next_fuse_sec != prev_fuse_sec:
			dirty = true
		if int(bomb["fuse_ticks"]) <= 0:
			bomb["state"] = "exploded"
			bomb["defuser_id"] = 0
			bomb["defuse_ticks"] = 0
			var killed_ids := _resolve_blast(fighters)
			events.append({"type": "exploded", "site": bomb["site"], "pos": bomb["pos"], "killed_ids": killed_ids})
			_finish_team_round(TEAM_A, "exploded")
			changed.emit()
			return events

	if dirty:
		changed.emit()
	return events


func _resolve_blast(fighters: Dictionary) -> Array[int]:
	# Count each surviving player in range once. C4 is not a weapon kill or assist.
	var killed: Array[int] = []
	for pid: int in fighters:
		var fighter: TrialFighter = fighters[pid]
		var entry := player_info(pid)
		if fighter == null or not fighter.alive or not bool(entry.get("alive", false)):
			continue
		if fighter.global_position.distance_to(bomb["pos"]) <= C4_BLAST_RADIUS:
			entry["alive"] = false
			entry["hp"] = 0
			entry["deaths"] = int(entry["deaths"]) + 1
			killed.append(pid)
	return killed


func _record_damage(attacker_id: int, victim_id: int, removed_hp: int) -> void:
	_round_damage[attacker_id] = int(_round_damage.get(attacker_id, 0)) + removed_hp
	var hits: Dictionary = _contributors.get_or_add(victim_id, {})
	hits[attacker_id] = int(hits.get(attacker_id, 0)) + removed_hp


func _award_assists(killer_id: int, victim_id: int) -> void:
	var hits: Dictionary = _contributors.get(victim_id, {})
	for pid: int in hits:
		if pid == killer_id or int(hits[pid]) < ASSIST_DAMAGE:
			continue
		# Death does not forfeit an assist, but leaving a side removes its contributions.
		var helper := player_info(pid)
		if helper.get("team") == players[killer_id]["team"]:
			helper["assists"] = int(helper["assists"]) + 1
	_contributors.erase(victim_id)


func resolve_team_hits(impacts: Array) -> Array[int]:
	var killed: Array[int] = []
	if phase not in ["live", "waiting"] or impacts.is_empty():
		return killed
	var dirty := false
	for hit: Dictionary in impacts:
		var damage := int(hit.get("damage", 0))
		if damage <= 0:
			continue
		var attacker_id := int(hit.get("attacker_id", 0))
		var victim_id := int(hit.get("victim_id", 0))
		if attacker_id == victim_id or not players.has(attacker_id) or not players.has(victim_id):
			continue
		var attacker: Dictionary = players[attacker_id]
		var victim: Dictionary = players[victim_id]
		var ateam := int(attacker["team"])
		var vteam := int(victim["team"])
		if ateam not in [TEAM_A, TEAM_B] or vteam not in [TEAM_A, TEAM_B] or ateam == vteam:
			continue
		# Every shooter had to be alive at the start of this physics step.
		if not bool(victim["alive"]) or (not bool(attacker["alive"]) and attacker_id not in killed):
			continue
		var removed_hp := mini(int(victim["hp"]), damage)
		victim["hp"] = int(victim["hp"]) - removed_hp
		if phase == "live":
			_record_damage(attacker_id, victim_id, removed_hp)
		dirty = true
		if int(victim["hp"]) == 0:
			victim["alive"] = false
			killed.append(victim_id)
			_cancel_bomb_action(victim_id)
			if phase == "live":
				_award_assists(attacker_id, victim_id)
				attacker["kills"] = int(attacker["kills"]) + 1
				victim["deaths"] = int(victim["deaths"]) + 1
			elif phase == "waiting":
				victim["respawn_ticks"] = WARMUP_RESPAWN_TICKS
			_kill_seq += 1
			kills.append({
				"seq": _kill_seq,
				"attacker_id": attacker_id,
				"attacker_name": attacker["name"],
				"attacker_team": ateam,
				"victim_id": victim_id,
				"victim_name": victim["name"],
				"victim_team": vteam,
				"weapon": int(hit["weapon"]),
				"hitgroup": int(hit["hitgroup"]),
				"damage": damage,
				"slot": ateam,
			})
			while kills.size() > MAX_KILLFEED:
				kills.pop_front()
	if not dirty:
		return killed
	if phase == "live":
		_check_team_elimination()
	changed.emit()
	return killed


func _finish_team_round(round_winner: int, reason: String) -> void:
	for pid: int in _round_damage:
		players[pid]["damage"] = int(players[pid]["damage"]) + int(_round_damage[pid])
	_clear_round_damage()
	winner = round_winner
	bomb["win_reason"] = reason
	if winner >= 0:
		score[winner] += 1
	if winner >= 0 and score[winner] >= win_score:
		phase = "finished"
		remaining = 0
		_ticks_left = 0
	else:
		phase = "intermission"
		_ticks_left = INTERMISSION_TICKS
		remaining = ceili(float(_ticks_left) / Engine.physics_ticks_per_second)


func _check_team_elimination() -> bool:
	if phase != "live":
		return false
	var alive_a := alive_count(TEAM_A)
	var alive_b := alive_count(TEAM_B)
	var bomb_planted := is_bomb_mode() and str(bomb.get("state", "none")) == "planted"
	if alive_a > 0 and alive_b > 0:
		return false
	# Authentic CS2 Bomb Mode: if Ts are eliminated AFTER planting C4, CTs must still defuse!
	if bomb_planted and alive_a == 0 and alive_b > 0:
		return false
	if alive_a > 0 and alive_b == 0:
		_finish_team_round(TEAM_A, "elim")
	elif alive_b > 0 and alive_a == 0:
		_finish_team_round(TEAM_B, "elim")
	else:
		# Both teams wiped simultaneously; if C4 is planted, T wins!
		if bomb_planted:
			_finish_team_round(TEAM_A, "elim")
		else:
			_finish_team_round(-1, "draw")
	return true


func advance_team() -> Dictionary:
	var result := {"new_round": false, "respawn_ids": [] as Array[int]}
	if phase == "waiting":
		var dirty := false
		for pid: int in players.keys():
			var entry: Dictionary = players[pid]
			if int(entry["team"]) in [TEAM_A, TEAM_B] and not bool(entry["alive"]):
				var ticks := int(entry["respawn_ticks"])
				if ticks > 0:
					ticks -= 1
					entry["respawn_ticks"] = ticks
					if ticks == 0:
						entry["alive"] = true
						entry["hp"] = MAX_HP
						entry["spawn_index"] = _free_spawn_index(int(entry["team"]), pid)
						result["respawn_ids"].append(pid)
						dirty = true
		if dirty:
			changed.emit()
		return result
	if phase != "freeze" and phase != "intermission":
		return result
	_ticks_left -= 1
	if _ticks_left <= 0:
		if phase == "freeze":
			phase = "live"
			remaining = 0
			changed.emit()
			return result
		if can_start_match():
			_begin_team_round()
		else:
			enter_waiting()
		result["new_round"] = true
		return result
	var seconds := ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	if remaining != seconds:
		remaining = seconds
		changed.emit()
	return result


func player_info(peer_id: int) -> Dictionary:
	return players.get(peer_id, {})


func state() -> Dictionary:
	if mode == "team":
		return {
			"mode": "team",
			"game_mode": game_mode,
			"phase": phase,
			"map": map_id,
			"win_score": win_score,
			"bot_diff": bot_difficulty,
			"round": round_number,
			"epoch": epoch,
			"score": score.duplicate(),
			"winner": winner,
			"remaining": remaining,
			"players": players.duplicate(true),
			"kills": kills.duplicate(true),
			"bomb": bomb.duplicate(true),
		}
	return {
		"mode": "bot",
		"phase": phase,
		"map": map_id,
		"win_score": win_score,
		"round": round_number,
		"epoch": epoch,
		"hp": hp.duplicate(),
		"score": score.duplicate(),
		"winner": winner,
		"remaining": remaining,
		"kills": kills.duplicate(true),
	}


func restore(data: Dictionary) -> void:
	var next_mode: String = data.get("mode", "bot")
	var next_map: String = data.get("map", "D01")
	if next_mode == "team":
		var next_gmode: String = data.get("game_mode", "elim")
		var next_players: Dictionary = data.get("players", {})
		var next_kills: Array = data.get("kills", [])
		var next_bomb: Dictionary = data.get("bomb", {})
		var next_win := int(data.get("win_score", WIN_SCORE))
		var next_diff := int(data.get("bot_diff", bot_difficulty))
		if (mode == "team" and game_mode == next_gmode and epoch == int(data["epoch"])
				and phase == str(data["phase"]) and map_id == next_map and win_score == next_win
				and bot_difficulty == next_diff and remaining == int(data["remaining"])
				and score == data["score"] and winner == int(data["winner"])
				and players == next_players and kills == next_kills and bomb == next_bomb):
			return
		mode = "team"
		phase = data["phase"]
		map_id = next_map if next_map in ["D01", "DUST2"] else "D01"
		game_mode = next_gmode if (map_id == "DUST2" and next_gmode in VALID_GAME_MODES) else "elim"
		win_score = next_win if next_win in VALID_WIN_SCORES else WIN_SCORE
		bot_difficulty = clampi(next_diff, 0, 2)
		round_number = int(data["round"])
		epoch = int(data["epoch"])
		score = data["score"].duplicate()
		winner = int(data["winner"])
		remaining = int(data["remaining"])
		players = next_players.duplicate(true)
		kills = next_kills.duplicate(true)
		if next_bomb.is_empty():
			_clear_bomb()
		else:
			bomb = next_bomb.duplicate(true)
		changed.emit()
		return
	if epoch == data["epoch"] and phase == data["phase"] and map_id == next_map and hp == data["hp"] and remaining == data["remaining"]:
		return
	mode = "bot"
	game_mode = "elim"
	phase = data["phase"]
	map_id = next_map if next_map in ["D01", "DUST2"] else "D01"
	round_number = data["round"]
	epoch = data["epoch"]
	hp = data["hp"].duplicate()
	score = data["score"].duplicate()
	winner = data["winner"]
	remaining = data["remaining"]
	kills = data.get("kills", []).duplicate(true)
	changed.emit()
