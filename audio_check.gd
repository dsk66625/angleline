extends SceneTree
## godot --headless --path . --script res://audio_check.gd

var Game: Script
var Fighter: Script
var PLAY_SCENE: PackedScene
var errors: Array[String] = []
const KNIFE_V098_SHA256 := "03f43da0411289bfc86e98f52b944a48ad6b634b36e0b5ddd836b08043f92ca9"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_load_requested_pack()
	Game = load("res://main.gd")
	Fighter = load("res://fighter.gd")
	PLAY_SCENE = load("res://main.tscn")
	if Game == null or Fighter == null or PLAY_SCENE == null:
		_expect(false, "Could not load game resources")
		_finish()
		return
	var game: Node3D = PLAY_SCENE.instantiate()
	root.add_child(game)
	_expect(game._audio.size() == 10, "Expected 10 round-robin audio voices")
	_expect(game._sounds.size() == 3, "Missing weapon audio bank")
	_expect(game._sounds[Fighter.PISTOL].size() == 3, "USP-S needs three variants")
	_expect(game._sounds[Fighter.RIFLE].size() == 3, "AK needs three variants")
	_expect(game._sounds[Fighter.KNIFE].size() == 1, "Knife audio must remain unchanged")
	var knife: AudioStreamWAV = game._sounds[Fighter.KNIFE][0]
	var knife_hash := HashingContext.new()
	knife_hash.start(HashingContext.HASH_SHA256)
	knife_hash.update(knife.data)
	_expect(knife.mix_rate == 22050 and knife.data.size() == 6000, "Knife PCM format changed")
	_expect(knife_hash.finish().hex_encode() == KNIFE_V098_SHA256, "Knife PCM differs from v0.9.8")

	for which in [Fighter.PISTOL, Fighter.RIFLE]:
		var first_data: PackedByteArray = game._sounds[which][0].data
		for index in game._sounds[which].size():
			var sound: AudioStreamWAV = game._sounds[which][index]
			var label := "USP-S" if which == Fighter.PISTOL else "AK"
			label += " variant %d" % (index + 1)
			_expect(sound.format == AudioStreamWAV.FORMAT_16_BITS, label + " is not 16-bit PCM")
			_expect(sound.mix_rate == 48000, label + " is not 48 kHz")
			_expect(sound.stereo, label + " is not stereo")
			var expected_length := 0.58 if which == Fighter.PISTOL else 0.84
			_expect(absf(sound.get_length() - expected_length) < 0.002, label + " has wrong duration")
			var peak := 0
			for offset in range(0, sound.data.size(), 2):
				peak = maxi(peak, absi(sound.data.decode_s16(offset)))
			_expect(peak > 10000 and peak < 32000, label + " peak is silent or clipped: %d" % peak)
			_expect(sound.data.decode_s16(sound.data.size() - 2) == 0, label + " has a nonzero tail")
			_expect(sound.data.decode_s16(sound.data.size() - 4) == 0, label + " has a nonzero tail")
			if index > 0:
				_expect(sound.data != first_data, label + " duplicates variant 1")

	for index in 12:
		game._play_weapon_sound(Fighter.RIFLE)
		var voice: AudioStreamPlayer = game._audio[index % game._audio.size()]
		var expected: AudioStreamWAV = game._sounds[Fighter.RIFLE][index % 3]
		_expect(voice.stream == expected, "AK round-robin selected the wrong voice or variant")
	_expect(game._audio_next == 2, "AK voice cursor did not wrap after ten shots")
	_expect(game._sound_next[Fighter.RIFLE] == 12, "AK variant cursor is incorrect")
	for index in 6:
		game._play_weapon_sound(Fighter.PISTOL)
		var voice: AudioStreamPlayer = game._audio[(2 + index) % game._audio.size()]
		var expected: AudioStreamWAV = game._sounds[Fighter.PISTOL][index % 3]
		_expect(voice.stream == expected, "USP-S round-robin selected the wrong voice or variant")
	_expect(game._sound_next[Fighter.PISTOL] == 6, "USP-S variant cursor is incorrect")
	_expect(game._audio_next == 8, "Shared voice cursor is incorrect after USP-S shots")

	game.options["volume"] = 37
	game._apply_options()
	var expected_db := linear_to_db(0.37)
	var master := AudioServer.get_bus_index(SpatialAudio.BUS_MASTER)
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(master), expected_db), "Wrong SFX master gain")
	for voice in game._audio:
		_expect(voice.bus == SpatialAudio.BUS_MASTER, "Weapon voice bypassed the volume slider")
	# A duel creates the spatial voice pool used by the other player's footsteps.
	game._arrive()
	_expect(not game._opponent_audio.is_empty(), "Duel has no spatial voices for the opponent")
	errors.append_array(feedback_errors(game))
	await _check_spatial_and_surfaces(game)
	_check_mechanisms(game)
	_check_bomb_events(game)
	await _check_impacts(game)

	var voice_count: int = game._audio.size()
	for voice in game._audio:
		voice.stop()
		voice.stream = null
	game.queue_free()
	await process_frame
	await process_frame
	_finish(voice_count)


