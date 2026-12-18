extends SceneTree
## Run on the Dummy driver in real time, without --fixed-fps. Check actual
## stereo frames downstream of the SFX limiter, filters and volume fader.

const F := preload("res://fighter.gd")
const EYE := Vector3(0, 80, 0)
var game: Node3D
var capture := AudioEffectCapture.new()
var probe := AudioStreamWAV.new()
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game._allow_headless_audio = true
	game.camera.global_position = EYE
	game.camera.rotation = Vector3.ZERO
	Engine.max_fps = 128
	capture.buffer_length = 1.5
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	_make_probe()
	await _check_tracking()
	game._build_spatial_voices(24)
	await _check_volume()
	await _check_direction()
	await _check_cover()
	await _check_cancel()
	await _check_overlap()
	AudioServer.remove_bus_effect(0, slot)
	game.free()
	for message in errors:
		push_error(message)
	print("AUDIO_MIX_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _make_probe() -> void:
	var data := PackedByteArray()
	data.resize(9600)
	for i in 4800:
		var t := TAU * i / 48000.0
		data.encode_s16(i * 2, int(3000 * (sin(400 * t) + sin(7200 * t))))
	probe.data = data
	probe.format = AudioStreamWAV.FORMAT_16_BITS
	probe.mix_rate = 48000
	probe.loop_mode = AudioStreamWAV.LOOP_FORWARD
	probe.loop_end = 4800


func _frames(seconds: float) -> PackedVector2Array:
	var count := ceili(AudioServer.get_mix_rate() * seconds)
	var deadline := Time.get_ticks_msec() + 3000
	while capture.get_frames_available() < count:
		if Time.get_ticks_msec() >= deadline:
			_fail("Dummy mixer stalled")
			quit(1)
			return PackedVector2Array()
		await process_frame
	return capture.get_buffer(capture.get_frames_available())


func _measure(frames: PackedVector2Array) -> Dictionary:
	var energy := Vector2.ZERO
	var diff := 0.0
	var peak := 0.0
	var prev := Vector2.ZERO
	for v in frames:
		energy += v * v
		peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
		diff += v.distance_squared_to(prev)
		prev = v
	var total := energy.x + energy.y
	return {
		"db": linear_to_db(sqrt(total / (2.0 * frames.size()))),
		"lr": linear_to_db(sqrt(energy.x / maxf(energy.y, 1e-12))),
		"hf": sqrt(diff / maxf(total, 1e-12)),
		"peak": peak,
	}


func _steady() -> Dictionary:
	# Let the audio-thread command queue, filters and volume ramps settle.
	capture.clear_buffer()
	var buf := await _frames(0.16)
	return _measure(buf.slice(buf.size() - 3072))


func _check_tracking() -> void:
	SpatialAudio.set_volume(100)
	game._play_spatial_sound(probe, EYE + Vector3.FORWARD * 6.0, "utility")
	var voice: AudioStreamPlayer3D = game._world_spatial_audio[0]
	var front := await _steady()
	game.camera.rotation.y = PI
	game._track_spatial_audio(0.06)
	var rear := await _steady()
	if voice.bus != SpatialAudio.BUS_REAR or front.hf < 0.3 or rear.hf >= front.hf * 0.65:
		_fail("A playing world sound did not acquire the rear filter")
	game.camera.rotation.y = 0.0
	game._track_spatial_audio(0.06)
	var back := await _steady()
	if back.hf <= rear.hf * 1.5 or voice.bus != SpatialAudio.BUS_DIRECT:
		_fail("Rear filter remained active after turning back")
	print("MIX_TURN hf=%.3f/%.3f/%.3f" % [front.hf, rear.hf, back.hf])
	voice.stop()


func _check_volume() -> void:
	for category in ["footstep", "shot_awp"]:
		var v: AudioStreamPlayer3D = game._opponent_audio[game._opponent_voice]
		var origin := EYE + Vector3.FORWARD * 0.1
		if category == "footstep":
			origin.y -= F.STAND_EYE
		game._play_spatial_sound(probe, origin, category)
		var db := []
		for level in [100, 50, 10, 0]:
			game.options["volume"] = level
			game._apply_options()
			var m := await _steady()
			db.append(snappedf(m.db, 0.01))
			if level == 0 and m.peak > 0.000001:
				_fail(category + " leaked at zero volume")
		print("MIX_FADER ", category, " 100/50/10/0 dB=", db)
		if db[0] < -48 or absf(db[0] - db[1] - 6.02) > 0.35 or absf(db[0] - db[2] - 20.0) > 0.35:
			_fail(category + " near-field gain ignored slider")
		v.stop()
	SpatialAudio.set_volume(100)
	await _steady()


func _check_direction() -> void:
	var sign_db := []
	var levels := []
	for offset: Vector3 in [Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD * 2.0]:
		capture.clear_buffer()
		game._play_motion_sound(0, false, EYE + offset * 6.0 - Vector3.UP * F.STAND_EYE)
		var m := _measure(await _frames(0.30))
		sign_db.append(snappedf(m.lr, 0.1))
		levels.append(snappedf(m.db, 0.1))
	if sign_db[0] < 10 or absf(sign_db[1]) > 0.5 or sign_db[2] > -10:
		_fail("Left/center/right separation on real steps")
	if levels[1] < -50 or levels[4] > levels[1] - 3.0:
		_fail("Far step did not fade")
	print("MIX_FEET left/front/right/rear/far lr_db=", sign_db, " rms_db=", levels)


func _check_cover() -> void:
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 5.0, 0.3)
	collision.shape = box
	wall.add_child(collision)
	wall.position = EYE + Vector3.FORWARD * 3
	game.add_child(wall)
	await physics_frame
	await physics_frame
	var voice: AudioStreamPlayer3D = game._opponent_audio[game._opponent_voice]
	game._play_spatial_sound(probe, EYE + Vector3.FORWARD * 6, "shot_rifle")
	var covered := await _steady()
	if voice.bus != SpatialAudio.BUS_OCC1:
		_fail("Expected a single wall")
	game.camera.global_position = EYE + Vector3.RIGHT * 4
	for tick in 4:
		game._track_spatial_audio(0.05)
	var exposed := await _steady()
	if voice.bus != SpatialAudio.BUS_DIRECT or exposed.hf < covered.hf * 2.0:
		_fail("Moving clear of a wall did not restore the direct signal")
	print("MIX_COVER hf=%.3f/%.3f" % [covered.hf, exposed.hf])
	voice.stop()
	wall.queue_free()
	game.camera.global_position = EYE
	await _steady()


