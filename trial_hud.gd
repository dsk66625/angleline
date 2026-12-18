class_name TrialHUD
extends CanvasLayer

signal applied(values: Dictionary)
signal resumed
signal host_requested(port: int)
signal join_requested(address: String, port: int)
signal leave_requested
signal rematch_requested
signal team_selected(team: int)
signal match_start_requested
signal warmup_requested
signal room_map_changed(map_id: String)
signal game_mode_changed(game_mode: String)
signal win_score_changed(win_score: int)
signal bot_fill_requested(team: int, delta: int)
signal room_bot_diff_changed(difficulty: int)
signal bot_requested(difficulty: int)
signal bot_exit_requested
signal practice_map_changed(map_id: String, spot_index: int)
signal duel_map_changed(map_id: String)
signal primary_weapon_selected(weapon_slot: int)
signal reset_requested
signal quit_requested

const Reticle = preload("res://crosshair.gd")
const Radar = preload("res://radar_hud.gd")
const Readouts = preload("res://hud_readouts.gd")
const Dust2Arena = preload("res://dust2_world.gd")
const DuelMatch = preload("res://duel_match.gd")
const GREEN := Color("#cdff7a")
const PAPER := Color("#e6ece8")
const MUTED := Color("#adbfbe")
const DARK := Color("#131e22")
const TEAM_A_COLOR := Color("#e6b773")
const TEAM_B_COLOR := Color("#8ad2df")
const DAMAGE_FLASH_SECONDS := 0.28
const KILLFEED_SECONDS := 3.5
const TEAM_KILLFEED_SECONDS := 4.5
const PRACTICE_KEYS := "WASD 移动 · 空格/滚轮 跳 · Ctrl 蹲 · Shift 静步 · 1-3 武器 · B 选枪 · Q 切枪 · 4/5 闪烟 · N 小地图 · Esc 设置"
const DUST2_PRACTICE_KEYS := "WASD 移动 · 空格/滚轮 跳 · 1-3 武器 · B 选枪 · Q 切枪 · 4/5 闪烟 · N 小地图 · F2 复位 · F3 换点 · Esc 设置"
const MP_KEYS := "WASD 移动 · 1-3 武器 · B 选枪 · Q 切枪 · 4/5 闪烟 · 6/E 安拆C4 · N 小地图 · M 选边 · Tab 计分板 · Esc 房间"
enum Page { GENERAL, CROSSHAIR, DUEL }
const CAPS := [0, 60, 120, 144, 165, 240, 360, 480, -1]
const RESOLUTIONS := [
	Vector2i.ZERO,
	Vector2i(1024, 768), Vector2i(1280, 960), Vector2i(1440, 1080), Vector2i(1600, 1200), Vector2i(1920, 1440),
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440),
]

class _ScopeReticle extends Control:
	var zoom_level := 0
	var blur_norm := 0.0
	var _badge: Label

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge = Label.new()
		_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_badge.add_theme_font_size_override("font_size", 13)
		_badge.add_theme_color_override("font_color", Color(0.84, 0.92, 0.88, 0.72))
		_badge.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		_badge.add_theme_constant_override("outline_size", 3)
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_badge)

	func update_scope(level: int, spread_deg: float) -> void:
		var next_blur := snappedf(clampf(spread_deg / 6.0, 0.0, 1.0), 0.02)
		if level == zoom_level and is_equal_approx(next_blur, blur_norm):
			return
		zoom_level = level
		blur_norm = next_blur
		visible = level > 0
		if visible:
			_badge.text = "AWP · 2× (10°)" if level >= 2 else "AWP · 1× (40°)"
			queue_redraw()

	func _draw() -> void:
		if zoom_level <= 0:
			return
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		var c := sz * 0.5
		var r := minf(sz.x, sz.y) * 0.455
		# Dynamic CS2 moving/unsettled scope crosshair blur!
		var blur_px := blur_norm * 13.0
		if blur_px > 0.35:
			var passes := [0.38, 0.72, 1.0]
			var alphas := [0.24, 0.14, 0.08]
			for i in passes.size():
				var off: float = blur_px * float(passes[i])
				var col := Color(0.02, 0.03, 0.03, float(alphas[i]) * (0.65 + 0.35 * blur_norm))
				var w := 1.4 + off * 0.55
				draw_line(Vector2(c.x - r, c.y - off), Vector2(c.x + r, c.y - off), col, w)
				draw_line(Vector2(c.x - r, c.y + off), Vector2(c.x + r, c.y + off), col, w)
				draw_line(Vector2(c.x - off, c.y - r), Vector2(c.x - off, c.y + r), col, w)
				draw_line(Vector2(c.x + off, c.y - r), Vector2(c.x + off, c.y + r), col, w)
		var core_alpha := lerpf(0.95, 0.48, blur_norm)
		var core_col := Color(0.02, 0.03, 0.03, core_alpha)
		var line_w := lerpf(1.3, 2.2, blur_norm)
		draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), core_col, line_w)
		draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), core_col, line_w)
		# Authentic CS2 subtle mil-dot rangefinder ticks along lower vertical & horizontal axes.
		var tick_step := r * 0.14
		var tick_col := Color(0.02, 0.03, 0.03, core_alpha * 0.88)
		for k in range(1, 5):
			var d := tick_step * float(k)
			var half := (4.5 if k % 2 == 0 else 2.8) * (1.0 + blur_norm * 0.6)
			draw_line(Vector2(c.x - half, c.y + d), Vector2(c.x + half, c.y + d), tick_col, line_w)
			draw_line(Vector2(c.x - d, c.y - half), Vector2(c.x - d, c.y + half), tick_col, line_w)
			draw_line(Vector2(c.x + d, c.y - half), Vector2(c.x + d, c.y + half), tick_col, line_w)
		# Crisp optical bezel ring.
		draw_arc(c, r, 0.0, TAU, 96, Color(0.0, 0.0, 0.0, 0.96), 3.0, true)
		_badge.position = Vector2(c.x + 16.0, c.y + r * 0.77)
		_badge.size = Vector2(150.0, 22.0)


# One CanvasItem for the whole board. Both sides share column positions and a
# vertical budget, so e.g. 15 vs 1 and 8 vs 8 take exactly the same space.
class _Scoreboard extends Readouts.Instrument:
	const WIDTH := 800.0
	const COMPACT_WIDTH := 704.0
	const TOP := 44.0
	const TEAM_BAR := 28.0
	const GAP := 6.0
	const FOOT := 32.0
	const ROW_BUDGET := 352.0
	const COLUMNS := [370.0, 446.0, 510.0, 574.0, 652.0, 744.0]
	const COMPACT_COLUMNS := [358.0, 418.0, 468.0, 518.0, 582.0, 657.0]
	const HEADINGS := ["状态", "击杀", "助攻", "阵亡", "伤害", "延迟 ms"]
	const COLORS := [Readouts.AMBER, Readouts.ICE]
	const NAME_WIDTH := 282.0
	const NAME_X := 43.0
	const NOTE := "伤害在回合结束时结算   ·   本回合对同一敌人造成至少 %d 点伤害后，队友击杀该敌人计助攻"

	var teams := [[], []]
	var spectators := PackedStringArray()
	var titles := ["", ""]
	var sides := ["", ""]
	var scores := [0, 0]
	var arena := ""
	var stage := ""
	var row_height := 0.0
	var _me := 0
	var _spec_index := -1
	var _columns := PackedFloat32Array(COLUMNS)

	func fit(width: float) -> void:
		if custom_minimum_size.x == width:
			return
		custom_minimum_size.x = width
		var factor := inverse_lerp(COMPACT_WIDTH, WIDTH, width)
		for i in COLUMNS.size():
			_columns[i] = lerpf(COMPACT_COLUMNS[i], COLUMNS[i], factor)
		queue_redraw()

	static func _rank_before(a: Dictionary, b: Dictionary) -> bool:
		for stat in ["kills", "damage", "assists", "deaths"]:
			var av := int(a.get(stat, 0))
			var bv := int(b.get(stat, 0))
			if av != bv:
				return av < bv if stat == "deaths" else av > bv
		# Unchanged ties stay put even if the packet dictionary order changes.
		return roster_order(a, b)

	static func roster_order(a: Dictionary, b: Dictionary) -> bool:
		var ia := int(a["id"])
		var ib := int(b["id"])
		if (ia < 0) != (ib < 0):
			return ia > 0
		return absi(ia) < absi(ib)

	static func _ping(entry: Dictionary) -> String:
		var pid := int(entry["id"])
		if pid == TrialLink.HOST_ID:
			return "房主"
		if pid < 0:
			return "BOT"
		var ms := int(entry.get("ping_ms", -1))
		return str(ms) if ms >= 0 else "—"

	func _fit_name(value: String, px: int, limit: float) -> String:
		if width_of(value, px) <= limit:
			return value
		# Leave the end intact to distinguish identical names with host suffixes.
		var left := value.left(-5)
		var suffix := "…" + value.right(5)
		while not left.is_empty() and width_of(left + suffix, px) > limit:
			left = left.left(-1)
		return left + suffix

	func refresh(state: Dictionary, local_id: int, lists: Array) -> void:
		_me = local_id
		var me: Dictionary = state.get("players", {}).get(local_id, {})
		var my_team := int(me.get("team", DuelMatch.TEAM_SPEC))
		var map_id: String = state.get("map", "D01")
		arena = "Dust2" if map_id == "DUST2" else "D/01"
		arena += "   ·   爆破" if state.get("game_mode", "elim") == "bomb" else "   ·   团队全歼"
		stage = "热身" if state["phase"] == "waiting" else "第 %d 回合" % int(state["round"])
		stage += "   ·   先赢 %d 回合" % int(state.get("win_score", DuelMatch.WIN_SCORE))
		scores = state["score"].duplicate()
		var lines := PackedStringArray([arena + "   " + stage])
		for side in 2:
			var entries: Array = lists[side]
			entries.sort_custom(_rank_before)
			var rows: Array[Dictionary] = []
			var living := 0
			var reveal := not me.is_empty() and (my_team == side or my_team == DuelMatch.TEAM_SPEC)
			sides[side] = DuelMatch.team_short(side, map_id)
			lines.append("%s %d 分" % [sides[side], int(scores[side])])
			for entry: Dictionary in entries:
				var alive := bool(entry["alive"])
				var pid := int(entry["id"])
				var status := "阵亡"
				if alive:
					living += 1
					status = "%d HP" % int(entry["hp"]) if reveal else "存活"
				var stats := [int(entry["kills"]), int(entry.get("assists", 0)), int(entry["deaths"]), int(entry.get("damage", 0))]
				var ping := _ping(entry)
				var name_text := _fit_name(str(entry["name"]), 15, NAME_WIDTH)
				rows.append({"id": pid, "name": name_text, "alive": alive, "status": status, "stats": stats, "ping": ping})
				lines.append("%s %s，%s，击杀 %d，助攻 %d，阵亡 %d，伤害 %d，%s" %
					["我" if pid == local_id else "", name_text, status, stats[0], stats[1], stats[2], stats[3],
					"延迟 %s 毫秒" % ping if ping.is_valid_int() else ping])
			teams[side] = rows
			titles[side] = "%s      %s" % [DuelMatch.team_label(side, map_id),
				"%d / %d 存活" % [living, rows.size()] if not rows.is_empty() else "暂无玩家"]
		spectators.clear()
		_spec_index = -1
		for entry: Dictionary in lists[2]:
			var tag := str(entry["name"])
			if int(entry["id"]) == local_id:
				_spec_index = spectators.size()
				tag = "我  ·  " + tag
			spectators.append(_fit_name(tag, 13, 286.0))
		if not spectators.is_empty():
			lines.append("观战   " + "、".join(spectators))
		accessibility_name = "\n".join(lines)
		var slots: int = teams[0].size() + teams[1].size() + ceili(spectators.size() / 2.0)
		row_height = minf(32.0, floorf(ROW_BUDGET / maxi(slots, 1)))
		custom_minimum_size.y = TOP + TEAM_BAR * 2 + GAP + slots * row_height + FOOT
		queue_redraw()

	func _centered(value: String, x: float, y: float, px: int, tint: Color) -> void:
		write(value, x - width_of(value, px) * 0.5, y, px, tint)

	func _draw() -> void:
		var mid := size.x * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color("#08161bf7"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("#527177"), false)
		write(arena, 19, TOP * 0.5, 17, Readouts.WHITE)
		write(stage, size.x - 19 - width_of(stage, 14), TOP * 0.5, 14, Readouts.HINT)
		draw_line(Vector2(mid - 3, 32), Vector2(mid + 3, 11), Color("#637e82"), 1.5, true)
		var y := TOP
		for side in 2:
			var color: Color = COLORS[side]
			var direction := -1 if side == 0 else 1
			number(sides[side], mid + direction * 66, TOP * 0.5, 17, color)
			number(str(scores[side]), mid + direction * 29, TOP * 0.5, 27, Readouts.WHITE)
			draw_rect(Rect2(1, y, size.x - 2, TEAM_BAR), Color(color, 0.13))
			draw_rect(Rect2(0, y, 4, TEAM_BAR), color)
			write(titles[side], 19, y + TEAM_BAR * 0.5, 15, color)
			for i in _columns.size():
				_centered(HEADINGS[i], _columns[i], y + TEAM_BAR * 0.5, 13, color)
			y += TEAM_BAR
			var rows: Array = teams[side]
			for i in rows.size():
				var row: Dictionary = rows[i]
				var is_me: bool = row["id"] == _me
				var tint := Readouts.LIME if is_me else (Readouts.WHITE if row["alive"] else Readouts.HINT)
				var cy := y + row_height * 0.5
				if is_me:
					draw_rect(Rect2(1, y, size.x - 2, row_height), Color(Readouts.LIME, 0.14))
					draw_rect(Rect2(0, y, 4, row_height), Readouts.LIME)
					_centered("我", 25, cy, 13, Readouts.LIME)
				else:
					if i % 2 == 1:
						draw_rect(Rect2(1, y, size.x - 2, row_height), Color(1, 1, 1, 0.036))
					number(str(i + 1), 25, cy, 14, Readouts.HINT)
				write(row["name"], NAME_X, cy, 15, tint)
				_centered(row["status"], _columns[0], cy, 14, tint if row["alive"] else Readouts.ALERT)
				for stat in 4:
					number(str(row["stats"][stat]), _columns[stat + 1], cy, 16, tint)
				var ping: String = row["ping"]
				_centered(ping, _columns[5], cy, 14, Readouts.ALERT if ping.to_int() >= 100 else Readouts.HINT)
				y += row_height
			if side == 0:
				y += GAP
		if not spectators.is_empty():
			write("观战  %d" % spectators.size(), 19, y + row_height * 0.5, 13, Readouts.HINT)
			var stride := (size.x - 108) * 0.5
			for i in spectators.size():
				var tint := Readouts.LIME if i == _spec_index else Readouts.HINT
				write(spectators[i], 97 + (i % 2) * stride, y + (floorf(i / 2.0) + 0.5) * row_height, 13, tint)
		draw_rect(Rect2(1, size.y - FOOT, size.x - 2, 1), Color("#30434a"))
		write(NOTE % DuelMatch.ASSIST_DAMAGE, 19, size.y - FOOT * 0.5, 12, Readouts.HINT)
		write("M  选边", size.x - 70, size.y - FOOT * 0.5, 13, Readouts.WHITE)


