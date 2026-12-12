class_name TacticalRadar
extends PanelContainer

## CS2-style tactical minimap / radar for Dust2, D/01, and Practice Range.
## Bakes crisp 256x256 2D floorplan textures once per map (zero SubViewport 3D cost)
## and renders dynamic FOV cone, teammates, fair fog-of-war spotted enemies,
## tactical smoke clouds, C4 icons, A/B site labels, and live callout text.

const Dust2 = preload("res://dust2_world.gd")
const Duel = preload("res://duel_world.gd")
const DuelMatch = preload("res://duel_match.gd")

enum { MODE_ROTATE = 0, MODE_OVERVIEW = 1, MODE_HIDDEN = 2 }

const RADAR_SIZE := 204
const TEX_SIZE := 256

const COL_BG := Color("#101b1fe8")
const COL_BORDER := Color("#4f686b")
const COL_GRID := Color(0.55, 0.72, 0.74, 0.08)
const COL_LOCAL := Color("#b9ec79")
const COL_FOV := Color(0.72, 0.92, 0.56, 0.16)
const COL_TEAM_A := Color("#f0aa4d")
const COL_TEAM_B := Color("#74cfe0")
const COL_ENEMY := Color("#ff4742")
const COL_SMOKE_FILL := Color(0.76, 0.79, 0.78, 0.56)
const COL_SMOKE_EDGE := Color(0.92, 0.94, 0.92, 0.78)
const COL_BOMB_GOLD := Color("#f5c451")
const COL_BOMB_ALERT := Color("#ff4238")
const COL_PAPER := Color("#eef3ed")
const COL_MUTED := Color("#9fb4b2")

# Per-map world square mapping: {"center": Vector2(wx, wz), "span": float, "zoom_radius": float}
const MAP_META := {
	"DUST2": {"center": Vector2(0.0, 0.508), "span": 117.856, "zoom_radius": 34.0},
	"D01": {"center": Vector2(0.0, 0.0), "span": 37.0, "zoom_radius": 20.5},
	"RANGE": {"center": Vector2(0.0, -15.0), "span": 62.0, "zoom_radius": 26.0},
}

var radar_mode := MODE_ROTATE
var map_id := "RANGE"
var callout_text := ""

var _canvas: _RadarCanvas
var _callout_label: Label
var _mode_label: Label
var _textures: Dictionary = {} # map_id -> ImageTexture (instance-owned, cleared on exit)
var _state: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(RADAR_SIZE + 8, RADAR_SIZE + 30)
	var style := StyleBoxFlat.new()
	style.bg_color = COL_BG
	style.border_color = COL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 4
	style.content_margin_bottom = 3
	add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	_canvas = _RadarCanvas.new()
	_canvas.owner_radar = self
	_canvas.custom_minimum_size = Vector2(RADAR_SIZE, RADAR_SIZE)
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_canvas)

	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 4)
	vbox.add_child(footer)

	_callout_label = Label.new()
	_callout_label.text = "靶场出生区"
	_callout_label.add_theme_font_size_override("font_size", 12)
	_callout_label.add_theme_color_override("font_color", COL_PAPER)
	_callout_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_callout_label.clip_text = true
	_callout_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_callout_label)

	_mode_label = Label.new()
	_mode_label.text = "旋转 [N]"
	_mode_label.add_theme_font_size_override("font_size", 11)
	_mode_label.add_theme_color_override("font_color", COL_MUTED)
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_mode_label)


func _exit_tree() -> void:
	_textures.clear()


func set_radar_mode(mode: int) -> void:
	radar_mode = clampi(mode, MODE_ROTATE, MODE_HIDDEN)
	visible = radar_mode != MODE_HIDDEN
	if _mode_label != null:
		_mode_label.text = "全局 [N]" if radar_mode == MODE_OVERVIEW else "旋转 [N]"
	if _canvas != null and visible:
		_canvas.queue_redraw()


func cycle_mode() -> int:
	if radar_mode == MODE_ROTATE:
		set_radar_mode(MODE_OVERVIEW)
	else:
		set_radar_mode(MODE_ROTATE)
	return radar_mode


func update_radar(payload: Dictionary) -> void:
	_state = payload
	var next_map: String = str(payload.get("map_id", "RANGE"))
	if next_map not in MAP_META:
		next_map = "RANGE"
	map_id = next_map
	callout_text = str(payload.get("callout", ""))
	if _callout_label != null and _callout_label.text != callout_text:
		_callout_label.text = callout_text
	if visible and _canvas != null:
		_canvas.queue_redraw()


