extends SceneTree
## godot --path . --rendering-method gl_compatibility --audio-driver Dummy --script res://dust2_preview.gd
## Captures player-eye review angles across all iconic CS2 Dust2 locations plus
## an exact top-down orthographic overview for radar overlay verification.

const Dust2 = preload("res://dust2_world.gd")
const Fighter = preload("res://fighter.gd")

## [name, source_x, source_y, source_z_floor, yaw_deg, pitch_deg]
## yaw_deg 0 = North (+Y source / -Z godot), -90 = East, +90 = West, 180 = South.
const VIEWS := [
	["t-spawn", -860.0, -900.0, 120.0, -34.0, -4.0],
	["t-spawn-suicide", -430.0, -760.0, 120.0, 0.0, -9.0],
	["suicide-drop-mid", -417.0, -530.0, 8.0, 0.0, -3.0],
	["suicide-mid", -417.0, -280.0, 8.0, 0.0, -4.0],
	["lower-mid-xbox", -420.0, 1250.0, -118.0, -10.0, 2.0],
	["catwalk-short", 260.0, 1480.0, 2.0, -24.0, 10.0],
	["a-short-west", 440.0, 2320.0, 96.0, 82.0, 0.0],
	["ct-mid-overpass", -260.0, 2240.0, -120.0, -85.0, 10.0],
	["ct-spawn-boost", 770.0, 2120.0, -56.0, 32.0, 10.0],
	["a-site-ramp", 1380.0, 2120.0, 0.0, 18.0, 8.0],
	["a-site-goose", 1420.0, 2960.0, 128.0, 152.0, -10.0],
	["long-a-pit", 1430.0, 1520.0, 0.0, 176.0, -8.0],
	["pit-to-a", 1430.0, 660.0, -56.0, 2.0, 4.0],
	["long-doors", 640.0, 460.0, 0.0, 0.0, -2.0],
	["upper-tunnels", -1960.0, 1180.0, 40.0, -76.0, -2.0],
	["tunnels-stairs", -1360.0, 1100.0, 40.0, -82.0, -14.0],
	["b-site-tunnels", -1960.0, 1920.0, 4.0, -28.0, 2.0],
	["b-window-inside", -1620.0, 2500.0, 10.0, -48.0, 10.0],
	["b-site-window", -960.0, 2320.0, -52.0, 64.0, 8.0],
]

var world: Dust2
var camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("dust2_preview needs a graphics client; run without --headless.")
		quit(1)
		return
	root.size = Vector2i(1920, 1080)
	world = Dust2.new()
	root.add_child(world)
	camera = Camera3D.new()
	camera.fov = 73.739795
	camera.near = 0.035
	camera.far = 360.0
	root.add_child(camera)
	camera.current = true
	await physics_frame

	var boxes := 0
	for finish in world._boxes:
		boxes += world._boxes[finish].size()
	var solids := 0
	for child in world.get_children():
		if child is StaticBody3D:
			solids += 1
	print("DUST2_MAP id=", Dust2.MAP_ID, " name=", Dust2.MAP_NAME, " boxes=", boxes, " solids=", solids, " finishes=", world._boxes.size())

	var out_dir := ProjectSettings.globalize_path("res://.toolchain/dust2-qa")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out_dir)

	for v in VIEWS:
		var eye := Dust2.source_to_world(v[1], v[2], v[3]) + Vector3.UP * Fighter.STAND_EYE
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.position = eye
		camera.rotation = Vector3(deg_to_rad(v[5]), deg_to_rad(v[4]), 0.0)
		await physics_frame
		await RenderingServer.frame_post_draw
		_save(out_dir, v[0])

	# Angled high-altitude aerial vista for 3D layout verification.
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.position = Dust2.source_to_world(-150.0, -2400.0, 3200.0)
	camera.rotation = Vector3(deg_to_rad(-44.0), 0.0, 0.0)
	await physics_frame
	await RenderingServer.frame_post_draw
	_save(out_dir, "aerial")

	# Exact square orthographic top-down render aligned to CS2 radar (pos_x=-2476, pos_y=3239, span=4505.6 u)!
	root.size = Vector2i(1024, 1024)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1024.0 * 4.4 * Dust2.U # 114.44224 m exact CS2 radar extent!
	var radar_cx := -2476.0 + 512.0 * 4.4
	var radar_cy := 3239.0 - 512.0 * 4.4
	camera.position = Dust2.source_to_world(radar_cx, radar_cy, 1400.0)
	camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	await physics_frame
	await RenderingServer.frame_post_draw
	_save(out_dir, "radar-ortho")

	print("DUST2_PREVIEW done")
	quit(0)


func _save(directory: String, label: String) -> void:
	var image := root.get_texture().get_image()
	var path := directory + "/dust2-%s.png" % label
	var err := image.save_png(path)
	print("DUST2_VIEW ", path, " code=", err, " size=", image.get_size())
