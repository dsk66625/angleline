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

	var voice_count: int = game._audio.size()
	for voice in game._audio:
		voice.stop()
		voice.stream = null
	game.queue_free()
	await process_frame
	await process_frame
	_finish(voice_count)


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
