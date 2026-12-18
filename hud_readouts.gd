extends RefCounted
## In-match instruments. All dimensions are in TrialHUD's 720p design space.
## CanvasItem caches these drawing commands until a value or layout changes.

const LIME := Color("#cdff7a")
const ALERT := Color("#ff906d")
const AMBER := Color("#ffca7d")
const ICE := Color("#92e3f3")
const WHITE := Color("#f5f9f7")
const HINT := Color("#b9cdcf")


static func make_theme() -> Theme:
	var ui := Theme.new()
	var body := SystemFont.new()
	body.font_names = PackedStringArray(["Microsoft YaHei UI", "Segoe UI", "Noto Sans CJK SC"])
	body.oversampling = 2.0
	ui.default_font = body
	ui.default_font_size = 16
	var figures := SystemFont.new()
	figures.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Noto Sans"])
	figures.font_weight = 650
	figures.oversampling = 2.0
	figures.fallbacks = [body]
	ui.set_font("figures", "Control", figures)
	return ui


class SidePanel extends PanelContainer:
	var right := false

	func _init(faces_left: bool) -> void:
		right = faces_left
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var padding := StyleBoxEmpty.new()
		padding.content_margin_left = 12
		padding.content_margin_right = 12
		padding.content_margin_top = 5
		padding.content_margin_bottom = 5
		add_theme_stylebox_override("panel", padding)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if right:
			draw_set_transform(Vector2(w, 0), 0.0, Vector2(-1, 1))
		var near_edge := Color("#0b181ef5")
		var far_edge := Color("#10222acf")
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w + 8, 0), Vector2(w - 4, h), Vector2(0, h)]),
			PackedColorArray([near_edge, far_edge, far_edge, near_edge]))
		draw_rect(Rect2(0, 0, 3, h), LIME)