var frame_label: Label
var rig_label: Label
var ammo_label: Readouts.WeaponName
var _magazine: Readouts.Meter
var util_label: Label
var status_label: Label
var hit_label: Label
var position_label: Label
var crosshair: Reticle
var radar: TacticalRadar
var _root: Control
var _marker_layer: Control
var _teammate_markers: Array[Label] = []
var _scope_mask: ColorRect
var _scope_reticle: _ScopeReticle
var _weapon_crosshair_hidden := false
var _smoke_overlay: ColorRect
var _flash_overlay: ColorRect
var _flash_full := 0.0
var _flash_fade := 0.0
var _flash_fade_max := 1.0
var _bomb_panel: PanelContainer
var _bomb_label: Label
var _bomb_bar: ProgressBar
var _bomb_fill: StyleBoxFlat
var _bomb_back: StyleBoxFlat
var _veil: ColorRect
var _center: CenterContainer
var _sense: LineEdit
var _axis_x: LineEdit
var _axis_y: LineEdit
var _nickname: LineEdit
var _address: LineEdit
var _port: SpinBox
var _win_score_opt: OptionButton
var _preset: OptionButton
var _resolution: OptionButton
var _fullscreen: CheckButton
var _cap: OptionButton
var _custom_cap: LineEdit
var _sync: CheckButton
var _sound: HSlider
var _radar_opt: OptionButton
var _primary_opt: OptionButton
var _connection: Label
var _play_button: Button
var _reset_button: Button
var _practice_map_label: Label
var practice_map: OptionButton
var _dust2_spot_label: Label
var dust2_spot: OptionButton
var _practice_map_id := "RANGE"
var _dust2_spot_index := 0
var _duel_page: VBoxContainer
var _duel_tab: Button
var _duel_map_row: HBoxContainer
var duel_map: OptionButton
var duel_mode: OptionButton
var _lan_title: Label
var _lan_section: VBoxContainer
var _bot_section: VBoxContainer
var _bot_title: Label
var _bot_active := false
var bot_difficulty: OptionButton
var bot_start: Button
var bot_stop: Button
var bot_rematch: Button
var _connect_form: VBoxContainer
var _room_details: VBoxContainer
var _room_endpoint: Label
var _host_addresses: HBoxContainer
var _interface_list: OptionButton
var _interface_ips := PackedStringArray()
var _host_room_controls: HBoxContainer
var _room_map_opt: OptionButton
var _room_mode_opt: OptionButton
var _room_win_opt: OptionButton
var _host_bot_row: HBoxContainer
var _room_bot_diff: OptionButton
var add_bot_a_btn: Button
var rem_bot_a_btn: Button
var add_bot_b_btn: Button
var rem_bot_b_btn: Button
var fill_5v5_btn: Button
var clear_bots_btn: Button
var _team_a_header: Label
var _team_b_header: Label
var _team_a_roster: Label
var _team_b_roster: Label
var join_team_a_btn: Button
var join_team_b_btn: Button
var _spec_roster: Label
var join_spec_btn: Button
var _start_match_button: Button
var _rematch_button: Button
var _warmup_button: Button
var _room_result: Label
var _room_active := false
var _hosting := false
var _room_in := false
var _score_panel: PanelContainer
var _round_label: Label
var _score_line: Readouts.Score
var _round_result: Label
var _health: Readouts.Meter
var _spec_panel: PanelContainer
var _spec_label: Label
var _damage_edge: ColorRect
var _killfeed: PanelContainer
var _killfeed_offset: MarginContainer
var _kill_label: Label
var _combat_epoch := -1
var _combat_health := 0
var _combat_peer_id := 0
var _combat_team := DuelMatch.TEAM_SPEC
var _damage_time := 0.0
var _kill_time := 0.0
var _team_kill_seq := 0
var _team_kill_entries: Array[Dictionary] = []
var _team_modal_veil: ColorRect
var _team_modal: CenterContainer
var _modal_subtitle: Label
var _modal_a_header: Label
var _modal_b_header: Label
var _modal_a_roster: Label
var _modal_b_roster: Label
var _modal_a_btn: Button
var _modal_b_btn: Button
var _modal_spec_btn: Button
var _weapon_modal_veil: ColorRect
var _weapon_modal: CenterContainer
var _weapon_modal_note: Label
var _weapon_ak_card: PanelContainer
var _weapon_awp_card: PanelContainer
var _weapon_m4_card: PanelContainer
var _weapon_ak_btn: Button
var _weapon_awp_btn: Button
var _weapon_m4_btn: Button
var _scoreboard: CenterContainer
var _sb_table: _Scoreboard
var _sb_pending: Dictionary = {}
var _roster_stamp: Array = []
var _keys: Readouts.KeyHints
var _settings_profile: Label
var _settings_error: Label
var _general_page: VBoxContainer
var _crosshair_page: VBoxContainer
var _general_tab: Button
var _crosshair_tab: Button
var _footer: HBoxContainer
var _preview: Reticle
var _shape: OptionButton
var _color: ColorPickerButton
var _length: HSlider
var _gap: HSlider
var _thickness: HSlider
var _dot: CheckButton
var _outline: CheckButton
var _dynamic: CheckButton
var _loading_style := false
var _syncing_room_opts := false


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Segoe UI", "Noto Sans CJK SC"])
	var ui := Theme.new()
	ui.default_font = font
	ui.default_font_size = 16
	_style_theme(ui)
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = ui
	_build_in_game()
	_build_team_modal()
	_build_weapon_modal()
	_build_scoreboard()
	_build_pause()
	set_process(false)
	show_menu(true)


func _style_theme(ui: Theme) -> void:
	for kind in ["Button", "OptionButton", "LineEdit", "CheckButton"]:
		ui.set_color("font_color", kind, PAPER)
		ui.set_color("font_hover_color", kind, PAPER)
		ui.set_color("font_pressed_color", kind, GREEN)
		ui.set_color("font_focus_color", kind, PAPER)
		ui.set_stylebox("normal", kind, _box(Color("#233337"), Color("#405657"), 12, 6))
		ui.set_stylebox("hover", kind, _box(Color("#354a4a"), GREEN, 12, 6))
		ui.set_stylebox("pressed", kind, _box(Color("#1d2c30"), GREEN, 12, 6))
		ui.set_stylebox("focus", kind, _box(Color(0, 0, 0, 0), GREEN, 12, 6))


func fit_render_size(render_size: Vector2i) -> void:
	if render_size.x <= 0 or render_size.y <= 0:
		return
	var ui_scale := minf(float(render_size.y) / 720.0, float(render_size.x) / 960.0)
	_root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_root.scale = Vector2.ONE * ui_scale
	_root.size = Vector2(render_size) / ui_scale
	_fit_scoreboard()
	# Keep the equipment panel clear of the scope magnification badge on 4:3.
	var compact := _root.size.x < 1060.0
	ammo_label.fit(compact)
	util_label.add_theme_font_size_override("font_size", 12 if compact else 13)
	if _scope_mask != null and _scope_mask.material is ShaderMaterial:
		(_scope_mask.material as ShaderMaterial).set_shader_parameter("aspect", float(render_size.x) / maxf(float(render_size.y), 1.0))
	if _scope_reticle != null and _scope_reticle.visible:
		_scope_reticle.queue_redraw()
	crosshair.set_render_height(render_size.y)
	_preview.set_render_height(render_size.y)


