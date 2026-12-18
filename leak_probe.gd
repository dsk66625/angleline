extends SceneTree
## Exercise the same world, audio and quit paths as the running game.

const Game = preload("res://main.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe="):
			mode = arg.trim_prefix("--probe=")
	var game: Game = load("res://main.tscn").instantiate()
	# Joining a match resumes play. Use the existing QA mouse guard throughout.
	game._smoke = "--leak-probe"
	root.add_child(game)
	await process_frame
	if game.active_play or not game.hud._center.is_visible_in_tree() or game.world.get_script() != Game.Arena:
		_fail("expected the startup menu in the range")
		return
	match mode:
		"menu":
			pass
		"bot":
			game._start_bot_duel(1)
			game._play_weapon_sound(Game.Fighter.RIFLE)
			game._play_hit_sound(Game.Fighter.HIT_HEAD)
			game._play_motion_sound(0, true, game.local_player.global_position)
			game._play_motion_sound(Game.LAND_SOUND, false, game.remote_player.global_position)
			await physics_frame
			if DisplayServer.get_name() != "headless":
				if not (game._audio[0].has_stream_playback() and game._hit_audio.has_stream_playback()
						and game._local_motion.has_stream_playback() and game._opponent_audio[0].has_stream_playback()):
					_fail("expected active weapon, hit, local step and spatial landing voices at quit")
					return
				print("LEAK_ACTIVE weapon=1 headshot=1 local_step=1 spatial_landing=1")
		"range", "roundtrip":
			game._resume(false)
			if not game.active_play or game.hud._center.is_visible_in_tree():
				_fail("failed to enter practice")
				return
			if mode == "roundtrip":
				for cycle in 3:
					var old_range := game.world.get_instance_id()
					game._arrive()
					await process_frame
					await process_frame
					if is_instance_id_valid(old_range) or game.world.get_script() != Game.DuelArena:
						_fail("range survived transition to D/01 or wrong map loaded")
						return
					var old_duel := game.world.get_instance_id()
					var old_peer := game.remote_player.get_instance_id()
					# Start a spatial voice before its owner leaves the match.
					game._feedback({"weapon": Game.Fighter.KNIFE, "origin": Vector3.ZERO, "shots": 1}, false)
					await physics_frame
					if DisplayServer.get_name() != "headless" and not game._opponent_audio[0].has_stream_playback():
						_fail("D/01 spatial voice did not start")
						return
					game._depart()
					await process_frame
					await process_frame
					if is_instance_id_valid(old_duel) or is_instance_id_valid(old_peer) or game.world.get_script() != Game.Arena:
						_fail("D/01 or its peer survived return to practice, or wrong map loaded")
						return
					game._resume(false)
				# Also verify Range -> Dust2 -> Range swap leaves zero leaked instances or sky RIDs.
				var pre_dust2 := game.world.get_instance_id()
				game._set_practice_map("DUST2", 0)
				await process_frame
				await process_frame
				if is_instance_id_valid(pre_dust2) or game.world.get_script() != Game.Dust2Arena:
					_fail("range survived transition to Dust2 or wrong map loaded")
					return
				var old_dust2 := game.world.get_instance_id()
				game._set_practice_map("RANGE", 0)
				await process_frame
				await process_frame
				if is_instance_id_valid(old_dust2) or game.world.get_script() != Game.Arena:
					_fail("Dust2 survived return to range")
					return
				# Exercise multi-player Dust2 Bomb room with avatars, Room Bot-fill, utility clouds, C4 prop, side switches, and map switch.
				game.link.is_host = true
				game.link.in_room = true
				game.link.local_id = 1
				game.link.room_map_id = "DUST2"
				game.link.room_game_mode = "bomb"
				game.duel_map_id = "DUST2"
				game.duel_game_mode = "bomb"
				game._on_room_opened()
				game._select_local_team(0)
				for fake_id in [2, 3, 4]:
					game._on_peer_joined(fake_id, "玩家 %d" % fake_id)
					game._apply_team_choice(fake_id, fake_id % 2)
				game._apply_team_choice(3, 0) # Side switch swaps avatar color cleanly
				game._handle_bot_fill(-1, 5)   # Fill 5v5 with Room Bots
				game._start_team_match()
				await process_frame
				# Spawn active Flash/Smoke projectiles, bloomed 19-puff Smoke MultiMesh, pop sphere, world C4 prop & utility SFX.
				game.utility.spawn_grenade(0, 1, game.local_player.eye_position(), Vector3(0.0, 2.0, -6.0))
				game.utility.spawn_grenade(1, 1, game.local_player.eye_position(), Vector3(1.0, 0.0, -4.0))
				game.utility.smokes.append({"id": 9901, "pos": game.local_player.global_position + Vector3(0, 1.4, -3.0), "ticks": 60})
				game.utility._update_smoke_visual(game.utility.smokes[0])
				game.utility.spawn_pop_effect(game.local_player.global_position + Vector3(0, 1.5, -2.0), false)
				game.utility.tick_visuals(0.02, {"state": "planted", "pos": game.local_player.global_position, "fuse_ticks": 5120})
				game._play_utility_2d("flash_ring")
				game._play_spatial_sound(game.utility.sounds["c4_beep"], game.local_player.global_position)
				await physics_frame
				# Bake all 3 tactical radar textures and verify clean RID disposal on exit.
				for mid: String in ["RANGE", "D01", "DUST2"]:
					game.hud.radar.ensure_map_texture(mid)
				# Exercise AWP & M4A1-S primary equip, dual-stage scope overlay, silencer & fire SFX.
				game._select_primary_weapon(Game.Fighter.AWP, true)
				game._play_awp_sound("zoom")
				game._play_awp_sound("fire")
				game._play_awp_sound("bolt")
				game._select_primary_weapon(Game.Fighter.M4A1S, true)
				game._play_m4_sound("fire_silenced")
				game._play_m4_sound("fire_unsilenced")
				game._play_m4_sound("silencer_detach")
				game._play_m4_sound("silencer_attach")
				game._play_knife_sound("deploy")
				game._play_knife_sound("slash_1")
				game._play_knife_sound("stab")
				game._play_knife_sound("spin")
				game._play_knife_sound("hit_backstab")
				game.hud.set_scope_state(2, 1.5)
				await process_frame
				game.hud.set_scope_state(0, 0.0)
				game._handle_bot_fill(-1, 0)   # Clear all Room Bots
				game._change_room_map("D01")
				await process_frame
				game.link.is_host = false
				game.link.in_room = false
				game.link.local_id = 0
				game._on_room_closed()
				await process_frame
				await process_frame
				if not game.remote_fighters.is_empty() or not game.utility.projectiles.is_empty() or not game.utility.smokes.is_empty() or game.world.get_script() != Game.Arena:
					_fail("multiplayer fighters, bots, utility, or world survived room close")
					return
				# Quit before the first draw of a new world. Replacing the sky
				# material here can leave GL radiance textures pending at shutdown.
				var original_sky: Sky = game.world.shared_sky
				var original_material := original_sky.sky_material
				game._set_practice_map("DUST2", 0)
				if game.world.shared_sky != original_sky or game.world.shared_sky.sky_material != original_material:
					_fail("map change replaced the shared sky or sky material")
					return
				game._resume(false)
			# Quit with all three distinct WAVs in flight, even on a fast renderer.
			for variant in 3:
				game._play_weapon_sound(Game.Fighter.RIFLE)
				if DisplayServer.get_name() != "headless" and not game._audio[variant].has_stream_playback():
					_fail("practice voice did not start")
					return
		_:
			_fail("unknown --probe mode")
			return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_fail("probe captured the mouse")
		return
	print("LEAK_PROBE PASS mode=", mode, " cycles=", 3 if mode == "roundtrip" else 0)
	game.hud.quit_requested.emit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
