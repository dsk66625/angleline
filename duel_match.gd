extends RefCounted

signal changed

const MAX_HP := 100
const WIN_SCORE := 5
const DAMAGE := [34, 40, 55] # Pistol, rifle, knife.
const INTERMISSION_TICKS := 256

var phase := "offline"
var epoch := 0
var round_number := 0
var score := [0, 0]
var hp := [MAX_HP, MAX_HP]
var winner := -1
var remaining := 0
var _ticks_left := 0

func begin() -> void:
	score.fill(0)
	round_number = 0
	_begin_round()

func close() -> void:
	phase = "offline"
	round_number = 0
	epoch = 0
	score.fill(0)
	hp.fill(MAX_HP)
	winner = -1
	remaining = 0
	_ticks_left = 0
	changed.emit()

func _begin_round() -> void:
	phase = "live"
	round_number += 1
	epoch += 1
	hp.fill(MAX_HP)
	winner = -1
	remaining = 0
	_ticks_left = 0
	changed.emit()

# Both shots from the same host physics step count, including a double knockout.
func resolve_hits(damage_to_host: int, damage_to_guest: int) -> void:
	if phase != "live" or (damage_to_host == 0 and damage_to_guest == 0):
		return
	hp[0] = maxi(0, hp[0] - damage_to_host)
	hp[1] = maxi(0, hp[1] - damage_to_guest)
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
	if phase != "intermission":
		return false
	_ticks_left -= 1
	if _ticks_left == 0:
		_begin_round()
		return true
	var seconds := ceili(float(_ticks_left) / Engine.physics_ticks_per_second)
	if remaining != seconds:
		remaining = seconds
		changed.emit()
	return false

func state() -> Dictionary:
	return {"phase": phase, "round": round_number, "epoch": epoch, "hp": hp.duplicate(),
		"score": score.duplicate(), "winner": winner, "remaining": remaining}

func restore(data: Dictionary) -> void:
	if epoch == data["epoch"] and phase == data["phase"] and hp == data["hp"] and remaining == data["remaining"]:
		return
	phase = data["phase"]
	round_number = data["round"]
	epoch = data["epoch"]
	hp = data["hp"].duplicate()
	score = data["score"].duplicate()
	winner = data["winner"]
	remaining = data["remaining"]
	changed.emit()
