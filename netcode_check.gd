extends SceneTree
## Deterministic checks of time bounds, cover, input replay and MP/8 encoding.
const Timeline = preload("res://duel_timeline.gd")
const Codec = preload("res://duel_snapshot.gd")
const Fighter = preload("res://fighter.gd")
var errors := PackedStringArray()
var game: Node
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok and why not in errors:
		errors.append(why)


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	game._smoke = "--netcode-check"
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.link.is_host = true
	game.link.active = true
	game.link.in_room = true
	game.link.local_id = 1
	game._on_room_opened()
	game._select_local_team(0)
	game._on_peer_joined(2, "Guest")
	game._apply_team_choice(2, 1)
	await physics_frame
	await physics_frame
	_check_clock()
	_check_hits()
	_check_commands()
	_check_codec()
	_check_reservation()
	game.link.is_host = false
	game.link.in_room = false
	game.link.active = false
	game._on_room_closed()
	game.queue_free()
	await process_frame
	await process_frame
	for e in errors:
		push_error(e)
	print("NETCODE_CHECK errors=", errors.size(), " assertions=", checks)
	quit(0 if errors.is_empty() else 1)


func _check_clock() -> void:
	var clock := Timeline.new()
	var actor: Fighter = game.remote_fighters[2]
	var first := actor.proxy_state()
	first[0] = Vector3.ZERO
	first[1] = deg_to_rad(179.0)
	var second := first.duplicate()
	second[0] = Vector3.RIGHT * 0.2
	second[1] = deg_to_rad(-179.0)
	second[3] = 1.0
	clock.push(10, 1, {2: first})
	clock.push(12, 1, {2: second})
	_expect(clock.rewind(11*16, 15, 1, 10), "valid interpolation rejected")
	var mid := clock.pose(2)
	_expect(is_equal_approx(mid[0].x, 0.1) and is_equal_approx(absf(mid[1]), PI) and mid[3] == 0.5, "pose, yaw wrap or stance")
	_expect(not clock.rewind(12*16, 15, 2, 50), "cross-round rewind")
	_expect(not clock.rewind(13*16, 15, 1, 50), "unpublished stamp")
	_expect(not clock.rewind(12*16, 11, 1, 50), "future stamp")
	_expect(not clock.rewind(10*16, 42, 1, 300), "unbounded rewind")
	_expect(not clock.rewind(10*16, 24, 1, 1), "RTT budget ignored")
	_expect(clock.rewind(10*16, 31, 1, 150) and is_equal_approx(clock.pose(2)[0].x, 0.1), "hard cap was not applied")
	var dead := second.duplicate()
	dead[6] = false
	clock.push(14, 1, {2: dead})
	clock.push(16, 1, {2: first})
	_expect(clock.rewind(12*16, 17, 1, 50) and clock.pose(2).is_empty(), "revived an old life")
	clock.push(18, 1, {2: second})
	var swap := second.duplicate()
	swap[7] = 0
	clock.push(20, 1, {2: swap})
	_expect(not clock.can_interpolate(2), "cross-team interpolation")
	var moved := swap.duplicate()
	moved[0] = Vector3.RIGHT * 6.0
	clock.push(22, 1, {2: moved})
	_expect(not clock.can_interpolate(2), "interpolated across a teleport")
	clock.push(24, 2, {2: first})
	_expect(not clock.rewind(22*16, 24, 2, 100), "old epoch survived")
	# A full room publishes every third tick. Irregular and missing arrivals
	# must not pull the simulation back or extrapolate through walls.
	var latest := 24
	var last := 0
	for t in range(25, 225):
		if t % 3 == 0 and t % 15 != 0:
			var entry := first.duplicate()
			entry[0] = Vector3.RIGHT * (t - 24) * 0.03
			clock.push(t, 2, {2: entry}, 3)
			latest = t
		_expect(clock.advance(1.0 / 128), "clock lost target")
		var current := clock.view_stamp()
		_expect(current >= last and current <= latest*16 and current >= (latest-7)*16, "playback beyond history")
		last = current
	print("TIMELINE_CHECK loss=1/5 stride=3 bounds=ok")


