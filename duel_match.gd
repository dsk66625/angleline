extends RefCounted

signal changed

const TEAM_SPEC := -1
const TEAM_A := 0
const TEAM_B := 1
const MAX_HP := 100
const WIN_SCORE := 5
const VALID_WIN_SCORES := [5, 8, 13]
const DAMAGE_BY_GROUP := {
	TrialFighter.HIT_BODY: [34, 40, 55], # Pistol, rifle, knife.
	TrialFighter.HIT_HEAD: [70, 100, 55],
	TrialFighter.HIT_LEG: [26, 30, 55],
}
const FREEZE_TICKS := 192
const INTERMISSION_TICKS := 256
const WARMUP_RESPAWN_TICKS := 256
const MAX_KILLFEED := 6

var mode := "bot"
var phase := "offline"
var map_id := "D01"
var win_score := WIN_SCORE
var epoch := 0
var round_number := 0
var score := [0, 0]
var hp := [MAX_HP, MAX_HP]
var winner := -1
var remaining := 0
var _ticks_left := 0
var players: Dictionary = {}
var kills: Array = []
var _kill_seq := 0
var _name_counter := 1


static func damage_for(weapon: int, hitgroup: int) -> int:
	if not DAMAGE_BY_GROUP.has(hitgroup) or weapon < TrialFighter.PISTOL or weapon > TrialFighter.KNIFE:
		return 0
	return DAMAGE_BY_GROUP[hitgroup][weapon]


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


# --- Single-player 1v1 Bot API (preserved for full compatibility) ---
func begin(next_map_id: String = "D01") -> void:
	mode = "bot"
	map_id = next_map_id if next_map_id in ["D01", "DUST2"] else "D01"
	win_score = WIN_SCORE
	players.clear()
	score = [0, 0]
	round_number = 0
	_kill_seq = 0
	_begin_round()


func close() -> void:
	mode = "bot"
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
	kills.clear()
	_kill_seq = 0
	_name_counter = 1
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


# --- Multi-player Free-Side Team Versus API ---
func open_room(next_map_id: String = "D01", next_win_score: int = WIN_SCORE) -> void:
	mode = "team"
	map_id = next_map_id if next_map_id in ["D01", "DUST2"] else "D01"
	win_score = next_win_score if next_win_score in VALID_WIN_SCORES else WIN_SCORE
	phase = "waiting"
	round_number = 0
	epoch += 1
	score = [0, 0]
	hp = [MAX_HP, MAX_HP]
	winner = -1
	remaining = 0
	_ticks_left = 0
	players.clear()
	kills.clear()
	_kill_seq = 0
	_name_counter = 1
	changed.emit()


func set_win_score(next_win_score: int) -> void:
	if next_win_score in VALID_WIN_SCORES and win_score != next_win_score:
		win_score = next_win_score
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
		"alive": false,
		"hp": 0,
		"kills": 0,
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


func remove_player(peer_id: int) -> Dictionary:
	var result := {"round_ended": false, "returned_to_waiting": false}
	if not players.has(peer_id):
		return result
	players.erase(peer_id)
	if phase in ["freeze", "live", "intermission"]:
		if not can_start_match():
			enter_waiting()
			result["returned_to_waiting"] = true
			return result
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
		if phase == "freeze" and not can_start_match():
			enter_waiting()
			result["returned_to_waiting"] = true
			return result
	elif phase == "live":
		# Mid-round side swap takes effect from the next round (player sits out current round).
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
	var ids: Array[int] = []
	for id: int in players.keys():
		if int(players[id]["team"]) == team:
			ids.append(id)
	ids.sort()
	return ids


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


func start_team_match() -> bool:
	if not can_start_match():
		return false
	score = [0, 0]
	round_number = 0
	kills.clear()
	for entry: Dictionary in players.values():
		entry["kills"] = 0
		entry["deaths"] = 0
		entry["respawn_ticks"] = 0
	_begin_team_round()
	return true


func enter_waiting(next_map_id: String = "") -> void:
	if next_map_id in ["D01", "DUST2"]:
		map_id = next_map_id
	phase = "waiting"
	round_number = 0
	epoch += 1
	score = [0, 0]
	winner = -1
	remaining = 0
	_ticks_left = 0
	kills.clear()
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


func _begin_team_round() -> void:
	phase = "freeze"
	round_number += 1
	epoch += 1
	winner = -1
	kills.clear()
	_ticks_left = FREEZE_TICKS
	remaining = ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	_assign_team_spawns(false)
	changed.emit()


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
		if not bool(victim["alive"]):
			continue
		victim["hp"] = maxi(0, int(victim["hp"]) - damage)
		dirty = true
		if int(victim["hp"]) == 0:
			victim["alive"] = false
			killed.append(victim_id)
			if phase == "live":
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


func _check_team_elimination() -> bool:
	if phase != "live":
		return false
	var alive_a := alive_count(TEAM_A)
	var alive_b := alive_count(TEAM_B)
	if alive_a > 0 and alive_b > 0:
		return false
	if alive_a > 0 and alive_b == 0:
		winner = TEAM_A
		score[TEAM_A] += 1
	elif alive_b > 0 and alive_a == 0:
		winner = TEAM_B
		score[TEAM_B] += 1
	else:
		winner = -1
	if winner >= 0 and score[winner] >= win_score:
		phase = "finished"
		remaining = 0
		_ticks_left = 0
	else:
		phase = "intermission"
		_ticks_left = INTERMISSION_TICKS
		remaining = ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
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
			"phase": phase,
			"map": map_id,
			"win_score": win_score,
			"round": round_number,
			"epoch": epoch,
			"score": score.duplicate(),
			"winner": winner,
			"remaining": remaining,
			"players": players.duplicate(true),
			"kills": kills.duplicate(true),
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
		var next_players: Dictionary = data.get("players", {})
		var next_kills: Array = data.get("kills", [])
		var next_win := int(data.get("win_score", WIN_SCORE))
		if (mode == "team" and epoch == int(data["epoch"]) and phase == str(data["phase"])
				and map_id == next_map and win_score == next_win and remaining == int(data["remaining"])
				and score == data["score"] and winner == int(data["winner"])
				and players == next_players and kills == next_kills):
			return
		mode = "team"
		phase = data["phase"]
		map_id = next_map if next_map in ["D01", "DUST2"] else "D01"
		win_score = next_win if next_win in VALID_WIN_SCORES else WIN_SCORE
		round_number = int(data["round"])
		epoch = int(data["epoch"])
		score = data["score"].duplicate()
		winner = int(data["winner"])
		remaining = int(data["remaining"])
		players = next_players.duplicate(true)
		kills = next_kills.duplicate(true)
		changed.emit()
		return
	if epoch == data["epoch"] and phase == data["phase"] and map_id == next_map and hp == data["hp"] and remaining == data["remaining"]:
		return
	mode = "bot"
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
