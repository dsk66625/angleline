extends SceneTree
## godot --headless --fixed-fps 128 --path . --script res://auto_reload_check.gd

const DT := 1.0 / 128.0

var Fighter: Script
var actor
var twin
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_load_requested_pack()
	Fighter = load("res://fighter.gd")
	if Fighter == null:
		_expect(false, "Could not load fighter script")
		_finish()
		return
	actor = Fighter.new()
	twin = Fighter.new()
	root.add_child(actor)
	root.add_child(twin)
	for weapon in [Fighter.PISTOL, Fighter.RIFLE]:
		await _check_empty_reload(weapon)
	await _check_switch_back()
	await _check_held_rifle()
	actor.queue_free()
	twin.queue_free()
	_finish()


func _reset(weapon: int) -> void:
	actor.reset_equipment()
	actor.weapon = weapon
	actor.velocity = Vector3.ZERO
	actor.cooldown = 0.0
	actor.reloading = 0.0


func _tick(command: Dictionary) -> Dictionary:
	await physics_frame
	return actor.step(command, DT)


func _check_empty_reload(weapon: int) -> void:
	_reset(weapon)
	actor.rounds[weapon] = Fighter.CAPACITY[weapon] - 1
	await _tick({})
	_expect(actor.reloading == 0.0, "A partly empty weapon reloaded without input")
	actor.rounds[weapon] = 1
	var final_shot := await _tick({"fire": true, "fire_pressed": true})
	var duration: float = Fighter.RELOAD_DURATION[weapon]
	_expect(not final_shot.is_empty(), "The last round did not fire")
	_expect(actor.rounds[weapon] == 0, "The last round did not empty the magazine")
	_expect(is_equal_approx(actor.reloading, duration), "Auto reload did not start on the final shot")

	var saved: Dictionary = actor.state()
	twin.restore(saved)
	_expect(twin.rounds[weapon] == 0 and is_equal_approx(twin.reloading, duration),
		"Snapshot did not preserve automatic reload state")

	var expected_ticks := ceili(duration / DT)
	for tick in expected_ticks:
		var shot := await _tick({})
		_expect(shot.is_empty(), "Weapon fired before automatic reload completed")
		if tick < expected_ticks - 1:
			_expect(actor.reloading > 0.0, "Automatic reload finished early")
		else:
			_expect(actor.reloading == 0.0, "Automatic reload finished late")
	_expect(actor.rounds[weapon] == Fighter.CAPACITY[weapon], "Automatic reload did not refill the magazine")
	await _tick({})
	_expect(actor.reloading == 0.0 and actor.rounds[weapon] == Fighter.CAPACITY[weapon],
		"Full magazine restarted automatic reload")
	print("AUTO_RELOAD weapon=", weapon, " ticks=", expected_ticks, " capacity=", actor.rounds[weapon])


func _check_switch_back() -> void:
	_reset(Fighter.RIFLE)
	actor.rounds[Fighter.RIFLE] = 1
	await _tick({"fire": true, "fire_pressed": true})
	await _tick({"weapon": Fighter.KNIFE})
	_expect(actor.reloading == 0.0, "Switching to knife did not cancel reload")
	var shot := await _tick({"weapon": Fighter.RIFLE})
	_expect(shot.is_empty() and actor.weapon == Fighter.RIFLE, "Empty rifle fired while being reselected")
	_expect(is_equal_approx(actor.reloading, Fighter.RELOAD_DURATION[Fighter.RIFLE]),
		"Selecting an empty rifle did not restart automatic reload")


func _check_held_rifle() -> void:
	_reset(Fighter.RIFLE)
	actor.rounds[Fighter.RIFLE] = 1
	await _tick({"fire": true, "fire_pressed": true})
	var resumed := false
	for tick in 400:
		var shot := await _tick({"fire": true})
		if shot.is_empty():
			continue
		resumed = true
		_expect(actor.reloading == 0.0, "Held fire resumed before reload completed")
		_expect(actor.rounds[Fighter.RIFLE] == Fighter.CAPACITY[Fighter.RIFLE] - 1,
			"Held fire did not resume with exactly one post-reload shot")
		break
	_expect(resumed, "Held rifle fire did not resume after automatic reload")


func _load_requested_pack() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--pack="):
			continue
		var path := argument.trim_prefix("--pack=")
		var file := FileAccess.open(path, FileAccess.READ)
		_expect(file != null, "Could not open embedded resource pack: " + path)
		if file == null:
			return
		file.seek(file.get_length() - 12)
		var pack_size := file.get_64()
		var magic := file.get_32()
		var offset := file.get_length() - 12 - pack_size
		file.close()
		_expect(magic == 0x43504447 and offset > 0, "Executable has no valid embedded PCK footer")
		var mounted := ProjectSettings.load_resource_pack(path, true, offset)
		_expect(mounted, "Could not mount embedded PCK")
		print("AUTO_RELOAD_PACK mounted=", mounted)


func _finish() -> void:
	for problem in errors:
		push_error(problem)
	print("AUTO_RELOAD_CHECK errors=", errors.size())
	quit(0 if errors.is_empty() else 1)


func _expect(passed: bool, message: String) -> void:
	if not passed:
		errors.append(message)
