extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://multiplayer_stats_check.gd

const Match = preload("res://duel_match.gd")
const Snapshot = preload("res://duel_snapshot.gd")

var _errors: Array[String] = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_errors.append(message)


func _hit(attacker: int, victim: int, damage: int) -> Dictionary:
	return {"attacker_id": attacker, "victim_id": victim, "damage": damage,
		"weapon": TrialFighter.RIFLE, "hitgroup": TrialFighter.HIT_BODY}


func _stats(room: Match, pid: int) -> Array:
	var entry := room.player_info(pid)
	return [entry.kills, entry.assists, entry.deaths, entry.damage]


func _sync(room: Match, viewer: Match) -> void:
	for pid: int in room.players:
		room.players[pid].ping_ms = -1 if pid < 0 else (0 if pid == 1 else 6 + pid)
	var payload := Snapshot.world(600, 2, room.state(), {}, {})
	var decoded := Snapshot.decode(payload, 11, PackedByteArray())
	_expect(decoded.has("duel"), "MP snapshot did not decode")
	if decoded.has("duel"):
		viewer.restore(decoded.duel)
		_expect(viewer.players == room.players and viewer.kills == room.kills, "MP roster or kill feed mismatch")


func _live(room: Match) -> void:
	for _i in Match.FREEZE_TICKS:
		room.advance_team()
	_expect(room.phase == "live", "freeze did not complete")


func _next_round(room: Match) -> void:
	for _i in Match.INTERMISSION_TICKS:
		room.advance_team()
	_live(room)


func _test_combat() -> void:
	var room := Match.new()
	room.open_room()
	room.add_player(1, "A1", Match.TEAM_A)
	room.add_player(2, "A2", Match.TEAM_A)
	room.add_player(3, "B1", Match.TEAM_B)
	room.add_player(4, "B2", Match.TEAM_B)
	room.add_player(5, "Spec")
	var bot := int(room.add_bot(Match.TEAM_A).id)
	room.resolve_team_hits([_hit(1, 3, 50), _hit(2, 3, 100)])
	_expect(not room.players[3].alive, "warmup kills should still respawn")
	for pid: int in room.players:
		_expect(_stats(room, pid) == [0, 0, 0, 0], "warmup gave points")
	room.start_team_match()
	room.resolve_team_hits([_hit(1, 3, 448)])
	_live(room)
	room.resolve_team_hits([_hit(1, 2, 50), _hit(2, 2, 100), _hit(5, 3, 50),
		_hit(0, 1, 100), _hit(4, 5, 48), _hit(1, 3, -10)])
	_expect(room.players[1].hp == 100 and room.players[2].hp == 100 and room.players[3].hp == 100,
		"friendly fire, self hit, spectator or invalid hit affected HP")

	room.resolve_team_hits([_hit(1, 3, 23), _hit(bot, 3, 40)])
	room.resolve_team_hits([_hit(1, 3, 17)])
	room.resolve_team_hits([_hit(4, 1, 111)])
	room.resolve_team_hits([_hit(1, 4, 99)]) # Already dead when this physics step started.
	_expect(room.players[4].hp == 100, "dead attacker dealt damage in a later step")
	var killed := room.resolve_team_hits([_hit(2, 3, 448), _hit(bot, 3, 111)])
	_expect(killed == [3] and room.kills.size() == 2, "duplicate lethal hits gave multiple kills")
	_expect(_stats(room, 1) == [0, 1, 1, 0] and _stats(room, bot) == [0, 1, 0, 0],
		"two helpers at exactly 40 HP should count, including deceased helper")
	_expect(_stats(room, 2) == [1, 0, 0, 0], "killer assisted their own kill")
	var viewer := Match.new()
	_sync(room, viewer)
	_expect(_stats(viewer, 1) == _stats(room, 1) and viewer.players[2].damage == 0,
		"live snapshot leaked damage or lost assists")
	room.resolve_team_hits([_hit(bot, 4, 39), _hit(2, 4, 140)])
	_expect(room.phase == "intermission" and room.score == [1, 0], "round was not settled")
	_expect(_stats(room, 1) == [0, 1, 1, 40] and _stats(room, bot) == [0, 1, 0, 79],
		"39 HP assisted or multiple hits counted twice")
	_expect(_stats(room, 2) == [2, 0, 0, 81] and _stats(room, 4) == [1, 0, 1, 100],
		"overkill counted as effective damage")
	_sync(room, viewer)
	_next_round(room)
	room.resolve_team_hits([_hit(2, 3, 100), _hit(2, 4, 100)])
	_expect(_stats(room, 2) == [4, 0, 0, 281] and room.players[1].assists == 1,
		"new round reset totals or retained old contributions")
	room.enter_waiting("DUST2", "bomb")
	for pid: int in room.players:
		_expect(_stats(room, pid) == [0, 0, 0, 0], "map change retained points")


func _test_full_roster() -> void:
	var room := Match.new()
	room.open_room()
	for i in 16:
		room.add_player(i + 1, "角线".repeat(8), Match.TEAM_A if i < 8 else Match.TEAM_B)
	room.start_team_match()
	_live(room)
	for victim in range(9, 17):
		room.resolve_team_hits([_hit(1, victim, 40), _hit(2, victim, 69)])
	var viewer := Match.new()
	_sync(room, viewer)
	_expect(viewer.players.size() == 16 and viewer.kills.size() == Match.MAX_KILLFEED
		and _stats(viewer, 1) == [0, 8, 0, 320] and _stats(viewer, 2) == [8, 0, 0, 480],
		"full-room stats depended on kill-feed truncation")


