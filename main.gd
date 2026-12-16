extends Node3D

const Arena = preload("res://world.gd")
const DuelArena = preload("res://duel_world.gd")
const Dust2Arena = preload("res://dust2_world.gd")
const DuelMatch = preload("res://duel_match.gd")
const BotController = preload("res://duel_bot.gd")
const Fighter = preload("res://fighter.gd")
const Utility = preload("res://utility_system.gd")
const HUD = preload("res://trial_hud.gd")
const Reticle = preload("res://crosshair.gd")
const Link = preload("res://trial_link.gd")
const Updater = preload("res://game_updater.gd")
const UpdateMenu = preload("res://update_menu.gd")
const SPAWN := [Vector3(0, 0.02, 6), Vector3(3, 0.02, 6)]
const VERTICAL_FOV := 73.739795
const SETTINGS_PATH := "user://angleline.cfg"
const TICK := 1.0 / 128.0
const HIT_BODY_SOUND := preload("res://audio/hit_body.wav")
const HIT_HEAD_SOUND := preload("res://audio/hit_head.wav")
const MOTION_SOUNDS := [
	preload("res://audio/step_01.wav"), preload("res://audio/step_02.wav"),
	preload("res://audio/step_03.wav"), preload("res://audio/step_04.wav"),
	preload("res://audio/land_01.wav"),
]
const LAND_SOUND := 4
const STEP_DISTANCE := 2.05
const LOCAL_MOTION_DB := -8.0
const SPATIAL_VOICES := 24
enum MotionContact { SPAWN, FLOOR, AIR }

var options := {"sensitivity": 1.0, "axis_x": 1.0, "axis_y": 1.0, "nickname": "", "view": 0,
	"resolution": Vector2i.ZERO, "fullscreen": false, "cap": 0, "vsync": false, "volume": 65,
	"radar": 0, "primary": 0, "crosshair": Reticle.DEFAULTS.duplicate()}
var _last_window_target := Vector2i(-1, -1)
var world: TrialWorld
var practice_map_id := "RANGE"
var dust2_spot_index := 0
var duel_map_id := "D01"
var duel_game_mode := "elim"
var room_win_score := DuelMatch.WIN_SCORE
var room_bot_diff := 1
var duel := DuelMatch.new()
var bot: BotController
var utility: UtilitySystem
var _bot_controllers: Dictionary = {} # bot_id (< 0) -> DuelBot
var _bot_blind: Dictionary = {}       # bot_id -> remaining blind seconds
var _solo_bot_blind := 0.0
var _radar_spotted: Dictionary = {}   # enemy_id -> {"pos", "yaw", "ttl", "seen", "has_c4"}
var _radar_c4_spotted := false
var _radar_spot_tick := 0
var _radar_ui_accum := 0.0
var _radar_ui_dirty := true
var _room_address := ""
var _room_port := 27428
var local_player: TrialFighter
var remote_player: TrialFighter
var remote_fighters: Dictionary = {}
var camera: Camera3D
var link: TrialLink
var hud: TrialHUD
var updater: Updater
var update_menu: UpdateMenu
var active_play := false
var aim := Vector2.ZERO
var requested_weapon := Fighter.RIFLE
var _last_weapon := Fighter.PISTOL
var _pending_primary := -1
var _applied_default_primary := -1
var _live_ticks := 0
var _awp_bolt_timer := 0.0
var _jump_pressed := false
var _fire_pressed := false
var _fire_alt_pressed := false
var _reload_pressed := false
var _drop_c4_pressed := false
var _eye_prior := Vector3.ZERO
var _proxy_from := Vector3.ZERO
var _proxy_to := Vector3.ZERO
var _proxy_elapsed := 0.0
var _proxy_interp: Dictionary = {}
var _peer_sim: Dictionary = {}
var _spectate_id := 0
var _snapshot_dirty := false
var _commands: Array[Dictionary] = []
var _remote_queue: Array[Dictionary] = []
var _last_remote: Dictionary = {}
var _ack := -1
var _seq := 0
var _world_tick := 0
var _last_snapshot := -1
var _silence := 0
var _pending_snapshot: Dictionary = {}
var _hit_time := 0.0
var _number_hits := 0
var _performance: Array[float] = []
var _performance_elapsed := 0.0
var _last_info := ""
var _viewmodel: VmRig
var _aim_prior := Vector2.ZERO
var _tracer_pool: Array[MeshInstance3D] = []
var _tracer_timers := PackedFloat32Array()
var _tracer_next := 0
var _marks: Array[MeshInstance3D] = []
var _mark_next := 0
var _sounds: Array = []
var _audio: Array[AudioStreamPlayer] = []
var _opponent_audio: Array[AudioStreamPlayer3D] = []
var _opponent_voice := 0
var _audio_next := 0
var _sound_next: Array[int] = [0, 0, 0]
var _hit_audio: AudioStreamPlayer
var _local_motion: AudioStreamPlayer
var _utility_audio: AudioStreamPlayer
var _awp_sounds: Dictionary = {}
var _awp_audio: Array[AudioStreamPlayer] = []
var _awp_audio_next := 0
var _awp_fire_next := 0
var _m4_sounds: Dictionary = {}
var _m4_audio: Array[AudioStreamPlayer] = []
var _m4_audio_next := 0
var _m4_fire_next := 0
var _knife_sounds: Dictionary = {}
var _knife_audio: Array[AudioStreamPlayer] = []
var _knife_audio_next := 0
var _knife_slash_next := 0
var _last_vm_weapon := -1
var _last_util_info := ""
# Index 0 follows the local fighter, index 1 the host's simulation of the single bot/legacy guest.
var _step_distance: Array[float] = [0.0, 0.0]
var _step_next: Array[int] = [0, 0]
var _motion_contact: Array[int] = [MotionContact.SPAWN, MotionContact.SPAWN]
var _smoke := ""
var _bench_fps := -1
var _visual_frames := 0
var _visual_view := 0
var _stats_elapsed := 0.0
var _showing_zero_spread := false
var _bench_start := 0
var _bench_previous := 0
var _bench_frames: Array[float] = []
var _test_round := 0
var _test_fires := 0
var _test_received := 0
var _test_last_remote_weapon := -1
var _test_verified := false
var _test_peer_verified := false
var _test_start := Vector3.ZERO
var _test_peak := 0.0
var _test_stop := 0.0
var _test_reverse := 0.0
var _test_jump := 0.0


func _ready() -> void:
	var viewport_window := get_window()
	viewport_window.min_size = Vector2i(720, 580)
	_load_world(Arena.new())
	utility = Utility.new()
	utility.name = "UtilitySystem"
	add_child(utility)
	link = Link.new()
	link.name = "TrialLink"
	add_child(link)
	link.state_changed.connect(_connection_status)
	link.room_opened.connect(_on_room_opened)
	link.room_closed.connect(_on_room_closed)
	link.peer_joined.connect(_on_peer_joined)
	link.peer_left.connect(_on_peer_left)
	link.input_received.connect(_enqueue_peer_input)
	link.snapshot_received.connect(_queue_snapshot)
	link.shot_received.connect(_receive_shot)
	link.team_requested.connect(_on_team_requested)
	link.room_notice.connect(_on_room_notice)

	local_player = Fighter.new()
	add_child(local_player)
	_place(local_player, 0)
	camera = Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = VERTICAL_FOV
	camera.near = 0.035
	camera.far = 260.0
	add_child(camera)
	camera.current = true
	_build_presentation()
	hud = HUD.new()
	add_child(hud)
	hud.applied.connect(_save_options)
	hud.resumed.connect(_resume)
	hud.host_requested.connect(_host)
	hud.join_requested.connect(_join)
	hud.leave_requested.connect(link.leave)
	hud.rematch_requested.connect(_rematch)
	hud.team_selected.connect(_select_local_team)
	hud.match_start_requested.connect(_start_team_match)
	hud.warmup_requested.connect(_return_to_warmup)
	hud.room_map_changed.connect(_change_room_map)
	hud.game_mode_changed.connect(_set_game_mode)
	hud.win_score_changed.connect(_set_win_score)
	hud.bot_fill_requested.connect(_handle_bot_fill)
	hud.room_bot_diff_changed.connect(_set_room_bot_diff)
	hud.bot_requested.connect(_start_bot_duel)
	hud.bot_exit_requested.connect(_stop_bot_duel)
	hud.practice_map_changed.connect(_set_practice_map)
	hud.duel_map_changed.connect(_set_duel_map)
	hud.primary_weapon_selected.connect(func(slot: int) -> void: _select_primary_weapon(slot, true))
	hud.reset_requested.connect(_reset_player)
	hud.quit_requested.connect(get_tree().quit)
	duel.changed.connect(_update_duel_hud)
	updater = Updater.new()
	add_child(updater)
	update_menu = UpdateMenu.new()
	update_menu.updater = updater
	var update_button := hud.mount_update_menu(update_menu, update_menu.open)
	updater.changed.connect(func() -> void:
		update_button.text = "重启可更新" if updater.state == Updater.State.READY else "游戏更新")
	viewport_window.size_changed.connect(_sync_render_size, CONNECT_DEFERRED)
	_load_options()
	_apply_options()
	hud.load_values(options)
	_eye_prior = local_player.eye_position()
	camera.position = _eye_prior
	for argument in OS.get_cmdline_user_args():
		if argument in ["--self-test", "--smoke-host", "--smoke-client", "--visual-test", "--bench-run"]:
			_smoke = argument
		elif argument.begins_with("--test-fps="):
			_bench_fps = int(argument.get_slice("=", 1))
		elif argument.begins_with("--test-view="):
			_visual_view = clampi(int(argument.get_slice("=", 1)), 0, 2)
		elif argument.begins_with("--test-resolution="):
			var parts := argument.get_slice("=", 1).split("x")
			if parts.size() == 2:
				var size := Vector2i(int(parts[0]), int(parts[1]))
				if size in HUD.RESOLUTIONS:
					options["resolution"] = size
		elif argument == "--test-fullscreen":
			options["fullscreen"] = true
		elif argument == "--print-engine-licenses":
			_print_engine_licenses()
			get_tree().quit()
			return
	if _bench_fps > 0:
		Engine.max_fps = _bench_fps
	if _smoke == "--smoke-host":
		_host(29428)
	elif _smoke == "--smoke-client":
		_join("127.0.0.1", 29428)
	elif _smoke == "--visual-test":
		options["view"] = _visual_view
		_apply_options()
		hud.load_values(options)
	elif _smoke == "--bench-run":
		options["view"] = 0
		options["cap"] = 0
		options["vsync"] = false
		_apply_options()
		_resume()
		_bench_start = Time.get_ticks_usec()
		_bench_previous = _bench_start
	if _smoke.is_empty() and DisplayServer.get_name() != "headless":
		updater.start.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(hud) and active_play and _smoke.is_empty():
		_pause()


func _is_spectating() -> bool:
	return link.in_room and duel.mode == "team" and (not local_player.alive or local_player.team == DuelMatch.TEAM_SPEC)


func _set_team_modal(open: bool) -> void:
	hud.set_team_modal_open(open)
	if open:
		_jump_pressed = false
		_fire_pressed = false
		_fire_alt_pressed = false
		_reload_pressed = false
		_drop_c4_pressed = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif active_play and _smoke.is_empty() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _set_weapon_modal(open: bool) -> void:
	if open:
		var note := ""
		if not _can_instant_swap_primary():
			note = "本回合购买时间已过：选择的新主武器将在下回合自动生效"
		hud.set_primary_weapon_state(local_player.primary_weapon, _pending_primary, note)
	hud.set_weapon_modal_open(open)
	if open:
		_jump_pressed = false
		_fire_pressed = false
		_fire_alt_pressed = false
		_reload_pressed = false
		_drop_c4_pressed = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif active_play and _smoke.is_empty() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _can_instant_swap_primary() -> bool:
	if bot == null and not link.in_room and not link.remote_ready:
		return true
	if duel.phase in ["offline", "waiting", "freeze"]:
		return true
	return duel.phase == "live" and _live_ticks <= 15 * 128


func _select_weapon_slot(slot: int) -> void:
	if slot != requested_weapon:
		if requested_weapon in [Fighter.PISTOL, Fighter.RIFLE, Fighter.KNIFE, Fighter.AWP, Fighter.M4A1S]:
			_last_weapon = requested_weapon
		requested_weapon = slot
		_awp_bolt_timer = 0.0


func _quick_switch_last_weapon() -> void:
	var current := local_player.weapon
	var target := _last_weapon
	if target == current or not local_player._can_equip(target):
		if current == local_player.primary_weapon:
			target = Fighter.PISTOL
		else:
			target = local_player.primary_weapon
	if target != current and local_player._can_equip(target):
		_select_weapon_slot(target)


func _select_primary_weapon(slot: int, equip_now: bool) -> void:
	if not Fighter.is_primary(slot):
		return
	var weapon_label := "M4A1-S 消音步枪" if slot == Fighter.M4A1S else ("AWP 狙击步枪" if slot == Fighter.AWP else "AK-47 突击步枪")
	if _can_instant_swap_primary():
		_pending_primary = -1
		local_player.primary_weapon = slot
		if equip_now or Fighter.is_primary(local_player.weapon):
			_select_weapon_slot(slot)
		hud.set_primary_weapon_state(local_player.primary_weapon, -1)
		hud.connection_status("主武器已切换：" + weapon_label)
	else:
		_pending_primary = slot
		hud.set_primary_weapon_state(local_player.primary_weapon, _pending_primary,
			"本回合购买时间已过：下回合将自动装备 " + weapon_label)
		hud.connection_status("已预约下回合主武器：" + weapon_label)


func _apply_pending_primary() -> void:
	if Fighter.is_primary(_pending_primary):
		local_player.primary_weapon = _pending_primary
		_pending_primary = -1
	hud.set_primary_weapon_state(local_player.primary_weapon, -1)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if not active_play and update_menu.visible:
				update_menu.hide()
				get_viewport().set_input_as_handled()
				return
			if not active_play and hud.dismiss_crosshair_popup():
				get_viewport().set_input_as_handled()
				return
			if active_play and hud.is_team_modal_open():
				_set_team_modal(false)
				get_viewport().set_input_as_handled()
				return
			if active_play and hud.is_weapon_modal_open():
				_set_weapon_modal(false)
				get_viewport().set_input_as_handled()
				return
			if active_play:
				_pause()
			else:
				_resume()
			get_viewport().set_input_as_handled()
			return
		if active_play and not _is_spectating() and not hud.is_team_modal_open():
			if event.physical_keycode == KEY_B:
				_set_weapon_modal(not hud.is_weapon_modal_open())
				get_viewport().set_input_as_handled()
				return
			if hud.is_weapon_modal_open():
				match event.physical_keycode:
					KEY_1:
						_select_primary_weapon(Fighter.RIFLE, true)
						_set_weapon_modal(false)
						get_viewport().set_input_as_handled()
					KEY_2:
						_select_primary_weapon(Fighter.AWP, true)
						_set_weapon_modal(false)
						get_viewport().set_input_as_handled()
					KEY_3:
						_select_primary_weapon(Fighter.M4A1S, true)
						_set_weapon_modal(false)
						get_viewport().set_input_as_handled()
				return
		if active_play and link.in_room and duel.mode == "team":
			if event.physical_keycode == KEY_M:
				_set_team_modal(not hud.is_team_modal_open())
				get_viewport().set_input_as_handled()
				return
			if hud.is_team_modal_open():
				match event.physical_keycode:
					KEY_1:
						_select_local_team(DuelMatch.TEAM_A)
						_set_team_modal(false)
						get_viewport().set_input_as_handled()
					KEY_2:
						_select_local_team(DuelMatch.TEAM_B)
						_set_team_modal(false)
						get_viewport().set_input_as_handled()
					KEY_3:
						_select_local_team(DuelMatch.TEAM_SPEC)
						_set_team_modal(false)
						get_viewport().set_input_as_handled()
				return
		if active_play and not hud.is_team_modal_open() and not hud.is_weapon_modal_open():
			if event.physical_keycode == KEY_N:
				var next_mode := hud.radar.cycle_mode()
				options["radar"] = next_mode
				hud.set_radar_mode(next_mode)
				_radar_ui_dirty = true
				hud.connection_status("小地图：%s" % ("全局俯瞰" if next_mode == TacticalRadar.MODE_OVERVIEW else "旋转跟随"))
				get_viewport().set_input_as_handled()
				return
			if _is_spectating():
				if event.physical_keycode == KEY_SPACE:
					_cycle_spectate(1)
				return
			match event.physical_keycode:
				KEY_1: _select_weapon_slot(local_player.primary_weapon)
				KEY_2: _select_weapon_slot(Fighter.PISTOL)
				KEY_3: _select_weapon_slot(Fighter.KNIFE)
				KEY_4:
					if local_player.grenades[0] > 0:
						_select_weapon_slot(Fighter.FLASH)
				KEY_5:
					if local_player.grenades[1] > 0:
						_select_weapon_slot(Fighter.SMOKE)
				KEY_6:
					if local_player.has_c4:
						_select_weapon_slot(Fighter.C4)
				KEY_7: _select_primary_weapon(Fighter.AWP, true)
				KEY_8: _select_primary_weapon(Fighter.M4A1S, true)
				KEY_Q: _quick_switch_last_weapon()
				KEY_G: _drop_c4_pressed = true
				KEY_SPACE: _jump_pressed = true
				KEY_R:
					if local_player.weapon == Fighter.KNIFE:
						if _viewmodel.knife_fr_flick():
							_play_knife_sound("spin")
					else:
						_reload_pressed = true
				KEY_F:
					_viewmodel.inspect()
					if local_player.weapon == Fighter.KNIFE:
						_play_knife_sound("spin")
				KEY_F2: _reset_player()
				KEY_F3: _cycle_dust2_spot()
	if not active_play or hud.is_team_modal_open() or hud.is_weapon_modal_open():
		return
	if _is_spectating():
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_cycle_spectate(1)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_cycle_spectate(-1)
		return
	if event is InputEventMouseMotion:
		var axis := Vector2(options["axis_x"], options["axis_y"])
		var zoom_scale := Fighter.zoom_sensitivity_scale(local_player.zoom_level if local_player.weapon == Fighter.AWP else 0)
		aim += Fighter.turn_delta(event.screen_relative, options["sensitivity"] * zoom_scale, axis)
		aim.x = wrapf(aim.x, -PI, PI)
		aim.y = clampf(aim.y, deg_to_rad(-89), deg_to_rad(89))
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: _fire_pressed = true
			MOUSE_BUTTON_RIGHT: _fire_alt_pressed = true
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN: _jump_pressed = true


func _pause() -> void:
	active_play = false
	_jump_pressed = false
	_fire_pressed = false
	_fire_alt_pressed = false
	_reload_pressed = false
	_drop_c4_pressed = false
	hud.set_team_modal_open(false)
	hud.set_weapon_modal_open(false)
	hud.set_scoreboard_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.load_values(options)
	hud.show_menu(true)


