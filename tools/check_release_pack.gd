extends SceneTree

# Run from outside the source project with --main-pack and an external copy of this driver.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("Expected the source directory and release version")
		quit(1)
		return
	var excluded := PackedStringArray(["tools/check_release_pack.gd"])
	for name in DirAccess.get_files_at(args[0]):
		if name.ends_with(".gd") and FileAccess.get_file_as_string(args[0].path_join(name)).begins_with("extends SceneTree"):
			excluded.append(name)
	if excluded.size() == 1:
		push_error("Could not locate the source test drivers")
		quit(1)
		return
	for driver in excluded:
		var path := "res://" + driver
		if ResourceLoader.exists(path) or FileAccess.file_exists(path + ".uid") or FileAccess.file_exists(path + ".remap"):
			push_error("Test driver exported in release pack: " + path)
			quit(1)
			return
	var required_assets := [
		"res://main.tscn", "res://duel_bot.gd", "res://dust2_world.gd", "res://utility_system.gd",
		"res://duel_timeline.gd", "res://duel_snapshot.gd",
		"res://radar_hud.gd", "res://hud_readouts.gd", "res://spatial_audio.gd", "res://weapon_audio.gd",
		"res://art/dust2/dust2_props.gd", "res://art/dust2/dust2_world.gdshader",
		"res://art/dust2/coastal_sky.gdshader", "res://art/dust2/courtyard.gd",
		"res://art/dust2/textures/courtyard_light.png", "res://art/dust2/textures/courtyard_uv.png",
		"res://art/dust2/textures/climate.png", "res://art/dust2/courtyard_layout.gd",
		"res://art/range/dockyard.gd", "res://art/range/yard_finish.gd", "res://art/range/plate.png",
		"res://art/range/wayfinding.png", "res://art/range/yard_surface.gdshader",
		"res://art/viewmodel/avatar.gd", "res://art/viewmodel/cs2_hitbox.gd",
		"res://art/viewmodel/finish.gdshader", "res://art/viewmodel/surface_detail.png",
		"res://art/effects/smoke.gdshader", "res://art/viewmodel/flash.gdshader", "res://art/range/plate.gdshader",
		"res://art/range/yard_ink.gdshader", "res://art/range/precast.png",
		"res://art/range/enamel.png", "res://art/range/pavement.png",
	]
	for required: String in required_assets:
		if not ResourceLoader.exists(required):
			push_error("Missing release resource: " + required)
			quit(1)
			return
	if ProjectSettings.get_setting("application/config/version") != args[1]:
		push_error("Unexpected embedded game version")
		quit(1)
		return
	print("PACK_CONTENTS PASS version=", args[1], " excluded_drivers=", excluded.size())
	quit(0)
