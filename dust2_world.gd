class_name Dust2World
extends TrialWorld

## Dust2 — 1:1 scale recreation of the latest CS2 Dust2 built entirely from
## original procedural Godot geometry, world-space materials, static lighting,
## and original procedural Moroccan desert textures (zero Valve assets).
## Calibrated to official CS2 de_dust2 coordinates (1 HU = 0.0254 m):
##   Godot +X = Source +X (East: B -> Mid -> Long A)
##   Godot +Y = Source +Z (Up)
##   Godot -Z = Source +Y (North: T Spawn -> CT Spawn / A / B)

const Courtyard = preload("res://art/dust2/courtyard.gd")
const Props = preload("res://art/dust2/dust2_props.gd")
const SHADER_WORLD = preload("res://art/dust2/dust2_world.gdshader")
const LIGHT_MAP = preload("res://art/dust2/textures/courtyard_light.png")
const LIGHT_INDEX = preload("res://art/dust2/textures/courtyard_uv.png")
const LightLayout = preload("res://art/dust2/courtyard_layout.gd")
const SHADER_UV = preload("res://art/dust2/dust2_uv.gdshader")
const SHADER_STENCIL = preload("res://art/dust2/dust2_stencil.gdshader")
const SHADER_SUNBEAM = preload("res://art/dust2/dust2_sunbeam.gdshader")

const TEX_SAND_ALB = preload("res://art/dust2/textures/sand_floor_albedo.png")
const TEX_SAND_NRA = preload("res://art/dust2/textures/sand_floor_nra.png")
const TEX_ROAD_ALB = preload("res://art/dust2/textures/asphalt_road_albedo.png")
const TEX_ROAD_NRA = preload("res://art/dust2/textures/asphalt_road_nra.png")
const TEX_COBBLE_ALB = preload("res://art/dust2/textures/cobble_albedo.png")
const TEX_COBBLE_NRA = preload("res://art/dust2/textures/cobble_nra.png")
const TEX_TFLOOR_ALB = preload("res://art/dust2/textures/tunnel_floor_albedo.png")
const TEX_TFLOOR_NRA = preload("res://art/dust2/textures/tunnel_floor_nra.png")
const TEX_STONE_ALB = preload("res://art/dust2/textures/sandstone_albedo.png")
const TEX_STONE_NRA = preload("res://art/dust2/textures/sandstone_nra.png")
const TEX_PLASTER_ALB = preload("res://art/dust2/textures/plaster_albedo.png")
const TEX_PLASTER_NRA = preload("res://art/dust2/textures/plaster_nra.png")
const TEX_TRIM_ALB = preload("res://art/dust2/textures/stone_trim_albedo.png")
const TEX_TRIM_NRA = preload("res://art/dust2/textures/stone_trim_nra.png")
const TEX_CRATE_W_ALB = preload("res://art/dust2/textures/crate_wood_albedo.png")
const TEX_CRATE_W_NRA = preload("res://art/dust2/textures/crate_wood_nra.png")
const TEX_CRATE_O_ALB = preload("res://art/dust2/textures/crate_olive_albedo.png")
const TEX_CRATE_O_NRA = preload("res://art/dust2/textures/crate_olive_nra.png")
const TEX_SCAFF_ALB = preload("res://art/dust2/textures/scaff_wood_albedo.png")
const TEX_SCAFF_NRA = preload("res://art/dust2/textures/scaff_wood_nra.png")
const TEX_DOOR_ALB = preload("res://art/dust2/textures/wood_door_albedo.png")
const TEX_DOOR_NRA = preload("res://art/dust2/textures/wood_door_nra.png")
const TEX_BLUE_ALB = preload("res://art/dust2/textures/metal_blue_albedo.png")
const TEX_BLUE_NRA = preload("res://art/dust2/textures/metal_blue_nra.png")
const TEX_WIN_ALB = preload("res://art/dust2/textures/window_shutter_albedo.png")
const TEX_WIN_NRA = preload("res://art/dust2/textures/window_shutter_nra.png")
const TEX_AWNING_ALB = preload("res://art/dust2/textures/awning_albedo.png")
const TEX_AWNING_NRA = preload("res://art/dust2/textures/awning_nra.png")
const TEX_BRED_ALB = preload("res://art/dust2/textures/barrel_red_albedo.png")
const TEX_BRED_NRA = preload("res://art/dust2/textures/barrel_red_nra.png")
const TEX_BBLU_ALB = preload("res://art/dust2/textures/barrel_blue_albedo.png")
const TEX_BBLU_NRA = preload("res://art/dust2/textures/barrel_blue_nra.png")

const TEX_STENCILS_ATLAS = preload("res://art/dust2/textures/stencils_atlas.png")

## UV rects (u0, v0, u1, v1) inside the single 1024x1024 stencils_atlas.png (1 draw call for all stencils!)
const STENCIL_UV_RECTS := {
	"a": Rect2(0.0, 0.0, 0.25, 0.25),
	"b": Rect2(0.25, 0.0, 0.25, 0.25),
	"goose": Rect2(0.5, 0.0, 0.5, 0.25),
	"a_long": Rect2(0.0, 0.25, 0.5, 0.25),
	"b_tunnels": Rect2(0.5, 0.25, 0.5, 0.25),
	"a_site": Rect2(0.0, 0.5, 0.5, 0.25),
	"short": Rect2(0.5, 0.5, 0.5, 0.25),
}

const MAP_ID := "DUST2"
const MAP_NAME := "Dust2"
const U := 0.0254
const OX := -200.0
const OY := 1000.0
const OZ := 0.0

## Slot 0 = T Spawn (facing North); Slot 1 = CT Spawn (facing West toward CT Mid).
const SPAWNS := [
	Vector3((-696.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
	Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2380.0 - OY) * U),
]
const SPAWN_YAW := [0.0, PI * 0.5]
const TEAM_NAMES := ["T 阵营", "CT 阵营"]
const TEAM_SPAWNS := [
	[
		Vector3((-696.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-820.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-944.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-1068.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-1192.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-1316.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-1440.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-1564.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U),
		Vector3((-758.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-882.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-1006.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-1130.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-1254.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-1378.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-1502.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
		Vector3((-1626.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-940.0 - OY) * U),
	],
	[
		Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2380.0 - OY) * U),
		Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2260.0 - OY) * U),
		Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2140.0 - OY) * U),
		Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2480.0 - OY) * U),
		Vector3((265.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2440.0 - OY) * U),
		Vector3((265.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2320.0 - OY) * U),
		Vector3((265.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2200.0 - OY) * U),
		Vector3((265.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2100.0 - OY) * U),
		Vector3((350.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2480.0 - OY) * U),
		Vector3((350.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2360.0 - OY) * U),
		Vector3((350.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2240.0 - OY) * U),
		Vector3((350.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2120.0 - OY) * U),
		Vector3((435.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2440.0 - OY) * U),
		Vector3((435.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2320.0 - OY) * U),
		Vector3((435.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2200.0 - OY) * U),
		Vector3((435.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2100.0 - OY) * U),
	],
]
const TEAM_SPAWN_YAW := [0.0, PI * 0.5]
const SPEC_VIEW := {
	"pos": Vector3((-420.0 - OX) * U, (190.0 - OZ) * U, -(1060.0 - OY) * U),
	"yaw": 0.0,
	"pitch": -0.25,
}
const SITE_A_ANCHOR := Vector3((1120.0 - OX) * U, (96.0 - OZ) * U + 0.02, -(2490.0 - OY) * U)
const SITE_B_ANCHOR := Vector3((-1540.0 - OX) * U, (10.0 - OZ) * U + 0.02, -(2620.0 - OY) * U)


static func bomb_site_at(pos: Vector3) -> String:
	var sx := pos.x / U + OX
	var sy := -pos.z / U + OY
	var sz := pos.y / U + OZ
	if sz >= 82.0 and sz <= 156.0:
		if (sx >= 955.0 and sx <= 1260.0 and sy >= 2415.0 and sy <= 2630.0) or (sx >= 1020.0 and sx <= 1260.0 and sy >= 2315.0 and sy <= 2430.0):
			return "A"
	if sz >= -6.0 and sz <= 74.0 and sx >= -1732.0 and sx <= -1345.0 and sy >= 2475.0 and sy <= 2876.0:
		return "B"
	return ""


static func callout_at(pos: Vector3) -> String:
	var site := bomb_site_at(pos)
	if site == "A":
		return "A 包点"
	if site == "B":
		return "B 包点"
	var sx := pos.x / U + OX
	var sy := -pos.z / U + OY
	var sz := pos.y / U + OZ
	if sy <= -580.0:
		if sx <= -1250.0:
			return "T 台"
		if sx >= 80.0:
			return "T 家东坡"
		return "T 出生点"
	if sx >= -530.0 and sx <= -320.0 and sy > -580.0 and sy <= 220.0:
		return "暗道"
	if sx <= -1280.0 and sy >= 1800.0:
		if sy >= 2640.0 and sx >= -1420.0:
			return "B 狗洞"
		if sx >= -1420.0 and sy >= 2040.0 and sy <= 2380.0:
			return "B 门"
		if sx <= -1840.0 and sy >= 2400.0:
			return "B 后高台"
		return "B 包点外"
	if sx <= -1200.0 and sy >= 650.0 and sy < 1800.0:
		return "上 B 洞"
	if sx <= -520.0 and sx > -1200.0 and sy >= 1040.0 and sy <= 1560.0:
		return "下 B 洞"
	if sx <= -1320.0 and sy > -580.0 and sy < 650.0:
		return "B 洞外"
	if sx >= 980.0 and sy >= 2720.0:
		return "鹅位"
	if sx >= 820.0 and sy >= 2160.0:
		if sz >= 70.0:
			return "A 包点"
		return "A 斜坡"
	if sx >= 240.0 and sx < 980.0 and sy >= 1800.0 and sy <= 2780.0:
		if sz >= 50.0:
			return "A 小"
		return "CT 出生点"
	if sx >= -120.0 and sx <= 460.0 and sy >= 1320.0 and sy < 1880.0 and sz >= -30.0:
		return "猫道"
	if sx >= -1280.0 and sx <= 520.0 and sy >= 1980.0:
		if sx >= -150.0:
			return "CT 出生点"
		return "CT 中路"
	if sx >= -620.0 and sx <= -220.0 and sy >= 1460.0 and sy <= 1980.0:
		return "中门"
	if sx >= -760.0 and sx <= 260.0 and sy > 220.0 and sy < 1560.0:
		if sy < 920.0:
			return "中路顶"
		return "中路"
	if sx >= 1100.0 and sy >= 180.0 and sy <= 820.0:
		if sz <= -70.0:
			return "A 坑"
		return "A 坑高台"
	if sx >= 450.0 and sx <= 980.0 and sy >= 200.0 and sy <= 840.0:
		return "A 门（小黑屋）"
	if sx >= 820.0 and sy > 820.0 and sy < 2160.0:
		return "A 大"
	if sx >= 100.0 and sy <= 480.0:
		return "A 门外"
	return "Dust2"


