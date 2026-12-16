extends SceneTree
## godot --headless --path . --fixed-fps 128 --script res://combat_feedback_check.gd

const Game = preload("res://main.gd")
const AudioCheck = preload("audio_check.gd")
const Fighter = preload("res://fighter.gd")
const DT := 1.0 / 128.0

# Keep the ordinary input, prediction, physics and raycast paths. Capture only
# the ENet boundary here; duel_network_check runs the same paths in two processes.
class TestLink extends TrialLink:
	var last_input: Dictionary
	var events: Array[Dictionary] = []

	func _ready() -> void:
		add_child(_join_timeout)

	func send_input(command: Dictionary) -> void:
		last_input = command.duplicate()

	func send_snapshot(_world_state: Dictionary) -> void:
		pass

	func send_shot(event: Dictionary) -> void:
		events.append(event.duplicate())

var game: Game
var wire := TestLink.new()
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game._smoke = "--combat-check"
	game.add_child(wire)
	game.link = wire
	wire.remote_ready = true
	wire.is_host = true
	game._arrive()
	await _check_freeze()
	await _check_hitgroups()
	_check_damage_feedback()
	await _check_movement_audio()
	errors.append_array(AudioCheck.feedback_errors(game))
	await _check_prediction()
	game.free()
	for problem in errors:
		push_error(problem)
	print("COMBAT_FEEDBACK_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)

func _expect(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _attack(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tick() -> void:
	await physics_frame
	game._physics_process(DT)

func _check_freeze() -> void:
	var actor := game.local_player
	var remote := game.remote_player
	var start := actor.position
	var remote_start := remote.position
	var epoch := game.duel.epoch
	_expect(game.duel.phase == "freeze" and game.duel.remaining == 2, "Missing opening freeze")
	_expect(game.hud._round_result.text == "准备阶段 · 2 秒后开局", "Missing initial HUD countdown")
	game.aim = Vector2(0.45, -0.12)
	_key(KEY_2, true)
	_key(KEY_2, false)
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	_attack(true)
	for tick in 192:
		if tick == 100:
			actor.rounds[Fighter.PISTOL] -= 1
			_key(KEY_R, true)
			_key(KEY_R, false)
		game._enqueue_remote({"seq": tick, "epoch": epoch, "move": Vector2.RIGHT,
			"yaw": 0.6, "pitch": -0.2, "weapon": Fighter.PISTOL, "jump": true,
			"jump_held": true, "reload": true, "fire": true, "fire_pressed": true})
		await _tick()
		_expect(actor.position.distance_to(start) < 0.025 and remote.position.distance_to(remote_start) < 0.025,
			"A frozen player moved or jumped")
		_expect(actor.shots == 0 and remote.shots == 0, "A frozen player fired")
		_expect(actor.reloading == 0.0, "A frozen player started reloading")
		if tick < 191:
			_expect(game.duel.phase == "freeze", "Freeze ended before 192 ticks")
		if tick == 63:
			_expect(game.duel.remaining == 1, "Countdown did not reach one second at tick 64")
		if tick == 140:
			_key(KEY_F, true)
			_key(KEY_F, false)
			_expect(game._viewmodel._state == "inspect", "Inspect input was blocked during freeze")
			_key(KEY_ESCAPE, true)
			_key(KEY_ESCAPE, false)
			_expect(not game.active_play, "Esc did not open the menu during freeze")
			_key(KEY_ESCAPE, true)
			_key(KEY_ESCAPE, false)
	_expect(game.duel.phase == "live" and game.duel.epoch == epoch and game.duel.round_number == 1,
		"Entering live changed the epoch or round")
	_expect(is_equal_approx(actor.yaw, 0.45) and is_equal_approx(actor.pitch, -0.12) and actor.weapon == Fighter.PISTOL,
		"Local look or weapon was blocked or reset at unlock")
	_expect(is_equal_approx(remote.yaw, 0.6) and is_equal_approx(remote.pitch, -0.2) and remote.weapon == Fighter.PISTOL,
		"Remote look or weapon was blocked or reset at unlock")
	_expect(actor.grounded and remote.grounded and game.duel.remaining == 0 and actor.rounds[Fighter.PISTOL] == 11,
		"Live started with a second spawn")
	await _tick()
	_expect(actor.shots == 1 and actor.velocity.y > 0.0 and actor.accuracy_speed > 0.0,
		"First live input did not unlock attack, jump and movement")
	_key(KEY_W, false)
	_key(KEY_SPACE, false)
	_attack(false)
	print("COMBAT_FREEZE ticks=192 round=", game.duel.round_number, " epoch=", epoch,
		" live_shots=", actor.shots)

func _check_hitgroups() -> void:
	var actor := game.local_player
	var victim := game.remote_player
	# Test on D/01's raised center table so using absolute world Y would fail.
	victim.respawn(Vector3(0, 0.75, 0), 0.0)
	actor.respawn(Vector3(1.1, 0.75, 0), 0.0)
	var groups := [Fighter.HIT_HEAD, Fighter.HIT_BODY, Fighter.HIT_STOMACH, Fighter.HIT_LEG]
	var ratios := [0.89, 0.65, 0.46, 0.21]
	# CS2 armored hitgroup damages at ~0.69 m ray hit distance (actor at x=1.1 -> hull face x=0.4064):
	# USP-S [70, 17, 21, 26], AK-47 [111, 27, 34, 26], Knife LMB [34, 34, 34, 34], AWP [448, 112, 140, 86], M4A1-S [92, 26, 33, 28].
	_expect([Fighter.HIT_NONE, Fighter.HIT_BODY, Fighter.HIT_HEAD, Fighter.HIT_LEG] == [0, 1, 2, 3],
		"Hitgroup IDs differ from the network contract")
	var rays := 0
	for crouch in [false, true]:
		for tick in 48:
			await physics_frame
			victim.step({"crouch": crouch}, DT)
		_expect(is_equal_approx(victim.stance_ratio(), 1.0 if crouch else 0.0), "Test stance did not settle")
		var height: float = Fighter.DUCK_HEIGHT if crouch else Fighter.STAND_HEIGHT
		for weapon in [Fighter.PISTOL, Fighter.RIFLE, Fighter.KNIFE, Fighter.AWP, Fighter.M4A1S]:
			for i in groups.size():
				# In a deep CS2 crouch, knees fold forward (-Z), leaving realistic empty air behind the calves.
				var z_off := -0.14 if (crouch and groups[i] == Fighter.HIT_LEG) else 0.0
				var origin := victim.global_position + Vector3(1.1, height * ratios[i], z_off)
				var shot := {"origin": origin, "direction": Vector3.LEFT, "range": Fighter.KNIFE_REACH,
					"weapon": weapon, "shots": 1}
				var hit := game._cast(shot, actor)
				var exp_dmg := game.DuelMatch.damage_for(weapon, groups[i], origin.distance_to(hit.end))
				_expect(hit.target == 99 and hit.hitgroup == groups[i] and hit.damage == exp_dmg,
					"Ray mismatch crouch=%s weapon=%d group=%d: %s exp=%d" % [crouch, weapon, groups[i], hit, exp_dmg])
				rays += 1
		# Verify true CS2 16-capsule precision: empty air inside the 32 u movement box MUST MISS!
		var miss_beside_head := game._cast({
			"origin": victim.global_position + Vector3(0.28, height * 0.90, 1.5),
			"direction": Vector3.FORWARD, "weapon": Fighter.RIFLE, "shots": 1,
		}, actor)
		_expect(miss_beside_head.target == 0 and miss_beside_head.hitgroup == Fighter.HIT_NONE,
			"Shot in empty air beside head (x=0.28m) must MISS (CS2 capsule hitbox), got: %s" % miss_beside_head)
		var miss_beside_waist := game._cast({
			"origin": victim.global_position + Vector3(0.34, height * 0.46, 1.5),
			"direction": Vector3.FORWARD, "weapon": Fighter.RIFLE, "shots": 1,
		}, actor)
		_expect(miss_beside_waist.target == 0 and miss_beside_waist.hitgroup == Fighter.HIT_NONE,
			"Shot in empty air outside waist (x=0.34m) must MISS, got: %s" % miss_beside_waist)
		# Verify CS2 yaw-rotated capsule alignment & arm-penetration headshot priority!
		if not crouch:
			var miss_between_ankles := game._cast({
				"origin": victim.global_position + Vector3(0.0, height * 0.14, 1.5),
				"direction": Vector3.FORWARD, "weapon": Fighter.RIFLE, "shots": 1,
			}, actor)
			_expect(miss_between_ankles.target == 0 and miss_between_ankles.hitgroup == Fighter.HIT_NONE,
				"Front shot cleanly between standing ankles must MISS, got: %s" % miss_between_ankles)
			var hit_leg_front := game._cast({
				"origin": victim.global_position + Vector3(0.13, height * 0.21, 1.5),
				"direction": Vector3.FORWARD, "weapon": Fighter.RIFLE, "shots": 1,
			}, actor)
			_expect(hit_leg_front.target == 99 and hit_leg_front.hitgroup == Fighter.HIT_LEG,
				"Front shot directly on right shin capsule must hit LEG, got: %s" % hit_leg_front)
			# Shooting upward through raised left hand toward head MUST prioritize HIT_HEAD (CS2 penetration rule)!
			var pose_s := Cs2Hitbox.compute_pose(0.0, 0.0, Cs2Hitbox.W_RIFLE)
			var hand_world := victim.global_position + (pose_s["hand_l"] as Vector3)
			var head_world := victim.global_position + (pose_s["head_pivot"] as Vector3)
			var pen_dir := (head_world - hand_world).normalized()
			var pen_hit := game._cast({
				"origin": hand_world - pen_dir * 1.2,
				"direction": pen_dir, "weapon": Fighter.RIFLE, "shots": 1,
			}, actor)
			_expect(pen_hit.target == 99 and pen_hit.hitgroup == Fighter.HIT_HEAD,
				"Shot passing through raised hand into head must award HIT_HEAD, got: %s" % pen_hit)
	print("COMBAT_RAYS poses=2 casts=", rays, " CS2_16_capsule_hitboxes=verified")

func _hit(weapon: int, group: int) -> Dictionary:
	return {"target": 99, "weapon": weapon, "hitgroup": group, "damage": game.DuelMatch.damage_for(weapon, group)}

func _check_damage_feedback() -> void:
	var hud := game.hud
	var head := _hit(Fighter.RIFLE, Fighter.HIT_HEAD)
	var body := _hit(Fighter.PISTOL, Fighter.HIT_BODY)
	game._show_hit({"target": 3})
	_expect(hud.hit_label.text == "命中靶标  03", "Practice hit label changed")
	game._show_hit(body)
	_expect(hud.hit_label.text == "命中对手  -17" and game._hit_audio.stream == game.HIT_BODY_SOUND,
		"Body hit label or feedback sound is incorrect")
	game._show_hit(head)
	_expect(hud.hit_label.text == "爆头  -111" and game._hit_audio.stream == game.HIT_HEAD_SOUND,
		"Headshot label or feedback sound is incorrect")
	game.duel.resolve_hits({}, body)
	_expect(game.duel.hp == [83, 100] and hud._damage_edge.visible, "Incoming live damage did not flash")
	hud._process(0.14)
	_expect(hud._damage_edge.visible and hud._damage_edge.modulate.a > 0.0 and hud._damage_edge.modulate.a < 1.0,
		"Damage flash did not fade partway through")
	hud._process(0.141)
	_expect(not hud._damage_edge.visible, "Damage flash remained after 0.28 seconds")
	for _k in 5:
		game.duel.resolve_hits({}, body)
	_expect(hud._kill_label.text == "对手  [USP-S]  我方" and hud._killfeed.visible, "Missing ordinary killfeed")
	for tick in game.duel.INTERMISSION_TICKS:
		game.duel.advance()
	_expect(game.duel.phase == "freeze" and not hud._killfeed.visible and not hud._damage_edge.visible,
		"New round retained old feedback")
	for tick in game.duel.FREEZE_TICKS:
		game.duel.advance()
	game.duel.resolve_hits(head, head)
	var feed := "我方  [AK-47 · 爆头]  对手\n对手  [AK-47 · 爆头]  我方"
	_expect(game.duel.winner == -1 and game.duel.score == [0, 1] and hud._killfeed.visible and hud._kill_label.text == feed,
		"Simultaneous headshots should show both kills and award neither side a point")
	hud._process(3.49)
	_expect(hud._killfeed.visible, "Killfeed expired too early")
	hud._process(0.02)
	hud.set_duel_state(game.duel.state(), 0, true)
	_expect(not hud._killfeed.visible, "Expired killfeed reappeared for an unchanged snapshot")
	print("COMBAT_HUD body=17 head=111 flash_s=0.28 feed_s=3.5 mutual_entries=", game.duel.kills.size())

func _check_movement_audio() -> void:
	var actor := game.local_player
	game.duel.begin()
	for tick in game.duel.FREEZE_TICKS:
		game.duel.advance()
	var counts := []
	for mode in ["run", "walk", "crouch"]:
		actor.respawn(Vector3(-4, 0.02, 14.5), 0.0)
		game._reset_motion_audio()
		wire.events.clear()
		for tick in 200:
			await physics_frame
			game._step_with_audio(actor, {"move": Vector2.RIGHT, "walk": mode == "walk", "crouch": mode == "crouch"})
		var steps := wire.events.size()
		counts.append(steps)
		_expect(actor.position.x > -2.0, "No measurable travel in " + mode)
		if mode == "run":
			_expect(steps >= 3, "Running emitted too few footsteps")
			for i in steps:
				_expect(wire.events[i].motion_sound == i % 4, "Wrong step variant or spurious spawn landing")
				if i > 0:
					var previous: Vector3 = wire.events[i - 1].origin
					_expect(absf(previous.distance_to(wire.events[i].origin) - 2.05) < 0.06, "Footstep spacing drifted")
		else:
			_expect(steps == 0, "Unexpected footsteps during " + mode)
	wire.events.clear()
	for tick in 150:
		await physics_frame
		game._step_with_audio(actor, {"jump": tick == 0})
	_expect(actor.grounded and wire.events.size() == 1 and wire.events[0].motion_sound == game.LAND_SOUND
		and game._local_motion.stream == game.MOTION_SOUNDS[game.LAND_SOUND], "Jump did not produce exactly one landing sound")
	print("COMBAT_MOTION steps_run_walk_crouch=", counts, " landings=", wire.events.size())

func _check_prediction() -> void:
	wire.is_host = false
	game._arrive()
	var start := game.local_player.position
	var epoch := game.duel.epoch
	_key(KEY_2, true)
	_key(KEY_2, false)
	_key(KEY_D, true)
	_key(KEY_SPACE, true)
	_attack(true)
	game.aim = Vector2(-0.4, 0.16)
	for tick in 132:
		await _tick()
	var sent := wire.last_input
	_expect(sent.move == Vector2.ZERO and not sent.jump and not sent.fire and not sent.fire_pressed and not sent.reload,
		"Guest transmitted live actions during freeze")
	_expect(game.local_player.position.distance_to(start) < 0.025 and game.local_player.shots == 0
		and game.local_player.weapon == Fighter.PISTOL and is_equal_approx(game.local_player.yaw, -0.4),
		"Guest predicted movement/fire or lost weapon/look during freeze")
	var live := game.duel.state()
	live.phase = "live"
	live.remaining = 0
	game._queue_snapshot({"tick": 192, "ack": sent.seq - 3, "duel": live, "host": game.remote_player.state(),
		"guest": game.local_player.state()})
	await _tick()
	_expect(game.duel.epoch == epoch and game.local_player.shots == 1 and game.local_player.velocity.y > 0.0
		and game.local_player.accuracy_speed > 0.0, "Guest unlock or replay duplicated or lost the first live command")
	print("COMBAT_PREDICTION frozen_ticks=132 replay=3 live_shots=", game.local_player.shots)
	_key(KEY_D, false)
	_key(KEY_SPACE, false)
	_attack(false)