func ensure_map_texture(id: String) -> ImageTexture:
	var resolved := id if id in MAP_META else "RANGE"
	if _textures.has(resolved):
		return _textures[resolved]
	var img: Image
	match resolved:
		"DUST2":
			img = _bake_dust2_image()
		"D01":
			img = _bake_d01_image()
		_:
			img = _bake_range_image()
	var tex := ImageTexture.create_from_image(img)
	_textures[resolved] = tex
	return tex


## Convert a 3D world position to radar canvas local pixels (for both rendering and QA verification).
func project_world(world_pos: Vector3, viewer_pos: Vector3, viewer_yaw: float, use_overview: bool = false, target_map: String = "") -> Vector2:
	var id := target_map if not target_map.is_empty() else map_id
	var meta: Dictionary = MAP_META.get(id, MAP_META["RANGE"])
	var half := float(RADAR_SIZE) * 0.5
	var center_px := Vector2(half, half)
	if use_overview:
		var map_center: Vector2 = meta["center"]
		var span: float = float(meta["span"])
		var px_per_m := (float(RADAR_SIZE) - 10.0) / span
		var rel := Vector2(world_pos.x - map_center.x, world_pos.z - map_center.y)
		return center_px + rel * px_per_m
	var zoom_r: float = float(meta["zoom_radius"])
	var px_per_m_rot := half / zoom_r
	var dx := world_pos.x - viewer_pos.x
	var dz := world_pos.z - viewer_pos.z
	var c := cos(viewer_yaw)
	var s := sin(viewer_yaw)
	var rx := c * dx - s * dz
	var ry := s * dx + c * dz
	return center_px + Vector2(rx, ry) * px_per_m_rot


# =============================================================================
# PROCEDURAL 2D MAP FLOORPLAN BAKING (RUNS ONCE PER MAP, < 6 ms, ZERO LEAKS)
# =============================================================================

static func _scanline_fill_source_poly(mask: PackedByteArray, poly: Array[Vector2], value: int, meta: Dictionary) -> void:
	var map_center: Vector2 = meta["center"]
	var span: float = float(meta["span"])
	var n := poly.size()
	var xs: Array[float] = []
	for py in TEX_SIZE:
		var wz := map_center.y + ((float(py) + 0.5) / float(TEX_SIZE) - 0.5) * span
		var sy := -wz / Dust2.U + Dust2.OY
		xs.clear()
		for i in n:
			var a := poly[i]
			var b := poly[(i + 1) % n]
			if (a.y > sy) != (b.y > sy):
				xs.append((b.x - a.x) * (sy - a.y) / (b.y - a.y) + a.x)
		if xs.size() < 2:
			continue
		xs.sort()
		var row := py * TEX_SIZE
		var k := 0
		while k + 1 < xs.size():
			var wx0 := (xs[k] - Dust2.OX) * Dust2.U
			var wx1 := (xs[k + 1] - Dust2.OX) * Dust2.U
			var px0 := clampi(int(ceil(((wx0 - map_center.x) / span + 0.5) * float(TEX_SIZE) - 0.5)), 0, TEX_SIZE - 1)
			var px1 := clampi(int(floor(((wx1 - map_center.x) / span + 0.5) * float(TEX_SIZE) - 0.5)), 0, TEX_SIZE - 1)
			for px in range(px0, px1 + 1):
				mask[row + px] = value
			k += 2


