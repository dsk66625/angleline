extends SceneTree
## godot --path . --script res://viewmodel_views.gd -- --test-resolution=1920x1080
## Captures the viewmodel action module at fixed phase points: deploy, idle,
## inspect, every reload beat (drop / fetch / seat / rack), fire and knife slash.
## Check that a reload really starts and each fire capture follows a real shot.

const Game = preload("res://main.gd")
const PLAY_SCENE = preload("res://main.tscn")

var game: Game
var player: TrialFighter


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = PLAY_SCENE.instantiate()
	game._smoke = "--qa-views"  # No updater, focus-out pause or mouse capture.
	root.add_child(game)
	game._resume(false)
	game.options["view"] = 0
	game.options["resolution"] = Vector2i(1920, 1080)
	game._apply_options()
	player = game.local_player
	player.global_position = Vector3(0, 0.02, 6)
	game.aim = Vector2(0, -0.06)
	game._eye_prior = player.eye_position()
	await _ticks(40)
	await _shot("rifle-idle")
	_stats("rifle")
	game._viewmodel.inspect()
	await _ticks(150)
	await _shot("rifle-inspect")
	await _ticks(260)
	await _reload_sequence(TrialFighter.RIFLE, "rifle")
	game.requested_weapon = TrialFighter.PISTOL
	await _ticks(8)
	await _shot("pistol-deploy")
	await _ticks(40)
	await _shot("pistol-idle")
	_stats("pistol")
	game._viewmodel.inspect()
	await _ticks(170)
	await _shot("pistol-inspect")
	await _ticks(280)
	await _reload_sequence(TrialFighter.PISTOL, "pistol")
	await _fire(TrialFighter.PISTOL, "pistol")
	await _ticks(30)
	game.requested_weapon = TrialFighter.KNIFE
	await _ticks(14)
	await _shot("knife-deploy")
	await _ticks(40)
	await _shot("knife-spin")
	await _ticks(80)
	await _shot("knife-settle")
	var kn: Node3D = game._viewmodel.weapons[TrialFighter.KNIFE].get_node("Knife")
	print("VM_KNIFE_ROT idle=", kn.rotation)
	_stats("knife")
	game._viewmodel.inspect()
	await _ticks(127)
	await _shot("knife-inspect")
	await _ticks(260)
	game._fire_pressed = true
	await _ticks(9)
	await _shot("knife-slash")
	await _ticks(90)
	await _shot("knife-idle2")
	print("VM_KNIFE_ROT late=", kn.rotation)
	game.requested_weapon = TrialFighter.RIFLE
	await _ticks(14)
	await _shot("rifle-deploy")
	await _ticks(ceili(TrialFighter.DEPLOY_TIME[TrialFighter.RIFLE] * Engine.physics_ticks_per_second))
	await _fire(TrialFighter.RIFLE, "rifle")
	print("VM_VIEWS done")
	quit(0)


# Sample the animation as a fraction of the weapon's actual reload length.
# Include the two physics ticks consumed while saving each frame.
func _reload_sequence(slot: int, label: String) -> void:
	player.rounds[slot] = 5
	game._reload_pressed = true
	var duration := float(TrialFighter.RELOAD_DURATION[slot])
	var steps := ceili(duration * Engine.physics_ticks_per_second)
	await _ticks(2)
	if player.reloading <= 0.0:
		push_error("Reload failed to start: " + label)
		quit(1)
		return
	for phase in [["drop", 0.22], ["fetch", 0.44], ["seat", 0.61], ["rack", 0.84]]:
		var remaining := duration * (1.0 - float(phase[1]))
		await _ticks(maxi(0, ceili((player.reloading - remaining) * Engine.physics_ticks_per_second)))
		await _shot(label + "-reload-" + phase[0])
	for frame in steps:
		if player.reloading <= 0.0:
			break
		await physics_frame
	await _ticks(8)
	await _shot(label + "-rest")


func _fire(slot: int, label: String) -> void:
	var before: int = player.rounds[slot]
	game._fire_pressed = true
	await _ticks(2)
	if player.rounds[slot] != before - 1:
		push_error("Expected a real shot: " + label)
		quit(1)
		return
	print("VM_FIRE ", label, " rounds=", before, "->", player.rounds[slot])
	await _shot(label + "-fire")


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _shot(name_of_view: String) -> void:
	RenderingServer.frame_post_draw.connect(_save.bind(name_of_view), CONNECT_ONE_SHOT)
	await _ticks(2)


func _stats(label: String) -> void:
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("VM_STATS ", label, " draw_calls=", calls, " primitives=", prims)


func _save(name_of_view: String) -> void:
	var image := root.get_texture().get_image()
	var filename := "vm-%s.png" % name_of_view
	var error := image.save_png("user://" + filename)
	print("VM_VIEW ", ProjectSettings.globalize_path("user://" + filename), " code=", error)