func _check_hits() -> void:
	var actor: Fighter = game.remote_fighters[2]
	var shooter: Fighter = game.local_player
	var shot := {"origin": Vector3(0,1.12,-14.5), "direction": Vector3.BACK, "weapon": Fighter.RIFLE, "shots": 1}
	var pose := actor.proxy_state()
	pose[0] = Vector3(0,0,-11)
	var now := Vector3(1.25,0,-11)
	actor.position = now
	game._timeline.push(50, game.duel.epoch, {2: pose})
	_expect(game._timeline.rewind(50*16, 58, game.duel.epoch, 50), "failed to sample a published pose")
	_expect(game._cast(shot, shooter).victim_id == 0, "current miss required for control")
	_expect(game._cast(shot, shooter, true).victim_id == 2 and actor.position == now, "historical shot moved body or missed")
	actor.team = 0
	_expect(game._cast(shot, shooter, true).victim_id == 0, "rewind hit a teammate")
	actor.team = 1
	actor.set_alive(false)
	_expect(game._cast(shot, shooter, true).victim_id == 0, "rewind hit a dead player")
	actor.set_alive(true)
	# D/01 spawn crate at (3, 0.6, 12.2) is solid and shields the target.
	pose = actor.proxy_state()
	pose[0] = Vector3(3,0,10.8)
	shot.origin = Vector3(3,0.85,14.5)
	game._timeline.push(52, game.duel.epoch, {2: pose})
	_expect(game._timeline.rewind(52*16, 56, game.duel.epoch, 20), "cover timing fixture")
	var hit: Dictionary = game._cast(shot, shooter, true)
	_expect(hit.victim_id == 0 and hit.end.z > 12.0, "historical hit bypassed hard cover")
	var ground: Vector3 = game._ground_for_bomb(Vector3(0,3,-14))
	_expect(absf(ground.y) < 0.01, "midair drop did not reach the floor")
	print("REWIND_CHECK hit=1 current=0 teammate=0 dead=0 covered=0")


func _check_commands() -> void:
	var sim: Dictionary = game._peer_sim[2]
	for i in 32:
		var cmd := {"seq": i, "epoch": game.duel.epoch, "fire": i == 12, "fire_pressed": i == 12,
			"move": Vector2.RIGHT, "weapon": Fighter.M4A1S, "fire_alt": i == 21, "drop_c4": i == 25}
		game._enqueue_peer_input(2, cmd)
	var taps := 0
	var secondary := 0
	var drops := 0
	var size: int = sim.queue.size()
	while not sim.queue.is_empty():
		var cmd: Dictionary = game._next_peer_command(2, game.remote_fighters[2])
		taps += int(cmd.fire_pressed)
		secondary += int(cmd.fire_alt)
		drops += int(cmd.drop_c4)
	_expect(size <= 8 and sim.ack == 31 and taps == 1 and secondary == 1 and drops == 1, "burst coalescing lost an edge or stayed backlogged")
	game._enqueue_peer_input(2, {"seq": 32, "epoch": game.duel.epoch - 1, "fire_pressed": true})
	_expect(sim.queue.is_empty(), "command from a previous round")
	game.duel.phase = "live"
	game._live_ticks = 16*128
	game._enqueue_peer_input(2, {"seq": 33, "epoch": game.duel.epoch, "weapon": Fighter.AWP})
	var cmd: Dictionary = game._next_peer_command(2, game.remote_fighters[2])
	_expect(cmd.weapon == Fighter.M4A1S, "guest switched primary after buy time")
	game._live_ticks = 0
	game.duel.phase = "waiting"


func _check_codec() -> void:
	var actor: Fighter = game.remote_fighters[2]
	var shooter: Fighter = game.local_player
	var duel: Dictionary = game.duel.state()
	var util := {"n": [[23, 1, Vector3.UP, Vector3.FORWARD]], "s": [[12, Vector3.ONE, 810]]}
	var proxies := {1: shooter.proxy_state(), 2: actor.proxy_state()}
	var common := Codec.world(88, 2, duel, proxies, util)
	for slot in [Fighter.RIFLE, Fighter.M4A1S, Fighter.AWP, Fighter.PISTOL, Fighter.KNIFE]:
		actor.weapon = slot
		actor.reset_equipment()
		for i in 24:
			actor.step({"fire_pressed": i == 0 or i == 18}, 1.0 / 128.0)
		var state := actor.state()
		var mine := Codec.personal(state)
		var restored := Codec.decode(common, 99, mine)
		_expect(restored.self == state and restored.proxies == proxies and restored.util == util, "MP/8 lost weapon or utility state")
		_expect(restored.tick == 88 and restored.ack == 99 and restored.duel.epoch == game.duel.epoch, "MP/8 lost tick, epoch or ack")
	_expect(not Codec.decode(common, 100, PackedByteArray()).has("self"), "spectator given personal prediction data")
	_expect(Codec.decode(PackedByteArray([0,0,1]), 100, PackedByteArray()).is_empty(), "invalid world length")
	_expect(Codec.decode(common, 100, PackedByteArray([1])).is_empty(), "truncated personal state")
	_expect(TrialLink.INPUT_BYTES * TrialLink.INPUT_HISTORY <= 1024 and TrialLink.INPUT_HISTORY >= 32, "oversized or truncated input history")


func _check_reservation() -> void:
	game.link.is_host = false
	game._pending_primary = Fighter.AWP
	var state: Dictionary = game.duel.state()
	state.epoch += 1
	state.phase = "freeze"
	var snap := {"tick": 101, "ack": 9, "duel": state, "self": game.local_player.state(),
		"proxies": {1: game.local_player.proxy_state(), 2: game.remote_fighters[2].proxy_state()}}
	game._reconcile_team(snap)
	_expect(game.requested_weapon == Fighter.AWP and game._pending_primary == -1, "new spawn overwrote guest reservation")
