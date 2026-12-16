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
	for required in ["res://main.tscn", "res://duel_bot.gd", "res://dust2_world.gd", "res://art/dust2/dust2_props.gd", "res://art/dust2/dust2_world.gdshader", "res://utility_system.gd", "res://radar_hud.gd", "res://art/viewmodel/avatar.gd", "res://art/viewmodel/cs2_hitbox.gd", "res://spatial_audio.gd"]:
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