func _box(fill: Color, outline: Color, horizontal: float, vertical: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = outline
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	return box


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel(parent: Node, fill: Color, outline: Color, x: float, y: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(fill, outline, x, y))
	parent.add_child(panel)
	return panel


func _build_in_game() -> void:
	var hud_theme := Readouts.make_theme()
	_marker_layer = Control.new()
	_root.add_child(_marker_layer)
	_marker_layer.theme = hud_theme
	_marker_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marker_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for _i in 15:
		var tag := _label("", 13, PAPER)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_color_override("font_outline_color", Color("#0d1518"))
		tag.add_theme_constant_override("outline_size", 4)
		tag.hide()
		_marker_layer.add_child(tag)
		_teammate_markers.append(tag)

	_build_scope_overlay()
	_build_damage_edge()
	_smoke_overlay = ColorRect.new()
	_smoke_overlay.color = Color(0.62, 0.64, 0.63, 0.0)
	_smoke_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_smoke_overlay)
	_smoke_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_smoke_overlay.hide()
	_flash_overlay = ColorRect.new()
	_flash_overlay.color = Color(0.99, 0.99, 0.96, 0.0)
	_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash_overlay)
	_flash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_overlay.hide()
	var overlay := MarginContainer.new()
	_root.add_child(overlay)
	overlay.theme = hud_theme
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		overlay.add_theme_constant_override("margin_" + side, 16)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layout := VBoxContainer.new()
	overlay.add_child(layout)
	layout.add_theme_constant_override("separation", 8)
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new()
	var bottom := HBoxContainer.new()
	layout.add_child(top)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(gap)
	_spec_panel = _panel(layout, Color("#19272bf0"), Color("#67b4c2"), 16, 6)
	_spec_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spec_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spec_label = _label("", 15, PAPER)
	_spec_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spec_panel.add_child(_spec_label)
	_spec_panel.hide()
	layout.add_child(bottom)

	var top_left := VBoxContainer.new()
	top_left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_left.add_theme_constant_override("separation", 1)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(top_left)
	radar = Radar.new()
	top_left.add_child(radar)
	var title := PanelContainer.new()
	var title_bg := _box(Color("#0c1a21dc"), GREEN, 8, 4)
	title_bg.set_corner_radius_all(0)
	title_bg.set_border_width_all(0)
	title_bg.border_width_left = 3
	title.add_theme_stylebox_override("panel", title_bg)
	top_left.add_child(title)
	title.custom_minimum_size.x = Radar.RADAR_SIZE + 8
	title.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_stack := VBoxContainer.new()
	title_stack.add_theme_constant_override("separation", 1)
	title.add_child(title_stack)
	title_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var brand := _label("角线    ANGLELINE", 14, GREEN)
	brand.add_theme_font_override("font", overlay.theme.get_font("figures", "Control"))
	title_stack.add_child(brand)
	status_label = _label("离线练习", 12, PAPER)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_stack.add_child(status_label)
	_spacer(top)
	var top_right := VBoxContainer.new()
	top_right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_right.add_theme_constant_override("separation", 6)
	top.add_child(top_right)
	frame_label = _label("", 14, PAPER)
	top_right.add_child(frame_label)
	frame_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	frame_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	frame_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	frame_label.add_theme_font_override("font", overlay.theme.get_font("figures", "Control"))
	frame_label.add_theme_color_override("font_outline_color", Color("#0d171edd"))
	frame_label.add_theme_constant_override("outline_size", 3)
	_build_killfeed(top_right)

	var telemetry := _instrument_row(bottom, false)
	_health = Readouts.Meter.new(true)
	telemetry.add_child(_health)
	var stats := VBoxContainer.new()
	telemetry.add_child(stats)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	rig_label = _label("", 16, Readouts.WHITE)
	stats.add_child(rig_label)
	position_label = _label("", 13, Readouts.HINT)
	stats.add_child(position_label)
	_spacer(bottom)
	var kit := _instrument_row(bottom, true)
	var kit_stack := VBoxContainer.new()
	kit_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kit_stack.add_theme_constant_override("separation", 2)
	kit_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	kit.add_child(kit_stack)
	ammo_label = Readouts.WeaponName.new()
	kit_stack.add_child(ammo_label)
	util_label = _label("", 13, Readouts.HINT)
	util_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kit_stack.add_child(util_label)
	_magazine = Readouts.Meter.new(false)
	kit.add_child(_magazine)
	_keys = Readouts.KeyHints.new()
	_keys.text = PRACTICE_KEYS
	layout.add_child(_keys)

	var score_anchor := CenterContainer.new()
	_root.add_child(score_anchor)
	score_anchor.theme = overlay.theme
	score_anchor.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	score_anchor.grow_horizontal = Control.GROW_DIRECTION_BOTH
	score_anchor.offset_top = 16
	score_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_panel = _panel(score_anchor, Color("#0b181ef0"), Color("#203a42ae"), 0, 5)
	_score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var score_stack := VBoxContainer.new()
	score_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_stack.add_theme_constant_override("separation", 3)
	_score_panel.add_child(score_stack)
	_round_label = _label("", 13, Readouts.HINT)
	_score_line = Readouts.Score.new()
	_round_result = _label("", 14, GREEN)
	for label in [_round_label, _round_result]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_stylebox_override("normal", _box(Color.TRANSPARENT, Color.TRANSPARENT, 12, 0))
	score_stack.add_child(_round_label)
	score_stack.add_child(_score_line)
	score_stack.add_child(_round_result)
	_score_panel.hide()
	_score_panel.resized.connect(_place_killfeed)
	_root.resized.connect(_place_killfeed)

	crosshair = Reticle.new()
	_root.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit_label = _label("", 15, GREEN)
	_root.add_child(hit_label)
	hit_label.theme = hud_theme
	hit_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hit_label.offset_top = 29
	hit_label.offset_left = -110
	hit_label.offset_right = 110
	hit_label.offset_bottom = 55
	hit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_label.add_theme_color_override("font_outline_color", Color("#1b2827"))
	hit_label.add_theme_constant_override("outline_size", 3)

	var bomb_anchor := CenterContainer.new()
	_root.add_child(bomb_anchor)
	bomb_anchor.theme = hud_theme
	bomb_anchor.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bomb_anchor.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bomb_anchor.offset_top = 38
	bomb_anchor.offset_bottom = 104
	bomb_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bomb_panel = PanelContainer.new()
	bomb_anchor.add_child(_bomb_panel)
	_bomb_back = _box(Color("#0c1a21e8"), TEAM_A_COLOR, 14, 7)
	_bomb_back.set_corner_radius_all(0)
	_bomb_back.set_border_width_all(0)
	_bomb_back.border_width_left = 3
	_bomb_panel.add_theme_stylebox_override("panel", _bomb_back)
	_bomb_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bomb_stack := VBoxContainer.new()
	bomb_stack.custom_minimum_size.x = 260
	bomb_stack.add_theme_constant_override("separation", 5)
	bomb_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bomb_panel.add_child(bomb_stack)
	_bomb_label = _label("", 15, PAPER)
	_bomb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bomb_stack.add_child(_bomb_label)
	_bomb_bar = ProgressBar.new()
	_bomb_bar.min_value = 0.0
	_bomb_bar.max_value = 1.0
	_bomb_bar.show_percentage = false
	_bomb_bar.custom_minimum_size.y = 6
	_bomb_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#425960")
	_bomb_fill = StyleBoxFlat.new()
	_bomb_fill.bg_color = TEAM_A_COLOR
	_bomb_bar.add_theme_stylebox_override("background", track)
	_bomb_bar.add_theme_stylebox_override("fill", _bomb_fill)
	bomb_stack.add_child(_bomb_bar)
	_bomb_panel.hide()