func _resume(capture_mouse: bool = true) -> void:
	active_play = true
	hud.set_team_modal_open(false)
	hud.set_weapon_modal_open(false)
	hud.show_menu(false)
	if capture_mouse and _smoke.is_empty() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _load_options() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	for key in options:
		var default_value: Variant = options[key]
		var loaded: Variant = config.get_value("client", key, default_value)
		if typeof(loaded) == typeof(default_value):
			options[key] = loaded
	for key in ["sensitivity", "axis_x", "axis_y"]:
		if not is_finite(options[key]) or options[key] <= 0.0 or options[key] > 50.0:
			options[key] = 1.0
	options["nickname"] = Link.sanitize_name(str(options.get("nickname", "")))
	options["view"] = clampi(options["view"], 0, 2)
	var size: Vector2i = options["resolution"]
	if size not in HUD.RESOLUTIONS:
		options["resolution"] = Vector2i.ZERO
	elif size != Vector2i.ZERO:
		if HUD.is_four_three(size):
			options["view"] = maxi(1, options["view"])
		else:
			options["view"] = 0
	options["cap"] = clampi(options["cap"], 0, 2000)
	options["volume"] = clampi(options["volume"], 0, 100)
	options["radar"] = clampi(int(options.get("radar", 0)), 0, 2)
	options["primary"] = clampi(int(options.get("primary", 0)), 0, 2)
	options["crosshair"] = Reticle.normalize(options["crosshair"])


func _save_options(values: Dictionary) -> void:
	options = values
	_apply_options()
	var config := ConfigFile.new()
	for key in options:
		config.set_value("client", key, options[key])
	if config.save(SETTINGS_PATH) != OK:
		push_warning("Could not save angleline.cfg")


func _configured_default_primary() -> int:
	var primary_idx := int(options.get("primary", 0))
	return Fighter.M4A1S if primary_idx == 2 else (Fighter.AWP if primary_idx == 1 else Fighter.RIFLE)


func _assign_team_default_primary(fighter: TrialFighter, team: int) -> void:
	if fighter == null or team not in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
		return
	fighter.primary_weapon = Fighter.default_primary_for_team(team)
	if fighter == local_player:
		_pending_primary = -1
		hud.set_primary_weapon_state(local_player.primary_weapon, -1)


func _apply_options() -> void:
	hud.crosshair.apply_style(options["crosshair"])
	hud.set_radar_mode(int(options.get("radar", 0)))
	var default_primary := _configured_default_primary()
	if local_player != null and default_primary != _applied_default_primary:
		_applied_default_primary = default_primary
		if _can_instant_swap_primary():
			if local_player.primary_weapon != default_primary:
				var holding_primary := local_player.weapon == local_player.primary_weapon
				local_player.primary_weapon = default_primary
				if holding_primary:
					requested_weapon = default_primary
		else:
			if local_player.primary_weapon != default_primary:
				_pending_primary = default_primary
		hud.set_primary_weapon_state(local_player.primary_weapon, _pending_primary)
	_radar_ui_dirty = true
	var window := get_window()
	Engine.max_fps = options["cap"]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if options["vsync"] else DisplayServer.VSYNC_DISABLED)
	Input.use_accumulated_input = false
	var selected: Vector2i = options["resolution"]
	var fullscreen: bool = options["fullscreen"]
	var was_fullscreen := window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if DisplayServer.get_name() != "headless":
		if fullscreen != was_fullscreen:
			window.mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
		if not fullscreen and selected != Vector2i.ZERO and (selected != _last_window_target or was_fullscreen):
			_fit_window(selected)
	_last_window_target = selected
	_sync_render_size()
	var volume := linear_to_db(maxf(float(options["volume"]) * 0.01, 0.0001))
	for voice in _audio:
		voice.volume_db = volume
	for voice in _opponent_audio:
		voice.volume_db = volume
	_hit_audio.volume_db = volume
	_local_motion.volume_db = volume + LOCAL_MOTION_DB
	_utility_audio.volume_db = volume
	for voice in _awp_audio:
		voice.volume_db = volume
	for voice in _m4_audio:
		voice.volume_db = volume
	for voice in _knife_audio:
		voice.volume_db = volume


func _fit_window(selected: Vector2i) -> void:
	var window := get_window()
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	if not usable.has_area():
		return
	var decorations := (window.get_size_with_decorations() - window.size).max(Vector2i.ZERO)
	var available := (usable.size - decorations).max(Vector2i.ONE)
	var desired := selected
	if HUD.is_four_three(selected):
		desired.x = roundi(float(selected.y) * 16.0 / 9.0)
	var fit := minf(1.0, minf(float(available.x) / desired.x, float(available.y) / desired.y))
	window.size = Vector2i(Vector2(desired) * fit)
	var decorated := window.get_size_with_decorations()
	var client_offset := window.position - window.get_position_with_decorations()
	window.position = usable.position + (usable.size - decorated) / 2 + client_offset


func _sync_render_size() -> void:
	var window := get_window()
	var selected: Vector2i = options["resolution"]
	var render_size := selected
	if render_size == Vector2i.ZERO:
		render_size = window.size
		if options["view"] != 0:
			render_size.x = roundi(float(render_size.y) * 4.0 / 3.0)
	if render_size.x < 1 or render_size.y < 1:
		return
	if selected == Vector2i.ZERO and options["view"] == 0:
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		window.content_scale_size = Vector2i.ZERO
	else:
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE if options["view"] == 2 else Window.CONTENT_SCALE_ASPECT_KEEP
		window.content_scale_size = render_size
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	hud.fit_render_size(render_size)


func _refresh_room_hud() -> void:
	var map_id := duel.map_id if link.in_room else (duel_map_id if link.is_host else link.room_map_id)
	var count := duel.players.size() if (link.in_room and duel.mode == "team") else link.peer_count()
	hud.set_room(link.active, link.is_host, link.in_room, _room_address, _room_port, map_id, count)


func _connection_status(message: String) -> void:
	_refresh_room_hud()
	hud.connection_status(message)
	if _smoke in ["--smoke-host", "--smoke-client"]:
		print("NETWORK_STATUS ", message)


func _on_room_notice(message: String) -> void:
	hud.connection_status(message)


func _host(port: int) -> void:
	if bot != null:
		return
	if not link.active:
		_room_address = ""
		_room_port = port
	room_win_score = hud.selected_win_score()
	duel_game_mode = hud.selected_game_mode()
	var nick := hud.player_name()
	if nick.is_empty():
		nick = str(options.get("nickname", ""))
	var result := link.start_host(port, duel_map_id, nick, Link.MAX_PLAYERS, duel_game_mode)
	if result != OK:
		hud.connection_status("开房失败（%s）。请先断开现有连接并检查端口。" % error_string(result))


func _join(address: String, port: int) -> void:
	if bot != null:
		return
	if not link.active:
		_room_address = address
		_room_port = port
	var nick := hud.player_name()
	if nick.is_empty():
		nick = str(options.get("nickname", ""))
	var result := link.join_host(address, port, nick)
	if result != OK:
		hud.connection_status("加入失败（%s）。请检查地址和端口。" % error_string(result))


func _place(fighter: TrialFighter, slot: int) -> void:
	fighter.global_position = SPAWN[slot]
	fighter.velocity = Vector3.ZERO
	fighter.grounded = false
	fighter.reset_physics_interpolation()


func _set_duel_map(map_id: String) -> void:
	if bot != null or link.active:
		return
	duel_map_id = "DUST2" if map_id == "DUST2" else "D01"
	if duel_map_id != "DUST2":
		duel_game_mode = "elim"


func _set_game_mode(next_mode: String) -> void:
	var resolved := "bomb" if (next_mode == "bomb" and duel_map_id == "DUST2") else "elim"
	duel_game_mode = resolved
	if link.in_room and link.is_host and duel.mode == "team" and duel.phase in ["waiting", "finished"]:
		var active_resolved := "bomb" if (next_mode == "bomb" and duel.map_id == "DUST2") else "elim"
		duel_game_mode = active_resolved
		link.set_host_map(duel.map_id, active_resolved)
		duel.set_game_mode(active_resolved)
		var label := "Dust2 爆破模式（安包/拆包）" if active_resolved == "bomb" else "团队全歼"
		hud.connection_status("已切换模式：" + label)
		link.broadcast_notice("房主已切换玩法模式：" + label)
		_snapshot_dirty = true


func _set_room_bot_diff(level: int) -> void:
	room_bot_diff = clampi(level, 0, 2)
	if link.in_room and link.is_host and duel.mode == "team":
		duel.set_bot_difficulty(room_bot_diff)
		for ctrl: BotController in _bot_controllers.values():
			ctrl.difficulty = room_bot_diff
		_snapshot_dirty = true


func _handle_bot_fill(team: int, delta: int) -> void:
	if not (link.in_room and link.is_host and duel.mode == "team"):
		return
	if delta == 1 and team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
		var entry := duel.add_bot(team, room_bot_diff)
		if entry.is_empty():
			hud.connection_status("房间人数已达上限（%d 人），无法继续添加 Bot。" % Link.MAX_PLAYERS)
			return
		var bid := int(entry["id"])
		var _fighter := _ensure_remote_fighter(bid, team)
		var ctrl := BotController.new(room_bot_diff, duel.map_id)
		ctrl.begin_team_round(maxi(1, duel.round_number), team, absi(bid))
		_bot_controllers[bid] = ctrl
		_bot_blind[bid] = 0.0
		_peer_sim[bid] = {"queue": [], "last_cmd": {}, "ack": -1, "silence": 0, "step_dist": 0.0, "step_next": 0, "contact": MotionContact.SPAWN}
		_apply_fighter_from_roster(bid, bool(entry["alive"]))
		var notice := "%s 已补位加入 %s" % [entry["name"], DuelMatch.team_label(team, duel.map_id)]
		hud.connection_status(notice)
		link.broadcast_notice(notice)
		_refresh_room_hud()
		_snapshot_dirty = true
	elif delta == -1 and team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
		var res := duel.remove_bot(team)
		var bid := int(res.get("removed_id", 0))
		if bid == 0:
			return
		_cleanup_bot_entity(bid, bool(res.get("returned_to_waiting", false)))
		var notice := "已移除 1 名 %s Bot" % DuelMatch.team_label(team, duel.map_id)
		hud.connection_status(notice)
		link.broadcast_notice(notice)
		_refresh_room_hud()
		_snapshot_dirty = true
	elif delta == 0:
		var ids := duel.bot_ids()
		if ids.is_empty():
			return
		var returned := false
		for bid in ids:
			var res := duel.remove_player(bid)
			if bool(res.get("returned_to_waiting", false)):
				returned = true
			_cleanup_bot_entity(bid, false)
		if returned:
			_spawn_team_round()
		hud.connection_status("已清空房间内全部 Bot。")
		link.broadcast_notice("房主已清空全部 Bot。")
		_refresh_room_hud()
		_snapshot_dirty = true
	elif delta == 5:
		var added := 0
		for side in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
			while duel.team_count(side) < 5 and duel.players.size() < Link.MAX_PLAYERS:
				_handle_bot_fill(side, 1)
				added += 1
		if added > 0:
			var notice := "已自动补位 %d 名 Bot（当前 %d vs %d）。" % [added, duel.team_count(0), duel.team_count(1)]
			hud.connection_status(notice)
			link.broadcast_notice(notice)


func _cleanup_bot_entity(bot_id: int, returned_to_waiting: bool) -> void:
	var fighter: TrialFighter = remote_fighters.get(bot_id, null)
	if fighter != null and duel.is_bomb_mode() and duel.bomb.get("state", "") == "carried" and int(duel.bomb.get("carrier_id", 0)) == bot_id:
		duel.drop_bomb(bot_id, fighter.global_position)
	_remove_remote_fighter(bot_id)
	_bot_controllers.erase(bot_id)
	_bot_blind.erase(bot_id)
	_peer_sim.erase(bot_id)
	if returned_to_waiting:
		_spawn_team_round()


func _set_win_score(next_win: int) -> void:
	if next_win not in DuelMatch.VALID_WIN_SCORES:
		return
	room_win_score = next_win
	if link.in_room and link.is_host and duel.mode == "team" and duel.phase in ["waiting", "finished"]:
		duel.set_win_score(next_win)
		_snapshot_dirty = true


func _change_room_map(map_id: String) -> void:
	if not (link.in_room and link.is_host and duel.mode == "team" and duel.phase in ["waiting", "finished"]):
		return
	var resolved := "DUST2" if map_id == "DUST2" else "D01"
	if resolved == duel.map_id:
		return
	duel_map_id = resolved
	if resolved != "DUST2":
		duel_game_mode = "elim"
	link.set_host_map(resolved, duel_game_mode)
	_load_world(Dust2Arena.new() if resolved == "DUST2" else DuelArena.new())
	duel.enter_waiting(resolved, duel_game_mode)
	for bid: int in _bot_controllers.keys():
		(_bot_controllers[bid] as BotController).map_id = resolved
	_spawn_team_round()
	_refresh_room_hud()
	var notice := "房主已切换地图至 %s，已进入热身。" % ("Dust2" if resolved == "DUST2" else "D/01")
	hud.connection_status(notice)
	link.broadcast_notice(notice)
	_snapshot_dirty = true


func _set_practice_map(map_id: String, spot_index: int) -> void:
	if bot != null or link.in_room:
		return
	var next_map := "DUST2" if map_id == "DUST2" else "RANGE"
	var next_spot := clampi(spot_index, 0, Dust2Arena.TELEPORTS.size() - 1)
	var changed_world: bool = next_map != practice_map_id or (next_map == "DUST2" and not (world is Dust2Arena)) or (next_map == "RANGE" and world.get_script() != Arena)
	practice_map_id = next_map
	dust2_spot_index = next_spot
	if changed_world:
		_load_world(Dust2Arena.new() if practice_map_id == "DUST2" else Arena.new())
	_spawn_practice_player()
	hud.set_practice_mode(practice_map_id, dust2_spot_index)


func _spawn_practice_player() -> void:
	_reset_motion_audio()
	utility.clear_all()
	hud.clear_flash_and_smoke()
	local_player.peer_id = 0
	local_player.team = DuelMatch.TEAM_SPEC
	local_player.set_alive(true)
	if practice_map_id == "DUST2":
		var tp: Dictionary = Dust2Arena.TELEPORTS[dust2_spot_index]
		local_player.respawn(tp["pos"], tp["yaw"])
	else:
		local_player.respawn(SPAWN[0], 0.0)
	_reset_view()


func _cycle_dust2_spot() -> void:
	if practice_map_id != "DUST2" or bot != null or link.in_room:
		return
	dust2_spot_index = (dust2_spot_index + 1) % Dust2Arena.TELEPORTS.size()
	_spawn_practice_player()
	hud.set_practice_mode(practice_map_id, dust2_spot_index)


func _reset_player() -> void:
	if bot != null:
		return
	if link.in_room:
		hud.connection_status("联机中请在离开房间后使用复位")
		return
	if practice_map_id == "DUST2":
		_spawn_practice_player()
		return
	_reset_motion_audio()
	utility.clear_all()
	hud.clear_flash_and_smoke()
	_place(local_player, 0)
	local_player.reset_equipment()
	requested_weapon = local_player.weapon
	aim = Vector2.ZERO
	_eye_prior = local_player.eye_position()
	_number_hits = 0
	for mark in _marks:
		mark.hide()


# --- Legacy 1v1 probe entry point (kept for audio_check / combat_feedback_check / leak_probe) ---
func _arrive() -> void:
	_open_duel(link.is_host, link.room_map_id)


func _start_bot_duel(difficulty: int) -> void:
	if link.active or bot != null:
		return
	var map_id := duel_map_id
	bot = BotController.new(difficulty, map_id)
	hud.set_bot_mode(bot.difficulty, map_id)
	_open_duel(true, map_id)


func _stop_bot_duel() -> void:
	if bot == null:
		return
	bot = null
	hud.set_bot_mode(-1)
	_depart()


func _open_duel(local_is_host: bool, map_id: String = "D01") -> void:
	_clear_network()
	var resolved_map := "DUST2" if map_id == "DUST2" else "D01"
	_load_world(Dust2Arena.new() if resolved_map == "DUST2" else DuelArena.new())
	local_player.peer_id = 1 if local_is_host else 2
	local_player.team = 0 if local_is_host else 1
	_assign_team_default_primary(local_player, local_player.team)
	local_player.set_alive(true)
	remote_player = Fighter.new()
	remote_player.peer_id = 2 if local_is_host else 1
	remote_player.team = 1 if local_is_host else 0
	_assign_team_default_primary(remote_player, remote_player.team)
	add_child(remote_player)
	remote_player.show_avatar(Color("#67b4c2") if local_is_host else Color("#c7a765"))
	duel.begin(resolved_map)
	_spawn_round()
	_build_spatial_voices(10)
	_resume()


func _build_spatial_voices(count: int) -> void:
	for index in count:
		var voice := AudioStreamPlayer3D.new()
		voice.volume_db = _audio[0].volume_db
		voice.unit_size = 6.0
		voice.max_distance = 75.0
		add_child(voice)
		_opponent_audio.append(voice)


# --- Multi-player Room Lifecycle ---
func _on_room_opened() -> void:
	_clear_network()
	var resolved_map := "DUST2" if link.room_map_id == "DUST2" else "D01"
	var resolved_mode := link.room_game_mode if resolved_map == "DUST2" else "elim"
	_load_world(Dust2Arena.new() if resolved_map == "DUST2" else DuelArena.new())
	_build_spatial_voices(SPATIAL_VOICES)
	duel.open_room(resolved_map, room_win_score, resolved_mode, room_bot_diff)
	local_player.peer_id = link.local_id
	local_player.team = DuelMatch.TEAM_SPEC
	local_player.set_alive(false)
	if link.is_host:
		var init_team := DuelMatch.TEAM_A if _smoke == "--smoke-host" else DuelMatch.TEAM_SPEC
		duel.add_player(Link.HOST_ID, link.local_name, init_team)
		if init_team != DuelMatch.TEAM_SPEC:
			_apply_fighter_from_roster(Link.HOST_ID, true)
	_refresh_room_hud()
	_update_duel_hud()
	if _smoke in ["--smoke-host", "--smoke-client"]:
		_resume(false)
	else:
		_pause()


func _on_room_closed() -> void:
	_depart()


func _on_peer_joined(peer_id: int, guest_name: String) -> void:
	if not (link.is_host and link.in_room and duel.mode == "team"):
		return
	var fighter := _ensure_remote_fighter(peer_id, DuelMatch.TEAM_SPEC)
	fighter.set_alive(false)
	_peer_sim[peer_id] = {
		"queue": [] as Array[Dictionary],
		"last_cmd": {},
		"ack": -1,
		"silence": 0,
		"step_dist": 0.0,
		"step_next": 0,
		"contact": MotionContact.SPAWN,
	}
	var init_team := DuelMatch.TEAM_B if _smoke == "--smoke-host" else DuelMatch.TEAM_SPEC
	var entry := duel.add_player(peer_id, guest_name, init_team)
	if init_team != DuelMatch.TEAM_SPEC:
		_apply_fighter_from_roster(peer_id, true)
	if _smoke == "--smoke-host" and duel.phase == "waiting" and duel.can_start_match():
		_start_team_match()
	_refresh_room_hud()
	var notice := "%s 加入了房间（当前 %d 人）。" % [entry["name"], duel.players.size()]
	hud.connection_status(notice)
	link.broadcast_notice(notice)
	_snapshot_dirty = true