const TELEPORTS := [
	{"name": "T 出生点", "pos": Vector3((-696.0 - OX) * U, (120.0 - OZ) * U + 0.02, -(-806.0 - OY) * U), "yaw": 0.0},
	{"name": "CT 出生点", "pos": Vector3((180.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(2380.0 - OY) * U), "yaw": PI * 0.5},
	{"name": "A 包点", "pos": Vector3((1120.0 - OX) * U, (96.0 - OZ) * U + 0.02, -(2560.0 - OY) * U), "yaw": PI * 0.85},
	{"name": "A 大 · 蓝箱", "pos": Vector3((920.0 - OX) * U, (0.0 - OZ) * U + 0.02, -(1040.0 - OY) * U), "yaw": -PI * 0.32},
	{"name": "A 坑", "pos": Vector3((1430.0 - OX) * U, (-182.0 - OZ) * U + 0.02, -(260.0 - OY) * U), "yaw": 0.0},
	{"name": "A 小 · 猫道", "pos": Vector3((160.0 - OX) * U, (2.0 - OZ) * U + 0.02, -(1450.0 - OY) * U), "yaw": -PI * 0.35},
	{"name": "中路 · X 箱", "pos": Vector3((-420.0 - OX) * U, (-120.0 - OZ) * U + 0.02, -(1340.0 - OY) * U), "yaw": 0.0},
	{"name": "CT 跳 A 小", "pos": Vector3((845.0 - OX) * U, (-30.0 - OZ) * U + 0.02, -(2280.0 - OY) * U), "yaw": PI * 0.35},
	{"name": "B 包点", "pos": Vector3((-1580.0 - OX) * U, (4.0 - OZ) * U + 0.02, -(2280.0 - OY) * U), "yaw": 0.0},
	{"name": "B 洞上层", "pos": Vector3((-1780.0 - OX) * U, (40.0 - OZ) * U + 0.02, -(1150.0 - OY) * U), "yaw": 0.25},
]

const BOUNDS := AABB(
	Vector3((-2320.0 - OX) * U, (-240.0 - OZ) * U, -(3240.0 - OY) * U),
	Vector3(4240.0 * U, 920.0 * U, 4520.0 * U)
)

const POLY_OUTER: Array[Vector2] = [
	Vector2(-2120.7, 2426.1), Vector2(-2120.7, 3136.7), Vector2(-1886.4, 3136.7), Vector2(-1886.4, 2874.9),
	Vector2(-1502.5, 2874.9), Vector2(-1345.2, 2783.9), Vector2(-1345.2, 2714.3), Vector2(-1052.6, 2714.3),
	Vector2(-1052.6, 2571.3), Vector2(-320.0, 2571.3), Vector2(-320.0, 2300.7), Vector2(-24.7, 2300.7),
	Vector2(68.3, 2391.1), Vector2(68.3, 2564.7), Vector2(267.4, 2564.7), Vector2(267.4, 2724.2),
	Vector2(259.7, 2724.2), Vector2(259.7, 2782.5), Vector2(1031.9, 2782.5), Vector2(1031.9, 3079.5),
	Vector2(1580.8, 3079.5), Vector2(1580.8, 2767.1), Vector2(1624.8, 2767.1), Vector2(1624.8, 2283.1),
	Vector2(1786.4, 2283.1), Vector2(1805.2, 2087.5), Vector2(1805.2, 1793.6), Vector2(1705.3, 1793.6),
	Vector2(1611.6, 1637.4), Vector2(1611.6, 1032.4), Vector2(1787.6, 1032.4), Vector2(1787.6, 291.0),
	Vector2(1591.8, 291.0), Vector2(1591.8, 181.0), Vector2(1273.9, 181.0), Vector2(1273.9, 198.6),
	Vector2(948.3, 198.6), Vector2(948.3, 604.5), Vector2(965.9, 604.5), Vector2(965.9, 701.8),
	Vector2(897.1, 770.6), Vector2(818.5, 770.6), Vector2(818.5, 792.6), Vector2(747.0, 792.6),
	Vector2(747.0, 775.0), Vector2(718.4, 775.0), Vector2(718.4, 718.9), Vector2(760.2, 718.9),
	Vector2(760.2, 315.2), Vector2(718.4, 315.2), Vector2(718.4, 275.0), Vector2(738.7, 254.7),
	Vector2(764.6, 254.7), Vector2(764.6, -83.0), Vector2(783.3, -413.0), Vector2(703.0, -413.0),
	Vector2(703.0, -430.6), Vector2(551.2, -430.6), Vector2(551.2, -382.2), Vector2(392.8, -382.2),
	Vector2(392.8, -640.7), Vector2(456.6, -640.7), Vector2(456.6, -1018.0), Vector2(194.8, -1018.0),
	Vector2(194.8, -1180.8), Vector2(-318.9, -1180.8), Vector2(-318.9, -1079.6), Vector2(-2058.0, -1079.6),
	Vector2(-2058.0, -1048.8), Vector2(-2221.9, -1048.8), Vector2(-2221.9, -644.0), Vector2(-2076.7, -498.8),
	Vector2(-2076.7, -117.1), Vector2(-2039.3, -117.1), Vector2(-2039.3, 143.6), Vector2(-2064.6, 143.6),
	Vector2(-2064.6, 608.9), Vector2(-1923.8, 608.9), Vector2(-1923.8, 699.1), Vector2(-1724.7, 699.1),
	Vector2(-1724.7, 959.8), Vector2(-1856.7, 959.8), Vector2(-1856.7, 1021.4), Vector2(-1959.0, 1021.4),
	Vector2(-1959.0, 1039.0), Vector2(-1987.6, 1039.0), Vector2(-1987.6, 1021.4), Vector2(-2201.0, 1021.4),
	Vector2(-2201.0, 1417.4), Vector2(-2043.7, 1417.4), Vector2(-2043.7, 1791.4), Vector2(-2175.7, 1791.4),
	Vector2(-2175.7, 2048.1), Vector2(-2144.9, 2048.1), Vector2(-2144.9, 2079.6), Vector2(-2205.4, 2079.6),
	Vector2(-2205.4, 2305.1), Vector2(-2144.9, 2305.1), Vector2(-2144.9, 2332.6), Vector2(-2175.7, 2332.6),
	Vector2(-2175.7, 2426.1),
]

const POLY_ISLAND_B_MID: Array[Vector2] = [
	Vector2(-1143.9, 1314.0), Vector2(-1143.9, 1279.9), Vector2(-1662.0, 1279.9), Vector2(-1662.0, 1405.3),
	Vector2(-1921.6, 1405.3), Vector2(-1921.6, 1793.6), Vector2(-1726.9, 1793.6), Vector2(-1726.9, 1602.2),
	Vector2(-1608.4, 1602.2), Vector2(-1564.7, 1691.5), Vector2(-1374.9, 1895.0), Vector2(-1374.9, 2075.2),
	Vector2(-1346.3, 2075.2), Vector2(-1346.3, 2110.4), Vector2(-1293.5, 2110.4), Vector2(-1293.5, 2075.2),
	Vector2(-1230.8, 2075.2), Vector2(-1230.8, 2051.0), Vector2(-1042.7, 2051.0), Vector2(-1042.7, 2081.8),
	Vector2(-887.6, 2081.8), Vector2(-887.6, 2044.4), Vector2(-740.2, 2044.4), Vector2(-740.2, 2081.8),
	Vector2(-589.5, 2081.8), Vector2(-589.5, 1927.8), Vector2(-621.4, 1927.8), Vector2(-621.4, 1782.6),
	Vector2(-589.5, 1782.6), Vector2(-589.5, 1650.6), Vector2(-509.2, 1650.6), Vector2(-509.2, 1484.5),
	Vector2(-537.8, 1484.5), Vector2(-537.8, 1539.5), Vector2(-1219.8, 1539.5), Vector2(-1219.8, 1314.0),
]

const POLY_ISLAND_WEST_MID: Array[Vector2] = [
	Vector2(-1538.8, 1039.0), Vector2(-1525.6, 1039.0), Vector2(-1525.6, 1021.4), Vector2(-1323.2, 1021.4),
	Vector2(-1323.2, 1039.0), Vector2(-1291.3, 1039.0), Vector2(-1291.3, 1021.4), Vector2(-1211.0, 1021.4),
	Vector2(-1068.8, 1083.0), Vector2(-1025.1, 1185.6), Vector2(-1025.1, 1311.8), Vector2(-537.8, 1311.8),
	Vector2(-537.8, 1364.6), Vector2(-508.1, 1364.6), Vector2(-508.1, 1120.4), Vector2(-540.0, 1120.4),
	Vector2(-540.0, 877.3), Vector2(-512.5, 877.3), Vector2(-512.5, 735.4), Vector2(-650.0, 735.4),
	Vector2(-650.0, 512.1), Vector2(-756.5, 512.1), Vector2(-700.3, 194.2), Vector2(-510.3, 194.2),
	Vector2(-510.3, -641.8), Vector2(-960.2, -641.8), Vector2(-960.2, -162.2), Vector2(-1150.5, -162.2),
	Vector2(-1150.5, -245.8), Vector2(-1357.0, -245.8), Vector2(-1409.0, -190.3), Vector2(-1409.0, -34.6),
	Vector2(-1347.1, 31.4), Vector2(-1255.0, 31.4), Vector2(-1255.0, 181.7), Vector2(-1312.2, 529.7),
	Vector2(-1312.2, 608.9), Vector2(-1404.6, 608.9), Vector2(-1404.6, 698.0), Vector2(-1604.8, 698.0),
	Vector2(-1604.8, 959.8), Vector2(-1538.8, 959.8),
]

const POLY_ISLAND_T_CENTER: Array[Vector2] = [
	Vector2(-386.0, -200.7), Vector2(-386.0, 225.7), Vector2(-320.7, 291.0), Vector2(61.0, 291.0),
	Vector2(117.8, 234.2), Vector2(117.8, -257.9), Vector2(96.9, -257.9), Vector2(96.9, -416.2),
	Vector2(30.8, -482.3), Vector2(-64.8, -482.3), Vector2(-64.8, -451.5), Vector2(-298.7, -451.5),
	Vector2(-368.4, -386.4), Vector2(-368.4, -200.7),
]

const POLY_ISLAND_LONG_MID: Array[Vector2] = [
	Vector2(287.2, 1347.0), Vector2(511.6, 1347.0), Vector2(511.6, 2048.8), Vector2(895.5, 2048.8),
	Vector2(895.5, 2018.0), Vector2(1250.8, 2018.0), Vector2(1250.8, 1787.0), Vector2(1220.0, 1787.0),
	Vector2(1220.0, 1531.8), Vector2(1250.8, 1531.8), Vector2(1250.8, 1363.5), Vector2(1233.2, 1363.5),
	Vector2(1233.2, 1254.6), Vector2(1250.8, 1254.6), Vector2(1250.8, 1213.9), Vector2(694.9, 1213.9),
	Vector2(497.3, 1170.4), Vector2(497.3, 788.2), Vector2(558.9, 788.2), Vector2(558.9, 718.9),
	Vector2(519.3, 718.9), Vector2(519.3, 318.5), Vector2(565.5, 318.5), Vector2(565.5, 273.2),
	Vector2(543.7, 251.4), Vector2(476.4, 251.4), Vector2(476.4, 476.9), Vector2(-67.9, 476.9),
	Vector2(-126.4, 539.6), Vector2(-126.4, 1264.3), Vector2(-65.4, 1329.4), Vector2(109.0, 1329.4),
	Vector2(109.0, 1309.6), Vector2(210.2, 1309.6), Vector2(210.2, 1329.4), Vector2(287.2, 1329.4),
]

const POLY_ISLAND_MID_CT: Array[Vector2] = [
	Vector2(285.0, 1909.1), Vector2(255.3, 1909.1), Vector2(255.3, 1535.1), Vector2(69.4, 1535.1),
	Vector2(69.4, 1604.4), Vector2(-131.9, 1604.4), Vector2(-131.9, 1535.1), Vector2(-320.0, 1535.1),
	Vector2(-320.0, 1723.2), Vector2(-258.4, 1723.2), Vector2(-258.4, 1792.5), Vector2(-320.0, 1792.5),
	Vector2(-320.0, 1985.0), Vector2(-0.5, 1985.0), Vector2(85.1, 2037.8), Vector2(285.0, 2037.8),
]

const _DUST_JITTERED := [
	"sand_floor", "asphalt_road", "cobble", "tunnel_floor", "sandstone", "plaster",
	"plaster_warm", "plaster_pale", "stone_trim", "stone_trim_flat", "wood_door",
	"crate_wood", "crate_olive", "scaff_wood", "metal_blue", "barrel_red", "barrel_blue"
]

const _UV_BOX_FINISHES := [
	"crate_wood", "crate_olive", "wood_door", "window_shutter", "awning", "metal_blue",
]

# Finishes excluded from directional shadow map passes (floors, flat decals, distant skyline, small flush trim).
# Cuts ~45% of shadow-pass draw calls while eliminating acne on flush details!
const _NO_SHADOW_FINISHES := [
	"sand_floor", "asphalt_road", "cobble", "tunnel_floor", "roof_terrace",
	"stone_trim_flat", "window_shutter", "flat_accent",
	"skyline", "lamp", "wood_beam",
]

# Same-shader batch merges via MultiMesh per-instance COLOR (cuts 10+ draw calls with identical visual output!)
const _BATCH_MERGE := {
	"plaster": {"target": "plaster", "color": Color("#c7bcb0")},
	"plaster_warm": {"target": "plaster", "color": Color("#bb8871")},
	"plaster_pale": {"target": "plaster", "color": Color("#bdd1d0")},
	"metal_rust": {"target": "flat_accent", "color": Color("#3a3530")},
	"ac_unit": {"target": "flat_accent", "color": Color("#ada699")},
	"site_paint": {"target": "flat_accent", "color": Color("#a63624")},
	"road_marking": {"target": "flat_accent", "color": Color("#9b917f")},
	"tunnel_liner": {"target": "sandstone", "color": Color("#d8d0c0")},
}

var _ornament := Courtyard.new()
var _cylinders: Dictionary = {}
var _roof_verts := PackedVector3Array()
var _roof_normals := PackedVector3Array()
var _stencil_verts := PackedVector3Array()
var _stencil_normals := PackedVector3Array()
var _stencil_uvs := PackedVector2Array()
var _cars: Array[Dictionary] = []
var _palms: Array[Transform3D] = []
var _domes: Array[Dictionary] = []


static func source_to_world(sx: float, sy: float, sz: float) -> Vector3:
	return Vector3((sx - OX) * U, (sz - OZ) * U, -(sy - OY) * U)


func _ready() -> void:
	_palette()
	_lighting()
	_walls_and_roofs()
	_t_spawn_and_suicide()
	_tunnels()
	_b_site()
	_mid_and_catwalk()
	_ct_spawn_and_short()
	_long_and_a_site()
	_architectural_details()
	_build_dust_batches()
	_add_courtyard_detail()


# =============================================================================
# 0. CS2 MOROCCAN DESERT PBR MATERIALS & SUN-BLEACHED DAYLIGHT
# =============================================================================
func _world_mat(alb: Texture2D, nra: Texture2D, tint: String, uv_scale: float, n_str: float,
		macro_var: float = 0.075, bot_dust: float = 0.0, top_shade: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_WORLD
	m.set_shader_parameter("climate", CLIMATE)
	m.set_shader_parameter("limewash", 0.62 if alb == TEX_STONE_ALB else 0.0)
	m.set_shader_parameter("pavement", 0.56 if alb == TEX_COBBLE_ALB or alb == TEX_ROAD_ALB else 0.0)
	m.set_shader_parameter("light_map", LIGHT_MAP)
	m.set_shader_parameter("light_index", LIGHT_INDEX)
	m.set_shader_parameter("albedo_tex", alb)
	m.set_shader_parameter("nra_tex", nra)
	m.set_shader_parameter("tint_color", Color(tint))
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("normal_strength", n_str)
	m.set_shader_parameter("macro_variation", macro_var)
	m.set_shader_parameter("bottom_dust_strength", bot_dust)
	m.set_shader_parameter("top_shade_strength", top_shade)
	return m


func _uv_mat(alb: Texture2D, nra: Texture2D, tint: String, uv_scale: Vector2, n_str: float,
		rough_scale: float = 1.0, metallic: float = 0.0, bot_dust: float = 0.22) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_UV
	m.set_shader_parameter("light_map", LIGHT_MAP)
	m.set_shader_parameter("light_index", LIGHT_INDEX)
	m.set_shader_parameter("albedo_tex", alb)
	m.set_shader_parameter("nra_tex", nra)
	m.set_shader_parameter("tint_color", Color(tint))
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("normal_strength", n_str)
	m.set_shader_parameter("metallic_val", metallic)
	m.set_shader_parameter("roughness_scale", rough_scale)
	m.set_shader_parameter("bottom_dust_strength", bot_dust)
	return m


func _flat_mat(hex_col: String, rough: float, metallic: float = 0.0, emit_hex: String = "", emit_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex_col)
	m.roughness = rough
	m.metallic = metallic
	m.vertex_color_use_as_albedo = true
	if not emit_hex.is_empty():
		m.emission_enabled = true
		m.emission = Color(emit_hex)
		m.emission_energy_multiplier = emit_energy
	return m


func _register_finish(name: String, mat: Material) -> void:
	_materials[name] = mat
	_boxes[name] = []
	_cylinders[name] = []


func _palette() -> void:
	# World-space finishes share a static contact and luminaire atlas.
	_register_finish("sand_floor", _world_mat(TEX_SAND_ALB, TEX_SAND_NRA, "#beb8ae", 0.24, 0.48, 0.17))
	_register_finish("asphalt_road", _world_mat(TEX_ROAD_ALB, TEX_ROAD_NRA, "#a9afb8", 0.24, 0.68, 0.155))
	_register_finish("cobble", _world_mat(TEX_COBBLE_ALB, TEX_COBBLE_NRA, "#b8b6b4", 0.29, 0.51, 0.13))
	_register_finish("tunnel_floor", _world_mat(TEX_TFLOOR_ALB, TEX_TFLOOR_NRA, "#c7c6c8", 0.29, 0.51, 0.09))
	_register_finish("sandstone", _world_mat(TEX_STONE_ALB, TEX_STONE_NRA, "#c8bdb4", 0.30, 0.56, 0.113, 0.21, 0.28))
	# Plaster ivory/warm/pale all share ONE merged MultiMesh tinted via per-instance COLOR!
	_register_finish("plaster", _world_mat(TEX_PLASTER_ALB, TEX_PLASTER_NRA, "#ffffff", 0.20, 0.36, 0.127, 0.11, 0.91))
	_boxes["plaster_warm"] = []
	_boxes["plaster_pale"] = []
	_boxes["tunnel_liner"] = []
	_register_finish("stone_trim", _world_mat(TEX_TRIM_ALB, TEX_TRIM_NRA, "#bfbab5", 0.40, 0.75, 0.055, 0.16))
	_register_finish("stone_trim_flat", _world_mat(TEX_TRIM_ALB, TEX_TRIM_NRA, "#c4beb3", 0.40, 0.72, 0.05, 0.14))
	_register_finish("scaff_wood", _world_mat(TEX_SCAFF_ALB, TEX_SCAFF_NRA, "#bda98d", 0.46, 0.78, 0.065, 0.15))
	_register_finish("wood_beam", _world_mat(TEX_SCAFF_ALB, TEX_SCAFF_NRA, "#7d6042", 0.52, 0.72, 0.05))
	_register_finish("roof_terrace", _world_mat(TEX_COBBLE_ALB, TEX_COBBLE_NRA, "#baac94", 0.24, 0.52, 0.07))
	_register_finish("skyline", _world_mat(TEX_PLASTER_ALB, TEX_PLASTER_NRA, "#bea98b", 0.14, 0.24, 0.08, 0.0, 0.30))

	# Local UVs preserve hardware details on individual cargo faces.
	_register_finish("crate_wood", _uv_mat(TEX_CRATE_W_ALB, TEX_CRATE_W_NRA, "#dad0bf", Vector2.ONE, 0.90, 0.98, 0.06, 0.24))
	_register_finish("crate_olive", _uv_mat(TEX_CRATE_O_ALB, TEX_CRATE_O_NRA, "#d6d9d0", Vector2.ONE, 0.90, 0.98, 0.08, 0.20))
	_register_finish("wood_door", _uv_mat(TEX_DOOR_ALB, TEX_DOOR_NRA, "#d4c9ba", Vector2.ONE, 0.95, 0.96, 0.10, 0.24))
	_register_finish("window_shutter", _uv_mat(TEX_WIN_ALB, TEX_WIN_NRA, "#dcd7ce", Vector2.ONE, 0.92, 0.95, 0.06, 0.0))
	_register_finish("awning", _uv_mat(TEX_AWNING_ALB, TEX_AWNING_NRA, "#d8cec0", Vector2(2.0, 1.0), 0.68, 1.0, 0.0, 0.0))
	_register_finish("metal_blue", _uv_mat(TEX_BLUE_ALB, TEX_BLUE_NRA, "#bed0d6", Vector2(2.0, 1.0), 0.92, 0.92, 0.28, 0.24))
	_register_finish("barrel_red", _uv_mat(TEX_BRED_ALB, TEX_BRED_NRA, "#dcd2cc", Vector2.ONE, 0.96, 0.88, 0.30, 0.18))
	_register_finish("barrel_blue", _uv_mat(TEX_BBLU_ALB, TEX_BBLU_NRA, "#d0dae0", Vector2.ONE, 0.96, 0.88, 0.30, 0.18))

	# Single merged MultiMesh for all non-shadow flat accents (metal_rust, ac_unit, site_paint, road_marking)
	_register_finish("flat_accent", _flat_mat("#ffffff", 0.86, 0.08))
	for sub_accent in ["metal_rust", "ac_unit", "site_paint", "road_marking"]:
		_boxes[sub_accent] = []
	_register_finish("lamp", _flat_mat("#fff0c8", 0.30, 0.0, "#ffdb96", 2.2))

	# Custom prop materials (distant skyline/palms/mountains skip directional shadow receive for free!)
	_materials["car_body"] = _flat_mat("#ffffff", 0.38, 0.24)
	_materials["car_glass"] = _flat_mat("#1e2a33", 0.14, 0.38)
	_materials["car_detail"] = _flat_mat("#ffffff", 0.76, 0.18)
	var p_trunk := _flat_mat("#ffffff", 0.94, 0.0)
	p_trunk.disable_receive_shadows = true
	_materials["palm_trunk"] = p_trunk
	var p_fronds := _flat_mat("#ffffff", 0.82, 0.0)
	p_fronds.disable_receive_shadows = true
	p_fronds.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["palm_fronds"] = p_fronds
	var m_dome := _flat_mat("#c2b39a", 0.92, 0.0)
	m_dome.disable_receive_shadows = true
	_materials["dome_plaster"] = m_dome
	var m_mtn := _flat_mat("#d2c8b6", 1.0, 0.0)
	m_mtn.disable_receive_shadows = true
	_materials["mountain_ring"] = m_mtn


func _lighting() -> void:
	_prepare_sky(1.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = shared_sky
	# Balanced Moroccan desert ambient (AMBIENT_SOURCE_COLOR avoids per-pixel sky cubemap lookup for max FPS!)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#adc7e6")
	env.ambient_light_energy = 0.585
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.89
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_light_color = Color("#c9d8e2")
	env.fog_density = 0.00182
	env.fog_sky_affect = 0.08
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47.0, -36.0, 0.0)
	sun.light_color = Color("#ffeed7")
	sun.light_energy = 0.89
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_max_distance = 88.0
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_reverse_cull_face = true
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.7
	add_child(sun)


func _build_dust_batches() -> void:
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var unit_uv := Props.build_unit_uv_box()
	# Consolidate same-shader finishes into merged MultiMeshes tinted by per-instance COLOR
	var merged_xf: Dictionary = {}
	var merged_col: Dictionary = {}
	var light_rows: Dictionary = {}
	for finish in _boxes:
		var transforms: Array = _boxes[finish]
		if transforms.is_empty():
			continue
		var target: String = finish
		var base_col := Color.WHITE
		if _BATCH_MERGE.has(finish):
			var spec: Dictionary = _BATCH_MERGE[finish]
			target = spec["target"]
			base_col = spec["color"]
		if not merged_xf.has(target):
			merged_xf[target] = []
			merged_col[target] = []
			light_rows[target] = []
		var dst_xf: Array = merged_xf[target]
		var dst_col: Array = merged_col[target]
		var rows: Array = light_rows[target]
		var start := 0
		if LightLayout.SPANS.has(finish):
			var span: Array = LightLayout.SPANS[finish]
			# Refuse stale atlas coordinates when the layout changes.
			if transforms.size() == span[1] and hash(transforms) == span[2]:
				start = span[0]
			else:
				push_warning("Rebake courtyard light for " + finish)
		var jitter: bool = finish in _DUST_JITTERED
		for index in transforms.size():
			dst_xf.append(transforms[index])
			rows.append(start + index if start else 0)
			if jitter:
				var value := 1.0 + (float(absi(hash(finish + str(index))) % 997) / 997.0 - 0.5) * 0.044
				var tint := base_col
				if finish == "plaster":
					var pos: Vector3 = transforms[index].origin
					# The upper storeys carry neighbourhood colour. Keep the lower
					# shooting lanes light and neutral even in shadow.
					if pos.x < -26.0 and pos.z < -21.0:
						tint = Color("#99b8bb") if pos.z < -39.0 else Color("#b5c5c1")
					elif pos.x > 28.0 and pos.z < -24.0:
						tint = Color("#c99e80") if pos.z > -49.0 else Color("#cdb393")
					elif pos.z > 38.0 and pos.x < -7.0:
						tint = Color("#caba95")
				dst_col.append(Color(tint.r * value, tint.g * value, tint.b * value))
			else:
				dst_col.append(base_col)

	for finish in merged_xf:
		var transforms: Array = merged_xf[finish]
		var colors: Array = merged_col[finish]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		var rows: Array = light_rows[finish]
		batch.mesh = unit_uv if finish in _UV_BOX_FINISHES else unit
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
			batch.set_instance_color(index, colors[index])
			batch.set_instance_custom_data(index, Color(rows[index], 0, 0, 0))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = _materials[finish]
		if finish in _NO_SHADOW_FINISHES:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)

	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = 0.5
	cyl_mesh.bottom_radius = 0.5
	cyl_mesh.height = 1.0
	cyl_mesh.radial_segments = 18
	cyl_mesh.rings = 0
	for finish in _cylinders:
		var transforms: Array = _cylinders[finish]
		if transforms.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = cyl_mesh
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
			batch.set_instance_color(index, Color.WHITE)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = _materials[finish]
		if finish in _NO_SHADOW_FINISHES:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)

	if not _roof_verts.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _roof_verts
		arrays[Mesh.ARRAY_NORMAL] = _roof_normals
		var roof_mesh := ArrayMesh.new()
		roof_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var roof_inst := MeshInstance3D.new()
		roof_inst.mesh = roof_mesh
		roof_inst.material_override = _materials["roof_terrace"]
		roof_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(roof_inst)

	# Single batched ArrayMesh for all 7 weathered wall stencils (1 draw call total!)
	if not _stencil_verts.is_empty():
		var s_arr := []
		s_arr.resize(Mesh.ARRAY_MAX)
		s_arr[Mesh.ARRAY_VERTEX] = _stencil_verts
		s_arr[Mesh.ARRAY_NORMAL] = _stencil_normals
		s_arr[Mesh.ARRAY_TEX_UV] = _stencil_uvs
		var s_mesh := ArrayMesh.new()
		s_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s_arr)
		var s_mat := ShaderMaterial.new()
		s_mat.shader = SHADER_STENCIL
		s_mat.set_shader_parameter("stencil_tex", TEX_STENCILS_ATLAS)
		var s_inst := MeshInstance3D.new()
		s_inst.mesh = s_mesh
		s_inst.material_override = s_mat
		s_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s_inst)

	# Batched sculpted low-poly Dust2 sedans (3 draw calls total across all 3 cars!)
	if not _cars.is_empty():
		var car_meshes := Props.build_car_meshes()
		for part: String in ["body", "glass", "detail"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = (part == "body")
			mm.mesh = car_meshes[part]
			mm.instance_count = _cars.size()
			for idx in _cars.size():
				mm.set_instance_transform(idx, _cars[idx]["xf"])
				if part == "body":
					mm.set_instance_color(idx, _cars[idx]["color"])
			var inst := MultiMeshInstance3D.new()
			inst.multimesh = mm
			inst.material_override = _materials["car_" + part]
			if part != "body":
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(inst)

	# Batched Moroccan date palm trees (2 draw calls total, 0 shadow cost since all sit outside outer perimeter!)
	if not _palms.is_empty():
		var palm_meshes := Props.build_palm_meshes()
		for part: String in ["trunk", "fronds"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = palm_meshes[part]
			mm.instance_count = _palms.size()
			for idx in _palms.size():
				mm.set_instance_transform(idx, _palms[idx])
			var inst := MultiMeshInstance3D.new()
			inst.multimesh = mm
			inst.material_override = _materials["palm_" + part]
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(inst)

	# Batched Moroccan mosque cupola domes on skyline towers (1 draw call, zero shadow cost!)
	if not _domes.is_empty():
		var dome_mesh := Props.build_dome_mesh()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = dome_mesh
		mm.instance_count = _domes.size()
		for idx in _domes.size():
			mm.set_instance_transform(idx, _domes[idx]["xf"])
			mm.set_instance_color(idx, _domes[idx]["color"])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = _materials["dome_plaster"]
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)

	# Distant Atlas desert mountain silhouette ring (1 draw call, 0 shadow cost, eliminates horizon void!)
	var mtn := MeshInstance3D.new()
	mtn.mesh = Props.build_mountain_ring_mesh()
	mtn.material_override = _materials["mountain_ring"]
	mtn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mtn)