static func feedback_errors(game: Node) -> Array[String]:
	var problems: Array[String] = []
	var sounds: Array = [game.HIT_BODY_SOUND, game.HIT_HEAD_SOUND]
	sounds.append_array(game.MOTION_SOUNDS)
	var unique_audio := {}
	for sound: AudioStreamWAV in sounds:
		var label := sound.resource_path.get_file()
		var data := sound.data
		if not sound.stereo or sound.format != AudioStreamWAV.FORMAT_16_BITS or sound.mix_rate != 48000:
			problems.append(label + " must be 48 kHz stereo PCM16")
			continue
		if data.size() < 8 or data.size() % 4 != 0:
			problems.append(label + " has incomplete stereo frames")
			continue
		var peak := 0
		for offset in range(0, data.size(), 2):
			peak = maxi(peak, absi(data.decode_s16(offset)))
		if peak < 1000 or peak >= 32767:
			problems.append("%s peak %d is silent or clipped" % [label, peak])
		if data.decode_u32(data.size() - 4) != 0:
			problems.append(label + " does not finish at zero in both channels")
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(data)
		unique_audio[digest.finish().hex_encode()] = true
	if unique_audio.size() != 7:
		problems.append("Expected seven distinct feedback sounds")

	var original_volume: int = game.options["volume"]
	var bus := AudioServer.get_bus_index(SpatialAudio.BUS_MASTER)
	for level in [0, 24, 83]:
		game.options["volume"] = level
		game._apply_options()
		if AudioServer.is_bus_mute(bus) != (level == 0):
			problems.append("SFX master mute mismatch")
		if level > 0 and not is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(level * 0.01)):
			problems.append("SFX master volume mismatch")
		if not is_equal_approx(game._local_motion.volume_db, -8.0):
			problems.append("Local movement lost its trim")
		for voice in [game._local_motion, game._hit_audio, game._mechanism, game._utility_audio] + game._audio + game._awp_audio + game._m4_audio + game._knife_audio:
			if voice.bus != SpatialAudio.BUS_MASTER:
				problems.append("Local voice bypassed volume control")
		for voice: AudioStreamPlayer3D in game._opponent_audio + game._world_spatial_audio:
			if AudioServer.get_bus_send(AudioServer.get_bus_index(voice.bus)) != SpatialAudio.BUS_MASTER or voice.max_distance <= 0:
				problems.append("Spatial voice lost its volume or distance attenuation")
	game.options["volume"] = original_volume
	game._apply_options()

	for group in [TrialFighter.HIT_HEAD, TrialFighter.HIT_BODY, TrialFighter.HIT_LEG]:
		game._play_hit_sound(group)
		var expected: AudioStreamWAV = game.HIT_HEAD_SOUND if group == TrialFighter.HIT_HEAD else game.HIT_BODY_SOUND
		if game._hit_audio.stream != expected:
			problems.append("Wrong confirmation sound for hitgroup %d" % group)
	if not game._opponent_audio.is_empty():
		var voice: AudioStreamPlayer3D = game._opponent_audio[game._opponent_voice]
		var origin := Vector3(-4.5, 0.01, 6.2)
		game.camera.global_position = origin + Vector3(0, 1.6, 3)
		game._play_motion_sound(game.LAND_SOUND, false, origin)
		if voice.stream != game.MOTION_SOUNDS[game.LAND_SOUND] or not voice.global_position.is_equal_approx(origin):
			problems.append("Opponent landing did not play at its world-space impact point")
	print("FEEDBACK_AUDIO sounds=", unique_audio.size(), " pcm_hz=48000 slider_levels=3 errors=", problems.size())
	return problems