func _on_peer_left(peer_id: int) -> void:
	if not (link.is_host and link.in_room and duel.mode == "team"):
		return
	var departed_name := str(duel.player_info(peer_id).get("name", "玩家"))
	var departed_fighter: TrialFighter = remote_fighters.get(peer_id, null)
	if departed_fighter != null and duel.is_bomb_mode() and duel.bomb.get("state", "") == "carried" and int(duel.bomb.get("carrier_id", 0)) == peer_id:
		duel.drop_bomb(peer_id, departed_fighter.global_position)
	_remove_remote_fighter(peer_id)
	_peer_sim.erase(peer_id)
	var res := duel.remove_player(peer_id)
	if res["returned_to_waiting"]:
		_spawn_team_round()
	_refresh_room_hud()
	var notice := "%s 离开了房间（当前 %d 人）。" % [departed_name, duel.players.size()]
	if res["returned_to_waiting"]:
		notice += " 对方阵营暂无玩家，已回到热身。"
	hud.connection_status(notice)
	link.broadcast_notice(notice)
	_snapshot_dirty = true


func _ensure_remote_fighter(peer_id: int, team: int) -> TrialFighter:
	if remote_fighters.has(peer_id) and is_instance_valid(remote_fighters[peer_id]):
		var existing: TrialFighter = remote_fighters[peer_id]
		existing.team = team
		if team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
			existing.show_avatar(DuelMatch.team_color(team))
		return existing
	var fighter := Fighter.new()
	fighter.peer_id = peer_id
	fighter.team = team
	_assign_team_default_primary(fighter, team)
	add_child(fighter)
	fighter.show_avatar(DuelMatch.team_color(team if team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] else DuelMatch.TEAM_B))
	fighter.set_alive(false)
	remote_fighters[peer_id] = fighter
	_sync_primary_remote()
	return fighter


func _remove_remote_fighter(peer_id: int) -> void:
	if remote_fighters.has(peer_id):
		var fighter: TrialFighter = remote_fighters[peer_id]
		remote_fighters.erase(peer_id)
		if is_instance_valid(fighter):
			remove_child(fighter)
			fighter.queue_free()
	_proxy_interp.erase(peer_id)
	if _spectate_id == peer_id:
		_spectate_id = 0
	_sync_primary_remote()


func _sync_primary_remote() -> void:
	if bot != null:
		return
	var ids: Array[int] = []
	for pid: int in remote_fighters.keys():
		if is_instance_valid(remote_fighters[pid]):
			ids.append(pid)
	ids.sort()
	remote_player = remote_fighters[ids[0]] if not ids.is_empty() else null


func _fighter_for_peer(peer_id: int) -> TrialFighter:
	if peer_id == local_player.peer_id:
		return local_player
	return remote_fighters.get(peer_id, null)


func _select_local_team(team: int) -> void:
	if not link.in_room or duel.mode != "team":
		return
	if link.is_host:
		_apply_team_choice(Link.HOST_ID, team)
	else:
		link.send_team_request(team)


func _on_team_requested(peer_id: int, team: int) -> void:
	if link.is_host and link.in_room and duel.mode == "team":
		_apply_team_choice(peer_id, team)


func _apply_team_choice(peer_id: int, team: int) -> void:
	var old_fighter := _fighter_for_peer(peer_id)
	if old_fighter != null and duel.is_bomb_mode() and duel.phase == "live" and duel.bomb.get("state", "") == "carried" and int(duel.bomb.get("carrier_id", 0)) == peer_id and team != DuelMatch.TEAM_A:
		duel.drop_bomb(peer_id, old_fighter.global_position)
	var res := duel.set_player_team(peer_id, team)
	if not res["changed"]:
		return
	var entry := duel.player_info(peer_id)
	if res["returned_to_waiting"]:
		_spawn_team_round()
	else:
		_apply_fighter_from_roster(peer_id, bool(res["needs_spawn"]))
	var label := DuelMatch.team_label(team, duel.map_id)
	var notice := "%s 切换至 %s" % [entry.get("name", "玩家"), label]
	if res["returned_to_waiting"]:
		notice += " · 已回到热身等待"
	hud.connection_status(notice)
	link.broadcast_notice(notice)
	_refresh_room_hud()
	_snapshot_dirty = true


func _team_spawn_transform(team: int, spawn_index: int) -> Dictionary:
	var team_spawns: Array = Dust2Arena.TEAM_SPAWNS if duel.map_id == "DUST2" else DuelArena.TEAM_SPAWNS
	var team_yaws: Array = Dust2Arena.TEAM_SPAWN_YAW if duel.map_id == "DUST2" else DuelArena.TEAM_SPAWN_YAW
	var side := clampi(team, 0, 1)
	var list: Array = team_spawns[side]
	var pos: Vector3 = list[posmod(spawn_index, list.size())]
	return {"pos": pos, "yaw": float(team_yaws[side])}


func _apply_fighter_from_roster(peer_id: int, do_respawn: bool) -> void:
	var entry := duel.player_info(peer_id)
	if entry.is_empty():
		return
	var team := int(entry["team"])
	var alive := bool(entry["alive"])
	var fighter := _fighter_for_peer(peer_id)
	if fighter == null:
		return
	var old_team := fighter.team
	fighter.team = team
	if team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] and (old_team != team or DuelMatch.is_bot_id(peer_id)):
		_assign_team_default_primary(fighter, team)
	if fighter != local_player and team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
		fighter.show_avatar(DuelMatch.team_color(team))
	fighter.set_alive(alive)
	if do_respawn and alive and team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
		var sp := _team_spawn_transform(team, int(entry["spawn_index"]))
		fighter.respawn(sp["pos"], sp["yaw"])
		fighter.set_alive(true)
		if fighter == local_player:
			_reset_motion_audio()
			_reset_view()
		elif _peer_sim.has(peer_id):
			var sim: Dictionary = _peer_sim[peer_id]
			sim["queue"].clear()
			sim["last_cmd"].clear()
			sim["silence"] = 0
			sim["step_dist"] = 0.0
			sim["contact"] = MotionContact.SPAWN


func _start_team_match() -> void:
	if not (link.is_host and link.in_room and duel.mode == "team"):
		return
	if not duel.start_team_match():
		hud.connection_status("开始失败：需要双方阵营至少各有 1 名玩家。")
		return
	_spawn_team_round()
	_refresh_room_hud()
	var notice := "对局开始（%d vs %d）！" % [duel.team_count(DuelMatch.TEAM_A), duel.team_count(DuelMatch.TEAM_B)]
	hud.connection_status(notice)
	link.broadcast_notice(notice)
	_snapshot_dirty = true
	_resume()


func _return_to_warmup() -> void:
	if not (link.is_host and link.in_room and duel.mode == "team"):
		return
	duel.enter_waiting()
	_spawn_team_round()
	_refresh_room_hud()
	var notice := "房主已切回热身模式，可自由选边或换图。"
	hud.connection_status(notice)
	link.broadcast_notice(notice)
	_snapshot_dirty = true


func _spawn_team_round() -> void:
	_reset_motion_audio()
	_apply_pending_primary()
	_live_ticks = 0
	_awp_bolt_timer = 0.0
	utility.clear_all()
	_radar_spotted.clear()
	_radar_c4_spotted = false
	_radar_ui_dirty = true
	hud.clear_flash_and_smoke()
	hud.set_bomb_prompt("")
	_spectate_id = 0
	for bid: int in _bot_controllers.keys():
		var ctrl: BotController = _bot_controllers[bid]
		ctrl.map_id = duel.map_id
		var bteam := int(duel.player_info(bid).get("team", DuelMatch.TEAM_B))
		ctrl.begin_team_round(maxi(1, duel.round_number), bteam, absi(bid))
		_bot_blind[bid] = 0.0
	for pid: int in duel.players.keys():
		_apply_fighter_from_roster(pid, true)
	_sync_c4_possession()
	for pid: int in _peer_sim.keys():
		var sim: Dictionary = _peer_sim[pid]
		sim["queue"].clear()
		sim["last_cmd"].clear()
		sim["silence"] = 0
		sim["step_dist"] = 0.0
		sim["contact"] = MotionContact.SPAWN
	_commands.clear()
	_snapshot_dirty = true


func _sync_c4_possession() -> void:
	var carried := duel.is_bomb_mode() and str(duel.bomb.get("state", "none")) == "carried"
	var carrier_id := int(duel.bomb.get("carrier_id", 0)) if carried else 0
	local_player.has_c4 = carried and local_player.peer_id == carrier_id
	var local_fallback := local_player.primary_weapon if Fighter.is_primary(local_player.primary_weapon) else Fighter.RIFLE
	if not local_player.has_c4:
		if local_player.weapon == Fighter.C4:
			local_player.weapon = local_fallback
		if requested_weapon == Fighter.C4:
			requested_weapon = local_fallback
	if requested_weapon == Fighter.FLASH and local_player.grenades[0] <= 0:
		requested_weapon = local_fallback
	elif requested_weapon == Fighter.SMOKE and local_player.grenades[1] <= 0:
		requested_weapon = local_fallback
	for pid: int in remote_fighters.keys():
		var f: TrialFighter = remote_fighters[pid]
		if is_instance_valid(f):
			f.has_c4 = carried and pid == carrier_id
			if not f.has_c4 and f.weapon == Fighter.C4:
				f.weapon = f.primary_weapon if Fighter.is_primary(f.primary_weapon) else Fighter.RIFLE


func _load_world(next: TrialWorld) -> void:
	_radar_spotted.clear()
	_radar_c4_spotted = false
	_radar_ui_dirty = true
	if is_instance_valid(world):
		# Keep the common sky RID alive across swaps, including before its first GL update.
		next.shared_sky = world.shared_sky
		remove_child(world)
		world.queue_free()
	world = next
	add_child(world)


func _spawn_round() -> void:
	_reset_motion_audio()
	_apply_pending_primary()
	_live_ticks = 0
	_awp_bolt_timer = 0.0
	utility.clear_all()
	_radar_spotted.clear()
	_radar_c4_spotted = false
	_radar_ui_dirty = true
	hud.clear_flash_and_smoke()
	_solo_bot_blind = 0.0
	var local_slot := 0 if bot != null or link.is_host else 1
	if bot != null:
		bot.begin_round(duel.round_number)
	var spawns: Array = Dust2Arena.SPAWNS if duel.map_id == "DUST2" else DuelArena.SPAWNS
	var yaws: Array = Dust2Arena.SPAWN_YAW if duel.map_id == "DUST2" else DuelArena.SPAWN_YAW
	local_player.set_alive(true)
	local_player.respawn(spawns[local_slot], yaws[local_slot])
	if is_instance_valid(remote_player):
		remote_player.set_alive(true)
		remote_player.respawn(spawns[1 - local_slot], yaws[1 - local_slot])
		_proxy_from = remote_player.global_position
		_proxy_to = _proxy_from
		_proxy_elapsed = 0.0
	_last_remote.clear()
	_remote_queue.clear()
	_commands.clear()
	_silence = 0
	_reset_view()


func _reset_view() -> void:
	requested_weapon = local_player.weapon
	_awp_bolt_timer = 0.0
	aim = Vector2(local_player.yaw, local_player.pitch)
	_aim_prior = aim
	_eye_prior = local_player.eye_position()
	_jump_pressed = false
	_fire_pressed = false
	_fire_alt_pressed = false
	_reload_pressed = false
	_drop_c4_pressed = false
	_number_hits = 0
	_hit_time = 0.0
	for mark in _marks:
		mark.hide()
	for tracer in _tracer_pool:
		tracer.hide()
	_tracer_timers.fill(0.0)


func _update_duel_hud() -> void:
	var state := {} if duel.phase == "offline" else duel.state()
	if duel.mode == "team" and link.in_room:
		_refresh_room_hud()
		hud.set_duel_state(state, link.local_id, link.is_host)
		return
	var local_authority := bot != null or link.is_host
	hud.set_duel_state(state, 0 if local_authority else 1, local_authority)


func _rematch() -> void:
	if duel.mode == "team" and link.in_room:
		if duel.phase == "finished" and link.is_host:
			_start_team_match()
		return
	if duel.phase != "finished" or (bot == null and not (link.is_host and link.remote_ready)):
		return
	duel.begin(duel.map_id)
	_spawn_round()
	_resume()


func _depart() -> void:
	_reset_motion_audio()
	_clear_network()
	duel.close()
	_load_world(Dust2Arena.new() if practice_map_id == "DUST2" else Arena.new())
	_depart_restore_primary()
	_spawn_practice_player()
	hud.set_practice_mode(practice_map_id, dust2_spot_index)
	_refresh_room_hud()
	_pause()


func _depart_restore_primary() -> void:
	_pending_primary = -1
	local_player.primary_weapon = _configured_default_primary()
	hud.set_primary_weapon_state(local_player.primary_weapon, -1)


func _clear_network() -> void:
	for pid: int in remote_fighters.keys():
		var fighter: TrialFighter = remote_fighters[pid]
		if fighter == remote_player:
			remote_player = null
		if is_instance_valid(fighter):
			if fighter.get_parent() == self:
				remove_child(fighter)
			fighter.queue_free()
	remote_fighters.clear()
	if is_instance_valid(remote_player):
		if remote_player.get_parent() == self:
			remove_child(remote_player)
		remote_player.queue_free()
	remote_player = null
	for voice in _opponent_audio:
		voice.stop()
		voice.queue_free()
	_opponent_audio.clear()
	_opponent_voice = 0
	_bot_controllers.clear()
	_bot_blind.clear()
	_solo_bot_blind = 0.0
	_radar_spotted.clear()
	_radar_c4_spotted = false
	_radar_ui_dirty = true
	if is_instance_valid(utility):
		utility.clear_all()
	if is_instance_valid(hud):
		hud.clear_flash_and_smoke()
		hud.set_bomb_prompt("")
	_peer_sim.clear()
	_proxy_interp.clear()
	_spectate_id = 0
	_snapshot_dirty = false
	_commands.clear()
	_remote_queue.clear()
	_last_remote.clear()
	_pending_snapshot.clear()
	_ack = -1
	_seq = 0
	_last_snapshot = -1
	_silence = 0


# Kept for legacy combat_feedback_check compatibility.
func _enqueue_remote(command: Dictionary) -> void:
	if duel.phase in ["freeze", "live"] and command.get("epoch", -1) == duel.epoch and _remote_queue.size() < 192:
		if duel.phase == "freeze":
			_freeze_command(command)
		_remote_queue.append(command)


func _enqueue_peer_input(peer_id: int, command: Dictionary) -> void:
	if duel.mode != "team":
		_enqueue_remote(command)
		return
	if not _peer_sim.has(peer_id):
		return
	if duel.phase not in ["waiting", "freeze", "live"] or command.get("epoch", -1) != duel.epoch:
		return
	var sim: Dictionary = _peer_sim[peer_id]
	var queue: Array = sim["queue"]
	if queue.size() >= 192:
		return
	if duel.phase == "freeze":
		_freeze_command(command)
	queue.append(command)


func _queue_snapshot(snapshot: Dictionary) -> void:
	if not snapshot.has("duel"):
		return
	if duel.mode != "team" and not is_instance_valid(remote_player):
		return
	var tick: int = snapshot.get("tick", -1)
	if tick > _last_snapshot:
		_pending_snapshot = snapshot
		_last_snapshot = tick


func _reconcile() -> void:
	var snapshot := _pending_snapshot
	_pending_snapshot = {}
	if snapshot["duel"].get("mode", "bot") == "team":
		_reconcile_team(snapshot)
		return
	var new_round: bool = duel.epoch != snapshot["duel"]["epoch"]
	var rematch_started: bool = duel.phase == "finished" and new_round
	duel.restore(snapshot["duel"])
	if new_round:
		_spawn_round()
	if rematch_started:
		_resume()
	if duel.phase not in ["freeze", "live"]:
		_commands.clear()
	_proxy_from = remote_player.global_position
	_proxy_to = snapshot["host"]["position"]
	if new_round:
		_proxy_from = _proxy_to
	_proxy_elapsed = 0.0
	var proxy_data: Dictionary = snapshot["host"].duplicate()
	proxy_data["position"] = _proxy_from
	remote_player.restore(proxy_data)
	var accepted: int = snapshot["ack"]
	while not _commands.is_empty() and int(_commands[0]["seq"]) <= accepted:
		_commands.pop_front()
	var predicted_before := local_player.global_position
	local_player.restore(snapshot["guest"])
	for command in _commands:
		local_player.step(command, TICK)
	if local_player.global_position.distance_to(predicted_before) > 1.0:
		_eye_prior = local_player.eye_position()


func _reconcile_team(snapshot: Dictionary) -> void:
	var snap_duel: Dictionary = snapshot["duel"]
	var old_phase := duel.phase
	var old_epoch := duel.epoch
	var old_map := duel.map_id
	var was_alive := local_player.alive
	var new_round := old_epoch != int(snap_duel["epoch"])
	var next_map: String = snap_duel.get("map", "D01")
	if next_map != old_map and next_map in Link.VALID_MAPS:
		_load_world(Dust2Arena.new() if next_map == "DUST2" else DuelArena.new())
	duel.restore(snap_duel)

	# Reconcile remote proxies.
	var proxies: Dictionary = snapshot.get("proxies", {})
	var active_ids := {}
	for raw_pid in proxies.keys():
		var pid := int(raw_pid)
		if pid == link.local_id:
			continue
		active_ids[pid] = true
		var pdata: Array = proxies[raw_pid]
		var pteam := int(pdata[7]) if pdata.size() >= 8 else DuelMatch.TEAM_SPEC
		var palive := bool(pdata[6]) if pdata.size() >= 7 else false
		var is_new := not remote_fighters.has(pid)
		var fighter := _ensure_remote_fighter(pid, pteam)
		var prev_alive := fighter.alive
		var prev_pos := fighter.global_position
		var prev_yaw := fighter.yaw
		var prev_pitch := fighter.pitch
		var target_pos: Vector3 = pdata[0]
		var target_yaw: float = pdata[1]
		var target_pitch: float = pdata[2]
		fighter.restore_proxy(pdata)
		var snap_pos := is_new or new_round or (not prev_alive and palive) or prev_pos.distance_to(target_pos) > 2.5
		if snap_pos:
			fighter.global_position = target_pos
			_proxy_interp[pid] = {"from": target_pos, "to": target_pos, "yaw_from": target_yaw, "yaw_to": target_yaw,
				"pitch_from": target_pitch, "pitch_to": target_pitch, "elapsed": 1.0}
		else:
			fighter.global_position = prev_pos
			_proxy_interp[pid] = {"from": prev_pos, "to": target_pos, "yaw_from": prev_yaw, "yaw_to": target_yaw,
				"pitch_from": prev_pitch, "pitch_to": target_pitch, "elapsed": 0.0}
	for existing_pid: int in remote_fighters.keys().duplicate():
		if not active_ids.has(existing_pid):
			_remove_remote_fighter(existing_pid)

	# Reconcile local player.
	var me := duel.player_info(link.local_id)
	var my_team := int(me.get("team", DuelMatch.TEAM_SPEC))
	var my_alive := bool(me.get("alive", false))
	var old_team := local_player.team
	var team_changed := my_team != old_team and my_team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]
	local_player.peer_id = link.local_id
	local_player.team = my_team
	local_player.set_alive(my_alive)
	if team_changed:
		_pending_primary = -1
	_sync_c4_possession()
	if snapshot.has("util"):
		utility.restore_network_state(snapshot["util"])
	if new_round:
		_apply_pending_primary()
		_live_ticks = 0
		_awp_bolt_timer = 0.0
		hud.clear_flash_and_smoke()

	if my_alive and snapshot.has("self"):
		var accepted := int(snapshot.get("ack", -1))
		while not _commands.is_empty() and int(_commands[0]["seq"]) <= accepted:
			_commands.pop_front()
		var predicted_before := local_player.global_position
		var prev_primary := local_player.primary_weapon
		local_player.restore(snapshot["self"])
		if team_changed or local_player.primary_weapon != prev_primary:
			hud.set_primary_weapon_state(local_player.primary_weapon, _pending_primary)
		var just_spawned := (not was_alive) or new_round or team_changed
		if just_spawned or duel.phase not in ["waiting", "freeze", "live"]:
			_commands.clear()
			if just_spawned:
				_reset_motion_audio()
				_reset_view()
		else:
			for command in _commands:
				if duel.phase == "freeze":
					var frozen_cmd := command.duplicate()
					_freeze_command(frozen_cmd)
					local_player.step(frozen_cmd, TICK)
				else:
					local_player.step(command, TICK)
			if local_player.global_position.distance_to(predicted_before) > 1.0:
				_eye_prior = local_player.eye_position()
	else:
		_commands.clear()

	# Auto-enter active play when host starts/restarts a match or a late joiner spawns into their first round.
	if duel.phase == "freeze" and (old_phase in ["waiting", "finished"] or (new_round and (old_phase == "offline" or (my_alive and not was_alive)))):
		_resume()