# =============================================================================
# PRIMITIVE GEOMETRY HELPERS (ALL USING scaled_local TO PREVENT SHEAR!)
# =============================================================================
func _slab(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String, solid: bool = true) -> void:
	var min_x := minf(x0, x1)
	var max_x := maxf(x0, x1)
	var min_y := minf(y0, y1)
	var max_y := maxf(y0, y1)
	var min_z := minf(z0, z1)
	var max_z := maxf(z0, z1)
	var size := Vector3((max_x - min_x) * U, (max_z - min_z) * U, (max_y - min_y) * U)
	if size.x <= 0.001 or size.y <= 0.001 or size.z <= 0.001:
		return
	var center := source_to_world((min_x + max_x) * 0.5, (min_y + max_y) * 0.5, (min_z + max_z) * 0.5)
	_box(center, size, finish, solid)


func _rot_slab(cx: float, cy: float, z0: float, sx: float, sy: float, sz: float, yaw_deg: float, finish: String, solid: bool = true) -> void:
	var size := Vector3(sx * U, sz * U, sy * U)
	var center := source_to_world(cx, cy, z0 + sz * 0.5)
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size, SpatialAudio.surface_for_finish(finish))


func _add_oriented_body(center: Vector3, basis: Basis, size: Vector3, surface: StringName = SpatialAudio.SURFACE_CONCRETE) -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(basis, center)
	body.set_meta("surface", surface)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