func _check_spatial_and_surfaces(game: Node3D) -> void:
	# 1. Verify all 9 SpatialAudio buses and master limiter.
	for bus_name in SpatialAudio.ALL_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		_expect(idx >= 0, "Missing spatial audio bus: %s" % bus_name)
		if idx >= 0 and bus_name != SpatialAudio.BUS_MASTER:
			_expect(AudioServer.get_bus_send(idx) == SpatialAudio.BUS_MASTER,
				"Bus %s must route to SFX_Master" % bus_name)
	var m_idx := AudioServer.get_bus_index(SpatialAudio.BUS_MASTER)
	_expect(m_idx >= 0 and AudioServer.get_bus_effect_count(m_idx) >= 1
		and AudioServer.get_bus_effect(m_idx, 0) is AudioEffectHardLimiter,
		"SFX_Master must carry AudioEffectHardLimiter")
	_expect(game._listener != null and game._listener.get_parent() == game.camera and game._listener.is_current(),
		"Explicit AudioListener3D must be attached to camera and current")

	# 2. Verify all 5 surface footstep/landing banks (25 distinct 48 kHz stereo PCM16 WAVs).
	var surf_digests := {}
	var expected_surfaces := [
		SpatialAudio.SURFACE_CONCRETE,
		SpatialAudio.SURFACE_SAND,
		SpatialAudio.SURFACE_TUNNEL,
		SpatialAudio.SURFACE_WOOD,
		SpatialAudio.SURFACE_METAL,
	]
	for surf in expected_surfaces:
		var bank: Array = game.SURFACE_MOTION_SOUNDS.get(surf, [])
		_expect(bank.size() == 5, "Surface '%s' must have 4 steps + 1 landing" % surf)
		for s_idx in bank.size():
			var wav: AudioStreamWAV = bank[s_idx]
			_expect(wav != null and wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == 48000,
				"Surface '%s' clip #%d must be 48 kHz stereo PCM16" % [surf, s_idx])
			if wav != null:
				var pk := 0
				for off in range(0, wav.data.size(), 2):
					pk = maxi(pk, absi(wav.data.decode_s16(off)))
				_expect(pk > 2000 and pk < 32500, "Surface '%s' clip #%d peak out of range: %d" % [surf, s_idx, pk])
				_expect(wav.data.decode_u32(wav.data.size() - 4) == 0, "Surface '%s' clip #%d tail must be zero" % [surf, s_idx])
				var h := HashingContext.new()
				h.start(HashingContext.HASH_SHA256)
				h.update(wav.data)
				surf_digests[h.finish().hex_encode()] = true
	_expect(surf_digests.size() == 25, "Expected 25 distinct 5-surface motion clips, got %d" % surf_digests.size())

	# 3. Verify 360-degree directional resolution (azimuth, front/rear pinna, above/below elevation, distance profiles).
	var lis := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))
	var r_left := SpatialAudio.resolve(null, lis, Vector3(-6.0, 0.0, 0.0), "footstep")
	var r_right := SpatialAudio.resolve(null, lis, Vector3(6.0, 0.0, 0.0), "footstep")
	var r_front := SpatialAudio.resolve(null, lis, Vector3(0.0, 0.0, -6.0), "footstep")
	var r_rear := SpatialAudio.resolve(null, lis, Vector3(0.0, 0.0, 6.0), "footstep")
	var r_above := SpatialAudio.resolve(null, lis, Vector3(0.0, 2.0, -4.0), "footstep")
	var r_below := SpatialAudio.resolve(null, lis, Vector3(0.0, -2.0, -4.0), "footstep")
	_expect(float(r_left["right_dot"]) < -0.95 and float(r_right["right_dot"]) > 0.95, "Azimuth L/R projection wrong")
	_expect(r_front["bus"] == SpatialAudio.BUS_DIRECT, "Front clear LOS must use SFX_Direct")
	_expect(r_rear["bus"] == SpatialAudio.BUS_REAR and float(r_rear["db_offset"]) < float(r_front["db_offset"]),
		"Rear clear LOS must route to SFX_Rear with rear pinna attenuation")
	_expect(r_above["bus"] == SpatialAudio.BUS_ABOVE, "Elevated source must route to SFX_Above")
	_expect(r_below["bus"] == SpatialAudio.BUS_BELOW, "Below source must route to SFX_Below")
	for ears in [Fighter.STAND_EYE, Fighter.DUCK_EYE]:
		for pitch in [-1.2, 0.0, 1.2]:
			var facing := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.UP * ears)
			for tag in ["landing", "footstep"]:
				var front := SpatialAudio.resolve(null, facing, Vector3.FORWARD * 2.0, tag, ears)
				var back := SpatialAudio.resolve(null, facing, Vector3.BACK * 2.0, tag, ears)
				_expect(front.bus == SpatialAudio.BUS_DIRECT and back.bus == SpatialAudio.BUS_REAR, "Same-floor motion misclassified")
	var r_far_step := SpatialAudio.resolve(null, lis, Vector3(0.0, 1.6, -28.0), "footstep")
	_expect(float(r_far_step["db_offset"]) < -20.0, "Footstep near outer boundary must taper smoothly")
	_expect(float(SpatialAudio.PROFILES["knife"]["max"]) < float(SpatialAudio.PROFILES["footstep"]["max"])
		and float(SpatialAudio.PROFILES["footstep"]["max"]) < float(SpatialAudio.PROFILES["shot_suppressed"]["max"])
		and float(SpatialAudio.PROFILES["shot_suppressed"]["max"]) < float(SpatialAudio.PROFILES["shot_rifle"]["max"])
		and float(SpatialAudio.PROFILES["shot_rifle"]["max"]) < float(SpatialAudio.PROFILES["shot_awp"]["max"]),
		"CS2 audible radius hierarchy violated")

	# 4. Verify real Dust2 5-surface detection + multi-ray wall occlusion & corner diffraction.
	var Dust2: Script = load("res://dust2_world.gd")
	game._set_practice_map("DUST2", 0)
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var surface_probes := [
		{"name": "t_spawn_sand", "pos": Dust2.source_to_world(-1200.0, -820.0, 120.0), "want": SpatialAudio.SURFACE_SAND},
		{"name": "a_site_concrete", "pos": Dust2.source_to_world(1120.0, 2550.0, 96.0), "want": SpatialAudio.SURFACE_CONCRETE},
		{"name": "upper_tunnel", "pos": Dust2.source_to_world(-1650.0, 1200.0, 40.0), "want": SpatialAudio.SURFACE_TUNNEL},
		{"name": "b_scaff_wood", "pos": Dust2.source_to_world(-1200.0, 2650.0, 82.0), "want": SpatialAudio.SURFACE_WOOD},
		{"name": "long_blue_metal", "pos": Dust2.source_to_world(802.0, 1150.0, 98.0), "want": SpatialAudio.SURFACE_METAL},
	]
	for p in surface_probes:
		var got := SpatialAudio.detect_surface(space, p["pos"])
		_expect(got == p["want"], "Dust2 surface mismatch at %s: got=%s want=%s" % [p["name"], got, p["want"]])
		game.camera.global_position = p["pos"] + Vector3(0, 1.6, 3)
		game._play_motion_sound(0, false, p["pos"])
		var used_idx: int = (int(game._opponent_voice) - 1 + game._opponent_audio.size()) % game._opponent_audio.size()
		var expected_stream: AudioStreamWAV = game.SURFACE_MOTION_SOUNDS[p["want"]][0]
		_expect(game._opponent_audio[used_idx].stream == expected_stream,
			"Motion playback did not select surface bank '%s' at %s" % [p["want"], p["name"]])

	# Wall occlusion on Dust2: open Mid vs deep B-Site-to-Mid masonry vs single wall.
	var mid_eye: Vector3 = Dust2.source_to_world(-420.0, 600.0, 72.0)
	var mid_open: Vector3 = Dust2.source_to_world(-420.0, 1200.0, 0.0)
	var b_deep: Vector3 = Dust2.source_to_world(-1620.0, 2300.0, 10.0)
	var occ_open := SpatialAudio.evaluate_occlusion(space, mid_eye, mid_open)
	var occ_deep := SpatialAudio.evaluate_occlusion(space, mid_eye, b_deep)
	_expect(occ_open == 0.0, "Open Mid sightline must have 0.0 occlusion, got %.2f" % occ_open)
	_expect(occ_deep >= 1.5, "Mid-to-B masonry must trigger deep occlusion (>=1.5), got %.2f" % occ_deep)

	# Synthetic thin-wall & corner-diffraction probe in live physics space.
	var wall := StaticBody3D.new()
	var wshape := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(2.4, 3.0, 0.4)
	wshape.shape = wbox
	wall.add_child(wshape)
	var probe_origin := Vector3(0.0, 80.0, 0.0)
	wall.position = probe_origin + Vector3(0.0, 0.0, -3.0)
	game.add_child(wall)
	await physics_frame
	await physics_frame
	var occ_wall := SpatialAudio.evaluate_occlusion(space, probe_origin, probe_origin + Vector3(0.0, -0.35, -6.0))
	var occ_corner := SpatialAudio.evaluate_occlusion(space, probe_origin, probe_origin + Vector3(1.65, -0.35, -5.0))
	_expect(occ_wall == 1.0, "Single 0.4m wall must evaluate to occlusion 1.0, got %.2f" % occ_wall)
	_expect(occ_corner == 0.5, "Edge peek behind corner must evaluate to corner diffraction 0.5, got %.2f" % occ_corner)
	var res_rear_occ := SpatialAudio.resolve(space, Transform3D(Basis(Vector3.UP, PI), probe_origin), probe_origin + Vector3(0.0, -0.35, -6.0), "footstep")
	_expect(res_rear_occ["bus"] == SpatialAudio.BUS_REAR_OCC, "Behind + single wall must route to SFX_RearOcc, got %s" % res_rear_occ["bus"])
	wall.queue_free()
	await physics_frame

	# 5. Remote knife backstab & wall hit spatialization.
	game.camera.global_position = mid_open + Vector3(0, 1.6, 3)
	game._feedback({"weapon": Fighter.KNIFE, "alt": true, "target": 99, "backstab": true, "shots": 1,
		"origin": mid_open, "end": mid_open + Vector3(0, 0, -0.8), "normal": Vector3.ZERO}, false)
	var last_v: AudioStreamPlayer3D = game._opponent_audio[(int(game._opponent_voice) - 1 + game._opponent_audio.size()) % game._opponent_audio.size()]
	_expect(last_v.stream == game._knife_sounds["hit_backstab"] and is_equal_approx(last_v.max_distance, 16.5),
		"Remote knife backstab must play spatially on knife profile")
	print("SPATIAL_AUDIO buses=9 surfaces=5/25 occ=0.0/0.5/1.0/2.0 pan=1.62 listener=ok")


