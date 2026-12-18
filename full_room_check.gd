extends SceneTree
## Optional 16-process integration test. Real clients replace a bot-filled
## warmup, start an 8v8 match and exchange two shots per player over ENet.
const TOTAL := 16
var game: Node
var seat := 0
var port := 0
var live_frames := 0
var max_gap := 0
var last_tick := -1
var max_pending := 0
var acknowledged := 0
var fired_by := {}
var max_size := 0
var full := false
var selected := false
var verified := false
var payloads := PackedInt32Array()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seat="):
			seat = int(arg.get_slice("=", 1))
		if arg.begins_with("--port="):
			port = int(arg.get_slice("=", 1))
	_run.call_deferred()


func _frame(snap: Dictionary) -> void:
	if snap.duel.phase != "live":
		return
	if last_tick != -1:
		max_gap = maxi(max_gap, int(snap.tick) - last_tick)
	last_tick = snap.tick
	live_frames += 1
	if seat == 2:
		var world := TrialLink.Snapshot.world(snap.tick, snap.stride, snap.duel, snap.proxies, snap.util)
		payloads.append(world.size() + TrialLink.Snapshot.personal(snap.self).size())
	acknowledged = maxi(acknowledged, int(snap.ack))


func _shot(event: Dictionary) -> void:
	if event.has("attacker_id") and game.duel.phase == "live":
		var id := int(event.attacker_id)
		fired_by[id] = int(fired_by.get(id, 0)) + 1


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	game._smoke = "--full-room-check"
	root.add_child(game)
	await physics_frame
	var nick := "选手%02d" % seat
	if seat == 1:
		game.link.start_host(port, "DUST2", nick, TOTAL, "bomb")
		game._select_local_team(0)
		for n in TOTAL - 1:
			game._handle_bot_fill(1 - n % 2, 1)
		if game.duel.bot_count() != TOTAL - 1:
			_fail("bot fill")
			return
		print("FULL_ROOM_LISTENING bots=15")
	else:
		game.link.snapshot_received.connect(_frame)
		game.link.shot_received.connect(_shot)
		game.link.join_host("127.0.0.1", port, nick)
	var deadline := Time.get_ticks_msec() + 45000
	var ticks := 0
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if not game.link.in_room:
			if verified:
				break
			continue
		var room = game.duel
		max_size = maxi(max_size, room.players.size())
		if max_size > TOTAL:
			_fail("over capacity")
			return
		if seat > 1 and not selected:
			game._select_local_team((seat - 1) % 2)
			selected = true
			print("FULL_ROOM_CONNECTED seat=", seat)
		if seat == 1 and room.phase == "waiting" and room.human_count() == TOTAL and room.team_count(0) == 8 and room.team_count(1) == 8:
			game._test_received = 0
			game._start_team_match()
		if room.phase == "freeze":
			game.aim = Vector2(0.0, 1.15)
			continue
		if room.phase != "live":
			continue
		ticks += 1
		if room.players.size() == TOTAL and room.bot_count() == 0 and room.team_count(0) == 8 and room.team_count(1) == 8:
			full = true
		# Vary aim continuously to exercise the larger moving-pose payload.
		game.aim = Vector2(sin(ticks * 0.03 + seat), 1.1 + sin(ticks * 0.02 + seat) * 0.1)
		if ticks == 96 or ticks == 192:
			game._fire_pressed = true
		if seat == 1:
			if ticks in [1, 128, 256, 384, 512, 640]:
				var peers := {}
				for id in game.link.connected_peer_ids():
					var peer: ENetPacketPeer = game.link._peer.get_peer(id)
					peers[room.players[id].name] = [int(peer.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE)), game.link.ping_ms(id)]
				print("FULL_PEERS throttle_rtt tick=", ticks, " peers=", peers)
			for sim: Dictionary in game._peer_sim.values():
				max_pending = maxi(max_pending, sim.queue.size())
		if ticks < 320:
			continue
		var pings := 0
		for entry: Dictionary in room.players.values():
			if int(entry.get("ping_ms", -1)) >= 0:
				pings += 1
		if not full or pings != TOTAL - 1 or game.local_player.shots != 2:
			continue
		if seat == 1:
			if game._test_received == 30 and ticks >= 640:
				verified = true
				break
		elif not verified and fired_by.size() == TOTAL and live_frames > 60 and acknowledged > 192:
			verified = true
			for count in fired_by.values():
				verified = verified and count == 2
	if not verified:
		_fail("missing complete 8v8, RTT or shots")
		return
	if not payloads.is_empty():
		payloads.sort()
		print("FULL_BYTES min=", payloads[0], " median=", payloads[payloads.size()/2], " max=", payloads[-1])
	print("FULL_ROOM_CHECK PASS seat=%02d size=%d teams=8v8 shots=%d frames=%d max_gap=%d ack=%d max_queue=%d" % [
		seat, max_size, 32 if seat > 1 else game._test_received + 2, live_frames, max_gap, acknowledged, max_pending])
	if game.link.active:
		game.link.leave()
	game.queue_free()
	await process_frame
	await process_frame
	quit()


func _fail(reason: String) -> void:
	push_error("full room seat %d: %s players=%d full=%s frames=%d fired=%s received=%d" % [
		seat, reason, max_size, full, live_frames, fired_by, game._test_received])
	quit(1)