func _read_player() -> Dictionary:
	var d := Vector2.ZERO
	var can_control := active_play and not hud.is_team_modal_open() and not hud.is_weapon_modal_open() and not _is_spectating()
	var jump_held := can_control and Input.is_physical_key_pressed(KEY_SPACE)
	if can_control:
		d.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		d.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var command := {"seq": _seq, "move": d, "yaw": aim.x, "pitch": aim.y, "weapon": requested_weapon,
		"walk": can_control and Input.is_physical_key_pressed(KEY_SHIFT),
		"crouch": can_control and Input.is_physical_key_pressed(KEY_CTRL),
		"jump": can_control and (_jump_pressed or jump_held), "jump_held": jump_held,
		"reload": can_control and _reload_pressed,
		"fire": can_control and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
		"fire_pressed": can_control and _fire_pressed,
		"fire_alt": can_control and (_fire_alt_pressed or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)),
		"use": can_control and Input.is_physical_key_pressed(KEY_E),
		"drop_c4": can_control and _drop_c4_pressed}
	_jump_pressed = false
	_fire_pressed = false
	_fire_alt_pressed = false
	_reload_pressed = false
	_drop_c4_pressed = false
	return command


func _freeze_command(command: Dictionary) -> void:
	command["move"] = Vector2.ZERO
	command["crouch"] = false
	command["jump"] = false
	command["jump_held"] = false
	command["reload"] = false
	command["fire"] = false
	command["fire_pressed"] = false
	command["fire_alt"] = false
	command["use"] = false
	command["drop_c4"] = false


func _physics_process(_dt: float) -> void:
	_world_tick += 1
	if bot != null and not active_play:
		return
	if not _pending_snapshot.is_empty():
		if duel.mode == "team" or is_instance_valid(remote_player):
			_reconcile()
	_eye_prior = local_player.eye_position()
	var command := _read_player()
	if _smoke == "--self-test":
		_simulate_test(command)
	elif _smoke in ["--smoke-host", "--smoke-client"]:
		_network_test(command)
	elif _smoke == "--bench-run":
		_benchmark_input(command)

	if link.in_room and duel.mode == "team":
		_physics_team(command)
		_update_radar_spotting(TICK)
		return

	# Offline practice range, Dust2 free-roam, single-player Bot, or legacy combat_feedback_check.
	var playing_duel := bot != null or link.remote_ready
	var hosting := link.is_host and link.remote_ready
	if playing_duel and duel.phase not in ["live", "freeze"]:
		if (bot != null or hosting) and duel.advance():
			_spawn_round()
		if hosting:
			_send_world_snapshot()
		return
	var frozen := playing_duel and duel.phase == "freeze"
	if duel.phase == "live":
		_live_ticks += 1
	elif duel.phase != "offline":
		_live_ticks = 0
	if frozen:
		_freeze_command(command)
	if link.remote_ready and not link.is_host:
		command["epoch"] = duel.epoch
		link.send_input(command)
		_commands.append(command)
		if _commands.size() > 256:
			_commands.pop_front()
		_seq += 1
	var local_shot := _step_with_audio(local_player, command)
	var other_shot := {}
	if bot != null:
		_solo_bot_blind = maxf(0.0, _solo_bot_blind - TICK)
		var bot_input := {} if (frozen or _solo_bot_blind > 0.0) else bot.command(remote_player, local_player, TICK)
		if not bot_input.is_empty() and utility.ray_blocked_by_smoke(remote_player.eye_position(), local_player.eye_position()):
			bot_input["fire"] = false
			bot_input["fire_pressed"] = false
		other_shot = _step_with_audio(remote_player, bot_input)
	elif hosting:
		other_shot = _step_with_audio(remote_player, _next_remote_command())
	# Resolve both shots after movement so a simultaneous knockout is independent of slot.
	var local_impact := {}
	var other_impact := {}
	if not local_shot.is_empty():
		if local_shot.has("zoom_changed"):
			_play_awp_sound("zoom")
			if hosting:
				link.send_shot({"epoch": duel.epoch, "peer_id": Link.HOST_ID, "awp_zoom": true, "origin": local_shot["origin"]})
		elif local_shot.has("silencer_toggle"):
			var attach := bool(local_shot["silencer_toggle"])
			_play_m4_sound("silencer_attach" if attach else "silencer_detach")
			_stats_elapsed = 0.05
			if hosting:
				link.send_shot({"epoch": duel.epoch, "peer_id": Link.HOST_ID, "m4_silencer": attach, "origin": local_shot["origin"]})
		elif local_shot.has("throw"):
			requested_weapon = local_player.weapon
			_viewmodel.notify_attack(local_shot["weapon"])
			utility.spawn_grenade(int(local_shot["throw"]), 0, local_shot["origin"], local_shot["velocity"])
		else:
			_test_fires += 1
			local_impact = _cast(local_shot, local_player)
			_viewmodel.notify_attack(local_shot["weapon"], bool(local_impact.get("alt", false)), bool(local_impact.get("backstab", false)))
			if local_shot["weapon"] == Fighter.AWP and local_player.rounds[Fighter.AWP] > 0:
				_awp_bolt_timer = 0.28
			_feedback(local_impact, true)
			if hosting:
				_send_duel_shot(local_impact, 0)
	_step_offline_utility()
	if bot == null and not hosting:
		return
	if not other_shot.is_empty():
		if other_shot.has("zoom_changed"):
			_play_spatial_sound(_awp_sounds["zoom"], other_shot["origin"])
		elif other_shot.has("silencer_toggle"):
			var s_key := "silencer_attach" if bool(other_shot["silencer_toggle"]) else "silencer_detach"
			_play_spatial_sound(_m4_sounds[s_key], other_shot["origin"])
		else:
			_test_received += 1
			other_impact = _cast(other_shot, remote_player)
			_feedback(other_impact, false)
			if hosting:
				_send_duel_shot(other_impact, 1)
	if frozen:
		duel.advance()
	elif not local_impact.is_empty() or not other_impact.is_empty():
		duel.resolve_hits(local_impact, other_impact)
	if hosting:
		_send_world_snapshot()
	_update_radar_spotting(TICK)


func _physics_team(command: Dictionary) -> void:
	if duel.phase == "live":
		_live_ticks += 1
	else:
		_live_ticks = 0
	var hosting := link.is_host
	if not hosting:
		# Guest client prediction.
		if duel.phase not in ["waiting", "freeze", "live"] or not local_player.alive:
			return
		if duel.phase == "freeze":
			_freeze_command(command)
		elif duel.is_bomb_mode() and ((int(duel.bomb.get("planter_id", 0)) == link.local_id and (command.get("use", false) or (local_player.weapon == Fighter.C4 and command.get("fire", false))))
				or (int(duel.bomb.get("defuser_id", 0)) == link.local_id and command.get("use", false))):
			command["move"] = Vector2.ZERO
			command["jump"] = false
			command["fire"] = false
			command["fire_pressed"] = false
		command["epoch"] = duel.epoch
		link.send_input(command)
		_commands.append(command)
		if _commands.size() > 256:
			_commands.pop_front()
		_seq += 1
		var guest_shot := _step_with_audio(local_player, command)
		if not guest_shot.is_empty():
			if guest_shot.has("zoom_changed"):
				_play_awp_sound("zoom")
			elif guest_shot.has("silencer_toggle"):
				_play_m4_sound("silencer_attach" if bool(guest_shot["silencer_toggle"]) else "silencer_detach")
				_stats_elapsed = 0.05
			elif guest_shot.has("throw"):
				requested_weapon = local_player.weapon
				_viewmodel.notify_attack(guest_shot["weapon"])
			else:
				_test_fires += 1
				var guest_impact := _cast(guest_shot, local_player)
				_viewmodel.notify_attack(guest_shot["weapon"], bool(guest_impact.get("alt", false)), bool(guest_impact.get("backstab", false)))
				if guest_shot["weapon"] == Fighter.AWP and local_player.rounds[Fighter.AWP] > 0:
					_awp_bolt_timer = 0.28
				_feedback(guest_impact, true)
		return

	# Host authoritative multi-player simulation (Humans + Room Bots + Utility + Dust2 Bomb Mode).
	if duel.phase in ["intermission", "finished"]:
		_step_host_utility({})
		var adv := duel.advance_team()
		if adv["new_round"]:
			_spawn_team_round()
		_send_team_snapshots()
		return

	if duel.phase == "waiting":
		var adv := duel.advance_team()
		for respawn_pid: int in adv["respawn_ids"]:
			_apply_fighter_from_roster(respawn_pid, true)
			_snapshot_dirty = true

	var frozen := duel.phase == "freeze"
	var pending_shots: Array[Dictionary] = []
	var living_fighters := {}
	var bomb_actions := {}
	var bomb_mode := duel.is_bomb_mode()
	var planter_id := int(duel.bomb.get("planter_id", 0))
	var defuser_id := int(duel.bomb.get("defuser_id", 0))

	# Step Host fighter first.
	if local_player.alive:
		living_fighters[Link.HOST_ID] = local_player
		var site_host := Dust2Arena.bomb_site_at(local_player.global_position) if bomb_mode else ""
		bomb_actions[Link.HOST_ID] = {"use": command.get("use", false), "fire": command.get("fire", false),
			"drop_c4": command.get("drop_c4", false), "site": site_host}
		if frozen:
			_freeze_command(command)
		elif bomb_mode and ((planter_id == Link.HOST_ID and (command.get("use", false) or (local_player.weapon == Fighter.C4 and command.get("fire", false))))
				or (defuser_id == Link.HOST_ID and command.get("use", false))):
			command["move"] = Vector2.ZERO
			command["jump"] = false
			command["fire"] = false
			command["fire_pressed"] = false
		var host_shot := _step_with_audio(local_player, command)
		if not host_shot.is_empty():
			if host_shot.has("zoom_changed"):
				_play_awp_sound("zoom")
				link.broadcast_shot({"epoch": duel.epoch, "peer_id": Link.HOST_ID, "awp_zoom": true, "origin": host_shot["origin"]})
			elif host_shot.has("silencer_toggle"):
				var h_attach := bool(host_shot["silencer_toggle"])
				_play_m4_sound("silencer_attach" if h_attach else "silencer_detach")
				_stats_elapsed = 0.05
				link.broadcast_shot({"epoch": duel.epoch, "peer_id": Link.HOST_ID, "m4_silencer": h_attach, "origin": host_shot["origin"]})
			else:
				if host_shot.has("throw"):
					requested_weapon = local_player.weapon
				pending_shots.append({"peer_id": Link.HOST_ID, "fighter": local_player, "shot": host_shot})

	# Step all living human guest fighters.
	for pid: int in link.connected_peer_ids():
		var fighter: TrialFighter = remote_fighters.get(pid, null)
		if fighter == null or not fighter.alive:
			_drain_peer_queue(pid)
			continue
		living_fighters[pid] = fighter
		var peer_cmd := _next_peer_command(pid, fighter)
		var site_p := Dust2Arena.bomb_site_at(fighter.global_position) if bomb_mode else ""
		bomb_actions[pid] = {"use": peer_cmd.get("use", false), "fire": peer_cmd.get("fire", false),
			"drop_c4": peer_cmd.get("drop_c4", false), "site": site_p}
		if frozen:
			_freeze_command(peer_cmd)
		elif bomb_mode and ((planter_id == pid and (peer_cmd.get("use", false) or (fighter.weapon == Fighter.C4 and peer_cmd.get("fire", false))))
				or (defuser_id == pid and peer_cmd.get("use", false))):
			peer_cmd["move"] = Vector2.ZERO
			peer_cmd["jump"] = false
			peer_cmd["fire"] = false
			peer_cmd["fire_pressed"] = false
		var peer_shot := _step_peer_with_audio(pid, fighter, peer_cmd)
		if not peer_shot.is_empty():
			if peer_shot.has("zoom_changed"):
				_play_spatial_sound(_awp_sounds["zoom"], peer_shot["origin"])
				link.broadcast_shot({"epoch": duel.epoch, "peer_id": pid, "awp_zoom": true, "origin": peer_shot["origin"]}, pid)
			elif peer_shot.has("silencer_toggle"):
				var p_attach := bool(peer_shot["silencer_toggle"])
				_play_spatial_sound(_m4_sounds["silencer_attach" if p_attach else "silencer_detach"], peer_shot["origin"])
				link.broadcast_shot({"epoch": duel.epoch, "peer_id": pid, "m4_silencer": p_attach, "origin": peer_shot["origin"]}, pid)
			else:
				pending_shots.append({"peer_id": pid, "fighter": fighter, "shot": peer_shot})

	# Step all living Room Bots (multi-target, smoke/flash aware, Dust2 Bomb plant/defuse AI!).
	var team_lists := [[], []]
	if local_player.alive and local_player.team in [0, 1]:
		team_lists[local_player.team].append(local_player)
	for rf: TrialFighter in remote_fighters.values():
		if is_instance_valid(rf) and rf.alive and rf.team in [0, 1]:
			team_lists[rf.team].append(rf)
	for bid: int in _bot_controllers.keys():
		var bfighter: TrialFighter = remote_fighters.get(bid, null)
		if bfighter == null or not bfighter.alive:
			continue
		living_fighters[bid] = bfighter
		_bot_blind[bid] = maxf(0.0, float(_bot_blind.get(bid, 0.0)) - TICK)
		var bot_cmd := {}
		var bsite := Dust2Arena.bomb_site_at(bfighter.global_position) if bomb_mode else ""
		if not frozen:
			var ctrl: BotController = _bot_controllers[bid]
			var enemies: Array = team_lists[1 - bfighter.team] if bfighter.team in [0, 1] else []
			var ctx := {
				"team": bfighter.team,
				"game_mode": duel.game_mode,
				"bomb": duel.bomb,
				"smoke_check": utility.ray_blocked_by_smoke,
				"flashed": float(_bot_blind.get(bid, 0.0)) > 0.0,
				"is_carrier": bfighter.has_c4,
				"site_at": bsite,
			}
			bot_cmd = ctrl.command_team(bfighter, enemies, ctx, TICK)
		bomb_actions[bid] = {"use": bot_cmd.get("use", false), "fire": bot_cmd.get("fire", false),
			"drop_c4": false, "site": bsite}
		if frozen:
			_freeze_command(bot_cmd)
		elif bomb_mode and ((planter_id == bid and bot_cmd.get("use", false)) or (defuser_id == bid and bot_cmd.get("use", false))):
			bot_cmd["move"] = Vector2.ZERO
			bot_cmd["jump"] = false
			bot_cmd["fire"] = false
			bot_cmd["fire_pressed"] = false
		var bshot := _step_peer_with_audio(bid, bfighter, bot_cmd)
		if not bshot.is_empty():
			pending_shots.append({"peer_id": bid, "fighter": bfighter, "shot": bshot})

	# Resolve all throws & weapon shots AFTER all movement so simultaneous knockouts are order-independent.
	var impacts: Array[Dictionary] = []
	for entry in pending_shots:
		var pid: int = entry["peer_id"]
		var shooter: TrialFighter = entry["fighter"]
		var shot: Dictionary = entry["shot"]
		if shot.has("throw"):
			if pid == Link.HOST_ID:
				_viewmodel.notify_attack(shot["weapon"])
			utility.spawn_grenade(int(shot["throw"]), pid, shot["origin"], shot["velocity"])
			_snapshot_dirty = true
			continue
		var impact := _cast(shot, shooter)
		impact["attacker_id"] = pid
		impact["slot"] = shooter.team
		impact["epoch"] = duel.epoch
		if pid == Link.HOST_ID:
			_test_fires += 1
			_viewmodel.notify_attack(shot["weapon"], bool(impact.get("alt", false)), bool(impact.get("backstab", false)))
			if shot["weapon"] == Fighter.AWP and local_player.rounds[Fighter.AWP] > 0:
				_awp_bolt_timer = 0.28
			_feedback(impact, true)
		else:
			_test_received += 1
			_feedback(impact, false)
		link.broadcast_shot(impact)
		if int(impact.get("damage", 0)) > 0 and int(impact.get("victim_id", 0)) != 0:
			impacts.append(impact)

	# Step authoritative Flashbang & Smoke projectiles/clouds!
	_step_host_utility(living_fighters)

	if frozen:
		duel.advance_team()
	else:
		if not impacts.is_empty():
			var killed_ids := duel.resolve_team_hits(impacts)
			for victim_id in killed_ids:
				var victim_fighter := _fighter_for_peer(victim_id)
				living_fighters.erase(victim_id)
				if victim_fighter != null:
					if bomb_mode and str(duel.bomb.get("state", "")) == "carried" and int(duel.bomb.get("carrier_id", 0)) == victim_id:
						if duel.drop_bomb(victim_id, victim_fighter.global_position) and duel.phase == "live":
							hud.connection_status("C4 已掉落！")
							link.broadcast_notice("C4 已掉落！")
					victim_fighter.set_alive(false)
				_sync_c4_possession()
				_snapshot_dirty = true
		if bomb_mode and duel.phase == "live":
			var bomb_events := duel.step_bomb(living_fighters, bomb_actions)
			if not bomb_events.is_empty():
				_handle_bomb_events(bomb_events, living_fighters)
				_sync_c4_possession()
				_snapshot_dirty = true

	_send_team_snapshots()