func _check_mechanisms(game: Node3D) -> void:
	game.set_physics_process(false)
	game.set_process(false)
	var actor: TrialFighter = game.local_player
	var distinct := {}
	for slot: int in [Fighter.PISTOL, Fighter.RIFLE, Fighter.M4A1S, Fighter.AWP]:
		var bank: Array = game.WeaponAudio.RELOAD[slot]
		for wav: AudioStreamWAV in bank:
			var hash := HashingContext.new()
			hash.start(HashingContext.HASH_SHA256)
			hash.update(wav.data)
			distinct[hash.finish().hex_encode()] = true
			_expect(wav.mix_rate == 48000 and wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS
				and wav.data.decode_u32(wav.data.size() - 4) == 0, "Bad reload format")
		for automatic in [false, true]:
			actor.respawn(Vector3(0, 1, 2), 0)
			actor.weapon = slot
			actor.rounds[slot] = 1
			game._reset_motion_audio()
			game._mechanism.stream = null
			var cmd := {"fire": true, "fire_pressed": true} if automatic else {"reload": true}
			game._step_weapon_audio(actor, cmd)
			var duration: float = Fighter.RELOAD_DURATION[slot]
			var phases := [0.12, 0.70, 0.86] if slot == Fighter.PISTOL else [0.18, 0.68, 0.84]
			var cues := []
			var last: AudioStream = null
			for tick in range(1, ceili(duration * 128) + 2):
				game._step_weapon_audio(actor, {})
				if game._mechanism.stream != last:
					last = game._mechanism.stream
					var cue := bank.find(last)
					cues.append(cue)
					_expect(cue >= 0 and absi(tick - ceili(duration * 128 * phases[cue])) <= 1,
						"Reload phase drift on slot %d at tick %d" % [slot, tick])
			_expect(cues == [0, 1, 2], "Wrong reload sequence on slot %d: %s" % [slot, cues])
	_expect(distinct.size() == 12, "Reload bank must contain twelve distinct sounds")
	actor.respawn(Vector3.ZERO, 0)
	actor.weapon = Fighter.RIFLE
	actor.rounds[Fighter.RIFLE] = 5
	game._step_weapon_audio(actor, {"reload": true})
	for tick in 64:
		game._step_weapon_audio(actor, {})
	var saved: AudioStream = game._mechanism.stream
	_expect(saved == game.WeaponAudio.RELOAD[Fighter.RIFLE][0], "Missing magazine release")
	game._step_weapon_audio(actor, {"weapon": Fighter.KNIFE})
	for tick in 330:
		game._step_weapon_audio(actor, {})
	_expect(game._mechanism.stream == saved and game._mechanism_weapon == -1, "Canceled reload continued playing")
	actor.respawn(Vector3.ZERO, 0)
	actor.weapon = Fighter.AWP
	game._step_weapon_audio(actor, {"fire_pressed": true, "fire": true})
	for tick in 37:
		game._step_weapon_audio(actor, {})
	_expect(game._mechanism.stream == game._awp_sounds["bolt"], "AWP did not cycle after firing")
	var event := {"epoch": game.duel.epoch, "peer_id": 17, "utility_event": "weapon_action",
		"weapon": Fighter.RIFLE, "cue": 2, "pos": game.camera.global_position + Vector3.RIGHT * 3}
	var next: int = game._opponent_voice
	game._receive_shot(event)
	var voice: AudioStreamPlayer3D = game._opponent_audio[next]
	_expect(voice.stream == game.WeaponAudio.RELOAD[Fighter.RIFLE][2] and voice.max_distance == 18.5,
		"Remote rack used wrong stream or audible radius")
	next = game._opponent_voice
	event.cue = -1
	game._receive_shot(event)
	event.cue = 0
	event.peer_id = game.link.local_id
	game._receive_shot(event)
	event.peer_id = 17
	event.epoch -= 1
	game._receive_shot(event)
	_expect(game._opponent_voice == next, "Malformed, predicted or stale reload was played")
	print("WEAPON_AUDIO banks=4 clips=", distinct.size(), " sequences=8 cancel=checked bolt=checked")