static func _fill_rect_world(img: Image, meta: Dictionary, min_x: float, max_x: float, min_z: float, max_z: float, col: Color, mask_check: PackedByteArray = PackedByteArray()) -> void:
	var map_center: Vector2 = meta["center"]
	var span: float = float(meta["span"])
	var x0 := clampi(int(floor(((min_x - map_center.x) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var x1 := clampi(int(ceil(((max_x - map_center.x) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var y0 := clampi(int(floor(((min_z - map_center.y) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var y1 := clampi(int(ceil(((max_z - map_center.y) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var check_mask := mask_check.size() == TEX_SIZE * TEX_SIZE
	for py in range(y0, y1 + 1):
		var row := py * TEX_SIZE
		for px in range(x0, x1 + 1):
			if check_mask and mask_check[row + px] == 0:
				continue
			img.set_pixel(px, py, col)


static func _fill_rect_source(img: Image, meta: Dictionary, sx0: float, sx1: float, sy0: float, sy1: float, col: Color, mask_check: PackedByteArray = PackedByteArray()) -> void:
	var wx0 := (sx0 - Dust2.OX) * Dust2.U
	var wx1 := (sx1 - Dust2.OX) * Dust2.U
	var wz0 := -(sy1 - Dust2.OY) * Dust2.U
	var wz1 := -(sy0 - Dust2.OY) * Dust2.U
	_fill_rect_world(img, meta, minf(wx0, wx1), maxf(wx0, wx1), minf(wz0, wz1), maxf(wz0, wz1), col, mask_check)


static func _stroke_rect_source(img: Image, meta: Dictionary, sx0: float, sx1: float, sy0: float, sy1: float, col: Color, thickness: int = 1) -> void:
	var map_center: Vector2 = meta["center"]
	var span: float = float(meta["span"])
	var wx0 := (sx0 - Dust2.OX) * Dust2.U
	var wx1 := (sx1 - Dust2.OX) * Dust2.U
	var wz0 := -(sy1 - Dust2.OY) * Dust2.U
	var wz1 := -(sy0 - Dust2.OY) * Dust2.U
	var x0 := clampi(int(round(((minf(wx0, wx1) - map_center.x) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var x1 := clampi(int(round(((maxf(wx0, wx1) - map_center.x) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var y0 := clampi(int(round(((minf(wz0, wz1) - map_center.y) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var y1 := clampi(int(round(((maxf(wz0, wz1) - map_center.y) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	for t in thickness:
		for px in range(x0, x1 + 1):
			img.set_pixel(px, clampi(y0 + t, 0, TEX_SIZE - 1), col)
			img.set_pixel(px, clampi(y1 - t, 0, TEX_SIZE - 1), col)
		for py in range(y0, y1 + 1):
			img.set_pixel(clampi(x0 + t, 0, TEX_SIZE - 1), py, col)
			img.set_pixel(clampi(x1 - t, 0, TEX_SIZE - 1), py, col)


static func _apply_wall_outline(img: Image, mask: PackedByteArray, wall_col: Color) -> void:
	# Crisp 2-pixel architectural wall outline in two fast linear passes.
	var ring1 := PackedByteArray()
	ring1.resize(TEX_SIZE * TEX_SIZE)
	for py in range(1, TEX_SIZE - 1):
		var row := py * TEX_SIZE
		for px in range(1, TEX_SIZE - 1):
			var idx := row + px
			if mask[idx] != 0:
				continue
			if (mask[idx - 1] != 0 or mask[idx + 1] != 0 or mask[idx - TEX_SIZE] != 0 or mask[idx + TEX_SIZE] != 0
					or mask[idx - TEX_SIZE - 1] != 0 or mask[idx - TEX_SIZE + 1] != 0
					or mask[idx + TEX_SIZE - 1] != 0 or mask[idx + TEX_SIZE + 1] != 0):
				ring1[idx] = 1
				img.set_pixel(px, py, wall_col)
	for py in range(1, TEX_SIZE - 1):
		var row := py * TEX_SIZE
		for px in range(1, TEX_SIZE - 1):
			var idx := row + px
			if mask[idx] != 0 or ring1[idx] != 0:
				continue
			if ring1[idx - 1] != 0 or ring1[idx + 1] != 0 or ring1[idx - TEX_SIZE] != 0 or ring1[idx + TEX_SIZE] != 0:
				img.set_pixel(px, py, wall_col)


static func _bake_dust2_image() -> Image:
	var meta: Dictionary = MAP_META["DUST2"]
	var map_center: Vector2 = meta["center"]
	var span: float = float(meta["span"])
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var mask := PackedByteArray()
	mask.resize(TEX_SIZE * TEX_SIZE)

	var islands: Array = [
		Dust2.POLY_ISLAND_B_MID,
		Dust2.POLY_ISLAND_WEST_MID,
		Dust2.POLY_ISLAND_T_CENTER,
		Dust2.POLY_ISLAND_LONG_MID,
		Dust2.POLY_ISLAND_MID_CT,
	]
	var col_floor := Color("#53666c")
	var col_high := Color("#61757c")
	var col_tunnel := Color("#39484f")
	var col_low := Color("#42535a")
	var col_wall := Color("#1c282d")

	# Fast scanline fill of Dust2 outer boundary minus all 5 architectural islands (< 15 ms).
	_scanline_fill_source_poly(mask, Dust2.POLY_OUTER, 1, meta)
	for isl: Array[Vector2] in islands:
		_scanline_fill_source_poly(mask, isl, 0, meta)
	# Carve B Wall pillar solid block between B Doors & B Window.
	var bp_x0 := clampi(int(floor((((-1345.2 - Dust2.OX) * Dust2.U - map_center.x) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var bp_x1 := clampi(int(ceil((((-1293.5 - Dust2.OX) * Dust2.U - map_center.x) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var bp_y0 := clampi(int(floor(((-(2649.4 - Dust2.OY) * Dust2.U - map_center.y) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	var bp_y1 := clampi(int(ceil(((-(2296.3 - Dust2.OY) * Dust2.U - map_center.y) / span + 0.5) * TEX_SIZE)), 0, TEX_SIZE - 1)
	for py in range(bp_y0, bp_y1 + 1):
		var row := py * TEX_SIZE
		for px in range(bp_x0, bp_x1 + 1):
			mask[row + px] = 0

	# Shade playable floor pixels by CS2 elevation / tunnel tier.
	for py in TEX_SIZE:
		var wz := map_center.y + ((float(py) + 0.5) / float(TEX_SIZE) - 0.5) * span
		var sy := -wz / Dust2.U + Dust2.OY
		var row := py * TEX_SIZE
		for px in TEX_SIZE:
			if mask[row + px] == 0:
				continue
			var wx := map_center.x + ((float(px) + 0.5) / float(TEX_SIZE) - 0.5) * span
			var sx := wx / Dust2.U + Dust2.OX
			var c := col_floor
			if (sx <= -1220.0 and sy >= 700.0 and sy <= 1790.0) or (sx >= -1220.0 and sx <= -510.0 and sy >= 1310.0 and sy <= 1545.0):
				c = col_tunnel
			elif sx >= 518.0 and sx <= 760.0 and sy >= 270.0 and sy <= 740.0:
				c = col_tunnel
			elif sx >= 1200.0 and sy <= 680.0:
				c = col_low
			elif sx >= -580.0 and sx <= 260.0 and sy >= 1520.0 and sy <= 2580.0:
				c = col_low
			elif sy <= -620.0 or (sx >= 920.0 and sy >= 2300.0) or (sx <= -1840.0 and sy >= 2420.0):
				c = col_high
			elif sx >= 268.0 and sx <= 526.0 and sy >= 1860.0 and sy <= 2680.0:
				c = col_high
			img.set_pixel(px, py, c)

	# A Short overpass bridge rails over CT Spawn.
	_fill_rect_source(img, meta, 260.0, 282.0, 2040.0, 2575.0, col_wall)
	_fill_rect_source(img, meta, 512.0, 534.0, 2040.0, 2575.0, col_wall)

	# Painted A & B Bombsite zones (exact match to Dust2World.bomb_site_at!).
	var col_site_fill := Color("#8a3c38")
	var col_site_edge := Color("#e05a4d")
	_fill_rect_source(img, meta, 955.0, 1260.0, 2415.0, 2630.0, col_site_fill, mask)
	_fill_rect_source(img, meta, 1020.0, 1260.0, 2315.0, 2430.0, col_site_fill, mask)
	_stroke_rect_source(img, meta, 955.0, 1260.0, 2415.0, 2630.0, col_site_edge, 1)
	_stroke_rect_source(img, meta, 1020.0, 1260.0, 2315.0, 2430.0, col_site_edge, 1)

	_fill_rect_source(img, meta, -1732.0, -1345.0, 2475.0, 2876.0, col_site_fill, mask)
	_stroke_rect_source(img, meta, -1732.0, -1345.0, 2475.0, 2876.0, col_site_edge, 1)

	# Iconic doors (Mid Doors, B Doors) and key tactical cover crates (Xbox, A/B crates).
	var col_door := Color("#997852")
	var col_cover := Color("#2e3c42")
	_fill_rect_source(img, meta, -505.0, -432.0, 1605.0, 1646.0, col_door, mask)
	_fill_rect_source(img, meta, -398.0, -325.0, 1605.0, 1646.0, col_door, mask)
	_fill_rect_source(img, meta, -1345.0, -1295.0, 2112.0, 2195.0, col_door, mask)
	_fill_rect_source(img, meta, -1345.0, -1295.0, 2248.0, 2295.0, col_door, mask)
	# Xbox, A Site double box, B Site center box, Blue bin at Long A
	_fill_rect_source(img, meta, -335.0, -250.0, 1375.0, 1465.0, col_cover, mask)
	_fill_rect_source(img, meta, 1110.0, 1210.0, 2460.0, 2560.0, col_cover, mask)
	_fill_rect_source(img, meta, -1620.0, -1500.0, 2520.0, 2630.0, col_cover, mask)
	_fill_rect_source(img, meta, 840.0, 940.0, 1160.0, 1250.0, col_cover, mask)

	_apply_wall_outline(img, mask, col_wall)
	return img


static func _bake_d01_image() -> Image:
	var meta: Dictionary = MAP_META["D01"]
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var mask := PackedByteArray()
	mask.resize(TEX_SIZE * TEX_SIZE)
	var map_center: Vector2 = meta["center"]
	var span: float = float(meta["span"])

	var col_floor := Color("#506369")
	var col_high := Color("#657c83")
	var col_duct := Color("#36464d")
	var col_wall := Color("#1c282d")
	var col_cover := Color("#2b393f")

	for py in TEX_SIZE:
		var wz := map_center.y + ((float(py) + 0.5) / float(TEX_SIZE) - 0.5) * span
		var row := py * TEX_SIZE
		for px in TEX_SIZE:
			var wx := map_center.x + ((float(px) + 0.5) / float(TEX_SIZE) - 0.5) * span
			if absf(wx) <= 12.7 and absf(wz) <= 16.7:
				mask[row + px] = 1
				var c := col_floor
				if wz >= 12.5:
					c = Color("#5f5b4e") # Subtle Team A amber tint
				elif wz <= -12.5:
					c = Color("#45616a") # Subtle Team B cyan tint
				img.set_pixel(px, py, c)

	# Central mid jump table + diagonal cover
	_fill_rect_world(img, meta, -2.3, 2.3, -2.3, 2.3, col_high, mask)
	_fill_rect_world(img, meta, 0.5, 2.2, 1.05, 1.65, col_cover, mask)
	_fill_rect_world(img, meta, -2.2, -0.5, -1.65, -1.05, col_cover, mask)

	# Symmetrical high walkways & ramps
	_fill_rect_world(img, meta, 9.0, 12.7, 6.6, 12.4, col_high, mask)
	_fill_rect_world(img, meta, 9.0, 12.7, 0.0, 4.8, col_high, mask)
	_fill_rect_world(img, meta, -12.7, -9.0, -12.4, -6.6, col_high, mask)
	_fill_rect_world(img, meta, -12.7, -9.0, -4.8, 0.0, col_high, mask)

	# Crouch ducts (darker covered tint)
	_fill_rect_world(img, meta, -12.7, -9.0, 6.2, 7.4, col_duct, mask)
	_fill_rect_world(img, meta, 9.0, 12.7, -7.4, -6.2, col_duct, mask)

	# Solid lane dividers (with doorway gaps at |z| = 6.2..7.8), staggered mid screens, corridor baffles & crates
	var solids := [
		[-6.3, -5.7, 3.0, 6.2], [-6.3, -5.7, 7.8, 10.5],
		[5.7, 6.3, 3.0, 6.2], [5.7, 6.3, 7.8, 10.5],
		[-0.4, 4.2, 7.75, 8.25],
		[2.8, 4.0, 4.0, 5.2], [-4.0, -2.8, 4.0, 5.2],
		[-12.7, -9.5, 11.6, 12.4], [-9.5, -6.3, 8.1, 8.9], [-12.7, -9.5, 4.6, 5.4],
	]
	for box: Array in solids:
		_fill_rect_world(img, meta, float(box[0]), float(box[1]), float(box[2]), float(box[3]), col_wall)
		_fill_rect_world(img, meta, -float(box[1]), -float(box[0]), -float(box[3]), -float(box[2]), col_wall)

	_apply_wall_outline(img, mask, col_wall)
	return img


static func _bake_range_image() -> Image:
	var meta: Dictionary = MAP_META["RANGE"]
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var mask := PackedByteArray()
	mask.resize(TEX_SIZE * TEX_SIZE)
	var map_center: Vector2 = meta["center"]
	var span: float = float(meta["span"])

	var col_floor := Color("#506369")
	var col_wall := Color("#1c282d")
	var col_block := Color("#657c83")
	var col_orange := Color("#e88446")
	var col_yellow := Color("#d4b24e")

	for py in TEX_SIZE:
		var wz := map_center.y + ((float(py) + 0.5) / float(TEX_SIZE) - 0.5) * span
		var row := py * TEX_SIZE
		for px in TEX_SIZE:
			var wx := map_center.x + ((float(px) + 0.5) / float(TEX_SIZE) - 0.5) * span
			if absf(wx) <= 12.4 and wz >= -43.2 and wz <= 13.4:
				mask[row + px] = 1
				img.set_pixel(px, py, col_floor)

	# Firing line & C/01 counter-strafe wall
	_fill_rect_world(img, meta, -6.2, 6.2, 3.45, 3.75, col_yellow, mask)
	_fill_rect_world(img, meta, -3.45, -0.25, 0.65, 1.35, col_wall, mask)
	_fill_rect_world(img, meta, -0.55, -0.25, 0.65, 1.40, col_orange, mask)

	# 4 KZ jump-course blocks & backstop
	for idx in 4:
		var bz := 2.0 - float(idx) * 2.8
		_fill_rect_world(img, meta, 7.9, 10.1, bz - 0.9, bz + 0.9, col_block, mask)
	_fill_rect_world(img, meta, 7.45, 10.55, -11.2, -10.8, col_wall, mask)

	# 4 Practice targets
	var targets := [Vector2(-4.7, -9.5), Vector2(0.15, -17.0), Vector2(4.15, -27.5), Vector2(-2.35, -38.0)]
	for t: Vector2 in targets:
		_fill_rect_world(img, meta, t.x - 0.75, t.x + 0.75, t.y - 0.55, t.y + 0.55, col_orange, mask)

	_apply_wall_outline(img, mask, col_wall)
	return img


# =============================================================================
# INNER CLIPPED RADAR CANVAS
# =============================================================================

class _RadarCanvas extends Control:
	var owner_radar: TacticalRadar

	func _draw() -> void:
		if owner_radar == null:
			return
		var sz := size
		var half := sz * 0.5
		var state: Dictionary = owner_radar._state
		var id: String = owner_radar.map_id
		var meta: Dictionary = TacticalRadar.MAP_META.get(id, TacticalRadar.MAP_META["RANGE"])
		var use_overview := owner_radar.radar_mode == TacticalRadar.MODE_OVERVIEW
		var viewer_pos: Vector3 = state.get("viewer_pos", Vector3.ZERO)
		var viewer_yaw: float = float(state.get("viewer_yaw", 0.0))
		var viewer_team: int = int(state.get("viewer_team", -1))
		var is_free_spec: bool = bool(state.get("free_spec", false))

		# 1. Subtle tactical crosshair grid background
		draw_rect(Rect2(Vector2.ZERO, sz), Color("#132024"), true)
		draw_line(Vector2(half.x, 0.0), Vector2(half.x, sz.y), TacticalRadar.COL_GRID, 1.0)
		draw_line(Vector2(0.0, half.y), Vector2(sz.x, half.y), TacticalRadar.COL_GRID, 1.0)

		# 2. Baked 2D floorplan texture (exact Transform2D matching project_world!)
		var tex := owner_radar.ensure_map_texture(id)
		var map_center: Vector2 = meta["center"]
		var span: float = float(meta["span"])
		var px_per_m := ((sz.x - 10.0) / span) if use_overview else (half.x / float(meta["zoom_radius"]))
		var tex_world_px := span * px_per_m
		if use_overview:
			var rect := Rect2(half - Vector2(tex_world_px * 0.5, tex_world_px * 0.5), Vector2(tex_world_px, tex_world_px))
			draw_texture_rect(tex, rect, false)
		else:
			var origin_world := map_center - Vector2(span * 0.5, span * 0.5)
			var rel_origin := (origin_world - Vector2(viewer_pos.x, viewer_pos.z)) * px_per_m
			var xform := Transform2D(viewer_yaw, half)
			draw_set_transform_matrix(xform)
			draw_texture_rect(tex, Rect2(rel_origin, Vector2(tex_world_px, tex_world_px)), false)
			draw_set_transform_matrix(Transform2D.IDENTITY)

		# 3. Active Smoke Clouds (soft grey circles at exact 4.1m world radius!)
		var smokes: Array = state.get("smokes", [])
		var smoke_px := maxf(4.0, 4.1 * px_per_m)
		for s_pos_var in smokes:
			var s_pos: Vector3 = s_pos_var
			var sp := owner_radar.project_world(s_pos, viewer_pos, viewer_yaw, use_overview, id)
			if sp.x > -smoke_px and sp.x < sz.x + smoke_px and sp.y > -smoke_px and sp.y < sz.y + smoke_px:
				draw_circle(sp, smoke_px, TacticalRadar.COL_SMOKE_FILL)
				draw_arc(sp, smoke_px, 0.0, TAU, 20, TacticalRadar.COL_SMOKE_EDGE, 1.1, true)

		# 4. Compass North Indicator on Rim in Rotate Mode (drawn under actors so icons always read cleanly)
		var font := ThemeDB.fallback_font
		if not use_overview and font != null:
			var north_dir := Vector2(0.0, -1.0).rotated(viewer_yaw)
			var npos := half + north_dir * (half.x - 10.0)
			npos.x = clampf(npos.x, 8.0, sz.x - 10.0)
			npos.y = clampf(npos.y, 12.0, sz.y - 6.0)
			draw_string(font, npos + Vector2(-4.0, 4.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.82, 0.90, 0.88, 0.55))

		# 5. Upright Dust2 A / B Bombsite letters
		if id == "DUST2" and font != null:
			for site_pair in [["A", Dust2.SITE_A_ANCHOR], ["B", Dust2.SITE_B_ANCHOR]]:
				var letter: String = site_pair[0]
				var pos3: Vector3 = site_pair[1]
				var p := owner_radar.project_world(pos3, viewer_pos, viewer_yaw, use_overview, id)
				if p.x >= 8.0 and p.x <= sz.x - 8.0 and p.y >= 12.0 and p.y <= sz.y - 6.0:
					draw_string(font, p + Vector2(-4.5, 4.5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd4cd"))

		# 5. Friendly Teammates (or all players in Free Spectator mode)
		var friendlies: Array = state.get("friendlies", [])
		for f: Dictionary in friendlies:
			var pos3: Vector3 = f["pos"]
			var fteam: int = int(f.get("team", 0))
			var col := TacticalRadar.COL_TEAM_A if fteam == 0 else TacticalRadar.COL_TEAM_B
			var raw := owner_radar.project_world(pos3, viewer_pos, viewer_yaw, use_overview, id)
			var clamped := _clamp_to_rim(raw, sz, 9.0)
			if clamped["clamped"]:
				_draw_edge_chevron(clamped["pos"], clamped["dir"], col)
			else:
				var fyaw: float = float(f.get("yaw", 0.0))
				var fdir := Vector2(-sin(fyaw), -cos(fyaw))
				if not use_overview:
					fdir = fdir.rotated(viewer_yaw)
				_draw_actor_dot(clamped["pos"], fdir, col, 4.5)
				if bool(f.get("has_c4", false)):
					_draw_c4_badge(clamped["pos"] + Vector2(5.5, -5.5))

		# 6. Fair Fog-of-War Spotted Enemies (red dot if live-seen, fading ? ring if last-known!)
		var enemies: Array = state.get("enemies", [])
		for e: Dictionary in enemies:
			var pos3: Vector3 = e["pos"]
			var seen: bool = bool(e.get("seen", true))
			var alpha: float = clampf(float(e.get("alpha", 1.0)), 0.0, 1.0)
			var raw := owner_radar.project_world(pos3, viewer_pos, viewer_yaw, use_overview, id)
			var clamped := _clamp_to_rim(raw, sz, 9.0)
			var ecol := Color(TacticalRadar.COL_ENEMY.r, TacticalRadar.COL_ENEMY.g, TacticalRadar.COL_ENEMY.b, alpha)
			if clamped["clamped"]:
				_draw_edge_chevron(clamped["pos"], clamped["dir"], ecol)
			elif seen:
				var eyaw: float = float(e.get("yaw", 0.0))
				var edir := Vector2(-sin(eyaw), -cos(eyaw))
				if not use_overview:
					edir = edir.rotated(viewer_yaw)
				_draw_actor_dot(clamped["pos"], edir, ecol, 4.6)
				if bool(e.get("has_c4", false)):
					_draw_c4_badge(clamped["pos"] + Vector2(5.5, -5.5))
			else:
				# Fading last-known-position hollow marker (authentic CS2 intel decay).
				draw_arc(clamped["pos"], 5.2, 0.0, TAU, 16, ecol, 1.8, true)
				if font != null:
					draw_string(font, clamped["pos"] + Vector2(-3.0, 4.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ecol)

		# 7. Dropped or Planted C4 World Icon (always rim-clamped when visible!)
		var bomb_icon: Dictionary = state.get("bomb", {})
		if not bomb_icon.is_empty():
			var bpos: Vector3 = bomb_icon["pos"]
			var planted: bool = bool(bomb_icon.get("planted", false))
			var raw_b := owner_radar.project_world(bpos, viewer_pos, viewer_yaw, use_overview, id)
			var cb := _clamp_to_rim(raw_b, sz, 11.0)
			var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * (0.014 if planted else 0.007))
			var bcol := TacticalRadar.COL_BOMB_ALERT if planted else TacticalRadar.COL_BOMB_GOLD
			if planted:
				draw_arc(cb["pos"], 5.0 + pulse * 5.0, 0.0, TAU, 20, Color(bcol.r, bcol.g, bcol.b, 0.85 * (1.0 - pulse * 0.55)), 1.6, true)
			draw_rect(Rect2(cb["pos"] - Vector2(4.0, 3.0), Vector2(8.0, 6.0)), Color("#111a1d"), true)
			draw_rect(Rect2(cb["pos"] - Vector2(3.0, 2.0), Vector2(6.0, 4.0)), bcol, true)
			if cb["clamped"]:
				_draw_edge_chevron(cb["pos"] + cb["dir"] * 5.5, cb["dir"], bcol)

		# 8. Local Viewer (or Spectated Teammate) FOV Vision Cone + Bright Player Arrow!
		if not is_free_spec:
			var self_px := owner_radar.project_world(viewer_pos, viewer_pos, viewer_yaw, use_overview, id)
			var self_dir := Vector2(0.0, -1.0) if not use_overview else Vector2(-sin(viewer_yaw), -cos(viewer_yaw))
			var base_ang := self_dir.angle()
			var fov_half := deg_to_rad(42.0)
			var cone_len := 28.0 if use_overview else 38.0
			var cone_pts := PackedVector2Array([self_px])
			for step in 9:
				var a := lerpf(base_ang - fov_half, base_ang + fov_half, float(step) / 8.0)
				cone_pts.append(self_px + Vector2(cos(a), sin(a)) * cone_len)
			draw_colored_polygon(cone_pts, TacticalRadar.COL_FOV)
			var self_col := TacticalRadar.COL_LOCAL
			if bool(state.get("spectating", false)):
				self_col = TacticalRadar.COL_TEAM_A if viewer_team == 0 else TacticalRadar.COL_TEAM_B
			_draw_player_arrow(self_px, self_dir, self_col)
			if bool(state.get("viewer_has_c4", false)):
				_draw_c4_badge(self_px + Vector2(6.0, -6.0))

		# 9. Crisp Inner Radar Frame Border
		draw_rect(Rect2(Vector2(0.5, 0.5), sz - Vector2(1.0, 1.0)), Color(0.32, 0.44, 0.46, 0.65), false, 1.0)


	func _clamp_to_rim(pt: Vector2, sz: Vector2, pad: float) -> Dictionary:
		if pt.x >= pad and pt.x <= sz.x - pad and pt.y >= pad and pt.y <= sz.y - pad:
			return {"pos": pt, "clamped": false, "dir": Vector2.ZERO}
		var half := sz * 0.5
		var d := pt - half
		var dir := d.normalized() if d.length_squared() > 0.0001 else Vector2(0, -1)
		var max_x := half.x - pad
		var max_y := half.y - pad
		var tx := max_x / maxf(0.0001, absf(dir.x))
		var ty := max_y / maxf(0.0001, absf(dir.y))
		var t := minf(tx, ty)
		return {"pos": half + dir * t, "clamped": true, "dir": dir}


	func _draw_actor_dot(pos: Vector2, dir: Vector2, col: Color, r: float) -> void:
		var perp := Vector2(-dir.y, dir.x)
		var tip := pos + dir * (r + 3.5)
		var wing_l := pos + dir * (r * 0.4) - perp * (r * 0.75)
		var wing_r := pos + dir * (r * 0.4) + perp * (r * 0.75)
		draw_colored_polygon(PackedVector2Array([tip, wing_l, wing_r]), col)
		draw_circle(pos, r + 1.1, Color("#101a1d"))
		draw_circle(pos, r, col)


	func _draw_player_arrow(pos: Vector2, dir: Vector2, col: Color) -> void:
		var perp := Vector2(-dir.y, dir.x)
		var outer := PackedVector2Array([
			pos + dir * 7.8,
			pos - dir * 5.2 + perp * 5.6,
			pos - dir * 2.5,
			pos - dir * 5.2 - perp * 5.6,
		])
		var inner := PackedVector2Array([
			pos + dir * 6.0,
			pos - dir * 3.8 + perp * 4.1,
			pos - dir * 1.6,
			pos - dir * 3.8 - perp * 4.1,
		])
		draw_colored_polygon(outer, Color("#0d171a"))
		draw_colored_polygon(inner, col)


	func _draw_edge_chevron(pos: Vector2, dir: Vector2, col: Color) -> void:
		var perp := Vector2(-dir.y, dir.x)
		var pts := PackedVector2Array([
			pos + dir * 4.8,
			pos - dir * 3.5 + perp * 4.2,
			pos - dir * 3.5 - perp * 4.2,
		])
		draw_colored_polygon(pts, col)


	func _draw_c4_badge(pos: Vector2) -> void:
		draw_rect(Rect2(pos - Vector2(3.5, 2.5), Vector2(7.0, 5.0)), Color("#11191c"), true)
		draw_rect(Rect2(pos - Vector2(2.5, 1.5), Vector2(5.0, 3.0)), TacticalRadar.COL_BOMB_GOLD, true)