func _step_offline_utility() -> void:
	if utility.projectiles.is_empty() and utility.smokes.is_empty():
		return
	var space := get_world_3d().direct_space_state
	var events := utility.step_authoritative(space)
	for ev in events:
		var ev_type: String = ev["type"]
		var pos: Vector3 = ev["pos"]
		if ev_type == "bounce":
			_play_spatial_or_local_util("nade_bounce", pos)
		elif ev_type == "smoke":
			_play_spatial_or_local_util("smoke_pop", pos)
		elif ev_type == "flash":
			_play_spatial_or_local_util("flash_bang", pos)
			var blind := utility.compute_flash_blind(space, pos, local_player.eye_position(), Fighter.look_direction(aim.x, aim.y))
			if float(blind["total"]) > 0.0:
				hud.trigger_flash_blind(float(blind["full"]), float(blind["fade"]))
				if float(blind["full"]) > 0.4:
					_play_utility_2d("flash_ring")
			if bot != null and is_instance_valid(remote_player):
				var bblind := utility.compute_flash_blind(space, pos, remote_player.eye_position(), Fighter.look_direction(remote_player.yaw, remote_player.pitch))
				_solo_bot_blind = maxf(_solo_bot_blind, float(bblind["total"]))


func _step_host_utility(living_fighters: Dictionary) -> void:
	if utility.projectiles.is_empty() and utility.smokes.is_empty():
		return
	var space := get_world_3d().direct_space_state
	var events := utility.step_authoritative(space)
	for ev in events:
		var ev_type: String = ev["type"]
		var pos: Vector3 = ev["pos"]
		if ev_type == "bounce":
			_play_spatial_sound(utility.sounds["nade_bounce"], pos)
			link.broadcast_shot({"epoch": duel.epoch, "utility_event": "bounce", "pos": pos})
		elif ev_type == "smoke":
			_play_spatial_sound(utility.sounds["smoke_pop"], pos)
			link.broadcast_shot({"epoch": duel.epoch, "utility_event": "smoke", "pos": pos})
			_snapshot_dirty = true
		elif ev_type == "flash":
			_play_spatial_sound(utility.sounds["flash_bang"], pos)
			link.broadcast_shot({"epoch": duel.epoch, "utility_event": "flash", "pos": pos})
			_apply_local_flash(pos)
			for bid: int in _bot_controllers.keys():
				var bf: TrialFighter = living_fighters.get(bid, null)
				if bf != null:
					var bblind := utility.compute_flash_blind(space, pos, bf.eye_position(), Fighter.look_direction(bf.yaw, bf.pitch))
					_bot_blind[bid] = maxf(float(_bot_blind.get(bid, 0.0)), float(bblind["total"]))
			_snapshot_dirty = true


func _apply_local_flash(flash_pos: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var eye := camera.global_position
	var look := -camera.global_basis.z
	if local_player.alive and not _is_spectating():
		eye = local_player.eye_position()
		look = Fighter.look_direction(aim.x, aim.y)
	var blind := utility.compute_flash_blind(space, flash_pos, eye, look)
	if float(blind["total"]) > 0.0:
		hud.trigger_flash_blind(float(blind["full"]), float(blind["fade"]))
		if float(blind["full"]) > 0.4:
			_play_utility_2d("flash_ring")


func _handle_bomb_events(events: Array[Dictionary], living_fighters: Dictionary) -> void:
	for ev in events:
		var kind: String = ev["type"]
		var pos: Vector3 = ev.get("pos", Vector3.ZERO)
		match kind:
			"plant_start":
				_play_spatial_sound(utility.sounds["c4_plant"], pos)
				link.broadcast_shot({"epoch": duel.epoch, "utility_event": "plant_start", "pos": pos})
			"planted":
				_play_spatial_sound(utility.sounds["c4_beep"], pos)
				var notice := "⚠ C4 已安放在 %s 点！（40 秒后引爆）" % str(ev.get("site", "A"))
				hud.connection_status(notice)
				link.broadcast_notice(notice)
				link.broadcast_shot({"epoch": duel.epoch, "utility_event": "planted", "pos": pos})
			"defuse_start":
				_play_spatial_sound(utility.sounds["c4_defuse"], pos)
				link.broadcast_shot({"epoch": duel.epoch, "utility_event": "defuse_start", "pos": pos})
			"defused":
				var notice := "C4 已拆除！CT 阵营赢得本回合！"
				hud.connection_status(notice)
				link.broadcast_notice(notice)
				link.broadcast_shot({"epoch": duel.epoch, "utility_event": "defuse_start", "pos": pos})
			"exploded":
				utility.spawn_pop_effect(pos, true)
				_play_spatial_sound(utility.sounds["c4_explode"], pos)
				_play_utility_2d("c4_explode")
				link.broadcast_shot({"epoch": duel.epoch, "utility_event": "c4_explode", "pos": pos})
				for pid: int in living_fighters.keys():
					var f: TrialFighter = living_fighters[pid]
					if f.global_position.distance_to(pos) <= DuelMatch.C4_BLAST_RADIUS:
						f.set_alive(false)
						if duel.players.has(pid):
							duel.players[pid]["alive"] = false
							duel.players[pid]["hp"] = 0
				var notice := "C4 已引爆！T 阵营赢得本回合！"
				hud.connection_status(notice)
				link.broadcast_notice(notice)
			"dropped":
				var notice := "C4 已掉落！"
				hud.connection_status(notice)
				link.broadcast_notice(notice)
			"picked_up":
				var pname := str(duel.player_info(int(ev.get("peer_id", 0))).get("name", "T 玩家"))
				var notice := "%s 拾取了 C4" % pname
				hud.connection_status(notice)
				link.broadcast_notice(notice)


func _play_utility_2d(sound_key: String) -> void:
	if not utility.sounds.has(sound_key):
		return
	_utility_audio.stream = utility.sounds[sound_key]
	if DisplayServer.get_name() != "headless":
		_utility_audio.play()


func _play_spatial_or_local_util(sound_key: String, pos: Vector3) -> void:
	if not utility.sounds.has(sound_key):
		return
	if not _opponent_audio.is_empty():
		_play_spatial_sound(utility.sounds[sound_key], pos)
	else:
		_play_utility_2d(sound_key)


func _drain_peer_queue(peer_id: int) -> void:
	if not _peer_sim.has(peer_id):
		return
	var sim: Dictionary = _peer_sim[peer_id]
	var queue: Array = sim["queue"]
	while not queue.is_empty():
		var cmd: Dictionary = queue.pop_front()
		sim["ack"] = int(cmd.get("seq", sim["ack"]))
		sim["last_cmd"] = cmd


func _next_peer_command(peer_id: int, fighter: TrialFighter) -> Dictionary:
	var sim: Dictionary = _peer_sim[peer_id]
	var queue: Array = sim["queue"]
	if not queue.is_empty():
		sim["silence"] = 0
		var cmd: Dictionary = queue.pop_front()
		sim["last_cmd"] = cmd
		sim["ack"] = int(cmd.get("seq", sim["ack"]))
		if peer_id == (remote_player.peer_id if is_instance_valid(remote_player) else -1):
			_ack = int(sim["ack"])
		return cmd
	sim["silence"] = int(sim["silence"]) + 1
	var repeat_held := int(sim["silence"]) < 8
	var last_cmd: Dictionary = sim["last_cmd"]
	var pistol_held: bool = fighter.weapon == Fighter.PISTOL and bool(last_cmd.get("fire", false))
	return {
		"move": last_cmd.get("move", Vector2.ZERO) if repeat_held else Vector2.ZERO,
		"fire": pistol_held,
		"fire_alt": repeat_held and bool(last_cmd.get("fire_alt", false)),
		"use": repeat_held and bool(last_cmd.get("use", false)),
		"drop_c4": false,
		"jump": repeat_held and bool(last_cmd.get("jump_held", false)),
		"crouch": repeat_held and bool(last_cmd.get("crouch", false)),
		"walk": repeat_held and bool(last_cmd.get("walk", false)),
		"yaw": last_cmd.get("yaw", fighter.yaw),
		"pitch": last_cmd.get("pitch", fighter.pitch),
	}


func _send_team_snapshots() -> void:
	var peer_ids := link.connected_peer_ids()
	if peer_ids.is_empty():
		_snapshot_dirty = false
		return
	var interval := 2 if peer_ids.size() <= 8 else 3
	if not _snapshot_dirty and _world_tick % interval != 0:
		return
	_snapshot_dirty = false
	var duel_state := duel.state()
	var util_state := utility.network_state()
	var proxies := {}
	proxies[Link.HOST_ID] = local_player.proxy_state()
	for pid: int in remote_fighters.keys():
		var fighter: TrialFighter = remote_fighters.get(pid, null)
		if fighter != null:
			proxies[pid] = fighter.proxy_state()
	for pid in peer_ids:
		var fighter: TrialFighter = remote_fighters.get(pid, null)
		var sim: Dictionary = _peer_sim.get(pid, {})
		var snap := {
			"tick": _world_tick,
			"ack": int(sim.get("ack", -1)),
			"proxies": proxies,
			"duel": duel_state,
			"util": util_state,
		}
		if fighter != null:
			snap["self"] = fighter.state()
		link.send_snapshot_to(pid, snap)


func _send_world_snapshot() -> void:
	if _world_tick % 2 == 0:
		link.send_snapshot({"tick": _world_tick, "ack": _ack, "host": local_player.state(),
			"guest": remote_player.state(), "duel": duel.state()})


func _send_duel_shot(impact: Dictionary, slot: int) -> void:
	impact["slot"] = slot
	impact["epoch"] = duel.epoch
	link.send_shot(impact)


func _next_remote_command() -> Dictionary:
	if not _remote_queue.is_empty():
		_silence = 0
		_last_remote = _remote_queue.pop_front()
		_ack = _last_remote["seq"]
		return _last_remote
	_silence += 1
	var repeat_held := _silence < 8
	# A missing command must not release the trigger and re-arm the semiautomatic pistol.
	var pistol_held: bool = remote_player.weapon == Fighter.PISTOL and _last_remote.get("fire", false)
	return {"move": _last_remote.get("move", Vector2.ZERO) if repeat_held else Vector2.ZERO,
		"fire": pistol_held,
		"jump": repeat_held and _last_remote.get("jump_held", false),
		"crouch": repeat_held and _last_remote.get("crouch", false),
		"walk": repeat_held and _last_remote.get("walk", false),
		"yaw": _last_remote.get("yaw", remote_player.yaw), "pitch": _last_remote.get("pitch", remote_player.pitch)}


func _cast(shot: Dictionary, shooter: TrialFighter) -> Dictionary:
	var origin: Vector3 = shot["origin"]
	var dir: Vector3 = (shot["direction"] as Vector3).normalized()
	var reach: float = shot.get("range", 150.0)
	var end: Vector3 = origin + dir * reach
	var is_knife := int(shot["weapon"]) == Fighter.KNIFE

	# 1. Trace against world geometry & practice targets (layer 1) to get exact cover distance.
	var world_ray := PhysicsRayQueryParameters3D.create(origin, end, 1, [shooter.get_rid()])
	world_ray.hit_from_inside = is_knife
	var impact := get_world_3d().direct_space_state.intersect_ray(world_ray)
	var best_dist := reach
	var target := 0
	var victim_id := 0
	var hitgroup := Fighter.HIT_NONE
	var normal := Vector3.ZERO
	var is_alt := bool(shot.get("alt", false))
	var is_rapid := bool(shot.get("knife_rapid", false))
	var backstab := false
	if not impact.is_empty():
		end = impact["position"]
		normal = impact["normal"]
		best_dist = origin.distance_to(end)
		var collider: Node = impact["collider"]
		if collider.is_in_group("practice_target"):
			target = int(collider.get_meta("target_id", 1))

	# 2. Trace against all living enemy TrialFighters using CS2 16-capsule skeletal hitboxes
	#    (firearms) or forgiving CS2 hull bounds (knife). Friendly fire OFF passes cleanly through teammates.
	var hit_fighter: TrialFighter = null
	var best_hitgroup := Fighter.HIT_NONE
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("fighters"):
			var cand := node as TrialFighter
			if cand == null or not is_instance_valid(cand) or cand == shooter or not cand.alive or cand.collision_layer == 0:
				continue
			if duel.mode == "team" and shooter.team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] and cand.team == shooter.team:
				continue
			var res: Dictionary
			if is_knife:
				res = cand.intersect_hull(origin, dir, best_dist, true)
			else:
				res = cand.intersect_hitboxes(origin, dir, best_dist)
			if res.is_empty():
				continue
			var t_hit := float(res["t"])
			if t_hit <= best_dist:
				best_dist = t_hit
				hit_fighter = cand
				end = res["position"]
				normal = res["normal"]
				best_hitgroup = cand.hitgroup_at(end.y) if is_knife else int(res["hitgroup"])

	if hit_fighter != null:
		target = 99
		victim_id = hit_fighter.peer_id
		if (not link.in_room and not link.remote_ready) or link.is_host:
			hitgroup = best_hitgroup
		if is_knife and is_alt:
			var atk_h := Vector2(dir.x, dir.z)
			var vic_h := Vector2(-sin(hit_fighter.yaw), -cos(hit_fighter.yaw))
			if atk_h.length_squared() > 0.0001 and atk_h.normalized().dot(vic_h) > 0.475:
				backstab = true
	var dist_m := origin.distance_to(end)
	return {"origin": origin, "end": end, "normal": normal, "target": target,
		"victim_id": victim_id, "hitgroup": hitgroup,
		"alt": is_alt, "backstab": backstab, "silenced": bool(shot.get("silenced", false)),
		"damage": DuelMatch.damage_for(shot["weapon"], hitgroup, dist_m, is_alt, backstab, is_rapid),
		"weapon": shot["weapon"], "shots": shot["shots"]}


func _receive_shot(event: Dictionary) -> void:
	if event.get("epoch", -1) != duel.epoch:
		return
	if event.has("motion_sound"):
		if int(event.get("peer_id", -1)) != link.local_id:
			_play_motion_sound(event["motion_sound"], false, event["origin"])
		return
	if event.has("awp_zoom"):
		if int(event.get("peer_id", -1)) != link.local_id:
			_play_spatial_sound(_awp_sounds["zoom"], event["origin"])
		return
	if event.has("m4_silencer"):
		if int(event.get("peer_id", -1)) != link.local_id:
			var mkey := "silencer_attach" if bool(event["m4_silencer"]) else "silencer_detach"
			_play_spatial_sound(_m4_sounds[mkey], event["origin"])
		return
	if event.has("utility_event"):
		var uev: String = event["utility_event"]
		var upos: Vector3 = event.get("pos", Vector3.ZERO)
		match uev:
			"bounce":
				_play_spatial_sound(utility.sounds["nade_bounce"], upos)
			"smoke":
				_play_spatial_sound(utility.sounds["smoke_pop"], upos)
			"flash":
				utility.spawn_pop_effect(upos, false)
				_play_spatial_sound(utility.sounds["flash_bang"], upos)
				_apply_local_flash(upos)
			"plant_start":
				_play_spatial_sound(utility.sounds["c4_plant"], upos)
			"planted":
				_play_spatial_sound(utility.sounds["c4_beep"], upos)
			"defuse_start":
				_play_spatial_sound(utility.sounds["c4_defuse"], upos)
			"c4_explode":
				utility.spawn_pop_effect(upos, true)
				_play_spatial_sound(utility.sounds["c4_explode"], upos)
				_play_utility_2d("c4_explode")
		return
	_test_received += 1
	if duel.mode == "team" and event.has("attacker_id"):
		var attacker_id := int(event["attacker_id"])
		if attacker_id == link.local_id:
			_show_hit(event)
		else:
			_feedback(event, false)
		return
	if int(event.get("slot", -1)) == 0:
		_feedback(event, false)
	else:
		_show_hit(event)


func _play_weapon_sound(which: int, silenced: bool = true) -> void:
	if which == Fighter.AWP:
		_play_awp_sound("fire")
		return
	if which == Fighter.M4A1S:
		_play_m4_sound("fire_silenced" if silenced else "fire_unsilenced")
		return
	var variants: Array = _sounds[which]
	var voice := _audio[_audio_next]
	_audio_next = (_audio_next + 1) % _audio.size()
	voice.stream = variants[_sound_next[which] % variants.size()]
	_sound_next[which] += 1
	if DisplayServer.get_name() != "headless":
		voice.play()


func _play_m4_sound(kind: String) -> void:
	if _m4_audio.is_empty() or not _m4_sounds.has(kind):
		return
	var stream: AudioStreamWAV
	if kind == "fire_silenced" or kind == "fire_unsilenced":
		var bank: Array = _m4_sounds[kind]
		stream = bank[_m4_fire_next % bank.size()]
		_m4_fire_next += 1
	else:
		stream = _m4_sounds[kind]
	var voice := _m4_audio[_m4_audio_next]
	_m4_audio_next = (_m4_audio_next + 1) % _m4_audio.size()
	voice.stream = stream
	if DisplayServer.get_name() != "headless":
		voice.play()


func _play_awp_sound(kind: String) -> void:
	if _awp_audio.is_empty() or not _awp_sounds.has(kind):
		return
	var stream: AudioStreamWAV
	if kind == "fire":
		var bank: Array = _awp_sounds["fire"]
		stream = bank[_awp_fire_next % bank.size()]
		_awp_fire_next += 1
	else:
		stream = _awp_sounds[kind]
	var voice := _awp_audio[_awp_audio_next]
	_awp_audio_next = (_awp_audio_next + 1) % _awp_audio.size()
	voice.stream = stream
	if DisplayServer.get_name() != "headless":
		voice.play()


func _play_knife_sound(kind: String) -> void:
	if _knife_audio.is_empty() or not _knife_sounds.has(kind):
		return
	var voice := _knife_audio[_knife_audio_next]
	_knife_audio_next = (_knife_audio_next + 1) % _knife_audio.size()
	voice.stream = _knife_sounds[kind]
	if DisplayServer.get_name() != "headless":
		voice.play()


func _play_hit_sound(hitgroup: int) -> void:
	_hit_audio.stream = HIT_HEAD_SOUND if hitgroup == Fighter.HIT_HEAD else HIT_BODY_SOUND
	if DisplayServer.get_name() != "headless":
		_hit_audio.play()


func _reset_motion_audio() -> void:
	_step_distance.fill(0.0)
	_step_next.fill(0)
	_motion_contact.fill(MotionContact.SPAWN)
	_local_motion.stop()
	_hit_audio.stop()


func _step_with_audio(fighter: TrialFighter, command: Dictionary) -> Dictionary:
	# Observe only this forward physics step. Reconciliation can teleport and replay
	# several commands at once and must never count that distance as new strides.
	var previous := fighter.global_position
	var was_grounded := fighter.grounded
	var shot := fighter.step(command, TICK)
	if duel.phase not in ["live", "offline", "waiting"]:
		return shot
	var own := fighter == local_player
	var index := 0 if own else 1
	var full_speed := float(Fighter.RUN_SPEED[fighter.weapon]) * Fighter.UNIT
	var quiet: bool = command.get("walk", false) or command.get("crouch", false)
	if not fighter.grounded:
		# Ignore the short drop on spawn, but remember a jump across client
		# corrections even when reconciliation processes the landing itself.
		if was_grounded or _motion_contact[index] == MotionContact.FLOOR:
			_motion_contact[index] = MotionContact.AIR
		_step_distance[index] = 0.0
		return shot
	var sound_index := -1
	if _motion_contact[index] == MotionContact.AIR:
		sound_index = LAND_SOUND
	elif quiet or fighter.accuracy_speed <= full_speed * 0.58:
		_step_distance[index] = 0.0
	else:
		var travel := fighter.global_position - previous
		_step_distance[index] += Vector2(travel.x, travel.z).length()
		if _step_distance[index] >= STEP_DISTANCE:
			_step_distance[index] = fmod(_step_distance[index], STEP_DISTANCE)
			sound_index = _step_next[index] % LAND_SOUND
			_step_next[index] += 1
	_motion_contact[index] = MotionContact.FLOOR
	if sound_index >= 0:
		_play_motion_sound(sound_index, own, fighter.global_position)
		if own and link.is_host and (link.in_room or link.remote_ready):
			link.send_shot({"epoch": duel.epoch, "peer_id": Link.HOST_ID,
				"motion_sound": sound_index, "origin": fighter.global_position})
	return shot