func _check_bomb_events(game: Node3D) -> void:
	var origin: Vector3 = game.camera.global_position + Vector3.FORWARD * 5.0
	for kind: String in ["plant_start", "planted", "defuse_start", "defused", "exploded"]:
		var expected := {"plant_start": "c4_plant", "defuse_start": "c4_defuse", "defused": "c4_defused", "exploded": "c4_explode"}
		var events: Array[Dictionary] = [{"type": kind, "pos": origin}]
		for host in [true, false]:
			var before: int = game._opponent_voice
			if host:
				game._handle_bomb_events(events, {})
			else:
				game._receive_shot({"epoch": game.duel.epoch, "utility_event": "c4_explode" if kind == "exploded" else kind, "pos": origin})
			if kind == "planted":
				_expect(before == game._opponent_voice, "Planted event duplicated the LED timer beep")
			else:
				var voice: AudioStreamPlayer3D = game._opponent_audio[before]
				_expect(voice.stream == game.utility.sounds[expected[kind]] and voice.max_distance == 78.0
					and game._opponent_voice == (before + 1) % game._opponent_audio.size(), "Wrong bomb sound " + kind)
	_expect(game._utility_audio.stream != game.utility.sounds["c4_explode"], "Bomb blast leaked into 2D")
	print("BOMB_AUDIO host=5 guest=5 blast_2d=0")