class Instrument extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func face(numeric: bool = false) -> Font:
		return get_theme_font("figures" if numeric else "font", "Control")

	func width_of(value: String, px: int, numeric: bool = false) -> float:
		return ceilf(face(numeric).get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)

	func write(value: String, x: float, mid_y: float, px: int, tint: Color, numeric: bool = false) -> void:
		var font := face(numeric)
		var y := mid_y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
		draw_string(font, Vector2(roundf(x), roundf(y)), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

	func number(value: String, mid_x: float, mid_y: float, px: int, tint: Color) -> void:
		write(value, mid_x - width_of(value, px, true) * 0.5, mid_y, px, tint, true)


class Meter extends Instrument:
	var health := false
	var remaining := -1
	var capacity := 0
	var eliminated := false

	func _init(is_health: bool) -> void:
		health = is_health
		custom_minimum_size = Vector2(90, 52)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hide()

	func update(current: int, maximum: int, dead: bool = false) -> void:
		visible = maximum > 0
		if remaining == current and capacity == maximum and eliminated == dead:
			return
		remaining = current
		capacity = maximum
		eliminated = dead
		if health:
			accessibility_name = "已阵亡（观战中）" if dead else "生命 %d" % current
		else:
			accessibility_name = "弹药 %d / %d" % [current, maximum]
		queue_redraw()

	func _draw() -> void:
		if capacity <= 0:
			return
		if eliminated:
			write("已阵亡", 14, 14, 19, ALERT)
			write("观战中", 24, 37, 14, HINT)
			return
		var fraction := clampf(float(remaining) / capacity, 0.0, 1.0)
		var tint := ALERT if fraction <= (0.30 if health else 0.20) else LIME
		var segments := 10 if health else capacity
		var step := size.x / segments
		for i in segments:
			var rect := Rect2(i * step, 43, step - 1, 5)
			var fill := clampf(fraction * segments - i, 0.0, 1.0)
			if fill < 1.0:
				draw_rect(rect, Color("#415058"))
			if fill > 0.0:
				rect.size.x *= fill
				draw_rect(rect, tint)
		if health:
			draw_rect(Rect2(0, 17, 19, 6), tint)
			draw_rect(Rect2(6.5, 10.5, 6, 19), tint)
			number(str(remaining), 54, 20, 34, WHITE if tint == LIME else tint)
		else:
			draw_line(Vector2(48, 32), Vector2(55, 12), Color("#819294"), 2.0, true)
			number("%02d" % remaining, 21, 20, 36, tint)
			number("%02d" % capacity, 74, 24, 20, HINT)


class WeaponName extends Instrument:
	var text := ""
	var _name := ""
	var _extra := ""
	var _item := -1
	var _title_px := 17
	var _detail_px := 14

	func fit(compact: bool) -> void:
		_title_px = 16 if compact else 17
		_detail_px = 13 if compact else 14
		_size_heading()

	func show_item(summary: String, item: int, title: String, detail: String) -> void:
		text = summary
		accessibility_name = summary
		_item = item
		_name = title
		_extra = detail
		_size_heading()

	func _size_heading() -> void:
		var w := width_of(_name, _title_px) + _icon_width()
		if not _extra.is_empty():
			w += 8.0 + width_of(_extra, _detail_px)
		custom_minimum_size = Vector2(w, 25)
		queue_redraw()

	func _icon_width() -> float:
		match _item:
			TrialFighter.RIFLE, TrialFighter.M4A1S, TrialFighter.AWP: return 62.0
			TrialFighter.PISTOL, TrialFighter.KNIFE: return 49.0
			TrialFighter.SMOKE, TrialFighter.FLASH, TrialFighter.C4: return 31.0
			_: return 0.0

	func _draw() -> void:
		var y := size.y * 0.5
		var x := size.x - custom_minimum_size.x
		var gun := TrialFighter.is_gun(_item)
		if _icon_width() > 0:
			draw_set_transform(Vector2(x, y - 10))
			_draw_profile()
			draw_set_transform_matrix(Transform2D.IDENTITY)
			x += _icon_width()
		write(_name, x, y, _title_px, WHITE)
		if not _extra.is_empty():
			write(_extra, x + width_of(_name, _title_px) + 8, y, _detail_px, AMBER if gun else LIME)

	# Original side profiles, muzzle to the left. The sight, magazine and
	# stock distinguish the rifles even when the UI is scaled down.
	func _draw_profile() -> void:
		match _item:
			TrialFighter.RIFLE:
				draw_rect(Rect2(0, 7, 16, 2), LIME)
				draw_line(Vector2(5, 8), Vector2(5, 4), LIME, 2)
				draw_colored_polygon(PackedVector2Array([Vector2(12, 6), Vector2(20, 6), Vector2(23, 4), Vector2(36, 4),
					Vector2(37, 6), Vector2(53, 7), Vector2(53, 14), Vector2(42, 10), Vector2(35, 10), Vector2(37, 16),
					Vector2(33, 16), Vector2(31, 10), Vector2(26, 10), Vector2(24, 15), Vector2(20, 19),
					Vector2(16, 16), Vector2(20, 13), Vector2(21, 10), Vector2(12, 10)]), LIME)
			TrialFighter.AWP:
				draw_rect(Rect2(0, 8, 24, 2), LIME)
				draw_rect(Rect2(21, 2, 16, 3), LIME)
				draw_rect(Rect2(19, 1, 4, 5), LIME)
				draw_rect(Rect2(27, 4, 5, 4), LIME)
				draw_colored_polygon(PackedVector2Array([Vector2(14, 10), Vector2(24, 7), Vector2(53, 7), Vector2(53, 15),
					Vector2(40, 13), Vector2(38, 11), Vector2(35, 11), Vector2(34, 17), Vector2(30, 17), Vector2(31, 12),
					Vector2(28, 12), Vector2(28, 16), Vector2(23, 16), Vector2(23, 12), Vector2(14, 12)]), LIME)
			TrialFighter.M4A1S:
				draw_rect(Rect2(0, 6, 18, 3), LIME)
				draw_rect(Rect2(28, 1, 10, 2), LIME)
				draw_rect(Rect2(29, 3, 2, 3), LIME)
				draw_rect(Rect2(35, 3, 2, 3), LIME)
				draw_colored_polygon(PackedVector2Array([Vector2(15, 5), Vector2(37, 5), Vector2(37, 6), Vector2(53, 6),
					Vector2(53, 14), Vector2(43, 11), Vector2(43, 9), Vector2(36, 9), Vector2(38, 16),
					Vector2(34, 16), Vector2(32, 11), Vector2(29, 11), Vector2(27, 18), Vector2(22, 17), Vector2(24, 10), Vector2(15, 10)]), LIME)
			TrialFighter.PISTOL:
				draw_rect(Rect2(0, 4, 20, 4), LIME)
				draw_colored_polygon(PackedVector2Array([Vector2(18, 3), Vector2(40, 3), Vector2(39, 9), Vector2(42, 18),
					Vector2(35, 18), Vector2(32, 9), Vector2(18, 9)]), LIME)
				draw_rect(Rect2(26, 8, 8, 5), LIME, false, 1.3)
			TrialFighter.KNIFE:
				draw_colored_polygon(PackedVector2Array([Vector2(0, 17), Vector2(5, 8), Vector2(14, 4), Vector2(34, 4),
					Vector2(34, 10), Vector2(14, 9), Vector2(7, 11)]), LIME)
				draw_arc(Vector2(36, 7), 4, 0, TAU, 18, LIME, 2.0, true)
			TrialFighter.SMOKE, TrialFighter.FLASH:
				draw_line(Vector2(4, 2), Vector2(15, 2), LIME, 2.0)
				draw_line(Vector2(15, 2), Vector2(20, 10), LIME, 2.0)
				draw_rect(Rect2(4, 5, 11, 14), LIME)
				if _item == TrialFighter.SMOKE:
					draw_rect(Rect2(4, 9, 11, 4), Color("#3c524f"))
				else:
					for y in [7, 11, 15]:
						draw_rect(Rect2(6, y, 2, 2), Color("#3c524f"))
						draw_rect(Rect2(11, y, 2, 2), Color("#3c524f"))
			TrialFighter.C4:
				draw_rect(Rect2(1, 3, 21, 15), LIME)
				draw_rect(Rect2(5, 6, 13, 5), Color("#3c524f"))
				draw_line(Vector2(6, 14), Vector2(17, 14), Color("#3c524f"), 2.0)


class Score extends Instrument:
	var _left := ""
	var _right := ""
	var _a := -1
	var _b := -1
	var _reversed := false

	func _init() -> void:
		custom_minimum_size = Vector2(272, 34)

	func set_sides(left: String, right: String, a: int = -1, b: int = -1, reversed: bool = false) -> void:
		if _left == left and _right == right and _a == a and _b == b and _reversed == reversed:
			return
		_reversed = reversed
		_left = left
		_right = right
		_a = a
		_b = b
		var center := "热身" if a < 0 else "%d 比 %d" % [a, b]
		accessibility_name = "%s  %s  %s" % [left, center, right]
		queue_redraw()

	func _draw() -> void:
		var mid := size.x * 0.5
		for side in [0, 1]:
			if side == 1:
				draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
			var color := AMBER if (side == 0) != _reversed else ICE
			var tint := Color(color, 0.20)
			var dim := Color(color, 0.035)
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(mid - 5, 0), Vector2(mid - 5, 34), Vector2(0, 34)]),
				PackedColorArray([tint, dim, dim, tint]))
			draw_rect(Rect2(0, 0, 3, 34), color)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		write(_left, 12, 17, 15, ICE if _reversed else AMBER)
		write(_right, size.x - width_of(_right, 15) - 12, 17, 15, AMBER if _reversed else ICE)
		if _a < 0:
			write("热身", mid - 16, 17, 16, WHITE)
		else:
			draw_line(Vector2(mid - 3, 26), Vector2(mid + 3, 8), Color("#637e82"), 1.5, true)
			number(str(_a), mid - 26, 16, 27, WHITE)
			number(str(_b), mid + 26, 16, 27, WHITE)