func _step_peer_with_audio(peer_id: int, fighter: TrialFighter, command: Dictionary) -> Dictionary:
	var previous := fighter.global_position
	var was_grounded := fighter.grounded
	var shot := fighter.step(command, TICK)
	if duel.phase not in ["live", "waiting"]:
		return shot
	var sim: Dictionary = _peer_sim[peer_id]
	var full_speed := float(Fighter.RUN_SPEED[fighter.weapon]) * Fighter.UNIT
	var quiet: bool = command.get("walk", false) or command.get("crouch", false)
	if not fighter.grounded:
		if was_grounded or int(sim["contact"]) == MotionContact.FLOOR:
			sim["contact"] = MotionContact.AIR
		sim["step_dist"] = 0.0
		return shot
	var sound_index := -1
	if int(sim["contact"]) == MotionContact.AIR:
		sound_index = LAND_SOUND
	elif quiet or fighter.accuracy_speed <= full_speed * 0.58:
		sim["step_dist"] = 0.0
	else:
		var travel := fighter.global_position - previous
		sim["step_dist"] = float(sim["step_dist"]) + Vector2(travel.x, travel.z).length()
		if float(sim["step_dist"]) >= STEP_DISTANCE:
			sim["step_dist"] = fmod(float(sim["step_dist"]), STEP_DISTANCE)
			sound_index = int(sim["step_next"]) % LAND_SOUND
			sim["step_next"] = int(sim["step_next"]) + 1
	sim["contact"] = MotionContact.FLOOR
	if sound_index >= 0:
		_play_motion_sound(sound_index, false, fighter.global_position)
		# Broadcast this peer's footstep/landing to every OTHER connected guest.
		link.broadcast_shot({"epoch": duel.epoch, "peer_id": peer_id,
			"motion_sound": sound_index, "origin": fighter.global_position}, peer_id)
	return shot


func _play_motion_sound(sound_index: int, own: bool, origin: Vector3) -> void:
	if sound_index < 0 or sound_index >= MOTION_SOUNDS.size():
		return
	if own:
		_local_motion.stream = MOTION_SOUNDS[sound_index]
		if DisplayServer.get_name() != "headless":
			_local_motion.play()
	else:
		_play_spatial_sound(MOTION_SOUNDS[sound_index], origin)


func _play_spatial_sound(stream: AudioStream, origin: Vector3) -> void:
	if _opponent_audio.is_empty():
		return
	var voice := _opponent_audio[_opponent_voice]
	_opponent_voice = (_opponent_voice + 1) % _opponent_audio.size()
	voice.stream = stream
	voice.global_position = origin
	if DisplayServer.get_name() != "headless":
		voice.play()


func _feedback(event: Dictionary, own: bool) -> void:
	if own:
		if int(event["weapon"]) == Fighter.KNIFE:
			if bool(event.get("alt", false)):
				_play_knife_sound("stab")
			else:
				_play_knife_sound("slash_1" if _knife_slash_next % 2 == 0 else "slash_2")
				_knife_slash_next += 1
			var tgt := int(event.get("target", 0))
			if tgt == 99:
				_play_knife_sound("hit_backstab" if bool(event.get("backstab", false)) else "hit_flesh")
			elif tgt > 0 or (event.get("normal", Vector3.ZERO) as Vector3).length_squared() > 0.5:
				_play_knife_sound("hit_wall")
		else:
			_play_weapon_sound(event["weapon"], bool(event.get("silenced", true)))
		if (not link.in_room and not link.remote_ready) or link.is_host:
			_show_hit(event)
	elif not _opponent_audio.is_empty():
		if _smoke in ["--smoke-host", "--smoke-client"]:
			_test_last_remote_weapon = event["weapon"]
		if event["weapon"] == Fighter.AWP:
			var abank: Array = _awp_sounds["fire"]
			_play_spatial_sound(abank[(int(event["shots"]) - 1) % abank.size()], event["origin"])
		elif event["weapon"] == Fighter.M4A1S:
			var mkey := "fire_silenced" if bool(event.get("silenced", true)) else "fire_unsilenced"
			var mbank: Array = _m4_sounds[mkey]
			_play_spatial_sound(mbank[(int(event["shots"]) - 1) % mbank.size()], event["origin"])
		elif event["weapon"] == Fighter.KNIFE:
			var kkey := "stab" if bool(event.get("alt", false)) else "slash_1"
			_play_spatial_sound(_knife_sounds[kkey], event["origin"])
		elif int(event["weapon"]) < _sounds.size():
			var bank: Array = _sounds[event["weapon"]]
			_play_spatial_sound(bank[(int(event["shots"]) - 1) % bank.size()], event["origin"])
	if event["weapon"] == Fighter.KNIFE:
		return
	var origin: Vector3 = event["origin"]
	var end: Vector3 = event["end"]
	var normal: Vector3 = event.get("normal", Vector3.ZERO)
	if normal.length_squared() > 0.5 and event["target"] != 99:
		var mark := _marks[_mark_next]
		var plane_up := Vector3.RIGHT if absf(normal.dot(Vector3.UP)) > 0.98 else Vector3.UP
		mark.global_transform = Transform3D(Basis.looking_at(-normal, plane_up), end + normal * 0.003)
		mark.show()
		_mark_next = (_mark_next + 1) % _marks.size()
	# CS2 authentic M4A1-S stealth: silenced shots leave NO visible bullet tracer!
	if int(event["weapon"]) == Fighter.M4A1S and bool(event.get("silenced", true)):
		return
	var direction := origin.direction_to(end)
	var tracer := _tracer_pool[_tracer_next]
	var is_awp := int(event["weapon"]) == Fighter.AWP
	var length := minf(origin.distance_to(end) * (0.55 if is_awp else 0.35), 5.6 if is_awp else 2.8)
	if length > 0.05:
		var center := end - direction * length * 0.5
		var up := Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP
		var girth := 1.8 if is_awp else 1.0
		tracer.global_transform = Transform3D(Basis.looking_at(direction, up).scaled_local(Vector3(girth, girth, length)), center)
		tracer.visible = true
		_tracer_timers[_tracer_next] = 0.16 if is_awp else 0.105
		_tracer_next = (_tracer_next + 1) % _tracer_pool.size()


func _show_hit(event: Dictionary) -> void:
	var target: int = event["target"]
	if target == 0:
		return
	_hit_time = 0.23
	_number_hits += 1
	if target == 99:
		var hitgroup: int = event.get("hitgroup", Fighter.HIT_BODY)
		_play_hit_sound(hitgroup)
		var damage: int = event.get("damage", DuelMatch.damage_for(event["weapon"], hitgroup))
		hud.hit_label.text = ("爆头  -%d" if hitgroup == Fighter.HIT_HEAD else "命中对手  -%d") % damage
	else:
		hud.hit_label.text = "命中靶标  %02d" % target


func _spectate_candidates() -> Array[int]:
	var candidates: Array[int] = []
	var my_team := local_player.team
	var team_only := my_team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] and duel.phase == "live"
	var ids: Array[int] = []
	for pid: int in duel.players.keys():
		ids.append(pid)
	ids.sort()
	for pid in ids:
		if pid == link.local_id:
			continue
		var entry: Dictionary = duel.players[pid]
		if not bool(entry.get("alive", false)):
			continue
		if team_only and int(entry.get("team", -1)) != my_team:
			continue
		var fighter := _fighter_for_peer(pid)
		if fighter != null and fighter.alive:
			candidates.append(pid)
	return candidates


func _cycle_spectate(step_dir: int) -> void:
	var candidates := _spectate_candidates()
	if candidates.is_empty():
		_spectate_id = 0
		return
	var idx := candidates.find(_spectate_id)
	if idx < 0:
		_spectate_id = candidates[0]
	else:
		_spectate_id = candidates[posmod(idx + step_dir, candidates.size())]


func _update_spectator_view() -> void:
	var candidates := _spectate_candidates()
	if _spectate_id not in candidates:
		_spectate_id = candidates[0] if not candidates.is_empty() else 0
	for pid: int in remote_fighters.keys():
		var fighter: TrialFighter = remote_fighters[pid]
		if is_instance_valid(fighter):
			fighter.set_avatar_visible(pid != _spectate_id)
	_viewmodel.visible = false
	hud.set_weapon_crosshair_hidden(true)
	hud.hit_label.visible = false
	if _spectate_id != 0:
		var target := _fighter_for_peer(_spectate_id)
		var info := duel.player_info(_spectate_id)
		if target != null and not info.is_empty():
			camera.position = target.eye_position()
			camera.rotation = Vector3(target.pitch, target.yaw, 0.0)
			var tzoom := target.zoom_level if target.weapon == Fighter.AWP else 0
			camera.fov = Fighter.vertical_fov_for_zoom(tzoom)
			hud.set_scope_state(tzoom, target.spread_degrees())
			var team_name := DuelMatch.team_label(int(info["team"]), duel.map_id)
			var hint := "左键/空格切换视角 · " if candidates.size() > 1 else ""
			hud.set_spectator_banner("正在观战：%s（%s · 生命 %d） · %sM 选边" % [info["name"], team_name, int(info["hp"]), hint])
			return
	var spec: Dictionary = Dust2Arena.SPEC_VIEW if duel.map_id == "DUST2" else DuelArena.SPEC_VIEW
	camera.position = spec["pos"]
	camera.rotation = Vector3(float(spec["pitch"]), float(spec["yaw"]), 0.0)
	camera.fov = VERTICAL_FOV
	hud.set_scope_state(0, 0.0)
	hud.set_spectator_banner("自由观察视角 · 按 M 选择阵营加入对战")


func _update_teammate_markers() -> void:
	if not (link.in_room and duel.mode == "team" and active_play):
		hud.update_teammate_markers([])
		return
	var my_team := local_player.team
	var markers: Array[Dictionary] = []
	var vp_rect := get_viewport().get_visible_rect()
	for pid: int in remote_fighters.keys():
		if pid == _spectate_id and _is_spectating():
			continue
		var fighter: TrialFighter = remote_fighters[pid]
		if not is_instance_valid(fighter) or not fighter.alive:
			continue
		var entry := duel.player_info(pid)
		if entry.is_empty() or not bool(entry.get("alive", false)):
			continue
		var pteam := int(entry["team"])
		if pteam not in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
			continue
		# Alive/dead players on a team only see their own teammates; pure spectators see both teams.
		if my_team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] and pteam != my_team:
			continue
		var world_pt := fighter.eye_position() + Vector3.UP * 0.36
		if camera.is_position_behind(world_pt):
			continue
		var screen_pt := camera.unproject_position(world_pt)
		if not vp_rect.has_point(screen_pt):
			continue
		markers.append({
			"pos": screen_pt,
			"text": "▼ %s · %d" % [str(entry["name"]), int(entry["hp"])],
			"color": DuelMatch.team_color(pteam).lightened(0.28),
		})
	# Show dropped C4 marker for T players & spectators!
	if duel.is_bomb_mode() and duel.bomb.get("state", "none") == "dropped":
		if my_team == DuelMatch.TEAM_A or my_team == DuelMatch.TEAM_SPEC:
			var c4_pt: Vector3 = duel.bomb.get("pos", Vector3.ZERO) + Vector3.UP * 0.45
			if not camera.is_position_behind(c4_pt):
				var sp := camera.unproject_position(c4_pt)
				if vp_rect.has_point(sp):
					markers.append({"pos": sp, "text": "◆ 掉落的 C4", "color": Color("#ffca6b")})
	hud.update_teammate_markers(markers)


func _update_bomb_hud() -> void:
	if not (link.in_room and duel.is_bomb_mode() and duel.phase == "live" and active_play):
		hud.set_bomb_prompt("")
		return
	var bomb := duel.bomb
	var bstate: String = bomb.get("state", "none")
	var my_id := link.local_id
	if int(bomb.get("planter_id", 0)) == my_id and bstate == "carried":
		var p := float(int(bomb.get("plant_ticks", 0))) / float(DuelMatch.PLANT_TICKS)
		var left := maxf(0.0, float(DuelMatch.PLANT_TICKS - int(bomb.get("plant_ticks", 0))) * TICK)
		var site := Dust2Arena.bomb_site_at(local_player.global_position)
		hud.set_bomb_prompt("正在 %s 点安放 C4 …… %.1f 秒" % [site if not site.is_empty() else "包", left], p, false)
		return
	if int(bomb.get("defuser_id", 0)) == my_id and bstate == "planted":
		var p := float(int(bomb.get("defuse_ticks", 0))) / float(DuelMatch.DEFUSE_TICKS)
		var left := maxf(0.0, float(DuelMatch.DEFUSE_TICKS - int(bomb.get("defuse_ticks", 0))) * TICK)
		hud.set_bomb_prompt("正在拆除 C4 …… %.1f 秒" % left, p, true)
		return
	if not local_player.alive:
		hud.set_bomb_prompt("")
		return
	if bstate == "carried" and int(bomb.get("carrier_id", 0)) == my_id:
		var site := Dust2Arena.bomb_site_at(local_player.global_position)
		if not site.is_empty():
			hud.set_bomb_prompt("按住 E 或切 6 左键安放 C4（%s 点）" % site)
			return
	elif bstate == "planted" and local_player.team == DuelMatch.TEAM_B:
		if local_player.global_position.distance_to(bomb.get("pos", Vector3.ZERO)) <= DuelMatch.C4_INTERACT_RADIUS:
			hud.set_bomb_prompt("按住 E 拆除 C4（5.0 秒）")
			return
	hud.set_bomb_prompt("")


func _current_radar_map_id() -> String:
	if is_instance_valid(world):
		var script: Script = world.get_script()
		if script == Dust2Arena:
			return "DUST2"
		if script == DuelArena:
			return "D01"
	return "RANGE"


func _callout_for_pos(map_id: String, pos: Vector3) -> String:
	if map_id == "DUST2":
		return Dust2Arena.callout_at(pos)
	if map_id == "D01":
		return DuelArena.callout_at(pos)
	return Arena.callout_at(pos)


func _can_radar_spot(space: PhysicsDirectSpaceState3D, viewer: TrialFighter, target: TrialFighter) -> bool:
	var eye := viewer.eye_position()
	var head := target.eye_position()
	var chest := target.global_position.lerp(head, 0.72)
	var dist := eye.distance_to(chest)
	if dist > 95.0:
		return false
	if dist > 4.5:
		var look := Fighter.look_direction(viewer.yaw, viewer.pitch)
		if look.dot((chest - eye).normalized()) < 0.25:
			return false
	var chest_clear := not utility.ray_blocked_by_smoke(eye, chest) and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, chest, 1)).is_empty()
	if chest_clear:
		return true
	return not utility.ray_blocked_by_smoke(eye, head) and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, head, 1)).is_empty()


func _update_radar_spotting(dt: float, force_scan: bool = false) -> void:
	# Always decay last-known enemy timestamps smoothly.
	for eid: int in _radar_spotted.keys().duplicate():
		var rec: Dictionary = _radar_spotted[eid]
		if not bool(rec.get("seen", false)):
			rec["ttl"] = float(rec.get("ttl", 0.0)) - dt
			if float(rec["ttl"]) <= 0.0:
				_radar_spotted.erase(eid)

	_radar_spot_tick += 1
	if not force_scan and _radar_spot_tick % 8 != 0:
		return
	if not is_instance_valid(world) or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var local_flashed := hud != null and hud.is_flash_blinded()

	if link.in_room and duel.mode == "team":
		var my_team := local_player.team
		if my_team not in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
			_radar_spotted.clear()
			_radar_c4_spotted = false
			return
		var viewers: Array[TrialFighter] = []
		if local_player.alive and not local_flashed:
			viewers.append(local_player)
		var enemies: Dictionary = {}
		for pid: int in remote_fighters.keys():
			var f: TrialFighter = remote_fighters[pid]
			if not is_instance_valid(f) or not f.alive:
				continue
			if f.team == my_team:
				viewers.append(f)
			elif f.team == 1 - my_team:
				enemies[pid] = f
		for eid: int in _radar_spotted.keys().duplicate():
			if not enemies.has(eid):
				_radar_spotted.erase(eid)
		for eid: int in enemies.keys():
			var enemy: TrialFighter = enemies[eid]
			var spotted := false
			for v: TrialFighter in viewers:
				if _can_radar_spot(space, v, enemy):
					spotted = true
					break
			if spotted:
				_radar_spotted[eid] = {
					"pos": enemy.global_position,
					"yaw": enemy.yaw,
					"ttl": 1.8,
					"seen": true,
					"has_c4": enemy.has_c4,
				}
			elif _radar_spotted.has(eid):
				_radar_spotted[eid]["seen"] = false
		if duel.is_bomb_mode() and str(duel.bomb.get("state", "")) == "dropped":
			if my_team == DuelMatch.TEAM_B and not _radar_c4_spotted:
				var bpt: Vector3 = duel.bomb.get("pos", Vector3.ZERO) + Vector3.UP * 0.25
				for v: TrialFighter in viewers:
					var eye := v.eye_position()
					if not utility.ray_blocked_by_smoke(eye, bpt) and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, bpt, 1)).is_empty():
						_radar_c4_spotted = true
						break
		else:
			_radar_c4_spotted = false
		return

	# Solo 1v1 Bot Duel or legacy 1v1 network duel.
	if (bot != null or link.remote_ready) and is_instance_valid(remote_player):
		if not remote_player.alive:
			_radar_spotted.erase(-999)
			return
		var spotted_solo := local_player.alive and not local_flashed and _can_radar_spot(space, local_player, remote_player)
		if spotted_solo:
			_radar_spotted[-999] = {
				"pos": remote_player.global_position,
				"yaw": remote_player.yaw,
				"ttl": 1.8,
				"seen": true,
				"has_c4": false,
			}
		elif _radar_spotted.has(-999):
			_radar_spotted[-999]["seen"] = false
	else:
		_radar_spotted.clear()
		_radar_c4_spotted = false