func _check_cancel() -> void:
	var actor: TrialFighter = game.local_player
	actor.respawn(Vector3.ZERO, 0)
	actor.weapon = F.M4A1S
	game._step_weapon_audio(actor, {"fire_alt": true})
	if not game._mechanism.playing or game._mechanism.stream != game._m4_sounds["silencer_detach"]:
		_fail("Silencer action did not start")
	game._step_weapon_audio(actor, {"weapon": F.KNIFE})
	if game._mechanism.playing:
		_fail("Switching to knife did not stop the thread sound")
	actor.respawn(Vector3.ZERO, 0)
	actor.weapon = F.AWP
	game._step_weapon_audio(actor, {"fire": true, "fire_pressed": true})
	game._step_weapon_audio(actor, {"weapon": F.PISTOL})
	for tick in 64:
		game._step_weapon_audio(actor, {})
	if game._mechanism.playing:
		_fail("Switching canceled AWP but its bolt still played")
	print("MIX_CANCEL silencer=1 bolt=1")


func _check_overlap() -> void:
	var cursor: int = game._opponent_voice
	var front := EYE + Vector3.FORWARD * 3.0
	game._play_spatial_sound(probe, EYE + Vector3.RIGHT * 44.0, "footstep")
	if game._opponent_voice != cursor:
		_fail("Inaudible event stole a voice")
	capture.clear_buffer()
	for i in 24:
		game._play_spatial_sound(probe, EYE + Vector3.LEFT * (20.0 + i), "shot_rifle")
	game._play_spatial_sound(probe, front, "c4")
	game._play_spatial_sound(probe, front - Vector3.UP * F.STAND_EYE, "footstep")
	for i in 36:
		game._play_spatial_sound(probe, EYE + Vector3.RIGHT * 15.0, "shot_rifle")
	var active := []
	for v: AudioStreamPlayer3D in game._opponent_audio:
		if v.playing:
			active.append(v.get_meta("spatial_category"))
	if active.size() != 24 or not active.has("c4") or not active.has("footstep"):
		_fail("Saturated pool dropped the nearby step or bomb: " + str(active))
	for i in 10:
		game._play_weapon_sound(F.RIFLE)
	game._play_weapon_sound(F.AWP)
	game._play_hit_sound(F.HIT_HEAD)
	var burst := _measure(await _frames(0.35))
	if burst.peak > 0.91 or burst.peak < 0.8:
		_fail("Unexpected simultaneous fire peak " + str(burst.peak))
	game._play_utility_2d("flash_ring")
	game._reset_player()
	var silence := await _steady()
	if silence.peak > 0.000001:
		_fail("Reset left stale sound")
	print("MIX_OVERLAP voices=", active.size(), " peak_db=", snappedf(linear_to_db(burst.peak), 0.01), " reset_peak=", silence.peak)


func _fail(message: String) -> void:
	errors.append(message)