class KeyHints extends Instrument:
	var text := "":
		set(value):
			if text != value:
				text = value
				accessibility_name = value
				queue_redraw()

	func _init() -> void:
		custom_minimum_size.y = 25

	func _draw() -> void:
		var labels := text.split(" · ", false)
		var widths := PackedFloat32Array()
		var positions := PackedFloat32Array()
		var total := 0.0
		for pair in labels:
			var key_width := maxf(19, width_of(pair.get_slice(" ", 0), 13) + 9)
			positions.append(total)
			widths.append(key_width)
			total += key_width + width_of(pair.get_slice(" ", 1), 13) + 15
		var start := roundf((size.x - total) * 0.5) + 5
		draw_rect(Rect2(start - 10, 0, total + 10, size.y), Color("#09171ed7"))
		# Keep all keycap quads in one batch and all glyphs in the next.
		for i in labels.size():
			draw_rect(Rect2(start + positions[i], 4, widths[i], 17), Color("#d0e4e92c"))
		for i in labels.size():
			var x := start + positions[i]
			var key := labels[i].get_slice(" ", 0)
			var caption := labels[i].get_slice(" ", 1)
			var w := widths[i]
			write(key, x + (w - width_of(key, 13)) * 0.5, 12.5, 13, WHITE)
			write(caption, x + w + 4, 12.5, 13, HINT)