func _update_radar_hud() -> void:
	if hud == null or hud.radar == null or not hud.radar.visible:
		return
	var mid := _current_radar_map_id()
	var spectating := _is_spectating()
	var free_spec := link.in_room and duel.mode == "team" and local_player.team == DuelMatch.TEAM_SPEC
	var viewer_pos := local_player.global_position
	var viewer_yaw := aim.x
	var viewer_team := local_player.team
	var bomb_carried := link.in_room and duel.is_bomb_mode() and str(duel.bomb.get("state", "none")) == "carried"
	var viewer_has_c4 := bomb_carried and local_player.has_c4
	var followed_id := 0
	if spectating:
		if _spectate_id != 0 and remote_fighters.has(_spectate_id) and is_instance_valid(remote_fighters[_spectate_id]) and remote_fighters[_spectate_id].alive:
			var sf: TrialFighter = remote_fighters[_spectate_id]
			viewer_pos = sf.global_position
			viewer_yaw = sf.yaw
			viewer_team = sf.team
			viewer_has_c4 = bomb_carried and sf.has_c4
			followed_id = _spectate_id
			free_spec = false
		else:
			viewer_pos = camera.global_position
			viewer_yaw = camera.rotation.y
			viewer_has_c4 = false

	var friendlies: Array[Dictionary] = []
	var enemies: Array[Dictionary] = []
	if link.in_room and duel.mode == "team":
		var is_observer := local_player.team == DuelMatch.TEAM_SPEC
		for pid: int in remote_fighters.keys():
			if pid == followed_id:
				continue
			var f: TrialFighter = remote_fighters[pid]
			if not is_instance_valid(f) or not f.alive or f.team not in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
				continue
			if is_observer or f.team == local_player.team:
				friendlies.append({
					"pos": f.global_position,
					"yaw": f.yaw,
					"team": f.team,
					"has_c4": f.has_c4 and (is_observer or f.team == DuelMatch.TEAM_A),
				})
		if not is_observer:
			for eid: int in _radar_spotted.keys():
				var rec: Dictionary = _radar_spotted[eid]
				var seen := bool(rec.get("seen", false))
				var alpha := 1.0 if seen else clampf(float(rec.get("ttl", 0.0)) / 1.8, 0.0, 1.0)
				if alpha > 0.02:
					enemies.append({
						"pos": rec["pos"],
						"yaw": float(rec.get("yaw", 0.0)),
						"seen": seen,
						"alpha": alpha,
						"has_c4": seen and bool(rec.get("has_c4", false)),
					})
	elif bot != null or link.remote_ready:
		if _radar_spotted.has(-999):
			var rec: Dictionary = _radar_spotted[-999]
			var seen := bool(rec.get("seen", false))
			var alpha := 1.0 if seen else clampf(float(rec.get("ttl", 0.0)) / 1.8, 0.0, 1.0)
			if alpha > 0.02:
				enemies.append({
					"pos": rec["pos"],
					"yaw": float(rec.get("yaw", 0.0)),
					"seen": seen,
					"alpha": alpha,
					"has_c4": false,
				})

	var smoke_positions: Array[Vector3] = []
	for s: Dictionary in utility.smokes:
		if int(s.get("ticks", 0)) >= 16:
			smoke_positions.append(s["pos"])

	var bomb_icon: Dictionary = {}
	if link.in_room and duel.is_bomb_mode():
		var bstate := str(duel.bomb.get("state", "none"))
		if bstate == "planted":
			bomb_icon = {"pos": duel.bomb.get("pos", Vector3.ZERO), "planted": true}
		elif bstate == "dropped":
			if local_player.team == DuelMatch.TEAM_A or local_player.team == DuelMatch.TEAM_SPEC or _radar_c4_spotted:
				bomb_icon = {"pos": duel.bomb.get("pos", Vector3.ZERO), "planted": false}

	hud.update_radar({
		"map_id": mid,
		"callout": _callout_for_pos(mid, viewer_pos),
		"viewer_pos": viewer_pos,
		"viewer_yaw": viewer_yaw,
		"viewer_team": viewer_team,
		"viewer_has_c4": viewer_has_c4,
		"spectating": spectating,
		"free_spec": free_spec,
		"friendlies": friendlies,
		"enemies": enemies,
		"smokes": smoke_positions,
		"bomb": bomb_icon,
	})


func _process(dt: float) -> void:
	# Interpolate remote proxies smoothly on guests.
	if link.in_room and not link.is_host and duel.mode == "team":
		for pid: int in _proxy_interp.keys():
			var fighter: TrialFighter = remote_fighters.get(pid, null)
			if not is_instance_valid(fighter) or not fighter.alive:
				continue
			var interp: Dictionary = _proxy_interp[pid]
			interp["elapsed"] = float(interp["elapsed"]) + dt
			var weight := clampf(float(interp["elapsed"]) * 64.0, 0.0, 1.0)
			fighter.global_position = (interp["from"] as Vector3).lerp(interp["to"] as Vector3, weight)
			fighter.yaw = lerp_angle(float(interp["yaw_from"]), float(interp["yaw_to"]), weight)
			fighter.pitch = lerpf(float(interp["pitch_from"]), float(interp["pitch_to"]), weight)
			fighter._apply_stance()
	elif link.remote_ready and not link.is_host and is_instance_valid(remote_player):
		_proxy_elapsed += dt
		remote_player.global_position = _proxy_from.lerp(_proxy_to, clampf(_proxy_elapsed * 64.0, 0.0, 1.0))

	if _is_spectating():
		_update_spectator_view()
	else:
		for fighter: TrialFighter in remote_fighters.values():
			if is_instance_valid(fighter):
				fighter.set_avatar_visible(true)
		var active_zoom := local_player.zoom_level if local_player.weapon == Fighter.AWP else 0
		camera.fov = Fighter.vertical_fov_for_zoom(active_zoom)
		_viewmodel.visible = active_zoom == 0
		hud.set_weapon_crosshair_hidden(local_player.weapon == Fighter.AWP)
		hud.set_scope_state(active_zoom, local_player.spread_degrees())
		hud.set_spectator_banner("")
		camera.position = _eye_prior.lerp(local_player.eye_position(), Engine.get_physics_interpolation_fraction())
		var recoil := local_player.recoil
		camera.rotation = Vector3(aim.y + deg_to_rad(recoil.y), aim.x + deg_to_rad(recoil.x), 0.0)
		var look_delta := aim - _aim_prior
		_aim_prior = aim
		if local_player.weapon != _last_vm_weapon:
			var prev_vm := _last_vm_weapon
			_last_vm_weapon = local_player.weapon
			if prev_vm >= 0 and local_player.weapon == Fighter.KNIFE:
				_play_knife_sound("deploy")
		_viewmodel.set_inspect_held(active_play and not hud.is_team_modal_open() and not hud.is_weapon_modal_open() and Input.is_physical_key_pressed(KEY_F))
		_update_knife_backstab_ready()
		_viewmodel.tick(dt, local_player, look_delta)
	if _awp_bolt_timer > 0.0:
		if local_player.weapon != Fighter.AWP or not local_player.alive or local_player.reloading > 0.0:
			_awp_bolt_timer = 0.0
		else:
			_awp_bolt_timer -= dt
			if _awp_bolt_timer <= 0.0:
				_awp_bolt_timer = 0.0
				_play_awp_sound("bolt")

	hud.set_scoreboard_visible(active_play and link.in_room and duel.mode == "team" and Input.is_physical_key_pressed(KEY_TAB))
	_update_teammate_markers()
	_update_bomb_hud()
	_radar_ui_accum += dt
	if _radar_ui_dirty or _radar_ui_accum >= 1.0 / 60.0:
		_radar_ui_accum = 0.0
		_radar_ui_dirty = false
		_update_radar_hud()
	var bomb_dict := duel.bomb if (link.in_room and duel.is_bomb_mode()) else {}
	if utility.tick_visuals(dt, bomb_dict):
		_play_spatial_or_local_util("c4_beep", bomb_dict.get("pos", Vector3.ZERO))
	hud.set_smoke_tint(utility.smoke_density_at(camera.global_position))

	_hit_time = maxf(_hit_time - dt, 0.0)
	for index in _tracer_pool.size():
		if _tracer_timers[index] > 0.0:
			_tracer_timers[index] -= dt
			if _tracer_timers[index] <= 0.0:
				_tracer_pool[index].hide()
	var spread := local_player.spread_degrees()
	hud.crosshair.set_feedback(snappedf(spread, 0.1), _viewmodel.firing(), _hit_time > 0.0)
	hud.hit_label.modulate.a = clampf(_hit_time * 9.0, 0.0, 1.0)
	_performance.append(dt * 1000.0)
	_performance_elapsed += dt
	if _performance_elapsed >= 0.8:
		_update_telemetry()
	_stats_elapsed += dt
	var zero_spread := spread == 0.0
	if _stats_elapsed >= 0.05 or zero_spread != _showing_zero_spread:
		_stats_elapsed = 0.0
		_showing_zero_spread = zero_spread
		_update_player_stats(spread)
	if _smoke == "--visual-test":
		_visual_check()
	elif _smoke == "--bench-run":
		_measure_benchmark()


func _update_telemetry() -> void:
	_performance.sort()
	var p99: float = _performance[mini(ceili(_performance.size() * 0.99) - 1, _performance.size() - 1)]
	var fps := float(_performance.size()) / _performance_elapsed
	hud.frame_label.text = "%d FPS   /   %.2f ms P99" % [roundi(fps), p99]
	_performance.clear()
	_performance_elapsed = 0.0


func _update_player_stats(spread: float) -> void:
	var sens: float = options["sensitivity"]
	var state_name := ["宽屏", "4:3 黑边", "4:3 拉伸"][int(options["view"])] as String
	hud.position_label.text = "%s  ·  灵敏度 %s  ·  命中 %d" % [state_name, str(sens), _number_hits]
	if _is_spectating():
		var target := _fighter_for_peer(_spectate_id) if _spectate_id != 0 else null
		hud.rig_label.text = "观战视角  ·  按 M 选择阵营"
		_update_ammo(target)
		return
	var speed := local_player.accuracy_speed / Fighter.UNIT
	if not Fighter.is_gun(local_player.weapon):
		hud.rig_label.text = "%03d u/s" % roundi(speed)
		_update_ammo(local_player)
		return
	var accuracy_state := "急停就绪"
	if not local_player.grounded:
		accuracy_state = "腾空散布"
	elif local_player.weapon == Fighter.AWP:
		if local_player.zoom_level == 0:
			accuracy_state = "盲狙散布"
		elif spread > 0.0:
			accuracy_state = "开镜散布"
		else:
			accuracy_state = "开镜精准"
	elif local_player.weapon == Fighter.M4A1S and not local_player.m4_silenced and speed <= float(Fighter.RUN_SPEED[Fighter.M4A1S]) * Fighter.ACCURATE_SPEED_RATIO + 0.05:
		accuracy_state = "无消音散布"
	elif spread > 0.0:
		accuracy_state = "移动散布"
	hud.rig_label.text = "%05.1f u/s   /   %s   /   %.1f°" % [speed, accuracy_state, spread]
	_update_ammo(local_player)


func _update_ammo(actor: TrialFighter = local_player) -> void:
	var info := "观战模式"
	var uinfo := ""
	if actor != null:
		if actor.weapon == Fighter.KNIFE:
			info = "3  近战刀    左划 34 / 右捅 55"
		elif actor.weapon == Fighter.FLASH:
			info = "4  闪光弹    %d 颗（左远/右近）" % actor.grenades[0]
		elif actor.weapon == Fighter.SMOKE:
			info = "5  烟雾弹    %d 颗（左远/右近）" % actor.grenades[1]
		elif actor.weapon == Fighter.C4:
			info = "6  C4 炸药包    包点左键/E 安放"
		elif actor.weapon == Fighter.AWP:
			var scope_tag := "" if actor.zoom_level == 0 else ("  2×镜" if actor.zoom_level >= 2 else "  1×镜")
			info = "1  AWP 狙击枪    %02d / %02d%s" % [actor.rounds[Fighter.AWP], Fighter.CAPACITY[Fighter.AWP], scope_tag]
			if actor.reloading > 0.0:
				info += "  换弹"
		elif actor.weapon == Fighter.M4A1S:
			var sil_tag := "消音" if actor.m4_silenced else "无消音"
			info = "1  M4A1-S（%s）    %02d / %02d" % [sil_tag, actor.rounds[Fighter.M4A1S], Fighter.CAPACITY[Fighter.M4A1S]]
			if actor.silencer_timer > 0.0:
				info += "  装消音" if actor.silencer_target_attached() else "  拆消音"
			elif actor.reloading > 0.0:
				info += "  换弹"
		else:
			var label := "1  AK-47" if actor.weapon == Fighter.RIFLE else "2  USP-S"
			info = "%s    %02d / %02d" % [label, actor.rounds[actor.weapon], Fighter.CAPACITY[actor.weapon]]
			if actor.reloading > 0.0:
				info += "  换弹"
		uinfo = "4 闪光×%d  ·  5 烟雾×%d  ·  B 选枪" % [actor.grenades[0], actor.grenades[1]]
		if actor.has_c4:
			uinfo += "  ·  6 C4"
	if info != _last_info:
		_last_info = info
		hud.ammo_label.text = info
	if uinfo != _last_util_info:
		_last_util_info = uinfo
		hud.util_label.text = uinfo


func _build_presentation() -> void:
	_sounds = [
		[preload("res://audio/usp_s_fire_01.wav"), preload("res://audio/usp_s_fire_02.wav"), preload("res://audio/usp_s_fire_03.wav")],
		[preload("res://audio/ak47_fire_01.wav"), preload("res://audio/ak47_fire_02.wav"), preload("res://audio/ak47_fire_03.wav")],
		[_knife_sound()],
	]
	for index in 10:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_audio.append(voice)
	_hit_audio = AudioStreamPlayer.new()
	add_child(_hit_audio)
	_local_motion = AudioStreamPlayer.new()
	add_child(_local_motion)
	_utility_audio = AudioStreamPlayer.new()
	add_child(_utility_audio)
	_build_awp_sounds()
	for index in 4:
		var awp_voice := AudioStreamPlayer.new()
		add_child(awp_voice)
		_awp_audio.append(awp_voice)
	_build_m4_sounds()
	for index in 6:
		var m4_voice := AudioStreamPlayer.new()
		add_child(m4_voice)
		_m4_audio.append(m4_voice)
	_build_knife_sounds()
	for index in 3:
		var knife_voice := AudioStreamPlayer.new()
		add_child(knife_voice)
		_knife_audio.append(knife_voice)
	_viewmodel = VmRig.new()
	camera.add_child(_viewmodel)
	var glow := _material(Color("#f9d38d"), true)
	for index in 12:
		var trace := _solid(self, Vector3(0.012, 0.012, 1.0), Vector3.ZERO, glow)
		trace.hide()
		_tracer_pool.append(trace)
		_tracer_timers.append(0.0)
	var ink := _material(Color("#101c21"), true)
	for index in 48:
		var mark := _solid(self, Vector3(0.038, 0.038, 0.005), Vector3.ZERO, ink)
		mark.hide()
		_marks.append(mark)


func _visual_check() -> void:
	_visual_frames += 1
	if _visual_frames == 45:
		RenderingServer.frame_post_draw.connect(_capture_visual.bind("menu"), CONNECT_ONE_SHOT)
	elif _visual_frames == 55:
		_resume()
	elif _visual_frames == 150:
		RenderingServer.frame_post_draw.connect(_capture_visual.bind("range"), CONNECT_ONE_SHOT)


