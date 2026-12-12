extends RefCounted

signal changed

const MAX_HP := 100
const WIN_SCORE := 5
const DAMAGE_BY_GROUP := {
	TrialFighter.HIT_BODY: [34, 40, 55], # Pistol, rifle, knife.
	TrialFighter.HIT_HEAD: [70, 100, 55],
	TrialFighter.HIT_LEG: [26, 30, 55],
}
const FREEZE_TICKS := 192
const INTERMISSION_TICKS := 256

var phase := "offline"
var map_id := "D01"
var epoch := 0
var round_number := 0
var score := [0, 0]
var hp := [MAX_HP, MAX_HP]
var winner := -1
var remaining := 0
var _ticks_left := 0
var kills: Array = []

static func damage_for(weapon: int, hitgroup: int) -> int:
	if not DAMAGE_BY_GROUP.has(hitgroup) or weapon < TrialFighter.PISTOL or weapon > TrialFighter.KNIFE:
		return 0
	return DAMAGE_BY_GROUP[hitgroup][weapon]

func begin(next_map_id: String = "D01") -> void:
	map_id = next_map_id if next_map_id in ["D01", "DUST2"] else "D01"
	score.fill(0)
	round_number = 0
	_begin_round()

func close() -> void:
	phase = "offline"
	map_id = "D01"
	round_number = 0
	epoch = 0
	score.fill(0)
	hp.fill(MAX_HP)
	winner = -1
	remaining = 0
	_ticks_left = 0
	kills.clear()
	changed.emit()

func _begin_round() -> void:
	phase = "freeze"
	round_number += 1
	epoch += 1
	hp.fill(MAX_HP)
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
			kills.append({"slot": attacker, "weapon": hit["weapon"], "hitgroup": hit["hitgroup"], "damage": damage})
	if not damaged:
		return
	if hp[0] == 0 or hp[1] == 0:
		if hp[0] != hp[1]:
			winner = 0 if hp[0] > 0 else 1
			score[winner] += 1
		if winner >= 0 and score[winner] >= WIN_SCORE:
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

func state() -> Dictionary:
	return {"phase": phase, "map": map_id, "round": round_number, "epoch": epoch, "hp": hp.duplicate(),
		"score": score.duplicate(), "winner": winner, "remaining": remaining, "kills": kills.duplicate(true)}

func restore(data: Dictionary) -> void:
	var next_map: String = data.get("map", "D01")
	if epoch == data["epoch"] and phase == data["phase"] and map_id == next_map and hp == data["hp"] and remaining == data["remaining"]:
		return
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
