extends SceneTree
## One actual guest tracks the rendered torso of a crossing target over ENet.
## This is a repeatable aiming fixture, not a measure of human accuracy.
const SHOTS := 14
var game: Node
var host := false
var port := 0
var fired := 0
var received := 0
var hits := 0
var max_queue := 0
var ages := PackedFloat32Array()
var measured_ping := -1
var baseline := false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--role=host":
			host = true
		elif arg.begins_with("--port="):
			port = int(arg.get_slice("=", 1))
		elif arg == "--baseline":
			baseline = true
	_run.call_deferred()


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	game._smoke = "--latency-check"
	root.add_child(game)
	await physics_frame
	if host:
		game._host(port)
		game._select_local_team(0)
		game._resume(false)
		print("LATENCY_LISTENING port=", port)
	else:
		game.link.shot_received.connect(_on_shot)
		game._join("127.0.0.1", port)
	var deadline := Time.get_ticks_msec() + 20000
	var selected := false
	var ticks := 0
	var done_ticks := 0
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if not game.link.in_room:
			if selected:
				break
			continue
		if not host and not selected:
			game._select_local_team(1)
			game._resume(false)
			selected = true
		if game.duel.team_count(1) < 1 or game.duel.team_count(0) < 1:
			if host and fired == SHOTS:
				break
			continue
		ticks += 1
		if host:
			# Crossing at 5.4 m/s. Keep the target alive for the next independent shot.
			var p := fposmod(float(ticks) * 5.4 / 128.0, 8.0)
			game.local_player.position = Vector3(2.0 - absf(p - 4.0), 0.001, -10.95)
			game.duel.players[1]["hp"] = 100
			var id: int = game.duel.team_members(1)[0]
			var sim: Dictionary = game._peer_sim[id]
			max_queue = maxi(max_queue, sim.queue.size())
			measured_ping = int(game.duel.players[id].get("ping_ms", -1))
			if game.remote_fighters[id].shots > fired and sim.last_cmd.has("view_stamp"):
				ages.append(float(game._world_tick) - float(sim.last_cmd.view_stamp) / 16.0)
			fired = game.remote_fighters[id].shots
			if fired >= SHOTS:
				done_ticks += 1
				if done_ticks > 320:
					break
		else:
			measured_ping = int(game.duel.players[game.link.local_id].get("ping_ms", -1))
			if received == SHOTS:
				await create_timer(0.25).timeout
				break
			if ticks >= 128 and ticks % 64 == 0 and fired < SHOTS:
				var enemy: Node3D = game.remote_fighters[1]
				var delta: Vector3 = enemy.position + Vector3.UP * 1.15 - game.local_player.eye_position()
				game.aim = Vector2(atan2(-delta.x, -delta.z), atan2(delta.y, Vector2(delta.x, delta.z).length()))
				game._fire_pressed = true
				fired += 1
	if host:
		print("LATENCY_AGE ticks=", ages)
	print("LATENCY_RESULT role=%s fired=%d received=%d hits=%d max_queue=%d ping_ms=%d" % [
		"host" if host else "guest", fired, received, hits, max_queue, measured_ping])
	var ok := fired == SHOTS and (host or (received == SHOTS and (baseline or hits >= SHOTS - 2)))
	ok = ok and (baseline or measured_ping > 0)
	if game.link.active:
		game.link.leave()
	game.queue_free()
	await process_frame
	await process_frame
	if ok:
		print("LATENCY_CHECK PASS")
	quit(0 if ok else 1)


func _on_shot(event: Dictionary) -> void:
	if int(event.get("attacker_id", 0)) != game.link.local_id:
		return
	received += 1
	if int(event.get("victim_id", 0)) == 1:
		hits += 1