func _test_roster_changes() -> void:
	var room := Match.new()
	room.open_room()
	for pid in [1, 2, 3]:
		room.add_player(pid, "", Match.TEAM_A)
	room.add_player(4, "", Match.TEAM_B)
	room.start_team_match()
	_live(room)
	room.resolve_team_hits([_hit(1, 4, 45)])
	for pid in [1, 2, 3]:
		room.resolve_team_hits([_hit(4, pid, 100)])
	_next_round(room)
	room.resolve_team_hits([_hit(3, 4, 100)])
	_expect(_stats(room, 1) == [0, 0, 1, 45], "surviving victim carried assist eligibility into a new round")
	room.start_team_match()
	_live(room)
	room.resolve_team_hits([_hit(1, 4, 45), _hit(2, 4, 41)])
	room.set_player_team(1, Match.TEAM_SPEC)
	room.set_player_team(1, Match.TEAM_A)
	room.remove_player(2)
	room.add_player(2, "replacement", Match.TEAM_A)
	room.resolve_team_hits([_hit(3, 4, 100)])
	_expect(_stats(room, 1) == [0, 0, 0, 45], "switching sides retained assist eligibility")
	_expect(_stats(room, 2) == [0, 0, 0, 0], "replacement inherited departed player's stats")
	_next_round(room)
	room.resolve_team_hits([_hit(1, 4, 45)])
	room.set_player_team(1, Match.TEAM_A)
	room.resolve_team_hits([_hit(3, 4, 100)])
	_expect(_stats(room, 1) == [0, 1, 0, 90], "same-side selection removed a valid assist")
	_next_round(room)
	room.resolve_team_hits([_hit(1, 4, 45)])
	room.remove_player(4)
	_expect(room.phase == "waiting" and _stats(room, 1) == [0, 0, 0, 0],
		"automatic return to warmup left stale points")


func _test_trade_and_rematch() -> void:
	for reverse in [false, true]:
		var room := Match.new()
		room.open_room()
		room.add_player(1, "", Match.TEAM_A)
		room.add_player(2, "", Match.TEAM_B)
		room.start_team_match()
		_live(room)
		var hits := [_hit(1, 2, 448), _hit(2, 1, 111)]
		if reverse:
			hits.reverse()
		room.resolve_team_hits(hits)
		_expect(room.winner == -1 and room.score == [0, 0], "mutual kill awarded a round")
		for pid in [1, 2]:
			_expect(_stats(room, pid) == [1, 0, 1, 100], "trade depended on shooter order")
		for _i in room.win_score:
			_next_round(room)
			room.resolve_team_hits([_hit(1, 2, 100)])
		_expect(room.phase == "finished" and room.players[1].damage == 600,
			"match end did not count the final hit")
		room.start_team_match()
		for pid in [1, 2]:
			_expect(_stats(room, pid) == [0, 0, 0, 0], "rematch retained old stats")


func _test_bomb() -> void:
	var room := Match.new()
	room.open_room("DUST2", 5, "bomb")
	room.add_player(1, "", Match.TEAM_A)
	room.add_player(2, "", Match.TEAM_A)
	room.add_player(3, "", Match.TEAM_B)
	room.add_player(4, "", Match.TEAM_B)
	room.add_player(5, "", Match.TEAM_B)
	room.start_team_match()
	room.remove_player(1)
	_expect(room.bomb.carrier_id == 2 and room.bomb.state == "carried", "no C4 reassignment on freeze disconnect")
	_live(room)
	var fighters := {}
	for pid: int in room.players:
		var fighter := TrialFighter.new()
		root.add_child(fighter)
		fighter.grounded = true
		fighters[pid] = fighter
	var actions := {2: {"use": true, "site": "A"}, 3: {"use": true}}
	for _i in Match.PLANT_TICKS:
		room.step_bomb(fighters, actions)
	_expect(room.bomb.state == "planted" and room.bomb.fuse_ticks == Match.C4_FUSE_TICKS
		and room.bomb.defuse_ticks == 0, "plant tick consumed fuse or defuse time")
	room.step_bomb(fighters, actions)
	_expect(room.bomb.defuser_id == 3 and room.bomb.defuse_ticks == 1, "CT could not start defusing")
	room.set_player_team(3, Match.TEAM_SPEC)
	_expect(room.bomb.defuser_id == 0 and room.bomb.defuse_ticks == 0, "departing CT retained defuse progress")
	fighters[4].global_position.x = Match.C4_BLAST_RADIUS
	fighters[5].global_position.x = Match.C4_BLAST_RADIUS + 0.01
	room.resolve_team_hits([_hit(2, 4, 50)])
	for _i in Match.C4_FUSE_TICKS - 2:
		room.step_bomb(fighters, {})
	_expect(room.phase == "live" and room.bomb.fuse_ticks == 1, "C4 exploded early")
	var events := room.step_bomb(fighters, {})
	_expect(events.size() == 1 and events[0].type == "exploded" and events[0].killed_ids == [2, 4],
		"C4 blast affected nonparticipants or players beyond range")
	_expect(_stats(room, 2) == [0, 0, 1, 50] and _stats(room, 4) == [0, 0, 1, 0]
		and room.players[5].alive and room.kills.is_empty(), "C4 incorrectly counted weapon kills, assists or deaths")
	for fighter: TrialFighter in fighters.values():
		fighter.free()


func _run() -> void:
	_test_combat()
	_test_full_roster()
	_test_roster_changes()
	_test_trade_and_rematch()
	_test_bomb()
	for message in _errors:
		push_error("MULTIPLAYER_STATS: " + message)
	print("MULTIPLAYER_STATS checks=", _checks)
	print("MULTIPLAYER_STATS_CHECK errors=", _errors.size())
	quit(0 if _errors.is_empty() else 1)