func _wall_seg(p0: Vector2, p1: Vector2, normal: Vector2, ext0: float, ext1: float, thick: float, z0: float, z1: float, finish: String, solid: bool = true) -> void:
	var diff := p1 - p0
	var length := diff.length()
	if length < 0.5 or z1 <= z0 + 0.5:
		return
	var tangent := diff / length
	var q0 := p0 - tangent * ext0
	var q1 := p1 + tangent * ext1
	var total_len := (q1 - q0).length()
	var mid2 := (q0 + q1) * 0.5 + normal * (thick * 0.5)
	var yaw := atan2(tangent.y, tangent.x)
	var size := Vector3(total_len * U, (z1 - z0) * U, thick * U)
	var center := source_to_world(mid2.x, mid2.y, (z0 + z1) * 0.5)
	var basis := Basis(Vector3.UP, yaw)
	_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size, SpatialAudio.surface_for_finish(finish))


func _wall_ring(poly: Array[Vector2], outward_left: bool, z0: float, z1: float, thick: float, lower_finish: String, upper_finish: String, add_windows: bool = true) -> void:
	var n := poly.size()
	var split_z := lerpf(maxf(z0, -120.0), z1, 0.56)
	for i in n:
		var p_prev := poly[(i - 1 + n) % n]
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		var p_next := poly[(i + 2) % n]
		var e_prev := (p0 - p_prev).normalized()
		var e_cur := (p1 - p0).normalized()
		var e_next := (p_next - p1).normalized()
		var n_prev := Vector2(-e_prev.y, e_prev.x) if outward_left else Vector2(e_prev.y, -e_prev.x)
		var n_cur := Vector2(-e_cur.y, e_cur.x) if outward_left else Vector2(e_cur.y, -e_cur.x)
		var n_next := Vector2(-e_next.y, e_next.x) if outward_left else Vector2(e_next.y, -e_next.x)

		var ext0 := 0.0
		var s0 := e_prev.dot(n_cur)
		if s0 > 0.05:
			var c0 := clampf(n_prev.dot(n_cur), 0.0, 0.99)
			ext0 = minf(thick, thick * (1.0 - c0) / maxf(s0, 0.25))
		var ext1 := 0.0
		var s1 := e_cur.dot(n_next)
		if s1 > 0.05:
			var c1 := clampf(n_cur.dot(n_next), 0.0, 0.99)
			ext1 = minf(thick, thick * (1.0 - c1) / maxf(s1, 0.25))

		var seg_len := p0.distance_to(p1)
		var mid := (p0 + p1) * 0.5
		var top_z := z1
		if outward_left:
			top_z = _outer_height_at(mid)
		var seg_split := minf(split_z, top_z - 70.0)
		if seg_split > z0 + 60.0:
			_wall_seg(p0, p1, n_cur, ext0, ext1, thick, z0, seg_split, lower_finish, true)
			_wall_seg(p0, p1, n_cur, ext0, ext1, thick, seg_split, top_z, upper_finish, true)
			# Carved limestone belt course & parapet coping (non-shadow-casting flat trim -> crisp + zero acne!)
			if seg_len >= 90.0:
				var q0_t := p0 - n_cur * 3.0 + e_cur * 2.5
				var q1_t := p1 - n_cur * 3.0 - e_cur * 2.5
				_wall_seg(q0_t, q1_t, n_cur, 0.0, 0.0, thick + 6.0, seg_split - 5.0, seg_split + 4.0, "stone_trim_flat", false)
				_wall_seg(q0_t, q1_t, n_cur, 0.0, 0.0, thick + 7.5, top_z - 9.0, top_z + 5.0, "stone_trim_flat", false)
		else:
			_wall_seg(p0, p1, n_cur, ext0, ext1, thick, z0, top_z, lower_finish, true)

		var allow_win := add_windows and seg_len >= 210.0 and top_z - seg_split >= 110.0
		if allow_win and mid.x < -500.0 and mid.y >= 690.0 and mid.y <= 1810.0:
			allow_win = false
		if allow_win and mid.x >= 500.0 and mid.x <= 775.0 and mid.y >= 270.0 and mid.y <= 785.0:
			allow_win = false
		if allow_win and mid.x >= 240.0 and mid.x <= 540.0 and mid.y >= 2020.0 and mid.y <= 2610.0:
			allow_win = false
		if allow_win and mid.y > 3040.0 and mid.x > 1000.0:
			allow_win = false
		if allow_win:
			var yaw := rad_to_deg(atan2(e_cur.y, e_cur.x))
			# Shuttered Moroccan windows (UV-mapped louvered teal shutters + recessed barred glass!)
			var count := mini(3, int(seg_len / 195.0))
			for w in count:
				var frac := float(w + 1) / float(count + 1)
				var wp := p0.lerp(p1, frac)
				var w_mid := wp - n_cur * 2.4
				var wz := seg_split + 26.0
				_rot_slab(w_mid.x, w_mid.y, wz, 56.0, 4.5, 64.0, yaw, "window_shutter", false)
				_rot_slab(w_mid.x, w_mid.y, wz - 6.0, 64.0, 8.5, 6.5, yaw, "stone_trim_flat", false)
				_rot_slab(w_mid.x, w_mid.y, wz + 64.0, 66.0, 8.5, 7.0, yaw, "wood_beam", false)
				# Select isolated upper sills. Never drape fabric over a callout.
				var right := Vector3(e_cur.x, 0, -e_cur.y)
				if not outward_left:
					right = -right
				var front := right.cross(Vector3.UP)
				var sill := source_to_world(wp.x, wp.y, wz - 1.0) + front * 0.19
				var key := absi(roundi(wp.x * 3 + wp.y))
				if (mid.y < -550 or mid.y > 1730 or mid.x > 820 or mid.x < -1850 or not outward_left) and absf(wp.x + 439) > 80:
					if key % 5 == 0 or (mid.y < -625 and wp.x > -910 and wp.x < -740):
						_ornament.flowers(sill, right, key)
					elif key % 7 == 1 and not (mid.y > 2750 and wp.x > 1000) and absf(wp.x + 1580) > 90:
						_ornament.rug(sill, right, Courtyard.JADE if wp.x < 0 else Courtyard.CLAY, 1.22)
			# Protruding Moroccan cedar ceiling vigas (rafter beam ends) just below roof parapet!
			if seg_len >= 240.0:
				var viga_count := mini(8, int(seg_len / 68.0))
				var viga_z := top_z - 24.0
				for vi in viga_count:
					var vf := float(vi + 1) / float(viga_count + 1)
					var vp := p0.lerp(p1, vf) - n_cur * 6.0
					_rot_slab(vp.x, vp.y, viga_z, 8.0, 14.0, 8.0, yaw, "wood_beam", false)


func _outer_height_at(mid: Vector2) -> float:
	if mid.y > 2600.0 and mid.x > 900.0:
		return 435.0
	if mid.y > 2400.0 and mid.x < -1200.0:
		return 405.0
	if mid.y < -500.0:
		return 420.0
	if mid.x > 1300.0:
		return 410.0
	return 385.0


func _cap_island_roof(poly: Array[Vector2], roof_z: float) -> void:
	var ccw := PackedVector2Array()
	for i in range(poly.size() - 1, -1, -1):
		ccw.append(poly[i])
	var indices := Geometry2D.triangulate_polygon(ccw)
	var i := 0
	while i + 2 < indices.size():
		var a := source_to_world(ccw[indices[i]].x, ccw[indices[i]].y, roof_z)
		var b := source_to_world(ccw[indices[i + 1]].x, ccw[indices[i + 1]].y, roof_z)
		var c := source_to_world(ccw[indices[i + 2]].x, ccw[indices[i + 2]].y, roof_z)
		var n := (b - a).cross(c - a)
		if n.y <= 0.0:
			_roof_verts.append(a)
			_roof_verts.append(b)
			_roof_verts.append(c)
		else:
			_roof_verts.append(a)
			_roof_verts.append(c)
			_roof_verts.append(b)
		_roof_normals.append(Vector3.UP)
		_roof_normals.append(Vector3.UP)
		_roof_normals.append(Vector3.UP)
		i += 3