func _check_impacts(game: Node3D) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	var eye := Vector3(0, 80, 0)
	game.camera.global_position = eye
	wall.position = eye + Vector3.FORWARD * 4
	game.add_child(wall)
	await physics_frame
	await physics_frame
	var space := game.get_world_3d().direct_space_state
	var shot := {"origin": eye, "direction": Vector3.FORWARD, "weapon": Fighter.RIFLE, "shots": 1}
	for material in ["wood", "metal", "sand", "concrete", "tunnel", "plate"]:
		wall.set_meta("surface", material)
		if material == "plate":
			wall.add_to_group("practice_target")
			wall.set_meta("target_id", 3)
		var hit: Dictionary = game._cast(shot, game.local_player)
		var next: int = game._opponent_voice
		game._feedback(hit, true)
		var voice: AudioStreamPlayer3D = game._opponent_audio[next]
		var expected: String = "concrete" if material == "tunnel" else material
		_expect(voice.stream == game.WeaponAudio.STRIKES[expected][0] and voice.global_position.distance_to(hit.end) < 0.05,
			"Wrong impact material or origin " + material)
	var start := eye + Vector3(0.9, 0, -3)
	var end := start + Vector3.BACK * 7.0
	var near: Vector3 = game.WeaponAudio.closest_pass(space, eye, start, end)
	_expect(near.is_equal_approx(eye + Vector3.RIGHT * 0.9), "Miss was not localized by the correct ear")
	_expect(not game.WeaponAudio.closest_pass(space, eye, start, start + Vector3.BACK * 2.7).is_finite(),
		"Bullet ended in front of listener")
	_expect(not game.WeaponAudio.closest_pass(space, eye, start + Vector3.RIGHT, end + Vector3.RIGHT).is_finite(),
		"Bullet passed outside the near-miss radius")
	var covered := eye + Vector3.FORWARD * 3.5
	_expect(not game.WeaponAudio.closest_pass(space, covered, wall.position + Vector3(-4, 0, -0.5),
		wall.position + Vector3(4, 0, -0.5)).is_finite(), "Near miss leaked through cover")
	var event := {"weapon": Fighter.RIFLE, "shots": 1, "origin": start, "end": end,
		"target": 0, "normal": Vector3.ZERO}
	game._feedback(event, false)
	_expect(game._last_spatial_info.category == "pass", "Incoming rifle pass missing")
	event.weapon = Fighter.PISTOL
	game._feedback(event, false)
	_expect(game._last_spatial_info.category == "shot_suppressed", "Pistol incorrectly produced a flyby")
	wall.queue_free()
	await physics_frame
	print("IMPACT_AUDIO surfaces=6 miss=right blocked=1 short=1 distant=1")


func _load_requested_pack() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--pack="):
			continue
		var path := argument.trim_prefix("--pack=")
		var file := FileAccess.open(path, FileAccess.READ)
		_expect(file != null, "Could not open embedded resource pack: " + path)
		if file == null:
			return
		_expect(file.get_length() > 12, "Executable is too small to contain a resource pack")
		file.seek(file.get_length() - 12)
		var pack_size := file.get_64()
		var magic := file.get_32()
		var offset := file.get_length() - 12 - pack_size
		file.close()
		_expect(magic == 0x43504447 and offset > 0, "Executable has no valid embedded PCK footer")
		var result := ProjectSettings.load_resource_pack(path, true, offset)
		_expect(result, "Could not mount embedded PCK")
		print("AUDIO_PACK offset=", offset, " size=", pack_size, " mounted=", result)


func _finish(voice_count: int = 10) -> void:
	for problem in errors:
		push_error(problem)
	print("AUDIO_CHECK variants=6 voices=", voice_count, " errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		errors.append(message)