func _capture_visual(name_of_view: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var filename := "angleline-%s-%d.png" % [name_of_view, _visual_view]
	var error := image.save_png("user://" + filename)
	print("VISUAL_TEST ", ProjectSettings.globalize_path("user://" + filename), " code=", error, " size=", image.get_size())
	if name_of_view == "range":
		get_tree().quit(error)


func _benchmark_input(command: Dictionary) -> void:
	var phase := _world_tick % 384
	var horizontal := 1.0 if phase < 90 else (-1.0 if phase >= 192 and phase < 282 else 0.0)
	command["move"] = Vector2(horizontal, 0)
	command["fire"] = phase % 96 >= 28 and phase % 96 < 62
	command["reload"] = phase == 294 or phase == 300
	if phase == 0:
		_place(local_player, 0)
		_eye_prior = local_player.eye_position()
	aim.x = sin(float(phase) / 384.0 * TAU) * 0.15
	command["yaw"] = aim.x


func _measure_benchmark() -> void:
	var now := Time.get_ticks_usec()
	var seconds := float(now - _bench_start) * 0.000001
	if seconds > 2.0:
		_bench_frames.append(float(now - _bench_previous) * 0.001)
	_bench_previous = now
	if seconds < 17.0:
		return
	_bench_frames.sort()
	var draw_size := get_viewport().get_texture().get_size()
	var cpu := OS.get_processor_name()
	var gpu := RenderingServer.get_video_adapter_name()
	var p99 := _bench_frames[ceili(float(_bench_frames.size()) * 0.99) - 1]
	print("RANGE_BENCH size=", draw_size, " CPU=", cpu, " GPU=", gpu, " seconds=", snappedf(seconds - 2.0, 0.01),
		" avg_fps=", snappedf(float(_bench_frames.size()) / (seconds - 2.0), 0.1), " p99_ms=", snappedf(p99, 0.01))
	get_tree().quit()


func _material(color: Color, flat: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	if flat:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _solid(parent: Node3D, size: Vector3, location: Vector3, material: Material) -> MeshInstance3D:
	var geometry := BoxMesh.new()
	geometry.size = size
	geometry.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.position = location
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _knife_sound() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	var count := 3000
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9183
	var low := 0.0
	for index in count:
		var noise := rng.randf_range(-1, 1)
		low = lerpf(low, noise, 0.19)
		var value := low * 0.7 * pow(sin(PI * index / float(count)), 2.0)
		samples.encode_s16(index * 2, roundi(clampf(value, -0.95, 0.95) * 32767.0))
	sound.data = samples
	return sound


func _build_awp_sounds() -> void:
	_awp_sounds = {
		"fire": [_synth_awp_fire(7101), _synth_awp_fire(7207), _synth_awp_fire(7313)],
		"zoom": _synth_awp_zoom(),
		"bolt": _synth_awp_bolt(),
	}


func _synth_awp_fire(seed_val: int) -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 1.18)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp_l := 0.0
	var lp_r := 0.0
	var sub_phase := 0.0
	var boom_freq := 112.0 + float(seed_val % 11) * 1.4
	for i in count:
		var t := float(i) / float(rate)
		var env_crack := exp(-t * 48.0) * minf(t / 0.0014, 1.0)
		var env_body := exp(-t * 11.5) * minf(t / 0.003, 1.0)
		var env_tail := exp(-t * 3.8) * smoothstep(0.01, 0.07, t)
		var fade_out := clampf(float(count - 1 - i) / 960.0, 0.0, 1.0)
		var f_now := lerpf(boom_freq, 38.0, minf(t * 9.0, 1.0))
		sub_phase += TAU * f_now / float(rate)
		var punch := sin(sub_phase) * 0.62 * env_body + sin(sub_phase * 2.15) * 0.24 * env_crack
		var nl := rng.randf_range(-1.0, 1.0)
		var nr := rng.randf_range(-1.0, 1.0)
		lp_l = lerpf(lp_l, nl, 0.14 if t < 0.09 else 0.06)
		lp_r = lerpf(lp_r, nr, 0.14 if t < 0.09 else 0.06)
		var crack_l := nl * 0.66 * env_crack
		var crack_r := nr * 0.66 * env_crack
		var tail_l := lp_l * 0.42 * env_tail
		var tail_r := lp_r * 0.42 * env_tail
		var out_l := clampf((punch + crack_l + tail_l) * 0.88 * fade_out, -0.92, 0.92)
		var out_r := clampf((punch + crack_r + tail_r) * 0.88 * fade_out, -0.92, 0.92)
		if i >= count - 2:
			out_l = 0.0
			out_r = 0.0
		samples.encode_s16(i * 4, roundi(out_l * 31000.0))
		samples.encode_s16(i * 4 + 2, roundi(out_r * 31000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_awp_zoom() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.11)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8401
	for i in count:
		var t := float(i) / float(rate)
		var env1 := exp(-t * 145.0) * minf(t / 0.0008, 1.0)
		var t2 := maxf(0.0, t - 0.022)
		var env2 := exp(-t2 * 165.0) * (1.0 if t >= 0.022 else 0.0)
		var fade := clampf(float(count - 1 - i) / 240.0, 0.0, 1.0)
		var tone := (sin(TAU * 2850.0 * t) * 0.42 + sin(TAU * 4720.0 * t) * 0.25) * env1
		var tone2 := sin(TAU * 1920.0 * t2) * 0.34 * env2
		var tick := rng.randf_range(-1.0, 1.0) * 0.28 * (env1 + env2 * 0.7)
		var v := clampf((tone + tone2 + tick) * 0.72 * fade, -0.85, 0.85)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 26000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_awp_bolt() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.62)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8521
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var fade := clampf(float(count - 1 - i) / 480.0, 0.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.28)
		var hp := n - lp
		# 3-phase crisp rifle bolt action: lift click (0.02s), slide pull (0.14s), push & lock (0.37s).
		var p1 := exp(-absf(t - 0.025) * 110.0) * (sin(TAU * 2250.0 * t) * 0.45 + hp * 0.38)
		var p2 := exp(-absf(t - 0.155) * 32.0) * (hp * 0.55 + sin(TAU * 1450.0 * t) * 0.22)
		var p3 := exp(-absf(t - 0.385) * 65.0) * (sin(TAU * 1780.0 * t) * 0.48 + sin(TAU * 920.0 * t) * 0.30 + hp * 0.32)
		var v := clampf((p1 + p2 + p3) * 0.68 * fade, -0.88, 0.88)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 26000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _build_m4_sounds() -> void:
	_m4_sounds = {
		"fire_silenced": [
			_synth_m4_fire_silenced(9101),
			_synth_m4_fire_silenced(9209),
			_synth_m4_fire_silenced(9319),
		],
		"fire_unsilenced": [
			_synth_m4_fire_unsilenced(9403),
			_synth_m4_fire_unsilenced(9511),
			_synth_m4_fire_unsilenced(9619),
		],
		"silencer_detach": _synth_m4_silencer(false),
		"silencer_attach": _synth_m4_silencer(true),
	}


func _synth_m4_fire_silenced(seed_val: int) -> AudioStreamWAV:
	# Authentic CS2 M4A1-S silenced shot: crisp pneumatic baffle "thwip", tight low-mid
	# suppressed thump, crisp metallic AR bolt-carrier snap, short restrained tail.
	var rate := 48000
	var count := int(rate * 0.44)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp_l := 0.0
	var lp_r := 0.0
	var bp_l := 0.0
	var bp_r := 0.0
	var phase := 0.0
	var base_f := 185.0 + float(seed_val % 13) * 2.2
	for i in count:
		var t := float(i) / float(rate)
		var env_puff := exp(-t * 42.0) * minf(t / 0.0012, 1.0)
		var env_body := exp(-t * 28.0) * minf(t / 0.0020, 1.0)
		var env_bolt := exp(-absf(t - 0.022) * 185.0)
		var env_tail := exp(-t * 11.5) * smoothstep(0.005, 0.032, t)
		var fade_out := clampf(float(count - 1 - i) / 480.0, 0.0, 1.0)
		var f_now := lerpf(base_f, 74.0, minf(t * 24.0, 1.0))
		phase += TAU * f_now / float(rate)
		var thump := sin(phase) * 0.34 * env_body
		var bolt := (sin(TAU * 3150.0 * t) * 0.16 + sin(TAU * 4850.0 * t) * 0.10) * env_bolt
		var nl := rng.randf_range(-1.0, 1.0)
		var nr := rng.randf_range(-1.0, 1.0)
		lp_l = lerpf(lp_l, nl, 0.22)
		lp_r = lerpf(lp_r, nr, 0.22)
		bp_l = lerpf(bp_l, lp_l, 0.09)
		bp_r = lerpf(bp_r, lp_r, 0.09)
		var puff_l := (lp_l - bp_l) * 0.78 * env_puff + bp_l * 0.28 * env_tail
		var puff_r := (lp_r - bp_r) * 0.78 * env_puff + bp_r * 0.28 * env_tail
		var out_l := clampf((thump + bolt + puff_l) * 0.72 * fade_out, -0.88, 0.88)
		var out_r := clampf((thump + bolt + puff_r) * 0.72 * fade_out, -0.88, 0.88)
		if i >= count - 2:
			out_l = 0.0
			out_r = 0.0
		samples.encode_s16(i * 4, roundi(out_l * 24000.0))
		samples.encode_s16(i * 4 + 2, roundi(out_r * 24000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_m4_fire_unsilenced(seed_val: int) -> AudioStreamWAV:
	# Authentic 5.56mm NATO unsilenced carbine crack: sharper/brighter than 7.62mm AK-47,
	# strong supersonic snap, crisp bark and longer room decay.
	var rate := 48000
	var count := int(rate * 0.78)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp_l := 0.0
	var lp_r := 0.0
	var phase := 0.0
	var base_f := 165.0 + float(seed_val % 11) * 2.0
	for i in count:
		var t := float(i) / float(rate)
		var env_crack := exp(-t * 62.0) * minf(t / 0.0009, 1.0)
		var env_bark := exp(-t * 17.0) * minf(t / 0.0022, 1.0)
		var env_tail := exp(-t * 5.6) * smoothstep(0.008, 0.048, t)
		var fade_out := clampf(float(count - 1 - i) / 720.0, 0.0, 1.0)
		var f_now := lerpf(base_f, 58.0, minf(t * 14.0, 1.0))
		phase += TAU * f_now / float(rate)
		var body := sin(phase) * 0.48 * env_bark + sin(phase * 2.6) * 0.28 * env_crack
		var nl := rng.randf_range(-1.0, 1.0)
		var nr := rng.randf_range(-1.0, 1.0)
		lp_l = lerpf(lp_l, nl, 0.26 if t < 0.06 else 0.09)
		lp_r = lerpf(lp_r, nr, 0.26 if t < 0.06 else 0.09)
		var crack_l := nl * 0.72 * env_crack + lp_l * 0.42 * env_tail
		var crack_r := nr * 0.72 * env_crack + lp_r * 0.42 * env_tail
		var out_l := clampf((body + crack_l) * 0.86 * fade_out, -0.92, 0.92)
		var out_r := clampf((body + crack_r) * 0.86 * fade_out, -0.92, 0.92)
		if i >= count - 2:
			out_l = 0.0
			out_r = 0.0
		samples.encode_s16(i * 4, roundi(out_l * 30000.0))
		samples.encode_s16(i * 4 + 2, roundi(out_r * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_m4_silencer(attaching: bool) -> AudioStreamWAV:
	# Multi-turn threaded metallic screw-on / screw-off + detent locking click.
	var rate := 48000
	var count := int(rate * 1.90)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9733 if attaching else 9719
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var fade := clampf(float(count - 1 - i) / 480.0, 0.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.26)
		var hp := n - lp
		var v := 0.0
		# Three threaded screw-turns at 0.38s, 0.88s, 1.38s.
		for k in 3:
			var center := 0.38 + float(k) * 0.48
			var env := exp(-pow((t - center) / 0.12, 2.0))
			var freq := (1650.0 + float(k) * 220.0) if attaching else (2150.0 - float(k) * 200.0)
			var thread_scrape := (sin(TAU * freq * t) * 0.24 + sin(TAU * (freq * 1.72) * t) * 0.14 + hp * 0.45) * env
			v += thread_scrape
		# Crisp mechanical lock/release detent click (start on detach, end on attach).
		var click_t := 1.72 if attaching else 0.14
		var click_env := exp(-absf(t - click_t) * 140.0)
		v += (sin(TAU * 2950.0 * t) * 0.48 + sin(TAU * 1420.0 * t) * 0.28 + hp * 0.35) * click_env
		v = clampf(v * 0.56 * fade, -0.86, 0.86)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 24000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _update_knife_backstab_ready() -> void:
	if local_player.weapon != Fighter.KNIFE or not local_player.alive or not is_inside_tree():
		_viewmodel.set_knife_backstab_ready(false)
		return
	var origin := local_player.eye_position()
	var dir := Fighter.look_direction(aim.x, aim.y)
	var exclude: Array[RID] = [local_player.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + dir * (Fighter.KNIFE_STAB_REACH + 0.42), 3, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var ready := false
	if not hit.is_empty() and hit["collider"] is TrialFighter:
		var victim := hit["collider"] as TrialFighter
		if victim.alive and (duel.mode != "team" or victim.team != local_player.team):
			var atk_h := Vector2(dir.x, dir.z)
			var vic_h := Vector2(-sin(victim.yaw), -cos(victim.yaw))
			if atk_h.length_squared() > 0.0001 and atk_h.normalized().dot(vic_h) > 0.475:
				ready = true
	_viewmodel.set_knife_backstab_ready(ready)


func _build_knife_sounds() -> void:
	_knife_sounds = {
		"deploy": _synth_knife_deploy(),
		"slash_1": _synth_knife_whoosh(9101, 0.22, 1.0, 2900.0),
		"slash_2": _synth_knife_whoosh(9107, 0.22, 0.92, 3400.0),
		"stab": _synth_knife_whoosh(9203, 0.30, 1.15, 1650.0),
		"spin": _synth_knife_spin(),
		"hit_wall": _synth_knife_wall(),
		"hit_flesh": _synth_knife_flesh(false),
		"hit_backstab": _synth_knife_flesh(true),
	}


func _synth_knife_deploy() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.42)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9301
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var fade := clampf(float(count - 1 - i) / 360.0, 0.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.22)
		var hp := n - lp
		# Metallic blade unsheath shing (0.01..0.24s) + crisp finger-ring catch click (0.29s).
		var shing_env := exp(-t * 14.0) * smoothstep(0.0, 0.018, t)
		var shing := (sin(TAU * (3100.0 + t * 2400.0) * t) * 0.30 + sin(TAU * 5420.0 * t) * 0.16 + hp * 0.45) * shing_env
		var spin_whoosh := exp(-pow((t - 0.14) / 0.055, 2.0)) * lp * 0.38
		var catch_t := maxf(0.0, t - 0.285)
		var catch_env := exp(-catch_t * 130.0) * (1.0 if t >= 0.285 else 0.0)
		var catch_click := (sin(TAU * 2650.0 * catch_t) * 0.42 + hp * 0.35) * catch_env
		var v := clampf((shing + spin_whoosh + catch_click) * 0.72 * fade, -0.88, 0.88)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 27000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_knife_whoosh(seed_val: int, dur: float, gain: float, whistle_hz: float) -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * dur)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp := 0.0
	var lp2 := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var u := t / dur
		var fade := clampf(float(count - 1 - i) / 280.0, 0.0, 1.0)
		var env := pow(sin(PI * u), 1.65)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.10 + 0.18 * env)
		lp2 = lerpf(lp2, lp, 0.16)
		var bp := lp - lp2
		var edge := sin(TAU * lerpf(whistle_hz, whistle_hz * 0.62, u) * t) * 0.12 * env
		var v := clampf((bp * 1.15 + edge) * 0.72 * gain * fade, -0.88, 0.88)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 26000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_knife_spin() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.18)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9409
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var fade := clampf(float(count - 1 - i) / 240.0, 0.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.22)
		var click := exp(-t * 140.0) * (sin(TAU * 3650.0 * t) * 0.35 + (n - lp) * 0.28)
		var whirr := exp(-pow((t - 0.075) / 0.042, 2.0)) * (lp * 0.35 + sin(TAU * 2200.0 * t) * 0.10)
		var v := clampf((click + whirr) * 0.60 * fade, -0.85, 0.85)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 23000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_knife_wall() -> AudioStreamWAV:
	var rate := 48000
	var count := int(rate * 0.20)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9511
	for i in count:
		var t := float(i) / float(rate)
		var fade := clampf(float(count - 1 - i) / 240.0, 0.0, 1.0)
		var env := exp(-t * 28.0) * minf(t / 0.001, 1.0)
		var ring := (sin(TAU * 3420.0 * t) * 0.38 + sin(TAU * 5180.0 * t) * 0.26 + sin(TAU * 7610.0 * t) * 0.14) * env
		var scrape := rng.randf_range(-1.0, 1.0) * 0.42 * exp(-t * 65.0)
		var v := clampf((ring + scrape) * 0.72 * fade, -0.88, 0.88)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 27000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _synth_knife_flesh(is_backstab: bool) -> AudioStreamWAV:
	var rate := 48000
	var dur := 0.28 if is_backstab else 0.22
	var count := int(rate * dur)
	var samples := PackedByteArray()
	samples.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9623 if is_backstab else 9613
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var fade := clampf(float(count - 1 - i) / 260.0, 0.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.16)
		var thud_f := 95.0 if is_backstab else 135.0
		var thud := sin(TAU * lerpf(thud_f, 42.0, minf(t * 14.0, 1.0)) * t) * exp(-t * 24.0) * (0.72 if is_backstab else 0.46)
		var rip := (n - lp) * exp(-t * (18.0 if is_backstab else 26.0)) * (0.62 if is_backstab else 0.48)
		var v := clampf((thud + rip) * 0.82 * fade, -0.90, 0.90)
		if i >= count - 2:
			v = 0.0
		var s := roundi(v * 29000.0)
		samples.encode_s16(i * 4, s)
		samples.encode_s16(i * 4 + 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = samples
	return wav


func _print_engine_licenses() -> void:
	print(Engine.get_license_text())
	var licenses := Engine.get_license_info()
	for license_name in licenses:
		print("\n" + str(license_name) + "\n" + str(licenses[license_name]))
	print("\nCopyright notices\n")
	for component in Engine.get_copyright_info():
		print(component["name"])
		for part in component["parts"]:
			for holder in part["copyright"]:
				print(holder)
			print("License: ", part["license"])


func _simulate_test(command: Dictionary) -> void:
	if _world_tick == 10:
		_test_start = local_player.global_position
	if _world_tick >= 10 and _world_tick < 90:
		command["move"] = Vector2(0, -1)
		_test_peak = maxf(_test_peak, local_player.accuracy_speed)
	if _world_tick == 90:
		_test_stop = local_player.position.z
	if _world_tick == 130:
		_test_stop = absf(local_player.position.z - _test_stop)
	if _world_tick >= 135 and _world_tick < 215:
		command["move"] = Vector2(1, 0)
	if _world_tick == 215:
		_test_reverse = local_player.position.x
	if _world_tick >= 215 and _world_tick < 227 and local_player.velocity.x > 0.0:
		command["move"] = Vector2(-1, 0)
	if _world_tick == 227:
		_test_reverse = absf(local_player.position.x - _test_reverse)
	if _world_tick == 235:
		command["jump"] = true
	if _world_tick > 235 and _world_tick < 325:
		_test_jump = maxf(_test_jump, local_player.position.y)
	if _world_tick >= 325 and _world_tick < 370:
		command["fire"] = true
	if _world_tick == 374:
		var count := 360.0 / 0.022
		var rotation := rad_to_deg(Fighter.turn_delta(Vector2(count, 0), 1.0, Vector2.ONE).x)
		var run := _test_peak / Fighter.UNIT
		var distance := _test_start.distance_to(local_player.position)
		var valid := absf(rotation + 360.0) < 0.001 and absf(run - 215.0) < 0.1
		valid = valid and _test_stop > _test_reverse and _test_reverse > 0.0
		valid = valid and _test_fires == 4 and _test_jump > 0.9 and local_player.grounded
		print("SELF_TEST ", "PASS" if valid else "FAIL", " rotation=", snappedf(rotation, 0.001),
			" vertical_fov=", camera.fov, " run=", snappedf(run, 0.001),
			" coast=", snappedf(_test_stop, 0.0001), " counter=", snappedf(_test_reverse, 0.0001),
			" jump=", snappedf(_test_jump, 0.0001), " shots=", _test_fires, " distance=", snappedf(distance, 0.0001))
		get_tree().quit(0 if valid else 1)


func _network_test(command: Dictionary) -> void:
	if not link.remote_ready:
		if _test_verified:
			get_tree().quit()
		elif _test_round > 0 or _world_tick > 1536:
			print("NETWORK_TEST FAIL no peer")
			get_tree().quit(1)
		return
	if duel.phase != "live":
		return
	_test_round += 1
	if _test_round < 53:
		command["move"] = Vector2(0, -1)
	if _test_round >= 90:
		command["weapon"] = Fighter.KNIFE
	if _test_round in [58, 78, 224]:
		command["fire_pressed"] = true
	if _test_round >= 240 and not _test_verified:
		var expected := 3 if link.is_host else 6
		var remote_knife := _test_last_remote_weapon == Fighter.KNIFE
		var valid := _test_fires == 3 and _test_received == expected and remote_knife and is_instance_valid(remote_player)
		var local_slot := 0 if link.is_host else 1
		var local_spawn: Vector3 = DuelArena.SPAWNS[local_slot]
		var other_spawn: Vector3 = DuelArena.SPAWNS[1 - local_slot]
		valid = valid and world is DuelArena and absf(local_player.position.z) < absf(local_spawn.z) - 0.6
		valid = valid and absf(remote_player.position.z) < absf(other_spawn.z) - 0.6
		valid = valid and local_player.weapon == Fighter.KNIFE and remote_player.weapon == Fighter.KNIFE
		if not valid and _test_round < 384:
			return
		print("NETWORK_TEST ", "PASS" if valid else "FAIL", " role=", "host" if link.is_host else "guest",
			" local_shots=", _test_fires, " confirmed=", _test_received, " ack=", _ack,
			" remote_knife=", int(remote_knife),
			" local_z=", snappedf(local_player.position.z, 0.001), " other_z=", snappedf(remote_player.position.z, 0.001))
		if not valid:
			get_tree().quit(1)
			return
		_test_verified = true
		_confirm_smoke_result.rpc()
	if _test_verified and _test_peer_verified:
		get_tree().quit()
	elif _test_round >= 640:
		print("NETWORK_TEST FAIL peer result timed out")
		get_tree().quit(1)


@rpc("any_peer", "call_remote", "reliable", 3)
func _confirm_smoke_result() -> void:
	if _smoke in ["--smoke-host", "--smoke-client"] and link.remote_ready:
		_test_peer_verified = true


func _exit_tree() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for voice in _audio:
		voice.stop()
	for voice in _opponent_audio:
		voice.stop()
	_hit_audio.stop()
	_local_motion.stop()
	_utility_audio.stop()
	for voice in _awp_audio:
		voice.stop()
	for voice in _m4_audio:
		voice.stop()
	for voice in _knife_audio:
		voice.stop()
	# stop() marks playbacks for deletion by the next mix. During tree teardown
	# there is no next game frame; observe one completed mix on the Master bus.
	var mix := AudioEffectCapture.new()
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, mix, slot)
	var deadline := Time.get_ticks_msec() + 500
	while mix.get_pushed_frames() == 0 and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
	AudioServer.remove_bus_effect(0, slot)