func _ramp_y(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String, solid: bool = true, visual: bool = true, thick: float = 28.0) -> void:
	var run := (y1 - y0) * U
	var rise := (z1 - z0) * U
	var width := absf(x1 - x0) * U
	var length := sqrt(run * run + rise * rise)
	var t := thick * U
	var angle := atan2(rise, run)
	var basis := Basis(Vector3.RIGHT, angle)
	var mid_top := source_to_world((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var center := mid_top - (basis * Vector3.UP) * (t * 0.5)
	var size := Vector3(width, t, length)
	if visual:
		_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size, SpatialAudio.surface_for_finish(finish))


func _ramp_x(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String, solid: bool = true, visual: bool = true, thick: float = 28.0) -> void:
	var run := (x1 - x0) * U
	var rise := (z1 - z0) * U
	var depth := absf(y1 - y0) * U
	var length := sqrt(run * run + rise * rise)
	var t := thick * U
	var angle := atan2(rise, run)
	var basis := Basis(Vector3.BACK, angle)
	var mid_top := source_to_world((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var center := mid_top - (basis * Vector3.UP) * (t * 0.5)
	var size := Vector3(length, t, depth)
	if visual:
		_boxes[finish].append(Transform3D(basis.scaled_local(size), center))
	if solid:
		_add_oriented_body(center, basis, size, SpatialAudio.surface_for_finish(finish))


func _stairs_y(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, steps: int, finish: String) -> void:
	_ramp_y(x0, x1, y0, y1, z0, z1, finish, true, false, 24.0)
	var base_z := minf(z0, z1) - 36.0
	for i in steps:
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var sy0 := lerpf(y0, y1, t0)
		var sy1 := lerpf(y0, y1, t1)
		var sz := lerpf(z0, z1, (t0 + t1) * 0.5)
		_slab(x0, x1, sy0, sy1, base_z, sz, finish, false)


func _stairs_x(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, steps: int, finish: String) -> void:
	_ramp_x(x0, x1, y0, y1, z0, z1, finish, true, false, 24.0)
	var base_z := minf(z0, z1) - 36.0
	for i in steps:
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var sx0 := lerpf(x0, x1, t0)
		var sx1 := lerpf(x0, x1, t1)
		var sz := lerpf(z0, z1, (t0 + t1) * 0.5)
		_slab(sx0, sx1, y0, y1, base_z, sz, finish, false)


## Detailed UV-mapped CS2 military/cargo crate (single framed box -> 3x fewer instances, rich corner brackets & braces!).
func _crate(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String = "crate_wood") -> void:
	_slab(x0, x1, y0, y1, z0, z1, finish, true)


## Detailed UV-mapped heavy studded wooden double-door leaf (single slab with iron straps, rivets & latch baked into PBR!).
func _door_leaf(x0: float, y0: float, x1: float, y1: float, z0: float, height: float, thick: float = 10.0) -> void:
	var dx := x1 - x0
	var dy := y1 - y0
	var length := sqrt(dx * dx + dy * dy)
	var yaw := rad_to_deg(atan2(dy, dx))
	var cx := (x0 + x1) * 0.5
	var cy := (y0 + y1) * 0.5
	_rot_slab(cx, cy, z0, length, thick, height, yaw, "wood_door", true)
	var tangent := Vector3(dx, 0, -dy).normalized()
	var mid := source_to_world(cx, cy, z0 + height * 0.487)
	for side: float in [-1.0, 1.0]:
		var latch := mid + (tangent * length * 0.34 + tangent.cross(Vector3.UP) * (thick * 0.5 + 0.35)) * U * side
		_ornament.knocker(latch, tangent * side)


## Moroccan stepped/corbeled stone archway portal (corbels strictly above clear_z -> zero headroom/door impact!).
func _arch_x(x0: float, x1: float, y0: float, y1: float, clear_z: float, top_z: float) -> void:
	_slab(x0, x1, y0, y1, clear_z, top_z, "sandstone", true)
	_slab(x0 - 4, x1 + 4, y0 - 4, y1 + 4, top_z - 8, top_z + 5, "stone_trim", false)
	_slab(x0 - 3, x1 + 3, y0 - 4, y1 + 4, clear_z, clear_z + 10, "stone_trim_flat", false)
	# Decorative keystone + stepped Moroccan corner spandrels tucked cleanly inside lintel height
	var mid_x := (x0 + x1) * 0.5
	_slab(mid_x - 10, mid_x + 10, y0 - 6, y1 + 6, clear_z - 2, clear_z + 16, "stone_trim_flat", false)
	if (x1 - x0) >= 120.0:
		_slab(x0, x0 + 22, y0 - 3, y1 + 3, clear_z - 12, clear_z + 2, "stone_trim_flat", false)
		_slab(x1 - 22, x1, y0 - 3, y1 + 3, clear_z - 12, clear_z + 2, "stone_trim_flat", false)


func _arch_y(x0: float, x1: float, y0: float, y1: float, clear_z: float, top_z: float) -> void:
	_slab(x0, x1, y0, y1, clear_z, top_z, "sandstone", true)
	_slab(x0 - 4, x1 + 4, y0 - 4, y1 + 4, top_z - 8, top_z + 5, "stone_trim", false)
	_slab(x0 - 4, x1 + 4, y0 - 3, y1 + 3, clear_z, clear_z + 10, "stone_trim_flat", false)


## Ribbed 55-gallon industrial steel oil drum (cylinder-UV hoops & scuffs -> 3x fewer instances!).
func _barrel_prop(sx: float, sy: float, z0: float, finish: String = "barrel_red") -> void:
	var diam := 28.0 * U
	var h := 42.0 * U
	var center := source_to_world(sx, sy, z0 + 21.0)
	_cylinders[finish].append(Transform3D(Basis.from_scale(Vector3(diam, h, diam)), center))
	var body := StaticBody3D.new()
	body.position = center
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = diam * 0.5
	shape.height = h
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


## Detailed sculpted Moroccan desert sedan (B Car, Long Car, Outside Long Car).
## Visual uses custom low-poly batched ArrayMesh; solid collision matches exact original cover boxes!
func _car_prop(cx: float, cy: float, z0: float, yaw_deg: float, body_finish: String = "metal_blue") -> void:
	var rad := deg_to_rad(yaw_deg)
	var fwd := Vector2(cos(rad), sin(rad))
	# Exact collision boxes (100% unchanged gameplay cover & head-glitch heights!)
	_add_oriented_body(source_to_world(cx, cy, z0 + 24.0), Basis(Vector3.UP, rad), Vector3(174.0 * U, 28.0 * U, 74.0 * U), SpatialAudio.SURFACE_METAL)
	var cab_x := cx - fwd.x * 8.0
	var cab_y := cy - fwd.y * 8.0
	_add_oriented_body(source_to_world(cab_x, cab_y, z0 + 50.0), Basis(Vector3.UP, rad), Vector3(88.0 * U, 24.0 * U, 66.0 * U), SpatialAudio.SURFACE_METAL)
	# Sculpted low-poly sedan visual instance
	var col := Color("#3f6f83") if body_finish == "metal_blue" else Color("#c2b090")
	_cars.append({
		"xf": Transform3D(Basis(Vector3.UP, rad), source_to_world(cx, cy, z0)),
		"color": col,
	})


## Overhead Moroccan striped cloth market awning with cedar rafters & wall support struts.
func _awning(x0: float, x1: float, y0: float, y1: float, z_beam: float, along_x: bool = true) -> void:
	_slab(x0, x1, y0, y1, z_beam, z_beam + 4.5, "awning", false)
	if along_x:
		var step := maxf(38.0, (x1 - x0) / 5.0)
		var x := x0 + 12.0
		while x < x1 - 6.0:
			_slab(x - 3.5, x + 3.5, y0 - 4.0, y1 + 4.0, z_beam - 5.0, z_beam + 1.5, "wood_beam", false)
			x += step
		# Hanging cloth front valance & wall ledger
		_slab(x0, x1, y0 - 3.0, y0 + 2.0, z_beam - 12.0, z_beam + 2.0, "awning", false)
		_slab(x0, x1, y1 - 5.0, y1 + 3.0, z_beam - 10.0, z_beam + 3.0, "wood_beam", false)
	else:
		var step := maxf(38.0, (y1 - y0) / 5.0)
		var y := y0 + 12.0
		while y < y1 - 6.0:
			_slab(x0 - 4.0, x1 + 4.0, y - 3.5, y + 3.5, z_beam - 5.0, z_beam + 1.5, "wood_beam", false)
			y += step
		_slab(x0 - 3.0, x0 + 2.0, y0, y1, z_beam - 12.0, z_beam + 2.0, "awning", false)
		_slab(x1 - 5.0, x1 + 3.0, y0, y1, z_beam - 10.0, z_beam + 3.0, "wood_beam", false)


## Appends a weathered spray-paint wall stencil quad into the single batched stencil atlas mesh!
func _stencil(key: String, sx: float, sy: float, sz: float, width_u: float, height_u: float, yaw_deg: float = 0.0) -> void:
	var r: Rect2 = STENCIL_UV_RECTS[key]
	var hw := width_u * U * 0.5
	var hh := height_u * U * 0.5
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var center := source_to_world(sx, sy, sz)
	var nrm := basis * Vector3.BACK
	var tl := center + basis * Vector3(-hw, hh, 0.0)
	var tr := center + basis * Vector3(hw, hh, 0.0)
	var br := center + basis * Vector3(hw, -hh, 0.0)
	var bl := center + basis * Vector3(-hw, -hh, 0.0)
	var uv_tl := Vector2(r.position.x, r.position.y)
	var uv_tr := Vector2(r.end.x, r.position.y)
	var uv_br := Vector2(r.end.x, r.end.y)
	var uv_bl := Vector2(r.position.x, r.end.y)
	for p in [tl, tr, br, tl, br, bl]:
		_stencil_verts.append(p)
		_stencil_normals.append(nrm)
	for uv in [uv_tl, uv_tr, uv_br, uv_tl, uv_br, uv_bl]:
		_stencil_uvs.append(uv)


## Caged industrial ceiling light fixture (housing + warm glowing bulb panel).
func _caged_lamp(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	_slab(x0 - 3, x1 + 3, y0 - 3, y1 + 3, z0 + 2, z1 + 3, "metal_rust", false)
	_slab(x0, x1, y0, y1, z0, z1, "lamp", false)
	for i in 4:
		var sy := lerpf(y0, y1, (i + 0.5) * 0.25)
		_slab(x0 - 0.6, x1 + 0.6, sy - 0.48, sy + 0.48, z0 - 0.35, z0 + 0.6, "metal_rust", false)


## High-mounted weathered outdoor AC condenser unit (visual facade articulation, high above gameplay).
func _ac_unit(sx: float, sy: float, sz: float, yaw_deg: float) -> void:
	var rad := deg_to_rad(yaw_deg)
	var n := Vector2(-sin(rad), cos(rad))
	var panel_pos := source_to_world(sx + n.x * 9.5, sy + n.y * 9.5, sz + 12.0)
	_ornament.fan(panel_pos, Vector3(-cos(rad), 0, sin(rad)))
	_rot_slab(sx, sy, sz, 34.0, 16.0, 24.0, yaw_deg, "ac_unit", false)
	_rot_slab(sx + n.x * 8.2, sy + n.y * 8.2, sz + 3.5, 22.0, 2.0, 17.0, yaw_deg, "metal_rust", false)
	# Wall support brackets underneath
	_rot_slab(sx, sy, sz - 5.0, 30.0, 15.0, 5.0, yaw_deg, "metal_rust", false)


## Decorative Moroccan upper-story wooden balcony with balusters (purely visual, mounted high above Z=+240 u).
func _balcony(sx: float, sy: float, sz: float, width_u: float, depth_u: float, yaw_deg: float) -> void:
	var rad := deg_to_rad(yaw_deg)
	var t := Vector2(cos(rad), sin(rad))
	var n := Vector2(-sin(rad), cos(rad))
	_rot_slab(sx, sy, sz, width_u, depth_u, 7.0, yaw_deg, "wood_beam", false)
	# Front railing top bar
	var rail_c := Vector2(sx, sy) + n * (depth_u * 0.5 - 2.5)
	_rot_slab(rail_c.x, rail_c.y, sz + 34.0, width_u, 4.5, 5.0, yaw_deg, "wood_beam", false)
	# Side end posts & evenly spaced balusters
	var posts := maxi(4, int(width_u / 26.0))
	for i in posts + 1:
		var off := lerpf(-width_u * 0.46, width_u * 0.46, float(i) / float(posts))
		var p := rail_c + t * off
		_rot_slab(p.x, p.y, sz + 7.0, 4.0, 4.0, 28.0, yaw_deg, "wood_beam", false)
	# Side returns
	for side: float in [-1.0, 1.0]:
		var sp := Vector2(sx, sy) + t * (side * (width_u * 0.5 - 2.5))
		_rot_slab(sp.x, sp.y, sz + 34.0, 4.5, depth_u, 5.0, yaw_deg, "wood_beam", false)


## Overhead draped power wire segment between two high skyline anchor points (visual only, non-shadow).
func _power_wire(a_src: Vector3, b_src: Vector3, sag_u: float = 28.0, segs: int = 5) -> void:
	var prev := a_src
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var cur := a_src.lerp(b_src, t)
		cur.z -= 4.0 * sag_u * t * (1.0 - t)
		var wa := source_to_world(prev.x, prev.y, prev.z)
		var wb := source_to_world(cur.x, cur.y, cur.z)
		var diff := wb - wa
		var dist := diff.length()
		if dist > 0.05:
			var mid := (wa + wb) * 0.5
			var dir := diff / dist
			var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
			var right := dir.cross(up).normalized()
			var true_up := right.cross(dir).normalized()
			var basis := Basis(dir, true_up, right)
			_boxes["metal_rust"].append(Transform3D(basis.scaled_local(Vector3(dist, 0.026, 0.026)), mid))
		prev = cur


func _palm(sx: float, sy: float, sz: float, yaw_deg: float, scale_factor: float = 1.0) -> void:
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3.ONE * scale_factor), source_to_world(sx, sy, sz))
	_palms.append(xf)


func _dome(sx: float, sy: float, sz: float, radius_u: float, height_u: float, hex_col: String = "#dfd1b8") -> void:
	var s := Vector3(radius_u * U, height_u * U, radius_u * U)
	_domes.append({
		"xf": Transform3D(Basis.from_scale(s), source_to_world(sx, sy, sz)),
		"color": Color(hex_col),
	})


# =============================================================================
# 1. EXACT CS2 POLYGON WALL RINGS, SOLID ISLAND ROOFS & PILLAR
# =============================================================================
func _walls_and_roofs() -> void:
	_wall_ring(POLY_OUTER, true, -220.0, 400.0, 12.0, "sandstone", "plaster", true)

	_wall_ring(POLY_ISLAND_B_MID, false, -220.0, 360.0, 12.0, "sandstone", "plaster", true)
	_cap_island_roof(POLY_ISLAND_B_MID, 360.0)

	_wall_ring(POLY_ISLAND_WEST_MID, false, -220.0, 380.0, 12.0, "sandstone", "plaster", true)
	_cap_island_roof(POLY_ISLAND_WEST_MID, 380.0)

	_wall_ring(POLY_ISLAND_T_CENTER, false, -120.0, 395.0, 12.0, "sandstone", "plaster_warm", true)
	_cap_island_roof(POLY_ISLAND_T_CENTER, 395.0)

	_wall_ring(POLY_ISLAND_LONG_MID, false, -220.0, 415.0, 12.0, "sandstone", "plaster_pale", true)
	_cap_island_roof(POLY_ISLAND_LONG_MID, 415.0)

	_wall_ring(POLY_ISLAND_MID_CT, false, -220.0, 375.0, 12.0, "sandstone", "plaster_warm", true)
	_cap_island_roof(POLY_ISLAND_MID_CT, 375.0)

	# Solid pillar between B Doors and open-top B Window (exact 51.7 u width, authentic CS2 height +272 u).
	_slab(-1345.2, -1293.5, 2296.3, 2649.4, -40.0, 190.0, "sandstone", true)
	_slab(-1345.2, -1293.5, 2110.4, 2649.4, 190.0, 272.0, "plaster", true)
	_slab(-1349.0, -1289.5, 2110.4, 2649.4, 186.0, 194.0, "stone_trim_flat", false)
	_slab(-1349.0, -1289.5, 2110.4, 2649.4, 264.0, 276.0, "stone_trim", false)


# =============================================================================
# 2. T SPAWN, T PLAT, SUICIDE DROP & CS2 HANGING MID-BLOCKER WALL
# =============================================================================
func _t_spawn_and_suicide() -> void:
	_slab(-2230, -340, -1190, -664, -40, 120, "sand_floor", true)
	_slab(-2230, -515, -664, -624, -40, 120, "sand_floor", true)
	# Gentle 10 u desert sand brow across the full Suicide drop-off lip (blocks rear-T crouch peek under tall archway).
	_ramp_y(-515, -340, -664, -624, 120, 130, "sand_floor", true, true, 160.0)
	_slab(-511, -340, -624, -620, -40, 124, "sandstone", true)
	_slab(-511, -340, -624, -618, 124, 130, "stone_trim", true)
	_ramp_x(-340, 140, -1190, -664, 120, 2, "sand_floor", true, true, 160.0)
	_ramp_x(-340, 140, -664, -624, 127, 2, "sand_floor", true, true, 160.0)
	_ramp_x(-340, 140, -624, -620, 124, 0, "sandstone", false, true, 125.0)
	_slab(140, 470, -1190, -624, -40, 2, "sand_floor", true)
	_slab(92, 470, -624, -445, -40, 2, "sand_floor", true)

	_ramp_y(-2230, -955, -664, -624, 120, 124, "cobble", true, true, 48.0)
	_slab(-1776, -955, -624, -131, -40, 124, "cobble", true)
	_slab(-2230, -1776, -624, -540, -40, 124, "cobble", true)
	_stairs_y(-2120, -1776, -540, -160, 124, 16, 12, "stone_trim")
	_slab(-1776, -1748, -624, -131, 124, 170, "stone_trim", true)
	_slab(-1776, -1409, -158, -131, -40, 170, "stone_trim", true)

	_slab(-520, -290, -624, 230, -40, 8, "sand_floor", true)
	_slab(-360, 0, -624, -445, -40, 8, "sand_floor", true)
	_ramp_x(0, 92, -624, -445, 8, 2, "sand_floor", true, true, 48.0)

	# MODERN CS2 HANGING SUICIDE MID-BLOCKER ARCHWAY (spacious Z_bot=+124 u -> 116 u / 2.95 m headroom, Y=-440..-308).
	_slab(-511, -368, -440, -308, 124, 224, "sandstone", true)
	_slab(-511, -368, -440, -308, 224, 384, "plaster_warm", true)
	# Non-overlapping south/north lintel fascia trims (zero coplanar soffit z-fighting!)
	_slab(-510, -369, -444, -440, 124, 134, "stone_trim_flat", false)
	_slab(-510, -369, -308, -304, 124, 134, "stone_trim_flat", false)
	_slab(-510, -369, -444, -304, 220, 229, "stone_trim_flat", false)
	_slab(-510, -369, -444, -304, 376, 390, "stone_trim", false)
	_rot_slab(-439, -442, 264, 54, 4.5, 64, 0.0, "window_shutter", false)
	_rot_slab(-439, -442, 258, 62, 8.5, 6.5, 0.0, "stone_trim_flat", false)
	_rot_slab(-439, -442, 328, 64, 8.5, 7.0, 0.0, "wood_beam", false)
	_caged_lamp(-454, -424, -392, -356, 121.5, 124)

	# Iconic T Spawn & T Plat props (exact SVG positions).
	_crate(-2040, -1851, -948, -860, 120, 172, "crate_wood")
	_crate(-1048, -960, -604, -406, 124, 186, "crate_olive")
	_crate(-956, -899, -692, -641, 120, 166, "crate_wood")
	_crate(-1730, -1635, -310, -215, 124, 180, "crate_wood")
	_crate(-1625, -1555, -260, -195, 124, 162, "crate_olive")
	_barrel_prop(-1510, -220, 124, "barrel_red")
	_crate(-549, -417, -1080, -1027, 120, 164, "crate_wood")
	_barrel_prop(364, -622, 2, "barrel_blue")
	_crate(-510, -455, -185, -75, 8, 56, "crate_wood")
	_crate(-510, -468, -140, -85, 56, 94, "crate_olive")
	# Weathered painted directional wall stencils (centered cleanly on sandstone masonry below belt trim!)
	_stencil("a_long", -181, -452.2, 116, 92, 40, 0.0)
	_stencil("b_tunnels", -735, -643.0, 219, 76, 35, 0.0)


# =============================================================================
# 3. OUTSIDE TUNNELS, UPPER B TUNNELS (WITH SKYLIGHT SUNBEAM), CURVED STAIRS & LOWER TUNNELS
# =============================================================================
func _tunnels() -> void:
	_ramp_y(-2100, -1250, -160, 474, 16, 10, "sand_floor", true, true, 48.0)
	_crate(-1462, -1409, -116, -46, 15, 65, "crate_wood")
	_rot_slab(-1379, 57, 13, 62, 62, 52, 42.0, "crate_olive", true)
	_stairs_y(-1788, -1540, 474, 540, 10, 40, 4, "stone_trim")
	_slab(-2075, -1787, 474, 540, -20, 74, "sandstone", true)
	_slab(-1541, -1305, 474, 540, -20, 74, "sandstone", true)

	_slab(-2075, -1305, 540, 1021, -20, 40, "tunnel_floor", true)
	_arch_x(-1730, -1600, 698, 962, 202, 340)
	_stencil("b", -1665, 694, 248, 68, 68, 0.0)

	_slab(-2205, -1248, 1021, 1418, -20, 40, "tunnel_floor", true)
	_slab(-1248, -1144, 1185, 1285, -150, 40, "tunnel_floor", true)
	# Upper B Tunnels vaulted stone ceiling WITH COLLAPSED SKYLIGHT HOLE!
	_slab(-2220, -1845, 960, 1430, 224, 305, "sandstone", true)
	_slab(-1665, -1010, 960, 1430, 224, 305, "sandstone", true)
	_slab(-1845, -1665, 960, 1135, 224, 305, "sandstone", true)
	_slab(-1845, -1665, 1255, 1430, 224, 305, "sandstone", true)
	# Broken stone & charred timber joists framing the collapsed skylight rim
	_slab(-1854, -1656, 1128, 1142, 218, 232, "stone_trim_flat", false)
	_slab(-1854, -1656, 1248, 1262, 218, 232, "stone_trim_flat", false)
	_slab(-1854, -1838, 1135, 1255, 218, 232, "stone_trim_flat", false)
	_slab(-1672, -1656, 1135, 1255, 218, 232, "stone_trim_flat", false)
	_rot_slab(-1825, 1168, 220, 52, 8, 8, 16.0, "wood_beam", false)
	_rot_slab(-1686, 1228, 222, 46, 8, 8, -24.0, "wood_beam", false)
	# Soft golden volumetric-look sunbeam shafts pouring diagonally through the skylight (1 draw call!)
	_add_skylight_sunbeam()

	_slab(-2198, -2190, 1030, 1405, 40, 224, "tunnel_liner", false)
	for rib_x in [-2060, -1900, -1560, -1380]:
		_slab(rib_x - 12, rib_x + 12, 1021, 1405, 206, 226, "stone_trim_flat", false)
		# Arched rib corner corbels along north/south tunnel walls
		_slab(rib_x - 11, rib_x + 11, 1021, 1044, 186, 208, "stone_trim_flat", false)
		_slab(rib_x - 11, rib_x + 11, 1384, 1405, 186, 208, "stone_trim_flat", false)
		_caged_lamp(rib_x - 9, rib_x + 9, 1185, 1235, 200, 208)

	_crate(-2195, -2050, 1292, 1412, 40, 126, "crate_wood")
	_rot_slab(-1804, 1276, 40, 56, 56, 54, 24.0, "crate_olive", true)
	_crate(-1325, -1245, 1198, 1275, 40, 96, "crate_wood")
	_crate(-1245, -1180, 1200, 1275, 40, 76, "crate_olive")

	# CURVED STAIRWELL (Upper Tunnels +40 u -> Lower Tunnels -108 u)
	_stairs_x(-1248, -1144, 1021, 1185, 40, -24, 6, "stone_trim")
	_slab(-1144, -1018, 1021, 1185, -150, -24, "tunnel_floor", true)
	_slab(-1152, -1136, 1021, 1185, -150, -26, "tunnel_floor", true)
	_stairs_y(-1144, -1018, 1185, 1314, -24, -108, 6, "stone_trim")
	_slab(-1230, -1015, 1185, 1320, 86, 305, "sandstone", true)

	# LOWER B TUNNELS
	_slab(-1225, -538, 1312, 1545, -152, -108, "tunnel_floor", true)
	_ramp_x(-538, -488, 1350, 1545, -108, -120, "tunnel_floor", true, true, 32.0)
	_slab(-1230, -508, 1305, 1550, 72, 175, "sandstone", true)
	for lx in [-1060, -860, -660]:
		_slab(lx - 11, lx + 11, 1312, 1540, 56, 74, "stone_trim_flat", false)
		_caged_lamp(lx - 8, lx + 8, 1405, 1455, 51, 58)
	_crate(-1215, -1140, 1464, 1536, -108, -56, "crate_wood")
	_crate(-859, -789, 1314, 1388, -108, -56, "crate_olive")

	# UPPER TUNNELS -> B SITE EXIT CORRIDOR
	_slab(-2050, -1918, 1418, 1790, -20, 40, "tunnel_floor", true)
	_ramp_y(-2050, -1918, 1790, 1870, 40, 4, "tunnel_floor", true, true, 36.0)
	_arch_x(-2050, -1918, 1410, 1795, 200, 320)
	_caged_lamp(-1990, -1978, 1580, 1650, 194, 202)


func _add_skylight_sunbeam() -> void:
	# Single 4-triangle crossed sunbeam ArrayMesh tilted along the afternoon sun vector (1 draw call total!).
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_SUNBEAM
	mat.set_shader_parameter("beam_color", Color("#ffe5b0"))
	mat.set_shader_parameter("intensity", 0.22)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var hw := 1.95
	var hh := 3.10
	for angle_deg: float in [0.0, 75.0]:
		var b := Basis(Vector3.UP, deg_to_rad(angle_deg))
		var n := b * Vector3.BACK
		var tl := b * Vector3(-hw, hh, 0.0)
		var tr := b * Vector3(hw, hh, 0.0)
		var br := b * Vector3(hw, -hh, 0.0)
		var bl := b * Vector3(-hw, -hh, 0.0)
		for p in [tl, tr, br, tl, br, bl]:
			verts.append(p)
			norms.append(n)
		for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			uvs.append(uv)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = source_to_world(-1725.0, 1175.0, 142.0)
	mi.rotation_degrees = Vector3(22.0, -34.0, -24.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# =============================================================================
# 4. BOMBSITE B, B BACK PLAT, B CAR, B DOORS & OPEN-TOP B WINDOW WITH SCAFFOLDING
# =============================================================================
func _b_site() -> void:
	_slab(-2215, -1320, 1595, 2885, -36, 4, "cobble", true)

	_slab(-1732, -1345, 2480, 2880, 0, 10, "cobble", true)
	_ramp_y(-1732, -1345, 2445, 2480, 4, 10, "stone_trim", true, true, 16.0)
	_slab(-1722, -1355, 2485, 2496, 10.0, 11.0, "site_paint", false)
	_slab(-1722, -1355, 2858, 2869, 10.0, 11.0, "site_paint", false)
	_slab(-1722, -1711, 2485, 2869, 10.0, 11.0, "site_paint", false)
	_slab(-1366, -1355, 2485, 2869, 10.0, 11.0, "site_paint", false)

	_slab(-2215, -1732, 2445, 3145, -20, 36, "cobble", true)
	_ramp_y(-1980, -1860, 2355, 2445, 4, 36, "stone_trim", true, true, 24.0)
	_slab(-2137, -1980, 2445, 2464, 36, 58, "stone_trim", true)
	_slab(-1860, -1732, 2445, 2464, 36, 58, "stone_trim", true)
	_slab(-1750, -1732, 2445, 2875, 10, 58, "stone_trim", true)

	_crate(-1862, -1754, 2322, 2427, 4, 92, "crate_wood")
	_crate(-1669, -1596, 2506, 2581, 10, 68, "crate_wood")
	_crate(-1669, -1615, 2525, 2578, 68, 114, "crate_olive")
	_rot_slab(-1583, 2755, 10, 68, 68, 56, 24.0, "crate_wood", true)
	_crate(-2122, -2023, 2448, 2504, 36, 86, "crate_olive")
	_crate(-2121, -2027, 2823, 2889, 36, 94, "crate_wood")
	_crate(-1968, -1886, 3061, 3136, 36, 96, "crate_wood")
	_crate(-2007, -1928, 3008, 3059, 36, 76, "crate_olive")
	_crate(-1862, -1783, 1794, 1868, 4, 78, "crate_wood")
	_rot_slab(-1603, 1700, 4, 68, 68, 56, 42.0, "crate_olive", true)
	_car_prop(-1591, 1870, 4, 32.0, "metal_blue")
	_barrel_prop(-1369, 2377, 4, "barrel_red")
	_barrel_prop(-1369, 2341, 4, "barrel_blue")
	_barrel_prop(-1774, 2783, 36, "barrel_red")
	_barrel_prop(-1816, 2667, 36, "barrel_red")
	_barrel_prop(-1842, 2641, 36, "barrel_blue")

	# B DOORS
	_ramp_x(-1365, -1285, 2110, 2296, 4, 10, "cobble", true, true, 24.0)
	_slab(-1345.2, -1293.5, 2110.4, 2296.3, 150.0, 190.0, "sandstone", true)
	_slab(-1348.5, -1290.2, 2110.4, 2296.3, 150.0, 160.0, "stone_trim_flat", false)
	# Heavy wooden door jamb posts framing B Doors
	_slab(-1336, -1302, 2106, 2116, 4, 152, "wood_beam", false)
	_slab(-1336, -1302, 2290, 2300, 4, 152, "wood_beam", false)
	_door_leaf(-1323.0, 2296.0, -1361.0, 2216.0, 4.0, 144.0)
	_door_leaf(-1322.0, 2109.0, -1280.0, 2195.0, 4.0, 144.0)

	# OPEN-TOP B WINDOW + ENHANCED TIMBER SCAFFOLDING
	_slab(-1345.2, -1293.5, 2649.4, 2714.3, -20.0, 114.0, "sandstone", true)
	_slab(-1347.5, -1291.2, 2649.4, 2714.3, 114.0, 122.0, "stone_trim", true)
	_crate(-1486, -1395, 2586, 2666, 10, 58, "crate_wood")
	_crate(-1425, -1345, 2645, 2714, 10, 82, "crate_olive")
	# Scaffolding deck & approach ramp using weathered timber planks (`scaff_wood`) + sturdy cross-braced frame!
	_slab(-1294, -1105, 2580, 2715, 70, 82, "scaff_wood", true)
	_slab(-1294, -1105, 2580, 2588, 60, 72, "wood_beam", false)
	_slab(-1294, -1105, 2706, 2714, 60, 72, "wood_beam", false)
	for sx_post in [-1284, -1198, -1114]:
		_slab(sx_post - 4.5, sx_post + 4.5, 2582, 2592, 10, 72, "wood_beam", false)
		_slab(sx_post - 4.5, sx_post + 4.5, 2704, 2714, 10, 72, "wood_beam", false)
	# Cross-ledger braces beneath scaffolding deck
	_slab(-1284, -1114, 2584, 2590, 34, 41, "wood_beam", false)
	_slab(-1284, -1114, 2706, 2712, 34, 41, "wood_beam", false)
	# Steel diagonal bracing struts along front of scaffolding (non-solid visual realism!)
	_power_wire(Vector3(-1284, 2587, 16), Vector3(-1198, 2587, 68), 0.0, 1)
	_power_wire(Vector3(-1198, 2587, 16), Vector3(-1114, 2587, 68), 0.0, 1)
	_ramp_y(-1294, -1155, 2340, 2580, 10, 82, "scaff_wood", true, true, 14.0)
	# Stringer side beams framing the scaffolding wooden ramp
	_ramp_y(-1294, -1286, 2340, 2580, 14, 86, "wood_beam", false, true, 10.0)
	_ramp_y(-1163, -1155, 2340, 2580, 14, 86, "wood_beam", false, true, 10.0)
	_crate(-1105, -1053, 2577, 2714, 10, 134, "crate_wood")

	_stencil("b", -1346, 2465, 133, 76, 76, -90.0)
	_stencil("b", -1585, 2870, 218, 76, 76, 0.0)


# =============================================================================
# 5. TOP MID, PALM, MID SLOPE, LOWER MID, XBOX, CATWALK, MID DOORS & CT MID
# =============================================================================
func _mid_and_catwalk() -> void:
	_slab(-760, -126, 190, 735, -40, 8, "sand_floor", true)
	_ramp_x(-126, 118, 240, 545, 8, 2, "sand_floor", true, true, 48.0)
	_slab(118, 520, 240, 545, -40, 2, "sand_floor", true)

	_ramp_y(-555, -243, 735, 1303, 8, -120, "sand_floor", true, true, 40.0)
	_slab(-625, -243, 1303, 2055, -160, -120, "sand_floor", true)

	_ramp_y(-243, -120, 735, 785, 8, 2, "cobble", true, true, 40.0)
	_slab(-243, -120, 785, 1545, -150, 2, "cobble", true)
	_slab(-248, -234, 779, 1378, 2, 26, "stone_trim", true)
	_slab(-136, 515, 1305, 1620, -40, 2, "cobble", true)
	_slab(385, 515, 1620, 1770, -40, 2, "cobble", true)

	# XBOX
	_crate(-355, -243, 1384, 1481, -120, -58, "crate_wood")
	_slab(-335, -243, 1372, 1384, -120, -96, "stone_trim_flat", false)

	# MID DOORS
	_arch_x(-515, -318, 1600, 1650, 26, 248)
	_slab(-514, -504, 1614, 1634, -120, 28, "wood_beam", false)
	_slab(-328, -318, 1614, 1634, -120, 28, "wood_beam", false)
	_door_leaf(-513.0, 1626.0, -435.0, 1578.0, -120.0, 144.0)
	_door_leaf(-320.0, 1622.0, -397.0, 1670.0, -120.0, 144.0)

	_barrel_prop(-230, 570, 8, "barrel_red")
	_barrel_prop(-199, 570, 8, "barrel_blue")
	_crate(-650, -545, 654, 732, 8, 62, "crate_wood")
	_crate(426, 510, 1347, 1432, 2, 56, "crate_wood")

	# CT MID roadway (authentic CS2 weathered dusty asphalt road from CT Spawn -> CT Mid!)
	_slab(-740, 530, 1985, 2580, -160, -120, "asphalt_road", true)
	_ramp_x(-1160, -740, 2040, 2580, 10, -120, "sand_floor", true, true, 40.0)
	_slab(-1285, -1160, 2040, 2720, -40, 10, "sand_floor", true)
	_slab(-1345, -1285, 2296, 2720, -40, 10, "sand_floor", true)
	_slab(-1345, -1285, 2040, 2110, -40, 10, "sand_floor", true)
	_slab(-1160, -1050, 2570, 2720, -40, 10, "sand_floor", true)

	# CT Mid dumpster/container against north wall
	_rot_slab(-465, 2506, -120, 240, 74, 84, -6.0, "metal_blue", true)
	_rot_slab(-465, 2506, -36, 246, 78, 6, -6.0, "metal_rust", false)
	_rot_slab(-465, 2506, -120, 246, 78, 5, -6.0, "metal_rust", false)
	_crate(-1178, -1122, 2052, 2124, 10, 62, "crate_olive")
	_crate(-1122, -1046, 2052, 2120, 10, 72, "crate_wood")
	_crate(-220, -148, 2220, 2300, -120, -64, "crate_wood")
	_crate(-146, -80, 1988, 2056, -120, -70, "crate_olive")
	_rot_slab(42, 2299, -120, 96, 96, 54, 42.0, "crate_olive", true)


# =============================================================================
# 6. CT SPAWN UNDERPASS, SHORT STAIRS, A SHORT OVERPASS (+96) & JULY 2024 BOOST
# =============================================================================
func _ct_spawn_and_short() -> void:
	_slab(267, 535, 2565, 2605, -160, 70, "sandstone", true)
	_slab(280, 516, 2015, 2042, -160, 70, "sandstone", true)
	_slab(512, 535, 2416, 2605, -160, 96, "sandstone", true)
	# Underpass concrete bridge girders, support corbels & warm caged CT lamp
	for ry in [2100, 2260, 2460]:
		_slab(268, 525, ry - 10, ry + 10, 58, 70, "stone_trim_flat", false)
	_slab(268, 525, 2042, 2064, 42, 70, "stone_trim_flat", false)
	_slab(268, 525, 2542, 2565, 42, 70, "stone_trim_flat", false)
	_caged_lamp(380, 420, 2320, 2400, 62, 69)

	_stairs_y(255.3, 385.0, 1620.0, 1815.0, 2.0, 96.0, 9, "stone_trim")
	_slab(382, 396, 1755, 1815, 0, 96, "stone_trim", true)
	_slab(385, 515, 1765, 1785, 0, 96, "sandstone", true)

	_slab(385, 527, 1770, 2416, 68, 96, "cobble", true)
	_slab(254, 385, 1815, 2416, 68, 96, "cobble", true)
	_slab(254, 527, 2416, 2786, 68, 96, "cobble", true)
	# Full-height Moroccan west wall along A Short Overpass
	_slab(251, 260, 2038, 2565, 66, 99, "stone_trim_flat", false)
	_slab(256, 282, 2036, 2566, 96, 224, "sandstone", true)
	_slab(256, 282, 2036, 2566, 224, 385, "plaster", true)
	_slab(253, 285, 2040, 2562, 219, 228, "stone_trim_flat", false)
	_slab(253, 285, 2040, 2562, 376, 390, "stone_trim", false)
	for wy: float in [2195.0, 2405.0]:
		_rot_slab(254.0, wy, 250.0, 56.0, 4.5, 64.0, 90.0, "window_shutter", false)
		_rot_slab(254.0, wy, 244.0, 64.0, 8.5, 6.5, 90.0, "stone_trim_flat", false)
		_rot_slab(254.0, wy, 314.0, 66.0, 8.5, 7.0, 90.0, "wood_beam", false)
	# Protruding vigas along A Short Overpass west facade
	for vy in range(2090, 2540, 68):
		_rot_slab(250.0, float(vy), 362.0, 8.0, 14.0, 8.0, 90.0, "wood_beam", false)
	_crate(428, 508, 1961, 2036, 96, 152, "crate_wood")

	# CT-TO-LONG ELEVATOR RAMP (dusty asphalt roadway climbing -120 u -> 0 u)
	_ramp_x(527, 990, 2015, 2416, -120, 0, "asphalt_road", true, true, 40.0)
	_slab(990, 1260, 2015, 2315, -40, 0, "asphalt_road", true)
	_slab(990, 1029, 2315, 2416, -40, 0, "asphalt_road", true)
	_slab(527, 1029, 2414, 2444, -160, 96, "sandstone", true)
	_slab(1029, 1260, 2315, 2444, -40, 56, "sandstone", true)
	for rx in range(565, 880, 44):
		_slab(rx, rx + 14, 2020, 2070, -118, -32, "stone_trim_flat", false)

	# CS2 JULY 2024 CT-TO-SHORT SOLO SELF-BOOST CRATES
	_crate(725, 805, 2312, 2410, -120, -12, "crate_wood")
	_slab(628, 725, 2300, 2412, -120, -32, "stone_trim", true)
	_crate(628, 725, 2300, 2412, -32, 25, "crate_wood")
	_slab(538, 628, 2298, 2414, -120, -48, "stone_trim", true)
	_crate(538, 628, 2298, 2414, -48, 12, "crate_wood")
	_crate(538, 628, 2298, 2414, 12, 67, "crate_olive")
	_stencil("short", 282.65, 2292, 166, 88, 39, 90.0)


# =============================================================================
# 7. OUTSIDE LONG, LONG DOORS (BEDROOM), BLUE CONTAINER, PIT, LONG A, A RAMP & A SITE
# =============================================================================
func _long_and_a_site() -> void:
	_slab(92, 785, -445, 275, -40, 2, "sand_floor", true)
	_slab(92, 515, 275, 310, -40, 2, "sand_floor", true)
	_car_prop(665, -59, 2, 76.0, "car_beige")
	_crate(118, 208, -164, -102, 2, 56, "crate_wood")
	_rot_slab(168, -49, 2, 68, 68, 46, 18.0, "crate_olive", true)
	_barrel_prop(138, 69, 2, "barrel_red")

	# LONG DOORS / BEDROOM
	_ramp_y(515, 765, 275, 310, 2, 0, "tunnel_floor", true, true, 32.0)
	_slab(515, 765, 310, 755, -40, 0, "tunnel_floor", true)
	_slab(508, 772, 275, 775, 196, 268, "sandstone", true)
	# Bedroom ceiling rafters + warm caged lamp
	for by in [390, 530, 670]:
		_slab(519, 760, by - 9, by + 9, 184, 198, "wood_beam", false)
	_caged_lamp(620, 665, 500, 560, 188, 196)
	_arch_x(550, 725, 275, 315, 140, 205)
	_arch_x(550, 725, 730, 775, 140, 205)
	_door_leaf(559.0, 299.0, 610.0, 344.0, 0.0, 138.0)
	_door_leaf(718.0, 299.0, 670.0, 252.0, 0.0, 138.0)
	_door_leaf(559.0, 743.0, 610.0, 790.0, 0.0, 138.0)
	_door_leaf(719.0, 748.0, 670.0, 700.0, 0.0, 138.0)
	_crate(680, 756, 597, 710, 0, 58, "crate_wood")
	_crate(702, 756, 635, 706, 58, 102, "crate_olive")

	# LONG CORNER & LONG A AVENUE
	_slab(495, 1274, 755, 1225, -40, 0, "sand_floor", true)
	_slab(1274, 1795, 820, 1225, -40, 0, "sand_floor", true)

	# BLUE CONTAINER (corrugated steel + corner castings + vertical cargo door locking bars!)
	_slab(712, 892, 1094, 1213, 0, 98, "metal_blue", true)
	_slab(709, 895, 1091, 1216, 93, 100, "metal_rust", false)
	_slab(709, 895, 1091, 1216, 0, 5, "metal_rust", false)
	# Corner steel vertical posts & cargo door locking rods on east end
	for cx in [712, 892]:
		for cy in [1094, 1213]:
			_slab(cx - 4, cx + 4, cy - 4, cy + 4, 0, 100, "metal_rust", false)
	for dy in [1124, 1144, 1166, 1186]:
		_slab(891, 895, dy - 2, dy + 2, 6, 94, "metal_rust", false)
	_crate(901, 971, 1140, 1213, 0, 35, "crate_wood")
	_barrel_prop(830, 799, 0, "barrel_red")

	# PIT WEST SIDEWALK & PIT
	_slab(945, 1274, 195, 760, -40, 0, "sand_floor", true)
	_slab(1262, 1278, 195, 775, -210, 16, "stone_trim", true)
	_slab(1274, 1592, 180, 300, -218, -182, "sand_floor", true)
	_ramp_y(1274, 1592, 300, 820, -182, 0, "sand_floor", true, true, 36.0)
	_crate(1278, 1326, 305, 375, -182, -124, "crate_wood")

	# PIT PLAT
	_slab(1588, 1604, 285, 780, -210, 62, "sandstone", true)
	_slab(1592, 1795, 285, 680, -210, 56, "cobble", true)
	_stairs_y(1592, 1795, 680, 820, 56, 0, 6, "stone_trim")

	# LONG A AVENUE & LONG CAR ALCOVE (dusty asphalt street + stone roadside curb strips!)
	_slab(1216, 1810, 1225, 2240, -40, 0, "asphalt_road", true)
	_slab(1625, 1810, 2240, 2292, -40, 0, "asphalt_road", true)
	# Subtle weathered road dash markings, stone transition threshold & roadside curb trim along Long A (0.5 u flat visual)
	for my in range(1320, 2060, 190):
		_slab(1426, 1436, my, my + 82, 0.0, 0.4, "road_marking", false)
	_slab(1250, 1612, 1216, 1234, 0.0, 0.45, "stone_trim_flat", false)
	_slab(1250, 1272, 1225, 1995, 0.0, 0.6, "stone_trim_flat", false)
	_slab(1590, 1612, 1225, 1640, 0.0, 0.6, "stone_trim_flat", false)
	_car_prop(1692, 2033, 0, 105.0, "metal_blue")
	_crate(1715, 1788, 1006, 1032, 0, 32, "crate_wood")

	# A RAMP & GOOSE & A SITE PLATFORM
	_ramp_y(1260, 1630, 2240, 2840, 0, 128, "cobble", true, true, 48.0)
	_slab(1260, 1280, 2240, 2840, -40, 0, "sandstone", true)
	_slab(1007, 1630, 2840, 3090, -20, 128, "cobble", true)
	_ramp_y(1007, 1260, 2765, 2840, 96, 128, "stone_trim", true, true, 32.0)

	_slab(527, 1260, 2416, 2765, 56, 96, "cobble", true)
	_slab(527, 1007, 2765, 2790, 56, 96, "cobble", true)
	_slab(1029, 1260, 2315, 2416, 56, 96, "cobble", true)
	_slab(1246, 1264, 2605, 2820, 60, 148, "stone_trim", true)

	# Painted CS2 red A Bombsite zone border lines
	_slab(965, 1255, 2610, 2622, 96.0, 97.0, "site_paint", false)
	_slab(965, 977, 2425, 2622, 96.0, 97.0, "site_paint", false)
	_slab(965, 1035, 2425, 2437, 96.0, 97.0, "site_paint", false)
	_slab(1025, 1255, 2320, 2332, 96.0, 97.0, "site_paint", false)
	_slab(1243, 1255, 2320, 2622, 96.0, 97.0, "site_paint", false)

	_rot_slab(1029, 2465, 96, 62, 66, 58, 10.0, "crate_wood", true)
	_rot_slab(1038, 2539, 96, 66, 68, 96, 8.0, "crate_olive", true)
	_crate(1187, 1255, 2478, 2546, 96, 152, "crate_wood")
	_crate(575, 637, 2713, 2782, 96, 154, "crate_wood")
	_crate(642, 705, 2711, 2781, 96, 168, "crate_olive")
	_crate(264, 396, 2696, 2781, 96, 142, "crate_wood")
	_barrel_prop(859, 2737, 96, "barrel_red")
	_barrel_prop(878, 2703, 96, "barrel_blue")
	_barrel_prop(769, 2449, 96, "barrel_red")
	_barrel_prop(729, 2449, 96, "barrel_red")
	_barrel_prop(552, 2560, 96, "barrel_blue")
	_barrel_prop(528, 2601, 96, "barrel_red")
	_barrel_prop(1295, 2839, 128, "barrel_red")
	_barrel_prop(1339, 2847, 128, "barrel_blue")

	# Iconic bold weathered spray-paint A Site & Goose wall murals!
	_stencil("a", 1185, 3074, 245, 92, 92, 0.0)
	_stencil("goose", 1445, 3074, 224, 156, 78, 0.0)
	_stencil("a_site", 1220.6, 1650, 112, 109, 46, 90.0)


# =============================================================================
# 8. MOROCCAN ARCHITECTURE, BALCONIES, UTILITY WIRES, PALM TREES & MEDINA SKYLINE
# =============================================================================
func _architectural_details() -> void:
	# Cantilevered striped cloth market awnings & wooden shade pergolas
	_awning(-378, -260, -140, 120, 245, false)
	_awning(-240, -130, 860, 1140, 235, false)
	_awning(580, 820, 2660, 2775, 265, true)
	_awning(1480, 1610, 1250, 1520, 235, false)
	_awning(-1920, -1580, 560, 690, 225, true)
	_awning(-980, -700, 2450, 2565, 195, true)

	# Decorative upper-story Moroccan wooden balconies & outdoor AC units (high above playable space, zero window overlap!)
	_balcony(1600.0, 1420.0, 246.0, 124.0, 30.0, -90.0) # Long A east facade balcony
	_balcony(-114.0, 960.0, 264.0, 120.0, 28.0, 90.0)   # Mid east balcony overlooking Catwalk
	_balcony(770.0, 2772.0, 270.0, 132.0, 28.0, 180.0)  # A Short north wall balcony
	_ac_unit(1258.2, 1960.0, 226.0, -90.0)              # Long A west upper facade
	_ac_unit(-532.5, 1056.0, 228.0, 90.0)                # Mid west upper facade
	_ac_unit(-760.0, 2562.0, 206.0, 180.0)              # CT Mid north facade
	_ac_unit(390.0, 2772.0, 252.0, 180.0)               # A Short NW facade
	_ac_unit(-1354.0, 2510.0, 214.0, 90.0)              # B Site pillar upper face
	_ac_unit(-78.0, -456.0, 254.0, 180.0)               # T Spawn center facade (beside window, facing South!)

	# Subtle wall pilasters terminating cleanly below limestone belt courses (strictly flush on straight walls!)
	for py in [1150, 1340, 1520]:
		_slab(1606, 1616, py - 10, py + 10, 0, 174, "stone_trim_flat", false)
	for px in [-1680, -1420, -1120, -820]:
		_slab(px - 10, px + 10, -1082, -1072, 120, 178, "stone_trim_flat", false)

	# Iconic overhead draped utility wires spanning streets high in the sky (Z = +340..+410 u, 0 collision!)
	_power_wire(Vector3(1250, 1180, 395), Vector3(1612, 1280, 385), 34.0, 6)  # Across Long A
	_power_wire(Vector3(1250, 1680, 395), Vector3(1612, 1760, 390), 30.0, 6)  # Across Long A north
	_power_wire(Vector3(-512, 880, 370), Vector3(-126, 980, 395), 26.0, 6)    # Across Mid / Catwalk
	_power_wire(Vector3(-589, 1840, 352), Vector3(-320, 1790, 365), 22.0, 5)  # Across Mid Doors sky
	_power_wire(Vector3(-1293, 2180, 270), Vector3(-1052, 2571, 375), 28.0, 6)# Across CT Mid west
	_power_wire(Vector3(-2120, 2520, 390), Vector3(-1345, 2450, 272), 38.0, 6)# Across B Site sky
	_power_wire(Vector3(-960, -640, 375), Vector3(-368, -440, 385), 26.0, 6)  # Across T Spawn / Suicide

	# Second-story terraced Moroccan adobe volumes on interior islands + rooftop parapets & chimneys
	_slab(-310, 40, -340, 180, 395, 485, "plaster_warm", false)
	_slab(-318, 48, -348, 188, 480, 492, "stone_trim_flat", false)
	_slab(-240, 180, 1630, 1940, 375, 465, "plaster_pale", false)
	_slab(-248, 188, 1622, 1948, 460, 472, "stone_trim_flat", false)
	_slab(580, 1150, 1300, 1940, 415, 515, "plaster", false)
	_slab(572, 1158, 1292, 1948, 510, 522, "stone_trim_flat", false)
	_slab(680, 920, 1440, 1720, 515, 585, "plaster_warm", false) # Stepped 3rd-tier rooftop turret
	_slab(672, 928, 1432, 1728, 580, 592, "stone_trim_flat", false)
	_slab(-50, 410, 560, 1210, 415, 495, "plaster_pale", false)
	_slab(-58, 418, 552, 1218, 490, 502, "stone_trim_flat", false)
	_slab(-1200, -680, 1620, 1980, 360, 445, "plaster_warm", false)
	_slab(-1208, -672, 1612, 1988, 440, 452, "stone_trim_flat", false)
	_slab(-1240, -680, 100, 740, 380, 470, "plaster_pale", false)
	_slab(-1248, -672, 92, 748, 465, 477, "stone_trim_flat", false)
	_slab(-900, -560, -580, 140, 380, 455, "plaster", false)
	_slab(-908, -552, -588, 148, 450, 462, "stone_trim_flat", false)

	# Authentic multi-tiered Moroccan Medina / Kasbah skyline clusters + mosque cupolas & minarets!
	# West B Medina Mosque & Minaret Tower
	_slab(-3080, -2380, 2220, 3360, -120, 580, "skyline", false)
	_slab(-2940, -2520, 2420, 3040, 580, 680, "plaster_pale", false)
	_dome(-2730, 2730, 675, 175.0, 150.0, "#e5d7be")
	_slab(-2980, -2740, 3060, 3300, 580, 960, "plaster_warm", false) # Slender B Minaret
	_slab(-2996, -2724, 3044, 3316, 952, 976, "stone_trim_flat", false)
	_dome(-2860, 3180, 972, 96.0, 125.0, "#d8c3a0")

	# East A Goose Kasbah Mosque & Tower (visible looking up A Ramp and from Pit!)
	_slab(1940, 2660, 2420, 3580, -120, 560, "skyline", false)
	_slab(2040, 2500, 2640, 3260, 560, 670, "plaster", false)
	_dome(2270, 2950, 665, 195.0, 165.0, "#eadcc4")
	_slab(2160, 2380, 3280, 3500, 560, 980, "plaster_pale", false) # Iconic East A Minaret
	_slab(2144, 2396, 3264, 3516, 972, 996, "stone_trim_flat", false)
	_dome(2270, 3390, 992, 92.0, 130.0, "#d6b38b")

	# North behind CT Spawn / Mid stepped Moroccan quarter
	_slab(-820, 480, 3320, 4050, -120, 540, "skyline", false)
	_slab(-620, -120, 3420, 3860, 540, 650, "plaster_warm", false)
	_slab(80, 440, 3440, 3880, 540, 635, "plaster_pale", false)
	_dome(-370, 3640, 645, 145.0, 125.0, "#e2d3b7")

	# East behind Long A & Pit stepped terraced houses
	_slab(1980, 2620, -80, 1180, -120, 510, "skyline", false)
	_slab(2060, 2480, 160, 740, 510, 600, "plaster_warm", false)
	_slab(2080, 2460, 820, 1140, 510, 575, "plaster_pale", false)

	# West & South T-Spawn stepped Moroccan hillside quarters
	_slab(-2940, -2360, -1280, -120, -120, 520, "skyline", false)
	_slab(-2800, -2420, -980, -340, 520, 610, "plaster", false)
	_slab(-1080, 520, -1980, -1380, -120, 540, "skyline", false)
	_slab(-720, -160, -1820, -1440, 540, 650, "plaster_warm", false)
	_dome(-440, -1630, 645, 150.0, 130.0, "#e5d7be")

	# Iconic Moroccan Date Palm Trees framing Dust2's skyline (strictly outside playable bounds -> 0 collision!)
	_palm(1740, 3190, 120, 22.0, 1.15)    # A Goose east palm
	_palm(1020, 3195, 125, 145.0, 1.20)   # A Site north-west palm
	_palm(1880, 2360, 20, 74.0, 1.12)     # Long A / Car backdrop palm
	_palm(1895, 1120, 20, 210.0, 1.08)    # Long A east palm
	_palm(1890, 240, 40, 315.0, 1.10)     # Pit Plat outer palm
	_palm(-2260, 2940, 40, 48.0, 1.15)    # B Site west palm
	_palm(-1720, 2980, 40, 185.0, 1.24)   # B Site north palm
	_palm(-1180, 2820, 20, 260.0, 1.08)   # B Window / CT Mid backdrop palm
	_palm(-2280, 1600, 40, 12.0, 1.02)    # Outside Upper Tunnels west palm
	_palm(-2310, -480, 110, 95.0, 1.14)   # T Plat west palm
	_palm(-1480, -1190, 110, 165.0, 1.10) # T Spawn south palm
	_palm(-620, -1210, 110, 290.0, 1.18)  # T Spawn center-south palm
	_palm(540, -960, 20, 35.0, 1.10)      # Outside Long south-east palm
	_palm(-140, 2670, -60, 125.0, 1.22)   # CT Spawn north palm peering over CT Mid!


func _add_courtyard_detail() -> void:
	# Right vectors point across each facade as seen from its street.
	const EAST := Vector3.RIGHT
	const WEST := Vector3.LEFT
	const SOUTH := Vector3.BACK
	const NORTH := Vector3.FORWARD
	_ornament.portal(source_to_world(-1351, 2203, 151), SOUTH, 4.61, 1.86, Courtyard.JADE)
	_ornament.portal(source_to_world(-1288, 2203, 151), NORTH, 4.61, 1.86, Courtyard.JADE)
	_ornament.portal(source_to_world(-416, 1593, 27), EAST, 4.79, 2.27, Courtyard.CLAY)
	_ornament.portal(source_to_world(-416, 1657, 27), WEST, 4.79, 2.27, Courtyard.CLAY)
	_ornament.portal(source_to_world(638, 268, 141), EAST, 4.38, 1.42, Courtyard.CLAY)
	_ornament.portal(source_to_world(638, 782, 141), WEST, 4.38, 1.42, Courtyard.CLAY)
	_ornament.portal(source_to_world(-440, -446, 125), EAST, 3.52, 1.56, Courtyard.JADE)
	_ornament.portal(source_to_world(-1984, 1801, 201), WEST, 3.26, 1.66, Courtyard.JADE)
	_ornament.mosaic(source_to_world(-1694, 2873, 339), EAST, 9.64, Courtyard.JADE)
	_ornament.mosaic(source_to_world(-735, -643, 302), EAST, 11.25, Courtyard.JADE)
	_ornament.mosaic(source_to_world(1306, 3078, 329), EAST, 13.84, Courtyard.CLAY)
	_ornament.mosaic(source_to_world(1610, 1329, 316), SOUTH, 14.45, Courtyard.CLAY)
	_ornament.mosaic(source_to_world(1434, 182, 315), WEST, 7.96, Courtyard.CLAY)
	_ornament.rug(source_to_world(-1700, 2866, 195), EAST, Courtyard.JADE, 1.32)
	_ornament.rug(source_to_world(795, 2749, 309), EAST, Courtyard.CLAY, 1.67)
	_ornament.flowers(source_to_world(721, 2749, 312), EAST, 1443)
	_ornament.flowers(source_to_world(-1545, 2870, 399), EAST, 155)
	_ornament.flowers(source_to_world(1195, 3075, 433), EAST, 4)
	_ornament.flowers(source_to_world(-450, -450, 259), EAST, 23)
	_ornament.flowers(source_to_world(-155, 928, 302), SOUTH, 527)
	_ornament.tower(source_to_world(-1410, 3270, 64), 15.28, 3.62, Color("#c49276"), Courtyard.JADE)
	_ornament.tower(source_to_world(1350, 3510, 68), 17.8, 4.27, Color("#e1c59e"), Courtyard.CLAY)
	_ornament.tower(source_to_world(1140, -265, 20), 16.45, 3.89, Color("#e4d2af"), Courtyard.JADE)
	_ornament.mount(self)
	_ornament = null
