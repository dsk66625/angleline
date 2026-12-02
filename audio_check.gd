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
	for voice in game._audio:
		_expect(absf(voice.volume_db - expected_db) < 0.0001, "Volume did not reach every audio voice")
	# A duel creates the spatial voice pool used by the other player's footsteps.
	game._arrive()
	_expect(not game._opponent_audio.is_empty(), "Duel has no spatial voices for the opponent")
	errors.append_array(feedback_errors(game))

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
	for level in [24, 83]:
		game.options["volume"] = level
		game._apply_options()
		var master := linear_to_db(float(level) * 0.01)
		if not is_equal_approx(game._local_motion.volume_db, master - 8.0):
			problems.append("Local movement did not follow the slider at its quieter level")
		if not is_equal_approx(game._hit_audio.volume_db, master):
			problems.append("Hit confirmation did not follow the volume slider")
		for voice: AudioStreamPlayer3D in game._opponent_audio:
			if not is_equal_approx(voice.volume_db, master) or voice.max_distance <= 0:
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
		game._play_motion_sound(game.LAND_SOUND, false, origin)
		if voice.stream != game.MOTION_SOUNDS[game.LAND_SOUND] or not voice.global_position.is_equal_approx(origin):
			problems.append("Opponent landing did not play at its world-space impact point")
	print("FEEDBACK_AUDIO sounds=", unique_audio.size(), " pcm_hz=48000 slider_levels=2 errors=", problems.size())
	return problems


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