func _instrument_row(parent: HBoxContainer, right: bool) -> HBoxContainer:
	var plate := Readouts.SidePanel.new(right)
	parent.add_child(plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	plate.add_child(row)
	return row


func set_weapon_info(summary: String, actor: TrialFighter, title: String, detail: String) -> void:
	var item := actor.weapon if actor != null else -1
	ammo_label.show_item(summary, item, title, detail)
	if TrialFighter.is_gun(item):
		_magazine.update(actor.rounds[item], TrialFighter.CAPACITY[item])
	else:
		_magazine.hide()


func _build_team_modal() -> void:
	_team_modal_veil = ColorRect.new()
	_team_modal_veil.color = Color(0.02, 0.036, 0.044, 0.72)
	_root.add_child(_team_modal_veil)
	_team_modal_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_team_modal_veil.hide()

	_team_modal = CenterContainer.new()
	_root.add_child(_team_modal)
	_team_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _panel(_team_modal, DARK, Color("#617775"), 24, 18)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 540
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	head.add_child(_label("自由选边  ·  选择阵营", 24, PAPER))
	_spacer(head)
	_button(head, "关闭 (M)", func() -> void: set_team_modal_open(false))
	_modal_subtitle = _label("不固定人数，随时自由换边 · 快捷键 1 / 2 / 3 快速切换", 13, MUTED)
	box.add_child(_modal_subtitle)

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	box.add_child(cards)

	var card_a := _panel(cards, Color("#1a272b"), TEAM_A_COLOR, 14, 10)
	card_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_a := VBoxContainer.new()
	col_a.add_theme_constant_override("separation", 6)
	card_a.add_child(col_a)
	_modal_a_header = _label("A 阵营（0 人）", 17, TEAM_A_COLOR)
	col_a.add_child(_modal_a_header)
	var modal_scroll_a := ScrollContainer.new()
	modal_scroll_a.custom_minimum_size.y = 92
	modal_scroll_a.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col_a.add_child(modal_scroll_a)
	_modal_a_roster = _label("暂无玩家", 13, PAPER)
	_modal_a_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_a_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_scroll_a.add_child(_modal_a_roster)
	_modal_a_btn = _button(col_a, "1 · 加入 A 阵营", func() -> void: _pick_modal_team(DuelMatch.TEAM_A))
	_modal_a_btn.add_theme_color_override("font_color", TEAM_A_COLOR)

	var card_b := _panel(cards, Color("#1a272b"), TEAM_B_COLOR, 14, 10)
	card_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_b := VBoxContainer.new()
	col_b.add_theme_constant_override("separation", 6)
	card_b.add_child(col_b)
	_modal_b_header = _label("B 阵营（0 人）", 17, TEAM_B_COLOR)
	col_b.add_child(_modal_b_header)
	var modal_scroll_b := ScrollContainer.new()
	modal_scroll_b.custom_minimum_size.y = 92
	modal_scroll_b.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col_b.add_child(modal_scroll_b)
	_modal_b_roster = _label("暂无玩家", 13, PAPER)
	_modal_b_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_b_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_scroll_b.add_child(_modal_b_roster)
	_modal_b_btn = _button(col_b, "2 · 加入 B 阵营", func() -> void: _pick_modal_team(DuelMatch.TEAM_B))
	_modal_b_btn.add_theme_color_override("font_color", TEAM_B_COLOR)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	box.add_child(bottom)
	_modal_spec_btn = _button(bottom, "3 · 进入观战", func() -> void: _pick_modal_team(DuelMatch.TEAM_SPEC))
	_spacer(bottom)
	bottom.add_child(_label("活人换边将在下回合生效", 13, MUTED))
	_team_modal.hide()


func _build_scope_overlay() -> void:
	var shader := Shader.new()
	shader.code = """
		shader_type canvas_item;
		uniform float aspect = 1.7777778;
		void fragment() {
			vec2 p = UV - vec2(0.5);
			p.x *= max(aspect, 1.0);
			p.y *= max(1.0 / max(aspect, 0.001), 1.0);
			float d = length(p);
			float vignette = smoothstep(0.415, 0.456, d);
			float bezel = smoothstep(0.450, 0.457, d);
			float a = clamp(vignette * 0.34 + bezel * 0.66, 0.0, 1.0);
			COLOR = vec4(0.0, 0.0, 0.0, a);
		}
	"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_scope_mask = ColorRect.new()
	_scope_mask.material = mat
	_scope_mask.color = Color.BLACK
	_scope_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_scope_mask)
	_scope_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope_mask.hide()
	_scope_reticle = _ScopeReticle.new()
	_root.add_child(_scope_reticle)
	_scope_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope_reticle.hide()


func set_scope_state(zoom_level: int, spread_deg: float) -> void:
	var active := zoom_level > 0 and not _center.visible and not _team_modal.visible and not _weapon_modal.visible
	_scope_mask.visible = active
	_scope_reticle.update_scope(zoom_level if active else 0, spread_deg)


func set_weapon_crosshair_hidden(hidden: bool) -> void:
	_weapon_crosshair_hidden = hidden
	_refresh_crosshair_visibility()


func _refresh_crosshair_visibility() -> void:
	crosshair.visible = not _weapon_crosshair_hidden and not _center.visible and not _team_modal.visible and not _weapon_modal.visible


func _build_weapon_modal() -> void:
	_weapon_modal_veil = ColorRect.new()
	_weapon_modal_veil.color = Color(0.02, 0.036, 0.044, 0.72)
	_root.add_child(_weapon_modal_veil)
	_weapon_modal_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_weapon_modal_veil.hide()

	_weapon_modal = CenterContainer.new()
	_root.add_child(_weapon_modal)
	_weapon_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _panel(_weapon_modal, DARK, Color("#617775"), 24, 18)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 840
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	head.add_child(_label("主武器配置  ·  CS2 标准属性", 23, PAPER))
	_spacer(head)
	_button(head, "关闭 (B)", func() -> void: set_weapon_modal_open(false))
	_weapon_modal_note = _label("按 1 / 2 / 3 快速切换主武器 · 键 7 切 AWP · 键 8 切 M4A1-S · Esc / B 关闭", 13, MUTED)
	box.add_child(_weapon_modal_note)

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 14)
	box.add_child(cards)

	_weapon_ak_card = _panel(cards, Color("#1a272b"), GREEN, 14, 12)
	_weapon_ak_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_ak := VBoxContainer.new()
	col_ak.add_theme_constant_override("separation", 5)
	_weapon_ak_card.add_child(col_ak)
	col_ak.add_child(_label("AK-47   突击步枪", 18, PAPER))
	col_ak.add_child(_label("弹匣 30 发 · 600 RPM · 换弹 2.43 s\n跑速 215 u/s · 切枪 1.00 s · 穿甲 77.5%", 13, MUTED))
	col_ak.add_child(_label("有甲伤害：头 111 / 腹 34 / 胸 27 / 腿 27", 13, TEAM_A_COLOR))
	_weapon_ak_btn = _button(col_ak, "1 · 装备 AK-47", func() -> void: _pick_primary_weapon(TrialFighter.RIFLE))

	_weapon_awp_card = _panel(cards, Color("#1a272b"), Color("#4f6668"), 14, 12)
	_weapon_awp_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_awp := VBoxContainer.new()
	col_awp.add_theme_constant_override("separation", 5)
	_weapon_awp_card.add_child(col_awp)
	col_awp.add_child(_label("AWP   栓动狙击步枪", 18, PAPER))
	col_awp.add_child(_label("弹匣 5 发 · 栓动 1.455 s · 换弹 3.67 s\n跑速 200 / 开镜 100 u/s · 切枪 1.25 s · 穿甲 97.5%", 13, MUTED))
	col_awp.add_child(_label("有甲伤害：头 448 / 腹 140 / 胸 112 / 腿 86 · 双倍镜 40°/10°", 13, TEAM_B_COLOR))
	_weapon_awp_btn = _button(col_awp, "2 · 装备 AWP", func() -> void: _pick_primary_weapon(TrialFighter.AWP))

	_weapon_m4_card = _panel(cards, Color("#1a272b"), Color("#4f6668"), 14, 12)
	_weapon_m4_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_m4 := VBoxContainer.new()
	col_m4.add_theme_constant_override("separation", 5)
	_weapon_m4_card.add_child(col_m4)
	col_m4.add_child(_label("M4A1-S   消音步枪", 18, PAPER))
	col_m4.add_child(_label("弹匣 20 发 · 600 RPM · 换弹 3.07 s\n跑速 225 u/s · 切枪 1.13 s · 穿甲 70%", 13, MUTED))
	col_m4.add_child(_label("有甲伤害：头 92 / 腹 33 / 胸 26 / 腿 28 · 右键拆装消音器", 13, GREEN))
	_weapon_m4_btn = _button(col_m4, "3 · 装备 M4A1-S", func() -> void: _pick_primary_weapon(TrialFighter.M4A1S))

	var footer := _label("默认按阵营配枪（T/A：AK-47 · CT/B：M4A1-S），换边自动切换，对局内随时可按 B 自由换装 · USP-S / 匕首已同步 CS2 数值", 12, MUTED)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(footer)
	_weapon_modal.hide()


func _pick_primary_weapon(slot: int) -> void:
	primary_weapon_selected.emit(slot)
	set_weapon_modal_open(false)


func is_weapon_modal_open() -> bool:
	return _weapon_modal.visible


func set_weapon_modal_open(open: bool) -> void:
	_weapon_modal.visible = open
	_weapon_modal_veil.visible = open
	if open:
		_team_modal.hide()
		_team_modal_veil.hide()
		_scoreboard.hide()
		_scope_mask.hide()
		_scope_reticle.update_scope(0, 0.0)
	_refresh_crosshair_visibility()


func set_primary_weapon_state(active_primary: int, pending_primary: int = -1, note: String = "") -> void:
	var shown := pending_primary if TrialFighter.is_primary(pending_primary) else active_primary
	_weapon_ak_card.add_theme_stylebox_override("panel", _box(Color("#1a272b"), GREEN if shown == TrialFighter.RIFLE else Color("#4f6668"), 14, 12))
	_weapon_awp_card.add_theme_stylebox_override("panel", _box(Color("#1a272b"), GREEN if shown == TrialFighter.AWP else Color("#4f6668"), 14, 12))
	_weapon_m4_card.add_theme_stylebox_override("panel", _box(Color("#1a272b"), GREEN if shown == TrialFighter.M4A1S else Color("#4f6668"), 14, 12))
	_weapon_ak_btn.text = "1 · 当前主武器 (AK-47)" if (active_primary == TrialFighter.RIFLE and pending_primary < 0) else "1 · 装备 AK-47"
	_weapon_awp_btn.text = "2 · 当前主武器 (AWP)" if (active_primary == TrialFighter.AWP and pending_primary < 0) else "2 · 装备 AWP"
	_weapon_m4_btn.text = "3 · 当前主武器 (M4A1-S)" if (active_primary == TrialFighter.M4A1S and pending_primary < 0) else "3 · 装备 M4A1-S"
	if not note.is_empty():
		_weapon_modal_note.text = note
	else:
		_weapon_modal_note.text = "按 1 / 2 / 3 快速切换主武器 · 键 7 切 AWP · 键 8 切 M4A1-S · Esc / B 关闭"


func _pick_modal_team(team: int) -> void:
	team_selected.emit(team)
	set_team_modal_open(false)


func is_team_modal_open() -> bool:
	return _team_modal.visible


func set_team_modal_open(open: bool) -> void:
	_team_modal.visible = open
	_team_modal_veil.visible = open
	if open:
		_weapon_modal.hide()
		_weapon_modal_veil.hide()
		_scoreboard.hide()
		_scope_mask.hide()
		_scope_reticle.update_scope(0, 0.0)
	_refresh_crosshair_visibility()


func _build_scoreboard() -> void:
	_scoreboard = CenterContainer.new()
	_root.add_child(_scoreboard)
	_scoreboard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scoreboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard.hide()
	_sb_table = _Scoreboard.new()
	_sb_table.theme = _marker_layer.theme
	_scoreboard.add_child(_sb_table)
	_fit_scoreboard()


func _fit_scoreboard() -> void:
	# On 4:3 the ranking uses the space to the radar's right. Preserve font
	# sizes and name width by tightening only the spaces between numbers.
	var inset := float(Radar.RADAR_SIZE + 36) if radar.visible else 16.0
	var width := clampf(_root.size.x - inset - 16.0, _Scoreboard.COMPACT_WIDTH, _Scoreboard.WIDTH)
	_scoreboard.offset_left = maxf(0.0, 2.0 * inset + width - _root.size.x)
	_sb_table.fit(width)


func set_scoreboard_visible(show_sb: bool) -> void:
	var permitted := show_sb and _room_in and not _roster_stamp.is_empty() and not _center.visible and not _team_modal.visible and not _weapon_modal.visible
	if permitted and not _scoreboard.visible:
		_fit_scoreboard()
	if permitted and not _sb_pending.is_empty():
		_refresh_scoreboard()
	_scoreboard.visible = permitted


func _refresh_scoreboard() -> void:
	_sb_table.refresh(_sb_pending["state"], _sb_pending["id"], _sb_pending["lists"])
	_sb_pending.clear()


func update_teammate_markers(markers: Array) -> void:
	var scale_inv := 1.0 / maxf(_root.scale.x, 0.001)
	var limit := mini(markers.size(), _teammate_markers.size())
	for i in _teammate_markers.size():
		var tag := _teammate_markers[i]
		if i < limit and not _center.visible:
			var info: Dictionary = markers[i]
			tag.text = info["text"]
			tag.add_theme_color_override("font_color", info["color"])
			var screen_pos: Vector2 = info["pos"] * scale_inv
			var size := tag.get_combined_minimum_size()
			tag.position = screen_pos - Vector2(size.x * 0.5, size.y)
			tag.show()
		else:
			tag.hide()


func set_spectator_banner(text: String) -> void:
	_spec_label.text = text
	_spec_panel.visible = not text.is_empty() and not _center.visible


func trigger_flash_blind(full_s: float, fade_s: float) -> void:
	if full_s + fade_s <= 0.0:
		return
	if full_s > _flash_full:
		_flash_full = full_s
	if fade_s > _flash_fade:
		_flash_fade = fade_s
		_flash_fade_max = maxf(0.1, fade_s)
	_flash_overlay.color.a = 1.0 if _flash_full > 0.0 else clampf(_flash_fade / _flash_fade_max, 0.0, 1.0)
	_flash_overlay.show()
	set_process(true)


func clear_flash_and_smoke() -> void:
	_flash_full = 0.0
	_flash_fade = 0.0
	_flash_overlay.color.a = 0.0
	_flash_overlay.hide()
	_smoke_overlay.color.a = 0.0
	_smoke_overlay.hide()


func set_smoke_tint(density: float) -> void:
	var a := clampf(density, 0.0, 0.94)
	_smoke_overlay.color.a = a
	_smoke_overlay.visible = a > 0.01


func is_flash_blinded() -> bool:
	return _flash_full > 0.0


func update_radar(payload: Dictionary) -> void:
	if radar != null:
		radar.update_radar(payload)


func set_radar_mode(mode: int) -> void:
	var clamped := clampi(mode, Radar.MODE_ROTATE, Radar.MODE_HIDDEN)
	if radar != null:
		radar.set_radar_mode(clamped)
		if _scoreboard != null and _scoreboard.visible:
			_fit_scoreboard()
	if _radar_opt != null:
		_radar_opt.select(clamped)


func set_bomb_prompt(text: String, progress: float = -1.0, is_defuse: bool = false) -> void:
	if text.is_empty() or _center.visible:
		_bomb_panel.hide()
		return
	_bomb_label.text = text
	_bomb_bar.visible = progress >= 0.0
	var col := TEAM_B_COLOR if is_defuse and progress >= 0.0 else TEAM_A_COLOR
	if _bomb_back.border_color != col:
		_bomb_fill.bg_color = col
		_bomb_back.border_color = col
	if progress >= 0.0:
		_bomb_bar.value = clampf(progress, 0.0, 1.0)
	_bomb_panel.show()


func _build_damage_edge() -> void:
	var shader := Shader.new()
	shader.code = """
		shader_type canvas_item;
		void fragment() {
			vec2 edge = smoothstep(vec2(0.72), vec2(1.0), abs(UV * 2.0 - 1.0));
			COLOR.a *= 1.0 - (1.0 - edge.x) * (1.0 - edge.y);
		}
	"""
	var material := ShaderMaterial.new()
	material.shader = shader
	_damage_edge = ColorRect.new()
	_root.add_child(_damage_edge)
	_damage_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage_edge.material = material
	_damage_edge.color = Color("#d12e32be")
	_damage_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_edge.hide()


func _build_killfeed(column: VBoxContainer) -> void:
	_killfeed_offset = MarginContainer.new()
	_killfeed_offset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_killfeed_offset)
	_killfeed = _panel(_killfeed_offset, Color("#0e1a20e8"), Color("#304047bd"), 10, 5)
	_killfeed.size_flags_horizontal = Control.SIZE_SHRINK_END
	_killfeed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_label = _label("", 14, PAPER)
	_killfeed.add_child(_kill_label)
	_killfeed.hide()
	_killfeed.resized.connect(_place_killfeed)
	_killfeed.visibility_changed.connect(_place_killfeed)


func _place_killfeed() -> void:
	# At 4:3 a long pair of names can reach the score. Only shift the feed
	# when needed, so the top right stays compact on wider screens.
	if _score_panel == null or not _killfeed.visible:
		return
	var free_width := (_root.size.x - _score_panel.size.x) * 0.5 - 24.0
	var drop := ceili(_score_panel.size.y + 8.0) if _killfeed.size.x > free_width else 0
	if _killfeed_offset.get_theme_constant("margin_top") != drop:
		_killfeed_offset.add_theme_constant_override("margin_top", drop)


func _spacer(parent: Container) -> void:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)


func _build_pause() -> void:
	_veil = ColorRect.new()
	_veil.color = Color(0.026, 0.044, 0.052, 0.83)
	_root.add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center = CenterContainer.new()
	_root.add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _panel(_center, DARK, Color("#53696a"), 24, 14)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 540
	body.add_theme_constant_override("separation", 7)
	panel.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	header.add_child(_label("角线", 32, PAPER))
	_spacer(header)
	_play_button = _button(header, "进入练习", _apply_and_resume)
	_play_button.add_theme_color_override("font_color", GREEN)
	_settings_profile = _label("ANGLELINE  /  手感测试场", 14, GREEN)
	body.add_child(_settings_profile)

	var tabs := HBoxContainer.new()
	body.add_child(tabs)
	var group := ButtonGroup.new()
	_general_tab = _button(tabs, "常规设置", _select_page.bind(Page.GENERAL))
	_crosshair_tab = _button(tabs, "准星设置", _select_page.bind(Page.CROSSHAIR))
	_duel_tab = _button(tabs, "对战与陪练", _select_page.bind(Page.DUEL))
	for tab in [_general_tab, _crosshair_tab, _duel_tab]:
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_general_page = VBoxContainer.new()
	_general_page.add_theme_constant_override("separation", 8)
	body.add_child(_general_page)
	var columns := GridContainer.new()
	columns.columns = 2
	columns.add_theme_constant_override("h_separation", 10)
	columns.add_theme_constant_override("v_separation", 6)
	_general_page.add_child(columns)
	_practice_map_label = _label("练习场景", 15, PAPER)
	columns.add_child(_practice_map_label)
	practice_map = OptionButton.new()
	practice_map.add_item("靶场（默认）")
	practice_map.add_item("Dust2 自由跑图")
	practice_map.item_selected.connect(_practice_map_selected)
	columns.add_child(practice_map)
	_dust2_spot_label = _label("Dust2 点位", 15, PAPER)
	columns.add_child(_dust2_spot_label)
	dust2_spot = OptionButton.new()
	for tp: Dictionary in Dust2Arena.TELEPORTS:
		dust2_spot.add_item(tp["name"])
	dust2_spot.item_selected.connect(_dust2_spot_selected)
	columns.add_child(dust2_spot)
	_dust2_spot_label.hide()
	dust2_spot.hide()
	_sense = _edit(columns, "CS2 鼠标灵敏度", "1.00")
	_axis_x = _edit(columns, "水平倍率", "1.00")
	_axis_y = _edit(columns, "垂直倍率", "1.00")
	columns.add_child(_label("渲染分辨率", 15, PAPER))
	_resolution = OptionButton.new()
	for size: Vector2i in RESOLUTIONS:
		if size == Vector2i.ZERO:
			_resolution.add_item("自动（跟随窗口）")
		else:
			var ratio := "4:3" if is_four_three(size) else "16:9"
			_resolution.add_item("%d × %d   (%s)" % [size.x, size.y, ratio])
	_resolution.item_selected.connect(_resolution_selected)
	columns.add_child(_resolution)
	columns.add_child(_label("世界视角", 15, PAPER))
	_preset = OptionButton.new()
	for name_of_mode in ["原生宽屏", "4:3 黑边", "4:3 拉伸"]:
		_preset.add_item(name_of_mode)
	_preset.item_selected.connect(_view_selected)
	columns.add_child(_preset)
	columns.add_child(_label("帧率上限", 15, PAPER))
	var rate_options := HBoxContainer.new()
	columns.add_child(rate_options)
	_cap = OptionButton.new()
	for cap in CAPS:
		_cap.add_item("不限帧" if cap == 0 else ("自定义" if cap == -1 else str(cap) + " FPS"))
	rate_options.add_child(_cap)
	_custom_cap = LineEdit.new()
	_custom_cap.custom_minimum_size.x = 92.0
	_custom_cap.max_length = 5
	_custom_cap.text = "300"
	rate_options.add_child(_custom_cap)
	_cap.item_selected.connect(func(index: int) -> void: _custom_cap.visible = CAPS[index] == -1)
	columns.add_child(_label("显示选项", 15, PAPER))
	var display_options := HBoxContainer.new()
	columns.add_child(display_options)
	_fullscreen = CheckButton.new()
	_fullscreen.text = "全屏"
	display_options.add_child(_fullscreen)
	_sync = CheckButton.new()
	_sync.text = "垂直同步"
	display_options.add_child(_sync)
	columns.add_child(_label("音效音量", 15, PAPER))
	_sound = HSlider.new()
	_sound.min_value = 0
	_sound.max_value = 100
	_sound.step = 1
	_sound.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_sound)
	columns.add_child(_label("战术小地图", 15, PAPER))
	_radar_opt = OptionButton.new()
	for rlabel in ["旋转跟随（CS2）", "全局俯瞰", "隐藏小地图"]:
		_radar_opt.add_item(rlabel)
	columns.add_child(_radar_opt)
	columns.add_child(_label("默认主武器", 15, PAPER))
	_primary_opt = OptionButton.new()
	for wlabel in ["AK-47 突击步枪", "AWP 狙击步枪", "M4A1-S 消音步枪"]:
		_primary_opt.add_item(wlabel)
	columns.add_child(_primary_opt)
	_crosshair_page = VBoxContainer.new()
	_crosshair_page.add_theme_constant_override("separation", 8)
	body.add_child(_crosshair_page)
	_build_crosshair_page()
	_build_duel_page(body)
	_select_page(Page.GENERAL)
	_settings_error = _label("", 13, Color("#ffc68e"))
	body.add_child(_settings_error)
	_settings_error.hide()
	_footer = HBoxContainer.new()
	body.add_child(_footer)
	_footer.add_child(_label("Esc 放弃更改并返回", 13, MUTED))
	_spacer(_footer)
	_reset_button = _button(_footer, "复位练习", func() -> void: reset_requested.emit())
	_button(_footer, "退出", func() -> void: quit_requested.emit())


func mount_update_menu(menu: Control, open_menu: Callable) -> Button:
	var button := _button(_footer, "游戏更新", open_menu)
	_footer.move_child(button, 2)
	_root.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.visibility_changed.connect(func() -> void:
		_center.visible = _veil.visible and not menu.visible
		if _center.is_visible_in_tree():
			button.grab_focus())
	return button


func _select_page(page: Page) -> void:
	_general_page.visible = page == Page.GENERAL
	_crosshair_page.visible = page == Page.CROSSHAIR
	_duel_page.visible = page == Page.DUEL
	_settings_profile.visible = not _duel_page.visible
	_general_tab.set_pressed_no_signal(_general_page.visible)
	_crosshair_tab.set_pressed_no_signal(_crosshair_page.visible)
	_duel_tab.set_pressed_no_signal(_duel_page.visible)


func _build_duel_page(body: Container) -> void:
	_duel_page = VBoxContainer.new()
	_duel_page.add_theme_constant_override("separation", 8)
	body.add_child(_duel_page)
	_duel_map_row = HBoxContainer.new()
	_duel_map_row.add_theme_constant_override("separation", 12)
	_duel_page.add_child(_duel_map_row)
	_duel_map_row.add_child(_label("对战地图", 15, PAPER))
	duel_map = OptionButton.new()
	duel_map.add_item("D/01 折廊")
	duel_map.add_item("Dust2")
	duel_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	duel_map.item_selected.connect(_duel_map_selected)
	_duel_map_row.add_child(duel_map)
	duel_mode = OptionButton.new()
	duel_mode.add_item("团队全歼")
	duel_mode.add_item("爆破模式（安包/拆包）")
	duel_mode.item_selected.connect(func(idx: int) -> void:
		if not _syncing_room_opts:
			_refresh_duel_map_labels()
			game_mode_changed.emit("bomb" if idx == 1 else "elim"))
	duel_mode.hide()
	_duel_map_row.add_child(duel_mode)
	_lan_section = VBoxContainer.new()
	_lan_section.add_theme_constant_override("separation", 8)
	_duel_page.add_child(_lan_section)
	_lan_title = _label("D/01   ·   局域网多人对战", 21, PAPER)
	_lan_section.add_child(_lan_title)
	_lan_section.add_child(_label("不固定人数，多人自由选边（支持 1v1、2v3、5v5 等任意对局）。", 14, MUTED))

	_connect_form = VBoxContainer.new()
	_connect_form.add_theme_constant_override("separation", 7)
	_lan_section.add_child(_connect_form)
	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 12)
	form.add_theme_constant_override("v_separation", 6)
	_connect_form.add_child(form)
	form.add_child(_label("玩家昵称", 15, PAPER))
	_nickname = LineEdit.new()
	_nickname.placeholder_text = "可选，留空将自动编号"
	_nickname.max_length = 16
	_nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(_nickname)
	form.add_child(_label("房主地址", 15, PAPER))
	_address = LineEdit.new()
	_address.placeholder_text = "加入时填写房主的局域网 IP"
	_address.max_length = 253
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(_address)
	_address.text_submitted.connect(func(_text: String) -> void: _request_join())
	form.add_child(_label("端口与赛制", 15, PAPER))
	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 8)
	form.add_child(port_row)
	_port = SpinBox.new()
	_port.min_value = 1
	_port.max_value = 65535
	_port.value = 27428
	_port.tooltip_text = "UDP 端口"
	port_row.add_child(_port)
	_win_score_opt = OptionButton.new()
	for target_score in DuelMatch.VALID_WIN_SCORES:
		_win_score_opt.add_item("先赢 %d 回合" % target_score)
	_win_score_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_score_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_room_opts:
			win_score_changed.emit(DuelMatch.VALID_WIN_SCORES[idx]))
	port_row.add_child(_win_score_opt)
	var actions := HBoxContainer.new()
	_connect_form.add_child(actions)
	_button(actions, "开房", _request_host)
	_button(actions, "加入", _request_join)

	_room_details = VBoxContainer.new()
	_room_details.add_theme_constant_override("separation", 7)
	_lan_section.add_child(_room_details)
	_room_endpoint = _label("", 15, PAPER)
	_room_endpoint.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_room_details.add_child(_room_endpoint)
	_host_addresses = HBoxContainer.new()
	_room_details.add_child(_host_addresses)
	_host_addresses.add_child(_label("房主地址", 14, PAPER))
	_interface_list = OptionButton.new()
	_interface_list.fit_to_longest_item = false
	_interface_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_addresses.add_child(_interface_list)
	_button(_host_addresses, "复制地址", func() -> void:
		var selected := _interface_list.selected
		if selected >= 0:
			DisplayServer.clipboard_set(_interface_ips[selected]))

	_host_room_controls = HBoxContainer.new()
	_host_room_controls.add_theme_constant_override("separation", 8)
	_room_details.add_child(_host_room_controls)
	_host_room_controls.add_child(_label("房间设置", 14, PAPER))
	_room_map_opt = OptionButton.new()
	_room_map_opt.add_item("D/01 折廊")
	_room_map_opt.add_item("Dust2")
	_room_map_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_map_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_room_opts:
			room_map_changed.emit("DUST2" if idx == 1 else "D01"))
	_host_room_controls.add_child(_room_map_opt)
	_room_mode_opt = OptionButton.new()
	_room_mode_opt.add_item("团队全歼")
	_room_mode_opt.add_item("爆破安拆")
	_room_mode_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_room_opts:
			game_mode_changed.emit("bomb" if idx == 1 else "elim"))
	_host_room_controls.add_child(_room_mode_opt)
	_room_win_opt = OptionButton.new()
	for target_score in DuelMatch.VALID_WIN_SCORES:
		_room_win_opt.add_item("抢 %d" % target_score)
	_room_win_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_room_opts:
			win_score_changed.emit(DuelMatch.VALID_WIN_SCORES[idx]))
	_host_room_controls.add_child(_room_win_opt)

	var team_cards := HBoxContainer.new()
	team_cards.add_theme_constant_override("separation", 10)
	_room_details.add_child(team_cards)

	var card_a := _panel(team_cards, Color("#1a272b"), TEAM_A_COLOR, 10, 8)
	card_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var va := VBoxContainer.new()
	va.add_theme_constant_override("separation", 5)
	card_a.add_child(va)
	_team_a_header = _label("A 阵营（0 人）", 15, TEAM_A_COLOR)
	va.add_child(_team_a_header)
	var scroll_a := ScrollContainer.new()
	scroll_a.custom_minimum_size.y = 74
	scroll_a.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	va.add_child(scroll_a)
	_team_a_roster = _label("暂无玩家", 13, PAPER)
	_team_a_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_a_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll_a.add_child(_team_a_roster)
	join_team_a_btn = _button(va, "加入 A 阵营", func() -> void: team_selected.emit(DuelMatch.TEAM_A))
	join_team_a_btn.add_theme_color_override("font_color", TEAM_A_COLOR)

	var card_b := _panel(team_cards, Color("#1a272b"), TEAM_B_COLOR, 10, 8)
	card_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card_b.add_child(vb)
	_team_b_header = _label("B 阵营（0 人）", 15, TEAM_B_COLOR)
	vb.add_child(_team_b_header)
	var scroll_b := ScrollContainer.new()
	scroll_b.custom_minimum_size.y = 74
	scroll_b.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll_b)
	_team_b_roster = _label("暂无玩家", 13, PAPER)
	_team_b_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_b_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll_b.add_child(_team_b_roster)
	join_team_b_btn = _button(vb, "加入 B 阵营", func() -> void: team_selected.emit(DuelMatch.TEAM_B))
	join_team_b_btn.add_theme_color_override("font_color", TEAM_B_COLOR)

	_host_bot_row = HBoxContainer.new()
	_host_bot_row.add_theme_constant_override("separation", 5)
	_room_details.add_child(_host_bot_row)
	_host_bot_row.add_child(_label("Bot补位", 13, MUTED))
	_room_bot_diff = OptionButton.new()
	for title in ["入门", "标准", "困难"]:
		_room_bot_diff.add_item(title)
	_room_bot_diff.select(1)
	_room_bot_diff.item_selected.connect(func(idx: int) -> void:
		if not _syncing_room_opts:
			room_bot_diff_changed.emit(idx))
	_host_bot_row.add_child(_room_bot_diff)
	add_bot_a_btn = _button(_host_bot_row, "+A", func() -> void: bot_fill_requested.emit(DuelMatch.TEAM_A, 1))
	add_bot_a_btn.add_theme_color_override("font_color", TEAM_A_COLOR)
	rem_bot_a_btn = _button(_host_bot_row, "-A", func() -> void: bot_fill_requested.emit(DuelMatch.TEAM_A, -1))
	add_bot_b_btn = _button(_host_bot_row, "+B", func() -> void: bot_fill_requested.emit(DuelMatch.TEAM_B, 1))
	add_bot_b_btn.add_theme_color_override("font_color", TEAM_B_COLOR)
	rem_bot_b_btn = _button(_host_bot_row, "-B", func() -> void: bot_fill_requested.emit(DuelMatch.TEAM_B, -1))
	fill_5v5_btn = _button(_host_bot_row, "补5v5", func() -> void: bot_fill_requested.emit(-99, 5))
	fill_5v5_btn.add_theme_color_override("font_color", GREEN)
	clear_bots_btn = _button(_host_bot_row, "清Bot", func() -> void: bot_fill_requested.emit(-99, 0))
	_host_bot_row.hide()

	var spec_row := HBoxContainer.new()
	spec_row.add_theme_constant_override("separation", 8)
	_room_details.add_child(spec_row)
	_spec_roster = _label("观战 / 未选边（0）：无", 13, MUTED)
	_spec_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spec_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec_row.add_child(_spec_roster)
	join_spec_btn = _button(spec_row, "进入观战", func() -> void: team_selected.emit(DuelMatch.TEAM_SPEC))

	_room_result = _label("", 17, GREEN)
	_room_details.add_child(_room_result)
	_room_result.hide()
	var room_actions := HBoxContainer.new()
	room_actions.add_theme_constant_override("separation", 8)
	_room_details.add_child(room_actions)
	_start_match_button = _button(room_actions, "开始对局", func() -> void: match_start_requested.emit())
	_start_match_button.add_theme_color_override("font_color", GREEN)
	_start_match_button.hide()
	_rematch_button = _button(room_actions, "再来一局", func() -> void: rematch_requested.emit())
	_rematch_button.add_theme_color_override("font_color", GREEN)
	_rematch_button.hide()
	_warmup_button = _button(room_actions, "返回热身", func() -> void: warmup_requested.emit())
	_warmup_button.hide()
	_spacer(room_actions)
	_button(room_actions, "离开房间", func() -> void: leave_requested.emit())
	_room_details.hide()

	_connection = _label("请在同一局域网使用相同版本和端口，最多支持 16 人自由选边。", 13, MUTED)
	_connection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lan_section.add_child(_connection)
	_bot_section = VBoxContainer.new()
	_bot_section.add_theme_constant_override("separation", 7)
	_duel_page.add_child(_bot_section)
	_bot_section.add_child(HSeparator.new())
	_bot_title = _label("单人折廊陪练", 19, PAPER)
	_bot_section.add_child(_bot_title)
	var bot_actions := HBoxContainer.new()
	_bot_section.add_child(bot_actions)
	bot_difficulty = OptionButton.new()
	for title in ["入门", "标准", "困难"]:
		bot_difficulty.add_item(title)
	bot_difficulty.select(1)
	bot_difficulty.tooltip_text = "陪练难度"
	bot_actions.add_child(bot_difficulty)
	bot_start = _button(bot_actions, "开始陪练", func() -> void:
		if _apply_edits():
			bot_requested.emit(bot_difficulty.selected))
	bot_rematch = _button(bot_actions, "再来一局", func() -> void: rematch_requested.emit())
	bot_stop = _button(bot_actions, "退出陪练", func() -> void: bot_exit_requested.emit())
	bot_rematch.hide()
	bot_stop.hide()


func selected_duel_map() -> String:
	return "DUST2" if duel_map.selected == 1 else "D01"


func selected_game_mode() -> String:
	if selected_duel_map() != "DUST2":
		return "elim"
	return "bomb" if duel_mode.selected == 1 else "elim"


func selected_win_score() -> int:
	return DuelMatch.VALID_WIN_SCORES[clampi(_win_score_opt.selected, 0, DuelMatch.VALID_WIN_SCORES.size() - 1)]


func player_name() -> String:
	return TrialLink.sanitize_name(_nickname.text)


func _practice_map_selected(index: int) -> void:
	var next_id := "DUST2" if index == 1 else "RANGE"
	_practice_map_id = next_id
	_refresh_practice_controls()
	practice_map_changed.emit(next_id, dust2_spot.selected)


func _dust2_spot_selected(index: int) -> void:
	_dust2_spot_index = index
	if _practice_map_id == "DUST2":
		practice_map_changed.emit("DUST2", index)


func _duel_map_selected(_index: int) -> void:
	var id := selected_duel_map()
	_refresh_duel_map_labels()
	duel_map_changed.emit(id)


func _refresh_duel_map_labels() -> void:
	var is_dust2 := selected_duel_map() == "DUST2"
	duel_mode.visible = is_dust2
	if is_dust2 and duel_mode.selected == 1:
		_lan_title.text = "Dust2   ·   爆破模式（安包/拆包）"
	else:
		_lan_title.text = "Dust2   ·   局域网多人对战" if is_dust2 else "D/01   ·   局域网多人对战"
	if not _bot_active:
		_bot_title.text = "单人 Dust2 陪练" if is_dust2 else "单人折廊陪练"


func _refresh_practice_controls() -> void:
	var offline := not _room_active and not _bot_active
	var show_dust2 := offline and _practice_map_id == "DUST2"
	_practice_map_label.visible = offline
	practice_map.visible = offline
	_dust2_spot_label.visible = show_dust2
	dust2_spot.visible = show_dust2


func set_practice_mode(map_id: String, spot_index: int) -> void:
	_practice_map_id = "DUST2" if map_id == "DUST2" else "RANGE"
	_dust2_spot_index = clampi(spot_index, 0, Dust2Arena.TELEPORTS.size() - 1)
	practice_map.select(1 if _practice_map_id == "DUST2" else 0)
	dust2_spot.select(_dust2_spot_index)
	_refresh_practice_controls()
	if not _room_active and not _bot_active:
		if _practice_map_id == "DUST2":
			var spot_name: String = Dust2Arena.TELEPORTS[_dust2_spot_index]["name"]
			status_label.text = "Dust2 自由跑图  ·  " + spot_name
			_keys.text = DUST2_PRACTICE_KEYS
			_play_button.text = "进入 Dust2"
		else:
			status_label.text = "离线练习"
			_keys.text = PRACTICE_KEYS
			_play_button.text = "进入练习"


func set_bot_mode(difficulty: int, map_id: String = "D01") -> void:
	_bot_active = difficulty >= 0
	_duel_map_row.visible = not _bot_active and not _room_active
	_lan_section.visible = not _bot_active
	bot_difficulty.visible = not _bot_active
	bot_start.visible = not _bot_active
	bot_stop.visible = _bot_active
	bot_rematch.hide()
	_reset_button.visible = not _bot_active
	_refresh_practice_controls()
	if _bot_active:
		var map_label := "Dust2  ·  " if map_id == "DUST2" else ""
		_play_button.text = "返回陪练"
		_keys.text = "WASD 移动 · 1-3 武器 · B 选枪 · Q 切枪 · 4/5 闪烟 · N 小地图 · R 换弹 · Esc 暂停陪练"
		status_label.text = "单人 AI 陪练  ·  " + map_label + bot_difficulty.get_item_text(difficulty)
		_bot_title.text = status_label.text
	else:
		_refresh_duel_map_labels()
		set_practice_mode(_practice_map_id, _dust2_spot_index)


func _request_host() -> void:
	if _apply_edits():
		host_requested.emit(int(_port.value))


func _request_join() -> void:
	var address := _address.text.strip_edges()
	if address.is_empty():
		_connection.text = "请填写房主地址。同机试玩可填 127.0.0.1。"
		_address.grab_focus()
		return
	if _apply_edits():
		join_requested.emit(address, int(_port.value))


func _list_host_addresses() -> void:
	_interface_list.clear()
	_interface_ips.clear()
	var preferred := -1
	for iface in IP.get_local_interfaces():
		for value: String in iface["addresses"]:
			if ":" in value or value.begins_with("127.") or value == "0.0.0.0" or value in _interface_ips:
				continue
			if preferred < 0 and not value.begins_with("169.254."):
				preferred = _interface_ips.size()
			_interface_ips.append(value)
			_interface_list.add_item("%s  ·  %s" % [value, iface["friendly"]])
	if _interface_ips.is_empty():
		_interface_ips.append("127.0.0.1")
		_interface_list.add_item("127.0.0.1  ·  仅限本机")
	_interface_list.select(maxi(preferred, 0))
	_interface_list.tooltip_text = "选择与其他玩家连接同一局域网的网卡。"


func set_room(active: bool, hosting: bool, in_room: bool, address: String, port: int, map_id: String = "D01", player_count: int = 0) -> void:
	if active and hosting and not _hosting:
		_list_host_addresses()
	_room_active = active
	_hosting = active and hosting
	_room_in = active and in_room
	_duel_map_row.visible = not active and not _bot_active
	_bot_section.visible = not active
	_connect_form.visible = not active
	_room_details.visible = active
	_host_addresses.visible = _hosting
	_reset_button.visible = not _room_in
	_refresh_practice_controls()
	if active:
		var map_label := "Dust2" if map_id == "DUST2" else "D/01"
		_lan_title.text = "%s   ·   局域网多人对战" % map_label
		if hosting:
			_room_endpoint.text = "房主（%s）  ·  UDP %d  ·  房间 %d / %d 人" % [map_label, port, maxi(1, player_count), TrialLink.MAX_PLAYERS]
		elif in_room:
			_room_endpoint.text = "%s  ·  房主 %s:%d  ·  房间 %d / %d 人" % [map_label, address, port, maxi(1, player_count), TrialLink.MAX_PLAYERS]
		else:
			_room_endpoint.text = "正在连接  %s  ·  UDP %d" % [address, port]
	if not _room_in:
		_roster_stamp.clear()
		_sb_pending.clear()
		set_team_modal_open(false)
		set_scoreboard_visible(false)
		set_spectator_banner("")
		set_bomb_prompt("")
		clear_flash_and_smoke()
		update_teammate_markers([])
		_host_bot_row.hide()
		if not _bot_active:
			_refresh_duel_map_labels()
			_play_button.text = "进入 Dust2" if _practice_map_id == "DUST2" else "进入练习"
			_keys.text = DUST2_PRACTICE_KEYS if _practice_map_id == "DUST2" else PRACTICE_KEYS
	else:
		_keys.text = MP_KEYS


func set_duel_state(state: Dictionary, local_slot: int, is_host: bool) -> void:
	var playing := not state.is_empty()
	_score_panel.visible = playing
	if not playing:
		_health.hide()
		_clear_combat_feedback()
		_room_result.hide()
		_start_match_button.hide()
		_rematch_button.hide()
		_warmup_button.hide()
		_host_room_controls.hide()
		return
	if state.get("mode", "bot") == "team":
		_set_team_state(state, local_slot, is_host)
		return
	var score = state["score"]
	var health: int = state["hp"][local_slot]
	_update_combat_feedback(state, local_slot, health)
	var arena_label := "Dust2" if state.get("map", "D01") == "DUST2" else "D/01"
	_round_label.text = "%s   ·   第 %d 回合   ·   先赢 %d 回合" % [arena_label, state["round"], int(state.get("win_score", DuelMatch.WIN_SCORE))]
	_round_label.add_theme_color_override("font_color", Readouts.HINT)
	_score_line.set_sides("我方", "对手", score[local_slot], score[1 - local_slot], local_slot == DuelMatch.TEAM_B)
	_health.update(health, DuelMatch.MAX_HP)
	var phase: String = state["phase"]
	var winner: int = state["winner"]
	var result := ""
	if phase == "freeze":
		result = "准备阶段 · %d 秒后开局" % state["remaining"]
	elif phase == "intermission":
		if winner < 0:
			result = "本回合平局"
		else:
			result = "本回合胜利" if winner == local_slot else "本回合落败"
		result += "   ·   %d 秒后开局" % state["remaining"]
	elif phase == "finished":
		result = "对局胜利" if winner == local_slot else "对局落败"
		if _bot_active:
			_bot_title.text = "%s   ·   %s  %d — %d" % [status_label.text, result, score[local_slot], score[1 - local_slot]]
			result += "   ·   Esc 再来一局"
		else:
			result += "   ·   Esc 打开房间重赛" if is_host else "   ·   等待房主重赛"
	if _bot_active and phase != "finished":
		_bot_title.text = status_label.text
	bot_rematch.visible = _bot_active and phase == "finished"
	_round_result.text = result
	_round_result.visible = not result.is_empty()
	_room_result.visible = phase == "finished"
	_rematch_button.visible = phase == "finished" and is_host
	if phase == "finished":
		_room_result.text = "%s   ·   %d — %d" % ["对局胜利" if winner == local_slot else "对局落败",
			score[local_slot], score[1 - local_slot]]
		if not is_host:
			_room_result.text += "   ·   等待房主重赛"


func _set_team_state(state: Dictionary, local_peer_id: int, is_host: bool) -> void:
	var map_id: String = state.get("map", "D01")
	var gmode: String = state.get("game_mode", "elim")
	var is_bomb := map_id == "DUST2" and gmode == "bomb"
	var arena_label := ("Dust2 爆破" if is_bomb else "Dust2") if map_id == "DUST2" else "D/01"
	var label_a := DuelMatch.team_label(DuelMatch.TEAM_A, map_id)
	var label_b := DuelMatch.team_label(DuelMatch.TEAM_B, map_id)
	var short_a := DuelMatch.team_short(DuelMatch.TEAM_A, map_id)
	var short_b := DuelMatch.team_short(DuelMatch.TEAM_B, map_id)
	var phase: String = state["phase"]
	var score: Array = state["score"]
	var target_win := int(state.get("win_score", DuelMatch.WIN_SCORE))
	var winner := int(state.get("winner", -1))
	var players: Dictionary = state.get("players", {})
	var bomb: Dictionary = state.get("bomb", {})
	var bstate: String = bomb.get("state", "none")
	var me: Dictionary = players.get(local_peer_id, {})
	var my_team := int(me.get("team", DuelMatch.TEAM_SPEC))
	var my_alive := bool(me.get("alive", false))
	var my_hp := int(me.get("hp", 0))

	if my_team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B]:
		_health.update(my_hp, DuelMatch.MAX_HP, not my_alive)
	else:
		_health.hide()
	_update_team_combat_feedback(state, local_peer_id, my_team, my_hp, my_alive)

	# Count first. Sorting is only needed when a room or board field changes.
	var list_a: Array[Dictionary] = []
	var list_b: Array[Dictionary] = []
	var list_spec: Array[Dictionary] = []
	var alive_a := 0
	var alive_b := 0
	for entry: Dictionary in players.values():
		var team := int(entry["team"])
		if team == DuelMatch.TEAM_A:
			list_a.append(entry)
			if bool(entry["alive"]):
				alive_a += 1
		elif team == DuelMatch.TEAM_B:
			list_b.append(entry)
			if bool(entry["alive"]):
				alive_b += 1
		else:
			list_spec.append(entry)

	# Top HUD score banner (with Dust2 Bomb clock / C4 alert!).
	_round_label.add_theme_color_override("font_color", Readouts.HINT)
	if phase == "waiting":
		_round_label.text = "%s   ·   热身选边   ·   先赢 %d 回合" % [arena_label, target_win]
		_score_line.set_sides("%s  %d人" % [label_a, list_a.size()], "%d人  %s" % [list_b.size(), label_b])
	else:
		if is_bomb and bstate == "planted":
			var fuse_s := ceili(float(int(bomb.get("fuse_ticks", 0))) / 128.0)
			_round_label.text = "⚠ C4 已安放在 %s 点   ·   引爆倒计时 %d 秒" % [str(bomb.get("site", "A")), fuse_s]
			_round_label.add_theme_color_override("font_color", Color("#ff8a6b"))
		elif is_bomb and phase == "live":
			var clk := DuelMatch.format_clock(int(bomb.get("round_ticks", 0)))
			_round_label.text = "%s   ·   第 %d 回合   ·   剩余 %s" % [arena_label, int(state["round"]), clk]
		else:
			_round_label.text = "%s   ·   第 %d 回合   ·   先赢 %d 回合" % [arena_label, int(state["round"]), target_win]
		_score_line.set_sides("%s   %d/%d" % [short_a, alive_a, list_a.size()],
			"%d/%d   %s" % [alive_b, list_b.size(), short_b], int(score[0]), int(score[1]))

	var result := ""
	if phase == "waiting":
		if list_a.size() >= 1 and list_b.size() >= 1:
			result = "热身中 · 按 M 换边 · 按 Esc 点击开始对局" if is_host else "热身中 · 按 M 换边 · 等待房主开始对局"
		else:
			result = "等待选边或加 Bot 补位 · 需双方至少各有 1 人（按 M 选边）"
	elif phase == "freeze":
		result = "准备阶段 · %d 秒后开局" % int(state["remaining"])
	elif phase == "live":
		if my_team == DuelMatch.TEAM_SPEC:
			result = "观战模式 · 按 M 选择阵营加入对战"
		elif is_bomb and bstate == "planted" and alive_a == 0 and alive_b > 0:
			result = "T 阵营已全灭 · CT 必须拆除 %s 点 C4！" % str(bomb.get("site", "A"))
		elif is_bomb and bstate == "carried" and int(bomb.get("carrier_id", 0)) == local_peer_id:
			result = "你携带 C4 · 前往 A/B 包点按住 E 安放"
	elif phase == "intermission":
		var reason: String = bomb.get("win_reason", "elim")
		if winner < 0:
			result = "本回合平局"
		elif reason == "exploded":
			result = "C4 引爆 · T 阵营获胜"
		elif reason == "defused":
			result = "C4 已拆除 · CT 阵营获胜"
		elif reason == "time":
			result = "时间耗尽 · CT 阵营获胜"
		else:
			var win_name := DuelMatch.team_label(winner, map_id)
			var prefix := "我方 · " if winner == my_team else ""
			result = "%s%s 获胜" % [prefix, win_name]
		result += "   ·   %d 秒后开局" % int(state["remaining"])
	elif phase == "finished":
		var win_name := DuelMatch.team_label(winner, map_id) if winner >= 0 else "平局"
		var suffix := "   ·   Esc 打开房间重赛" if is_host else "   ·   等待房主重赛"
		result = "%s 赢得本局（%d — %d）%s" % [win_name, int(score[0]), int(score[1]), suffix]
	_round_result.text = result
	_round_result.visible = not result.is_empty()

	# The host's C4 clock can change every snapshot. Refresh it above, but
	# leave the room controls, team selector and Tab alone on clock-only ticks.
	var roster := [local_peer_id, is_host, map_id, gmode, phase, state["round"], target_win, winner,
		score[0], score[1], state.get("bot_diff", 1), players]
	if _roster_stamp == roster:
		return
	_roster_stamp = roster.duplicate(true)

	# Keep humans first on the Esc and M rosters regardless of Tab rank.
	for side: Array in [list_a, list_b, list_spec]:
		side.sort_custom(_Scoreboard.roster_order)
	var roster_a_text := _format_roster(list_a, local_peer_id, phase != "waiting")
	var roster_b_text := _format_roster(list_b, local_peer_id, phase != "waiting")
	_team_a_header.text = "%s（%d 人）" % [label_a, list_a.size()]
	_team_b_header.text = "%s（%d 人）" % [label_b, list_b.size()]
	_team_a_roster.text = roster_a_text
	_team_b_roster.text = roster_b_text
	join_team_a_btn.text = ("已在 " + label_a) if my_team == DuelMatch.TEAM_A else ("加入 " + label_a)
	join_team_b_btn.text = ("已在 " + label_b) if my_team == DuelMatch.TEAM_B else ("加入 " + label_b)
	join_team_a_btn.disabled = my_team == DuelMatch.TEAM_A
	join_team_b_btn.disabled = my_team == DuelMatch.TEAM_B

	var spec_names := PackedStringArray()
	for entry in list_spec:
		var tag := str(entry["name"])
		if int(entry["id"]) == local_peer_id:
			tag += "(我)"
		spec_names.append(tag)
	_spec_roster.text = "观战 / 未选边（%d）：%s" % [list_spec.size(), "、".join(spec_names) if not spec_names.is_empty() else "无"]
	join_spec_btn.text = "正在观战" if my_team == DuelMatch.TEAM_SPEC else "进入观战"
	join_spec_btn.disabled = my_team == DuelMatch.TEAM_SPEC

	# Sync M quick-select modal.
	_modal_subtitle.text = "%s · 不固定人数，自由选边 · 快捷键 1 / 2 / 3 · Esc / M 关闭" % arena_label
	_modal_a_header.text = "%s（%d 人）" % [label_a, list_a.size()]
	_modal_b_header.text = "%s（%d 人）" % [label_b, list_b.size()]
	_modal_a_roster.text = roster_a_text
	_modal_b_roster.text = roster_b_text
	_modal_a_btn.text = ("已在 " + label_a) if my_team == DuelMatch.TEAM_A else ("1 · 加入 " + label_a)
	_modal_b_btn.text = ("已在 " + label_b) if my_team == DuelMatch.TEAM_B else ("2 · 加入 " + label_b)
	_modal_spec_btn.text = "正在观战" if my_team == DuelMatch.TEAM_SPEC else "3 · 进入观战"
	_modal_a_btn.disabled = my_team == DuelMatch.TEAM_A
	_modal_b_btn.disabled = my_team == DuelMatch.TEAM_B
	_modal_spec_btn.disabled = my_team == DuelMatch.TEAM_SPEC

	# Sync Host room controls & Bot-fill buttons.
	_syncing_room_opts = true
	_room_map_opt.select(1 if map_id == "DUST2" else 0)
	_room_mode_opt.visible = map_id == "DUST2"
	_room_mode_opt.select(1 if is_bomb else 0)
	_room_bot_diff.select(clampi(int(state.get("bot_diff", 1)), 0, 2))
	var win_idx := DuelMatch.VALID_WIN_SCORES.find(target_win)
	if win_idx >= 0:
		_room_win_opt.select(win_idx)
		_win_score_opt.select(win_idx)
	_syncing_room_opts = false
	_host_room_controls.visible = is_host and phase in ["waiting", "finished"]
	_host_bot_row.visible = is_host
	add_bot_a_btn.text = "+%s" % short_a
	rem_bot_a_btn.text = "-%s" % short_a
	add_bot_b_btn.text = "+%s" % short_b
	rem_bot_b_btn.text = "-%s" % short_b
	var total_players := players.size()
	var bots_a := 0
	var bots_b := 0
	for entry: Dictionary in players.values():
		if bool(entry.get("is_bot", false)):
			if int(entry["team"]) == DuelMatch.TEAM_A:
				bots_a += 1
			elif int(entry["team"]) == DuelMatch.TEAM_B:
				bots_b += 1
	add_bot_a_btn.disabled = total_players >= TrialLink.MAX_PLAYERS
	add_bot_b_btn.disabled = total_players >= TrialLink.MAX_PLAYERS
	rem_bot_a_btn.disabled = bots_a == 0
	rem_bot_b_btn.disabled = bots_b == 0
	clear_bots_btn.disabled = (bots_a + bots_b) == 0
	fill_5v5_btn.disabled = (list_a.size() >= 5 and list_b.size() >= 5) or total_players >= TrialLink.MAX_PLAYERS
	var can_start := list_a.size() >= 1 and list_b.size() >= 1
	_start_match_button.visible = is_host and phase == "waiting"
	_start_match_button.disabled = not can_start
	_start_match_button.text = ("开始对局（%d vs %d）" % [list_a.size(), list_b.size()]) if can_start else "开始对局（需双方有人）"
	_rematch_button.visible = is_host and phase == "finished" and can_start
	_warmup_button.visible = is_host and phase != "waiting"
	_room_result.visible = phase == "finished"
	if phase == "finished":
		var win_name := DuelMatch.team_label(winner, map_id) if winner >= 0 else "平局"
		_room_result.text = "%s 获胜   ·   %d — %d" % [win_name, int(score[0]), int(score[1])]
		if not is_host:
			_room_result.text += "   ·   可自由换边，等待房主重赛"
	if phase == "waiting":
		_play_button.text = "进入热身" if my_team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] else "观战地图"
	else:
		_play_button.text = "返回对战" if my_team in [DuelMatch.TEAM_A, DuelMatch.TEAM_B] else "返回观战"

	# Build the ranked presentation only while Tab is held. The room and M
	# lists above keep their human-first order even when a player changes rank.
	_sb_pending = {"state": state, "id": local_peer_id, "lists": [list_a, list_b, list_spec]}
	if _scoreboard.visible:
		_refresh_scoreboard()


func _format_roster(entries: Array[Dictionary], local_peer_id: int, show_kd: bool) -> String:
	if entries.is_empty():
		return "暂无玩家"
	var lines := PackedStringArray()
	for entry in entries:
		var label := str(entry["name"])
		if int(entry["id"]) == TrialLink.HOST_ID:
			label += " [房主]"
		if int(entry["id"]) == local_peer_id:
			label += " (我)"
		if show_kd:
			label += "  %d/%d" % [int(entry["kills"]), int(entry["deaths"])]
		lines.append(label)
	return "\n".join(lines)


static func _weapon_name(slot: int) -> String:
	match slot:
		TrialFighter.PISTOL: return "USP-S"
		TrialFighter.RIFLE: return "AK-47"
		TrialFighter.KNIFE: return "刀"
		TrialFighter.AWP: return "AWP"
		TrialFighter.M4A1S: return "M4A1-S"
		_: return "武器"


func _update_team_combat_feedback(state: Dictionary, peer_id: int, team: int, health: int, alive: bool) -> void:
	var phase: String = state["phase"]
	var epoch: int = int(state["epoch"])
	var new_round := _combat_epoch != epoch
	# A live switch to another team or to spectator sets HP to zero without a hit.
	if new_round or peer_id != _combat_peer_id or team != _combat_team:
		_damage_time = 0.0
		_damage_edge.hide()
		if new_round and phase in ["freeze", "waiting"]:
			_team_kill_entries.clear()
			_killfeed.hide()
			_kill_label.text = ""
	elif phase in ["live", "waiting"] and health < _combat_health and (_combat_health > 0):
		_damage_time = DAMAGE_FLASH_SECONDS
		_damage_edge.modulate.a = 1.0
		_damage_edge.show()
		set_process(true)
	var kills: Array = state.get("kills", [])
	var added := false
	for kill: Dictionary in kills:
		var seq := int(kill.get("seq", 0))
		if seq > _team_kill_seq:
			_team_kill_seq = seq
			var weapon := _weapon_name(int(kill.get("weapon", 0)))
			if int(kill.get("hitgroup", 0)) == TrialFighter.HIT_HEAD:
				weapon += " · 爆头"
			var line := "%s  [%s]  %s" % [str(kill.get("attacker_name", "玩家")), weapon, str(kill.get("victim_name", "玩家"))]
			_team_kill_entries.append({"text": line, "ttl": TEAM_KILLFEED_SECONDS})
			while _team_kill_entries.size() > 5:
				_team_kill_entries.pop_front()
			added = true
	if added:
		_refresh_team_killfeed()
		set_process(true)
	_combat_epoch = epoch
	_combat_health = health if alive else 0
	_combat_peer_id = peer_id
	_combat_team = team


func _refresh_team_killfeed() -> void:
	if _team_kill_entries.is_empty():
		_killfeed.hide()
		_kill_label.text = ""
		return
	var lines := PackedStringArray()
	for entry in _team_kill_entries:
		lines.append(entry["text"])
	_kill_label.text = "\n".join(lines)
	_killfeed.show()


func _update_combat_feedback(state: Dictionary, local_slot: int, health: int) -> void:
	var phase: String = state["phase"]
	var epoch: int = state["epoch"]
	var new_round := _combat_epoch != epoch
	if new_round:
		_clear_combat_feedback()
	elif phase != "freeze" and health < _combat_health:
		_damage_time = DAMAGE_FLASH_SECONDS
		_damage_edge.modulate.a = 1.0
		_damage_edge.show()
		set_process(true)
	var kills: Array = state.get("kills", [])
	if not kills.is_empty() and (new_round or _kill_label.text.is_empty()):
		var lines := PackedStringArray()
		for kill: Dictionary in kills:
			var own: bool = kill["slot"] == local_slot
			var weapon := _weapon_name(int(kill["weapon"]))
			if kill["hitgroup"] == TrialFighter.HIT_HEAD:
				weapon += " · 爆头"
			lines.append("%s  [%s]  %s" % ["我方" if own else "对手", weapon, "对手" if own else "我方"])
		_kill_label.text = "\n".join(lines)
		_kill_time = KILLFEED_SECONDS
		_killfeed.show()
		set_process(true)
	_combat_epoch = epoch
	_combat_health = health


func _clear_combat_feedback() -> void:
	_combat_epoch = -1
	_combat_health = 0
	_combat_peer_id = 0
	_combat_team = DuelMatch.TEAM_SPEC
	_damage_time = 0.0
	_kill_time = 0.0
	_team_kill_seq = 0
	_team_kill_entries.clear()
	_damage_edge.hide()
	_killfeed.hide()
	_kill_label.text = ""
	set_process(false)


func _process(delta: float) -> void:
	if _damage_time > 0.0:
		_damage_time = maxf(0.0, _damage_time - delta)
		_damage_edge.modulate.a = smoothstep(0.0, DAMAGE_FLASH_SECONDS, _damage_time)
		_damage_edge.visible = _damage_time > 0.0
	if _flash_full > 0.0 or _flash_fade > 0.0:
		if _flash_full > 0.0:
			_flash_full = maxf(0.0, _flash_full - delta)
			_flash_overlay.color.a = 1.0
		else:
			_flash_fade = maxf(0.0, _flash_fade - delta)
			_flash_overlay.color.a = smoothstep(0.0, _flash_fade_max, _flash_fade)
		_flash_overlay.visible = _flash_full > 0.0 or _flash_fade > 0.0
	if _kill_time > 0.0:
		_kill_time = maxf(0.0, _kill_time - delta)
		_killfeed.visible = _kill_time > 0.0
	if not _team_kill_entries.is_empty():
		var expired := false
		for i in range(_team_kill_entries.size() - 1, -1, -1):
			_team_kill_entries[i]["ttl"] = float(_team_kill_entries[i]["ttl"]) - delta
			if float(_team_kill_entries[i]["ttl"]) <= 0.0:
				_team_kill_entries.remove_at(i)
				expired = true
		if expired:
			_refresh_team_killfeed()
	if _damage_time == 0.0 and _flash_full == 0.0 and _flash_fade == 0.0 and _kill_time == 0.0 and _team_kill_entries.is_empty():
		set_process(false)


func _build_crosshair_page() -> void:
	_crosshair_page.custom_minimum_size.x = 460
	var preview_panel := _panel(_crosshair_page, Color("#37474b"), Color("#53696a"), 12, 6)
	var preview_body := VBoxContainer.new()
	preview_panel.add_child(preview_body)
	var preview_header := HBoxContainer.new()
	preview_body.add_child(preview_header)
	preview_header.add_child(_label("准星预览", 15, PAPER))
	_spacer(preview_header)
	var movement := CheckButton.new()
	movement.text = "模拟移动"
	preview_header.add_child(movement)
	_preview = Reticle.new()
	_preview.custom_minimum_size.y = 124
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_body.add_child(_preview)
	movement.toggled.connect(func(moving: bool) -> void:
		_preview.set_feedback(2.0 if moving else 0.0, false, false))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 15)
	grid.add_theme_constant_override("v_separation", 6)
	_crosshair_page.add_child(grid)
	grid.add_child(_label("准星形状", 15, PAPER))
	_shape = OptionButton.new()
	for title in ["十字", "T 形", "圆点"]:
		_shape.add_item(title)
	_shape.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_shape)
	_shape.item_selected.connect(func(_index: int) -> void: _update_preview())
	grid.add_child(_label("准星颜色", 15, PAPER))
	_color = ColorPickerButton.new()
	_color.edit_alpha = false
	_color.custom_minimum_size.y = 28
	grid.add_child(_color)
	_color.color_changed.connect(func(_value: Color) -> void: _update_preview())
	_length = _dimension(grid, "线长", Reticle.LENGTH_MIN, Reticle.LENGTH_MAX)
	_gap = _dimension(grid, "单侧间距", Reticle.GAP_MIN, Reticle.GAP_MAX)
	_thickness = _dimension(grid, "粗细", Reticle.THICKNESS_MIN, Reticle.THICKNESS_MAX)
	var flags := HBoxContainer.new()
	_crosshair_page.add_child(flags)
	_dot = _style_toggle(flags, "中心点")
	_outline = _style_toggle(flags, "描边")
	_dynamic = _style_toggle(flags, "动态散布")
	var defaults_row := HBoxContainer.new()
	_crosshair_page.add_child(defaults_row)
	defaults_row.add_child(_label("尺寸以 960p 像素计", 13, MUTED))
	_spacer(defaults_row)
	_button(defaults_row, "CS2 静态准星", func() -> void: _load_style(Reticle.CS2_STATIC))
	_button(defaults_row, "恢复默认准星", func() -> void: _load_style(Reticle.DEFAULTS))
	_load_style(Reticle.DEFAULTS)


func _dimension(parent: Container, title: String, minimum: int, maximum: int) -> HSlider:
	parent.add_child(_label(title, 15, PAPER))
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var reading := _label(str(int(slider.value)), 15, PAPER)
	reading.custom_minimum_size.x = 28
	reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(reading)
	slider.value_changed.connect(func(value: float) -> void:
		reading.text = str(int(value))
		_update_preview())
	return slider


func _style_toggle(parent: Container, title: String) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = title
	parent.add_child(toggle)
	toggle.toggled.connect(func(_pressed: bool) -> void: _update_preview())
	return toggle


func _load_style(raw: Variant) -> void:
	var style := Reticle.normalize(raw)
	_loading_style = true
	_shape.select(style["shape"])
	_color.color = style["color"]
	_length.value = style["length"]
	_gap.value = style["gap"]
	_thickness.value = style["thickness"]
	_dot.set_pressed_no_signal(style["dot"])
	_outline.set_pressed_no_signal(style["outline"])
	_dynamic.set_pressed_no_signal(style["dynamic"])
	_loading_style = false
	_update_preview()


func _edited_style() -> Dictionary:
	return Reticle.normalize({"shape": _shape.selected, "color": _color.color,
		"length": int(_length.value), "gap": int(_gap.value), "thickness": int(_thickness.value),
		"dot": _dot.button_pressed, "outline": _outline.button_pressed, "dynamic": _dynamic.button_pressed})


func _update_preview() -> void:
	if _loading_style:
		return
	var has_lines := _shape.selected != Reticle.Shape.DOT
	_length.editable = has_lines
	_gap.editable = has_lines
	_dot.disabled = not has_lines
	_dynamic.disabled = not has_lines
	_preview.apply_style(_edited_style())


func dismiss_crosshair_popup() -> bool:
	for button in [practice_map, dust2_spot, duel_map, duel_mode, _win_score_opt, _room_map_opt, _room_mode_opt, _room_win_opt, _room_bot_diff, bot_difficulty, _interface_list, _radar_opt, _primary_opt, _color, _shape]:
		if button != null and button.get_popup().visible:
			button.get_popup().hide()
			return true
	return false


func _edit(parent: Container, title: String, initial: String) -> LineEdit:
	parent.add_child(_label(title, 15, PAPER))
	var field := LineEdit.new()
	field.text = initial
	field.custom_minimum_size.x = 180.0
	field.max_length = 12
	field.text_submitted.connect(func(_entered: String) -> void: _apply_and_resume())
	parent.add_child(field)
	return field


func _button(parent: Container, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


static func is_four_three(size: Vector2i) -> bool:
	return size != Vector2i.ZERO and size.x * 3 == size.y * 4


func _resolution_selected(index: int) -> void:
	var size: Vector2i = RESOLUTIONS[index]
	if size == Vector2i.ZERO:
		return
	if is_four_three(size):
		if _preset.selected == 0:
			_preset.select(1)
	else:
		_preset.select(0)


func _view_selected(index: int) -> void:
	var current: Vector2i = RESOLUTIONS[_resolution.selected]
	if current == Vector2i.ZERO or is_four_three(current) == (index != 0):
		return
	var best := -1
	var distance := 2147483647
	for i in range(1, RESOLUTIONS.size()):
		var choice: Vector2i = RESOLUTIONS[i]
		if is_four_three(choice) != (index != 0):
			continue
		var difference := absi(choice.y - current.y)
		if difference < distance:
			distance = difference
			best = i
	_resolution.select(best)


func load_values(settings: Dictionary) -> void:
	_settings_error.hide()
	_load_style(settings.get("crosshair", Reticle.DEFAULTS))
	crosshair.apply_style(_edited_style())
	_sense.text = str(settings["sensitivity"])
	_axis_x.text = str(settings["axis_x"])
	_axis_y.text = str(settings["axis_y"])
	_nickname.text = str(settings.get("nickname", ""))
	_preset.select(int(settings["view"]))
	_resolution.select(maxi(0, RESOLUTIONS.find(settings["resolution"])))
	_fullscreen.button_pressed = settings["fullscreen"]
	var limit_index := CAPS.find(settings["cap"])
	_cap.select(CAPS.size() - 1 if limit_index < 0 else limit_index)
	_custom_cap.visible = limit_index < 0
	if limit_index < 0:
		_custom_cap.text = str(settings["cap"])
	_sync.button_pressed = settings["vsync"]
	_sound.value = settings["volume"]
	if _radar_opt != null:
		_radar_opt.select(clampi(int(settings.get("radar", 0)), 0, 2))
	if _primary_opt != null:
		_primary_opt.select(clampi(int(settings.get("primary", 0)), 0, 2))


func _apply_and_resume() -> void:
	if _apply_edits():
		resumed.emit()


func _apply_edits() -> bool:
	var fields := [_sense, _axis_x, _axis_y]
	for field in fields:
		if not field.text.is_valid_float() or float(field.text) <= 0.0 or float(field.text) > 50.0:
			_select_page(Page.GENERAL)
			_settings_error.text = "灵敏度和轴向倍率请输入大于 0 且不超过 50 的数字。"
			_settings_error.show()
			return false
	if CAPS[_cap.selected] == -1 and (not _custom_cap.text.is_valid_int() or int(_custom_cap.text) < 30 or int(_custom_cap.text) > 2000):
		_select_page(Page.GENERAL)
		_settings_error.text = "自定义帧率请输入 30 到 2000 之间的整数。"
		_settings_error.show()
		return false
	_settings_error.hide()
	applied.emit({"sensitivity": float(_sense.text), "axis_x": float(_axis_x.text),
		"axis_y": float(_axis_y.text), "nickname": player_name(), "view": _preset.selected,
		"resolution": RESOLUTIONS[_resolution.selected], "fullscreen": _fullscreen.button_pressed,
		"cap": int(_custom_cap.text) if CAPS[_cap.selected] == -1 else CAPS[_cap.selected],
		"vsync": _sync.button_pressed, "volume": int(_sound.value),
		"radar": _radar_opt.selected if _radar_opt != null else 0,
		"primary": _primary_opt.selected if _primary_opt != null else 0,
		"crosshair": _edited_style()})
	return true


func show_menu(visible_menu: bool) -> void:
	if visible_menu:
		set_team_modal_open(false)
		set_weapon_modal_open(false)
		_scoreboard.hide()
		_scope_mask.hide()
		_scope_reticle.update_scope(0, 0.0)
		if _room_active or _bot_active:
			_select_page(Page.DUEL)
	_center.visible = visible_menu
	_veil.visible = visible_menu
	_refresh_crosshair_visibility()
	hit_label.visible = not visible_menu


func connection_status(message: String) -> void:
	status_label.text = message
	_connection.text = message
