class_name Dust2World
extends TrialWorld

## Dust2 — 1:1 scale recreation of the latest CS2 Dust2 built entirely from
## original procedural Godot geometry and procedural materials (zero Valve
## assets). Calibrated to official CS2 de_dust2 coordinates (1 HU = 0.0254 m):
##   Godot +X = Source +X (East: B -> Mid -> Long A)
##   Godot +Y = Source +Z (Up)
##   Godot -Z = Source +Y (North: T Spawn -> CT Spawn / A / B)
##
## Architecture:
##   - Watertight outer perimeter & 6 interior building islands extruded directly
##     from exact CS2 de_dust2 wall contours (zero wall gaps or corridor drift).
##   - Exact CS2 Hammer Z elevation tiers verified against live CS2 coordinates:
##     Deep Pit (-182), CT Spawn / Lower Mid (-120), Lower Tunnels (-108),
##     Long A / Top Mid / Catwalk / B Floor (0..+10), B Back Plat (+36),
##     Upper B Tunnels (+40), Pit Plat (+56), A Short / A Site (+96),
##     T Spawn / T Plat (+120..+124), Goose (+128), B Window sill (+122).
##   - Modern CS2 Dust2 features: T-Spawn Suicide drop + hanging Mid-blocker
##     archway wall, full-height A Short west facade blocking B Doors sightlines,
##     counter-angled Mid Doors with central sniper gap, Xbox crouch-jump to
##     Catwalk, July 2024 CT-to-Short solo self-boost crates, open-top B Window
##     with interior crates and exterior CT-Mid scaffolding ramp, Upper B Tunnels
##     skylight hole, curved Upper->Lower Tunnel stairs, Short Stairs + Ninja
##     Cubby, and Moroccan desert sandstone arches, awnings, vehicles & skyline.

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
	# A Bombsite (L-shaped red paint border at Z = +96 u).
	if sz >= 82.0 and sz <= 156.0:
		if (sx >= 955.0 and sx <= 1260.0 and sy >= 2415.0 and sy <= 2630.0) or (sx >= 1020.0 and sx <= 1260.0 and sy >= 2315.0 and sy <= 2430.0):
			return "A"
	# B Bombsite (red paint rectangle at Z = +10 u).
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
	# T Spawn, T Plat & Suicide
	if sy <= -580.0:
		if sx <= -1250.0:
			return "T 台"
		if sx >= 80.0:
			return "T 家东坡"
		return "T 出生点"
	if sx >= -530.0 and sx <= -320.0 and sy > -580.0 and sy <= 220.0:
		return "暗道"
	# B Site & Tunnels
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
	# A Site, Goose, A Short, Catwalk & CT Spawn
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
	# Mid & Mid Doors
	if sx >= -620.0 and sx <= -220.0 and sy >= 1460.0 and sy <= 1980.0:
		return "中门"
	if sx >= -760.0 and sx <= 260.0 and sy > 220.0 and sy < 1560.0:
		if sy < 920.0:
			return "中路顶"
		return "中路"
	# Long A, Pit & Long Doors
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

## Free-roam practice teleport points across iconic CS2 Dust2 callouts.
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

# Exact CW CS2 de_dust2 wall contour rings in Source Hammer (X, Y) coordinates.
# Outer perimeter extrudes OUTWARD (left normal); interior islands extrude INWARD (right normal).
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
	"sand_floor", "cobble", "tunnel_floor", "sandstone", "plaster",
	"plaster_warm", "plaster_pale", "stone_trim", "tunnel_wall", "wood_door",
	"crate_wood", "crate_olive", "metal_blue", "metal_rust", "barrel_red", "barrel_blue"
]

var _cylinders: Dictionary = {}
var _roof_verts := PackedVector3Array()
var _roof_normals := PackedVector3Array()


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


# =============================================================================
# 0. PROCEDURAL MOROCCAN DESERT PALETTE & CS2 DAYLIGHT
# =============================================================================
func _palette() -> void:
	var defs := {
		"sand_floor": ["#b39567", 0.96, 0.0, 0.24],
		"cobble": ["#a18c6a", 0.94, 0.0, 0.34],
		"tunnel_floor": ["#80796c", 0.93, 0.0, 0.32],
		"sandstone": ["#b8996c", 0.93, 0.0, 0.30],
		"plaster": ["#cab89b", 0.94, 0.0, 0.22],
		"plaster_warm": ["#bd865e", 0.93, 0.0, 0.24],
		"plaster_pale": ["#d6c9b2", 0.94, 0.0, 0.20],
		"stone_trim": ["#8f7b5d", 0.92, 0.0, 0.36],
		"tunnel_wall": ["#8b8374", 0.94, 0.0, 0.30],
		"wood_door": ["#69462a", 0.85, 0.0, 0.44],
		"wood_beam": ["#583c24", 0.88, 0.0, 0.42],
		"crate_wood": ["#a8834f", 0.87, 0.0, 0.40],
		"crate_olive": ["#576745", 0.87, 0.04, 0.38],
		"metal_blue": ["#39697f", 0.68, 0.24, 0.42],
		"car_beige": ["#b09b7c", 0.56, 0.16, 0.28],
		"car_glass": ["#232d35", 0.28, 0.25, 0.30],
		"rubber": ["#1e1f21", 0.90, 0.02, 0.30],
		"metal_rust": ["#4b443c", 0.78, 0.28, 0.35],
		"barrel_red": ["#9e3b2a", 0.70, 0.18, 0.35],
		"barrel_blue": ["#355874", 0.70, 0.18, 0.35],
		"awning": ["#b25e3e", 0.92, 0.0, 0.36],
		"site_paint": ["#b8341f", 0.90, 0.0, 0.30],
		"skyline": ["#9c896d", 0.97, 0.0, 0.14],
		"window_dark": ["#22262b", 0.60, 0.10, 0.36],
		"roof_terrace": ["#b39e7c", 0.95, 0.0, 0.20],
	}
	var sand_tex := _desert_texture(31, 0.09, 0, 0.09)
	var cobble_tex := _desert_texture(67, 0.08, 1, 0.10)
	var block_tex := _desert_texture(113, 0.06, 2, 0.10)
	var wood_tex := _desert_texture(157, 0.08, 3, 0.11)
	var plaster_tex := _desert_texture(211, 0.05, 0, 0.06)
	var metal_tex := _desert_texture(257, 0.07, 4, 0.10)

	for finish in defs:
		var spec: Array = defs[finish]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(spec[0])
		mat.roughness = spec[1]
		mat.metallic = spec[2]
		mat.vertex_color_use_as_albedo = true
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		var s: float = spec[3]
		mat.uv1_scale = Vector3(s, s, s)
		if finish == "sand_floor":
			mat.albedo_texture = sand_tex
		elif finish in ["cobble", "tunnel_floor", "roof_terrace"]:
			mat.albedo_texture = cobble_tex
		elif finish in ["sandstone", "tunnel_wall", "stone_trim"]:
			mat.albedo_texture = block_tex
		elif finish in ["wood_door", "wood_beam", "crate_wood", "crate_olive"]:
			mat.albedo_texture = wood_tex
		elif finish in ["plaster", "plaster_warm", "plaster_pale", "awning"]:
			mat.albedo_texture = plaster_tex
		elif finish in ["metal_blue", "metal_rust"]:
			mat.albedo_texture = metal_tex
		_materials[finish] = mat
		_boxes[finish] = []
		_cylinders[finish] = []

	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color("#fff2d2")
	lamp.roughness = 0.35
	lamp.emission_enabled = true
	lamp.emission = Color("#ffe2a4")
	lamp.emission_energy_multiplier = 1.75
	lamp.vertex_color_use_as_albedo = true
	_materials["lamp"] = lamp
	_boxes["lamp"] = []

	var tunnel_liner := StandardMaterial3D.new()
	tunnel_liner.albedo_color = Color("#aea696")
	tunnel_liner.roughness = 0.94
	tunnel_liner.emission_enabled = true
	tunnel_liner.emission = Color("#bdb198")
	tunnel_liner.emission_energy_multiplier = 0.22
	tunnel_liner.vertex_color_use_as_albedo = true
	tunnel_liner.uv1_triplanar = true
	tunnel_liner.uv1_world_triplanar = true
	tunnel_liner.uv1_scale = Vector3(0.30, 0.30, 0.30)
	tunnel_liner.albedo_texture = block_tex
	_materials["tunnel_liner"] = tunnel_liner
	_boxes["tunnel_liner"] = []


## Procedural 256x256 seamless Moroccan desert textures:
## mode 0=wind sand/stucco, 1=cobble pavers, 2=sandstone ashlar courses,
## 3=timber planks, 4=corrugated container steel.
func _desert_texture(seed_value: int, frequency: float, mode: int, strength: float) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	var fine := FastNoiseLite.new()
	fine.seed = seed_value + 7919
	fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fine.frequency = frequency * 3.1
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var n := noise.get_noise_2d(x, y) * 0.72 + fine.get_noise_2d(x, y) * 0.28
			var v := 0.94 + strength * n
			if mode == 0:
				var ripple := sin((float(x) * 0.08 + float(y) * 0.14) + n * 2.2) * 0.018
				v += ripple
			elif mode == 1:
				var row := y / 32
				var shift := (row % 2) * 16
				var bx := (x + shift) / 32
				var tone := float((bx * 37 + row * 71) % 11) / 11.0 - 0.5
				v += tone * 0.06
				if y % 32 < 2 or (x + shift) % 32 < 2:
					v *= 0.84
			elif mode == 2:
				var row := y / 32
				var shift := (row % 2) * 32
				var bx := (x + shift) / 64
				var tone := float((bx * 53 + row * 89) % 13) / 13.0 - 0.5
				v += tone * 0.075
				if y % 32 < 2 or (x + shift) % 64 < 2:
					v *= 0.83
			elif mode == 3:
				var streak := noise.get_noise_2d(x * 0.20, y * 1.9)
				v = 0.93 + strength * streak
				if x % 24 < 2:
					v *= 0.80
			elif mode == 4:
				var rib := sin(float(x) * TAU / 16.0)
				v = 0.92 + 0.08 * rib + 0.04 * n
			v = clampf(v, 0.62, 1.0)
			image.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(image)


func _lighting() -> void:
	var sky: Sky = null
	if "shared_sky" in self and get("shared_sky") != null:
		sky = get("shared_sky")
	else:
		sky = Sky.new()
		sky.sky_material = ProceduralSkyMaterial.new()
		if "shared_sky" in self:
			set("shared_sky", sky)
	var sky_mat := sky.sky_material as ProceduralSkyMaterial
	if sky_mat != null:
		sky_mat.sky_top_color = Color("#4a8cc4")
		sky_mat.sky_horizon_color = Color("#f0e3d0")
		sky_mat.ground_horizon_color = Color("#e3d4bc")
		sky_mat.ground_bottom_color = Color("#b59f7c")
		sky_mat.sun_angle_max = 4.5

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dfd0b5")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.85
	env.tonemap_white = 3.2
	env.fog_enabled = true
	env.fog_light_color = Color("#dfd0b8")
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.14
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54.0, -34.0, 0.0)
	sun.light_color = Color("#ffeed0")
	sun.light_energy = 0.82
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 145.0
	add_child(sun)


func _build_dust_batches() -> void:
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for finish in _boxes:
		var transforms: Array = _boxes[finish]
		if transforms.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = unit
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
			var tint := Color.WHITE
			if finish in _DUST_JITTERED:
				var value := 1.0 + (float(absi(hash(finish + str(index))) % 997) / 997.0 - 0.5) * 0.048
				tint = Color(value, value, value)
			batch.set_instance_color(index, tint)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = _materials[finish]
		add_child(instance)

	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = 0.5
	cyl_mesh.bottom_radius = 0.5
	cyl_mesh.height = 1.0
	cyl_mesh.radial_segments = 20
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
		add_child(roof_inst)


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
		_add_oriented_body(center, basis, size)


func _add_oriented_body(center: Vector3, basis: Basis, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(basis, center)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


## Oriented wall segment from (x0, y0) to (x1, y1), thickness thick along solid normal,
## extending from z0 to z1. Inner face lies EXACTLY on segment p0 -> p1.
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
		_add_oriented_body(center, basis, size)


## Extrudes a closed CW contour ring into watertight Moroccan sandstone + plaster walls.
## outward_left=true for outer perimeter; outward_left=false for solid interior islands.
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

		# Exact outer miter extension ONLY at exterior opening corners (never intrudes!).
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
			# Carved limestone belt course & parapet coping (shifted outward 3 u & inset 2.5 u -> zero corner Z-fighting!).
			if seg_len >= 90.0:
				var q0_t := p0 - n_cur * 3.0 + e_cur * 2.5
				var q1_t := p1 - n_cur * 3.0 - e_cur * 2.5
				_wall_seg(q0_t, q1_t, n_cur, 0.0, 0.0, thick + 6.0, seg_split - 5.0, seg_split + 4.0, "stone_trim", false)
				_wall_seg(q0_t, q1_t, n_cur, 0.0, 0.0, thick + 7.0, top_z - 9.0, top_z + 5.0, "stone_trim", false)
		else:
			_wall_seg(p0, p1, n_cur, ext0, ext1, thick, z0, top_z, lower_finish, true)

		# Recessed dark shuttered Moroccan upper windows on outdoor facades only (skip tunnels, Bedroom & Goose stencil wall!).
		var allow_win := add_windows and seg_len >= 210.0 and top_z - seg_split >= 110.0
		if allow_win and mid.x < -500.0 and mid.y >= 690.0 and mid.y <= 1810.0:
			allow_win = false # Inside Upper/Lower B Tunnels
		if allow_win and mid.x >= 500.0 and mid.x <= 775.0 and mid.y >= 270.0 and mid.y <= 785.0:
			allow_win = false # Inside Long Doors Bedroom
		if allow_win and mid.x >= 240.0 and mid.x <= 540.0 and mid.y >= 2020.0 and mid.y <= 2610.0:
			allow_win = false # CT Spawn underpass
		if allow_win and mid.y > 3040.0 and mid.x > 1000.0:
			allow_win = false # Goose north wall (keep clean for A / GOOSE stencils!)
		if allow_win:
			var count := mini(3, int(seg_len / 185.0))
			for w in count:
				var frac := float(w + 1) / float(count + 1)
				var wp := p0.lerp(p1, frac)
				var w_mid := wp - n_cur * 2.2
				var yaw := rad_to_deg(atan2(e_cur.y, e_cur.x))
				var wz := seg_split + 28.0
				_rot_slab(w_mid.x, w_mid.y, wz, 42.0, 4.0, 62.0, yaw, "window_dark", false)
				_rot_slab(w_mid.x, w_mid.y, wz - 5.0, 50.0, 7.0, 6.0, yaw, "stone_trim", false)
				_rot_slab(w_mid.x, w_mid.y, wz + 62.0, 50.0, 7.0, 6.0, yaw, "wood_beam", false)


func _outer_height_at(mid: Vector2) -> float:
	if mid.y > 2600.0 and mid.x > 900.0:
		return 435.0 # Goose / A Site tall fortress walls
	if mid.y > 2400.0 and mid.x < -1200.0:
		return 405.0 # B Site / B Back Plat
	if mid.y < -500.0:
		return 420.0 # T Spawn & T Plat terrace
	if mid.x > 1300.0:
		return 410.0 # Long A & Pit
	return 385.0


func _cap_island_roof(poly: Array[Vector2], roof_z: float) -> void:
	# Geometry2D.triangulate_polygon handles arbitrary non-convex polygons cleanly.
	var ccw := PackedVector2Array()
	for i in range(poly.size() - 1, -1, -1):
		ccw.append(poly[i])
	var indices := Geometry2D.triangulate_polygon(ccw)
	var i := 0
	while i + 2 < indices.size():
		var a := source_to_world(ccw[indices[i]].x, ccw[indices[i]].y, roof_z)
		var b := source_to_world(ccw[indices[i + 1]].x, ccw[indices[i + 1]].y, roof_z)
		var c := source_to_world(ccw[indices[i + 2]].x, ccw[indices[i + 2]].y, roof_z)
		# Godot front faces are CLOCKWISE viewed from +Y -> (b-a).cross(c-a).y <= 0 faces UP!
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


## Walkable ramp along Source Y: top surface connects (y0, z0) to (y1, z1).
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
		_add_oriented_body(center, basis, size)


## Walkable ramp along Source X: top surface connects (x0, z0) to (x1, z1).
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
		_add_oriented_body(center, basis, size)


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


## Detailed military/cargo wooden crate with outer timber framing.
func _crate(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, finish: String = "crate_wood") -> void:
	_slab(x0, x1, y0, y1, z0, z1, finish, true)
	var trim := "wood_beam" if finish == "crate_wood" else "stone_trim"
	_slab(x0 - 1.5, x1 + 1.5, y0 - 1.5, y1 + 1.5, z1 - 4.5, z1 + 0.3, trim, false)
	_slab(x0 - 1.2, x1 + 1.2, y0 - 1.2, y1 + 1.2, z0, z0 + 4.5, trim, false)


## Detailed wooden double-door leaf defined directly by exact SVG endpoints (x0,y0)->(x1,y1).
func _door_leaf(x0: float, y0: float, x1: float, y1: float, z0: float, height: float, thick: float = 10.0) -> void:
	var dx := x1 - x0
	var dy := y1 - y0
	var length := sqrt(dx * dx + dy * dy)
	var yaw := rad_to_deg(atan2(dy, dx))
	var cx := (x0 + x1) * 0.5
	var cy := (y0 + y1) * 0.5
	_rot_slab(cx, cy, z0, length, thick, height, yaw, "wood_door", true)
	# Horizontal dark iron strap hinges & top/bottom door frame rails (visual).
	_rot_slab(cx, cy, z0 + height * 0.22, length * 0.92, thick + 2.2, 5.0, yaw, "metal_rust", false)
	_rot_slab(cx, cy, z0 + height * 0.76, length * 0.92, thick + 2.2, 5.0, yaw, "metal_rust", false)


## Moroccan corbeled stone archway lintel over a doorway opening (corbels above door top -> zero door clipping!).
func _arch_x(x0: float, x1: float, y0: float, y1: float, clear_z: float, top_z: float) -> void:
	_slab(x0, x1, y0, y1, clear_z, top_z, "sandstone", true)
	_slab(x0 - 4, x1 + 4, y0 - 4, y1 + 4, top_z - 8, top_z + 5, "stone_trim", false)
	_slab(x0 - 3, x1 + 3, y0 - 3, y1 + 3, clear_z, clear_z + 10, "stone_trim", false)


func _arch_y(x0: float, x1: float, y0: float, y1: float, clear_z: float, top_z: float) -> void:
	_slab(x0, x1, y0, y1, clear_z, top_z, "sandstone", true)
	_slab(x0 - 4, x1 + 4, y0 - 4, y1 + 4, top_z - 8, top_z + 5, "stone_trim", false)
	_slab(x0 - 3, x1 + 3, y0 - 3, y1 + 3, clear_z, clear_z + 10, "stone_trim", false)


func _barrel_prop(sx: float, sy: float, z0: float, finish: String = "barrel_red") -> void:
	var diam := 28.0 * U
	var h := 42.0 * U
	var center := source_to_world(sx, sy, z0 + 21.0)
	_cylinders[finish].append(Transform3D(Basis.from_scale(Vector3(diam, h, diam)), center))
	_cylinders["metal_rust"].append(Transform3D(Basis.from_scale(Vector3(diam * 1.05, 3.0 * U, diam * 1.05)), source_to_world(sx, sy, z0 + 14.0)))
	_cylinders["metal_rust"].append(Transform3D(Basis.from_scale(Vector3(diam * 1.05, 3.0 * U, diam * 1.05)), source_to_world(sx, sy, z0 + 29.0)))
	var body := StaticBody3D.new()
	body.position = center
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = diam * 0.5
	shape.height = h
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


## Detailed parked Moroccan sedan/hatchback (B Car, Long Car, Outside Long Car)
## with sculpted hood, cabin, tinted glass, roof, bumpers, and 4 rubber tires.
func _car_prop(cx: float, cy: float, z0: float, yaw_deg: float, body_finish: String = "metal_blue") -> void:
	var rad := deg_to_rad(yaw_deg)
	var fwd := Vector2(cos(rad), sin(rad))
	var right := Vector2(-sin(rad), cos(rad))
	# Main lower body chassis (solid cover: crouch hides, stand peeks over hood/trunk).
	_rot_slab(cx, cy, z0 + 10.0, 174.0, 74.0, 28.0, yaw_deg, body_finish, true)
	# Front & rear dark bumpers + grille strip.
	_rot_slab(cx + fwd.x * 87.0, cy + fwd.y * 87.0, z0 + 12.0, 8.0, 76.0, 14.0, yaw_deg, "metal_rust", false)
	_rot_slab(cx - fwd.x * 87.0, cy - fwd.y * 87.0, z0 + 12.0, 8.0, 76.0, 14.0, yaw_deg, "metal_rust", false)
	# Upper greenhouse / cabin (shifted slightly rearward for authentic sedan silhouette).
	var cab_x := cx - fwd.x * 8.0
	var cab_y := cy - fwd.y * 8.0
	_rot_slab(cab_x, cab_y, z0 + 38.0, 88.0, 66.0, 24.0, yaw_deg, "car_glass", true)
	_rot_slab(cab_x, cab_y, z0 + 59.0, 84.0, 68.0, 5.0, yaw_deg, body_finish, false)
	# Corner window pillars (visual detail).
	for sx_off: float in [-40.0, 40.0]:
		for sy_off: float in [-30.0, 30.0]:
			var px: float = cab_x + fwd.x * sx_off + right.x * sy_off
			var py: float = cab_y + fwd.y * sx_off + right.y * sy_off
			_rot_slab(px, py, z0 + 37.0, 6.0, 6.0, 24.0, yaw_deg, body_finish, false)
	# 4 cylindrical black rubber wheels (rotated horizontally onto car axle!).
	var wheel_basis := Basis(Vector3.UP, rad) * Basis(Vector3.RIGHT, PI * 0.5)
	var wheel_scale := Vector3(24.0 * U, 12.0 * U, 24.0 * U)
	for axle: float in [-52.0, 54.0]:
		for side: float in [-34.0, 34.0]:
			var wx: float = cx + fwd.x * axle + right.x * side
			var wy: float = cy + fwd.y * axle + right.y * side
			_cylinders["rubber"].append(Transform3D(wheel_basis.scaled_local(wheel_scale), source_to_world(wx, wy, z0 + 12.0)))


## Overhead Moroccan wooden market awning / shade pergola (visual only, high clearance).
func _awning(x0: float, x1: float, y0: float, y1: float, z_beam: float, along_x: bool = true) -> void:
	_slab(x0, x1, y0, y1, z_beam, z_beam + 5.0, "awning", false)
	if along_x:
		var step := maxf(36.0, (x1 - x0) / 5.0)
		var x := x0 + 12.0
		while x < x1 - 6.0:
			_slab(x - 4.0, x + 4.0, y0 - 4.0, y1 + 4.0, z_beam - 5.0, z_beam + 2.0, "wood_beam", false)
			x += step
	else:
		var step := maxf(36.0, (y1 - y0) / 5.0)
		var y := y0 + 12.0
		while y < y1 - 6.0:
			_slab(x0 - 4.0, x1 + 4.0, y - 4.0, y + 4.0, z_beam - 5.0, z_beam + 2.0, "wood_beam", false)
			y += step


func _decal_sign(caption: String, sx: float, sy: float, sz: float, pixel: float, tint: Color, yaw_deg: float = 0.0) -> void:
	_sign(caption, source_to_world(sx, sy, sz), pixel, tint, deg_to_rad(yaw_deg))


# =============================================================================
# 1. EXACT CS2 POLYGON WALL RINGS, SOLID ISLAND ROOFS & SKYLINE
# =============================================================================
func _walls_and_roofs() -> void:
	# Outer watertight perimeter (101 exact CS2 edges, thick=12 u strictly outward -> ZERO intrusion!).
	_wall_ring(POLY_OUTER, true, -220.0, 400.0, 12.0, "sandstone", "plaster", true)

	# 5 complex interior building islands (exact CS2 contours + solid triangulated roofs!).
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
	# Upper plaster + trim extends seamlessly across B Doors (Y=2110.4..2649.4) for one continuous Moroccan facade!
	_slab(-1345.2, -1293.5, 2296.3, 2649.4, -40.0, 190.0, "sandstone", true)
	_slab(-1345.2, -1293.5, 2110.4, 2649.4, 190.0, 272.0, "plaster", true)
	_slab(-1349.0, -1289.5, 2110.4, 2649.4, 186.0, 194.0, "stone_trim", false)
	_slab(-1349.0, -1289.5, 2110.4, 2649.4, 264.0, 276.0, "stone_trim", false)


# =============================================================================
# 2. T SPAWN, T PLAT, SUICIDE DROP & CS2 HANGING MID-BLOCKER WALL
# =============================================================================
func _t_spawn_and_suicide() -> void:
	# T Spawn west & center high terrace (Z = +120 u across full Suicide drop lip, solid down to -40 u).
	_slab(-2230, -340, -1190, -624, -40, 120, "sand_floor", true)
	# Crisp sandstone retaining face & flush stone curb along the open Suicide drop lip (Y = -624..-618).
	_slab(-511, -340, -624, -620, -40, 114, "sandstone", true)
	_slab(-511, -340, -624, -618, 114, 120, "stone_trim", true)
	# T Spawn east slope down from Z = +120 u (X=-340) smoothly to Z = +2 u (X=+140), flush with Outside Long.
	_ramp_x(-340, 140, -1190, -624, 120, 2, "sand_floor", true, true, 160.0)
	_ramp_x(-340, 140, -624, -620, 117, 0, "sandstone", false, true, 125.0)
	# T Spawn far-east apron & SE Outside Long floor (flat Z = +2 u, 100% flush with Outside Long!).
	_slab(140, 470, -1190, -624, -40, 2, "sand_floor", true)
	_slab(92, 470, -624, -445, -40, 2, "sand_floor", true)

	# T Plat (north-west of T Spawn, Z = +124 u with smooth 4 u transition from T Spawn +120 u).
	_ramp_y(-2230, -955, -664, -624, 120, 124, "cobble", true, true, 48.0)
	_slab(-1776, -955, -624, -131, -40, 124, "cobble", true)
	_slab(-2230, -1776, -624, -540, -40, 124, "cobble", true)
	# T Plat West Stairs down to Outside Tunnels (+124 u -> +16 u, 12 stone steps).
	_stairs_y(-2120, -1776, -540, -160, 124, 16, 12, "stone_trim")
	# Solid masonry skirt along T Plat stairs east face & north face (L216 parapet).
	_slab(-1776, -1748, -624, -131, 124, 170, "stone_trim", true)
	_slab(-1776, -1409, -158, -131, -40, 170, "stone_trim", true)

	# Suicide alley & south connector extended flush south to Y = -624 so Ts drop cleanly from T Spawn (+120 -> +8 u)!
	_slab(-520, -290, -624, 230, -40, 8, "sand_floor", true)
	_slab(-360, 0, -624, -445, -40, 8, "sand_floor", true)
	_ramp_x(0, 92, -624, -445, 8, 2, "sand_floor", true, true, 48.0)

	# MODERN CS2 HANGING SUICIDE MID-BLOCKER WALL (bridges Suicide side walls at Y=-384..-240, bottom Z=+90 u).
	# Blocks ALL standing/crouched sightlines from T Spawn (+120 u) to Mid Doors, while leaving 234 u open drop pit
	# south of it and 82 u standing headroom (Z=+8..+90 u) so Ts drop into Suicide and immediately see Mid Doors!
	_slab(-511, -368, -384, -240, 90, 210, "sandstone", true)
	_slab(-511, -368, -384, -240, 210, 380, "plaster_warm", true)
	_slab(-510, -369, -388, -236, 90, 102, "stone_trim", false)
	_slab(-510, -369, -388, -236, 206, 215, "stone_trim", false)
	_slab(-510, -369, -388, -236, 372, 386, "stone_trim", false)
	_rot_slab(-439, -386, 252, 44, 4, 62, 0.0, "window_dark", false)
	_rot_slab(-439, -386, 247, 52, 7, 6, 0.0, "stone_trim", false)
	_rot_slab(-439, -386, 314, 52, 7, 6, 0.0, "wood_beam", false)
	_slab(-454, -424, -330, -294, 88, 91, "lamp", false)

	# Iconic T Spawn & T Plat props (exact SVG positions L100..L105, L125, L180, L205).
	_crate(-2040, -1851, -948, -860, 120, 172, "crate_wood")
	_crate(-1048, -960, -604, -406, 124, 186, "crate_olive")
	_crate(-956, -899, -692, -641, 120, 166, "crate_wood")
	_crate(-1730, -1635, -310, -215, 124, 180, "crate_wood")
	_crate(-1625, -1555, -260, -195, 124, 162, "crate_olive")
	_barrel_prop(-1510, -220, 124, "barrel_red")
	_crate(-549, -417, -1080, -1027, 120, 164, "crate_wood")
	_barrel_prop(364, -622, 2, "barrel_blue")
	# Suicide west-wall cover crates (strictly west of X=-448 so Suicide->Mid Doors X=-417 is open!).
	_crate(-510, -455, -185, -75, 8, 56, "crate_wood")
	_crate(-510, -468, -140, -85, 56, 94, "crate_olive")
	_decal_sign("A  LONG  ->", -181, -454.5, 140, 0.008, Color("#613a20"), 0.0)
	_decal_sign("<-  B  TUNNELS", -735, -645.0, 142, 0.008, Color("#613a20"), 0.0)


# =============================================================================
# 3. OUTSIDE TUNNELS, UPPER B TUNNELS (WITH SKYLIGHT), CURVED STAIRS & LOWER TUNNELS
# =============================================================================
func _tunnels() -> void:
	# Outside Tunnels courtyard (gentle slope +16 u at Y=-160 -> +10 u at Y=+474).
	_ramp_y(-2100, -1250, -160, 474, 16, 10, "sand_floor", true, true, 48.0)
	# Outside Tunnels crates (exact SVG L103..L105).
	_crate(-1462, -1409, -116, -46, 15, 65, "crate_wood")
	_rot_slab(-1379, 57, 13, 62, 62, 52, 42.0, "crate_olive", true)
	# Outside Tunnels 3 wide stone steps up to Upper B Tunnels porch (+10 u -> +40 u, L91).
	_stairs_y(-1788, -1540, 474, 540, 10, 40, 4, "stone_trim")
	# Flanking low stone walls beside Outside Tunnels steps (L207, L208) + solid ground fill.
	_slab(-2075, -1787, 474, 540, -20, 74, "sandstone", true)
	_slab(-1541, -1305, 474, 540, -20, 74, "sandstone", true)

	# Upper B Tunnels porch & entrance corridor (Y=540..1021, Z = +40 u!).
	_slab(-2075, -1305, 540, 1021, -20, 40, "tunnel_floor", true)
	# Stone archway over the B Tunnel entrance doorway (Y=698..960, clear height 162 u above +40).
	_arch_x(-1730, -1600, 698, 962, 202, 340)
	_decal_sign("B", -1665, 694, 245, 0.015, Color("#9a3320"), 0.0)

	# Upper B Tunnels main chamber (X=-2205..-1248, Y=1021..1418, Z = +40 u!).
	_slab(-2205, -1248, 1021, 1418, -20, 40, "tunnel_floor", true)
	# Upper Tunnel corner shelf next to curved stairs (X=-1248..-1144, Y=1185..1285, Z = +40 u, solid down to -150 u!).
	_slab(-1248, -1144, 1185, 1285, -150, 40, "tunnel_floor", true)
	# Upper B Tunnels vaulted stone ceiling WITH CS2'S ICONIC COLLAPSED SKYLIGHT HOLE!
	# Skylight opening at X=-1845..-1665, Y=1135..1255 pours real sunbeams onto the tunnel floor!
	_slab(-2220, -1845, 960, 1430, 224, 305, "sandstone", true)
	_slab(-1665, -1010, 960, 1430, 224, 305, "sandstone", true)
	_slab(-1845, -1665, 960, 1135, 224, 305, "sandstone", true)
	_slab(-1845, -1665, 1255, 1430, 224, 305, "sandstone", true)
	# Broken timber & stone beams framing the skylight rim (visual richness).
	_slab(-1852, -1658, 1128, 1142, 220, 232, "stone_trim", false)
	_slab(-1852, -1658, 1248, 1262, 220, 232, "stone_trim", false)
	_slab(-1852, -1838, 1135, 1255, 220, 232, "stone_trim", false)
	_slab(-1672, -1658, 1135, 1255, 220, 232, "stone_trim", false)
	# Interior tunnel arch ribs & warm bounce liner panels.
	_slab(-2198, -2190, 1030, 1405, 40, 224, "tunnel_liner", false)
	for rib_x in [-2060, -1900, -1560, -1380]:
		_slab(rib_x - 12, rib_x + 12, 1021, 1405, 206, 226, "stone_trim", false)
		_slab(rib_x - 8, rib_x + 8, 1185, 1235, 200, 208, "lamp", false)

	# Upper B Tunnels iconic cover crates (exact SVG L107..L111).
	_crate(-2195, -2050, 1292, 1412, 40, 126, "crate_wood")
	_rot_slab(-1804, 1276, 40, 56, 56, 54, 24.0, "crate_olive", true)
	_crate(-1325, -1245, 1198, 1275, 40, 96, "crate_wood")
	_crate(-1245, -1180, 1200, 1275, 40, 76, "crate_olive")

	# CURVED STAIRWELL (Upper Tunnels +40 u -> Lower Tunnels -108 u, 100% WATERTIGHT & ZERO SNAG!):
	# Flight 1 (East-ward): X=-1248..-1144, Y=1021..1185 (+40 -> -24 u, 6 steps).
	_stairs_x(-1248, -1144, 1021, 1185, 40, -24, 6, "stone_trim")
	# Flush Corner Landing: X=-1144..-1018, Y=1021..1185 (Z = -24 u, exact flush seam -> zero UP-snag!).
	_slab(-1144, -1018, 1021, 1185, -150, -24, "tunnel_floor", true)
	# Sub-seam solid foundation beneath Flight 1 / Landing / Flight 2 joints (strictly below walking plane -> zero ray slip!).
	_slab(-1152, -1136, 1021, 1185, -150, -26, "tunnel_floor", true)
	# Flight 2 (North-ward): X=-1144..-1018, Y=1185..1314 (-24 -> -108 u, 6 steps).
	_stairs_y(-1144, -1018, 1185, 1314, -24, -108, 6, "stone_trim")
	# Lower stairwell masonry fill under Flight 2 & outer ceiling over stairwell.
	_slab(-1230, -1015, 1185, 1320, 86, 305, "sandstone", true)

	# LOWER B TUNNELS (X=-1225..-538, Y=1312..1545, Z = -108 u!).
	_slab(-1225, -538, 1312, 1545, -152, -108, "tunnel_floor", true)
	# Gentle step-down ramp entering Lower Mid (-108 u -> -120 u).
	_ramp_x(-538, -488, 1350, 1545, -108, -120, "tunnel_floor", true, true, 32.0)
	# Lower Tunnels vaulted ceiling + warm ribs & lamps so silhouettes pop cleanly!
	_slab(-1230, -508, 1305, 1550, 72, 175, "sandstone", true)
	for lx in [-1060, -860, -660]:
		_slab(lx - 11, lx + 11, 1312, 1540, 56, 74, "stone_trim", false)
		_slab(lx - 7, lx + 7, 1405, 1455, 51, 58, "lamp", false)
	# Lower Tunnels cover boxes (exact SVG L112, L113).
	_crate(-1215, -1140, 1464, 1536, -108, -56, "crate_wood")
	_crate(-859, -789, 1314, 1388, -108, -56, "crate_olive")

	# UPPER TUNNELS -> B SITE EXIT CORRIDOR (exact CS2: flat +40 u to Y=1790, short exit slope to +4 u!).
	_slab(-2050, -1918, 1418, 1790, -20, 40, "tunnel_floor", true)
	_ramp_y(-2050, -1918, 1790, 1870, 40, 4, "tunnel_floor", true, true, 36.0)
	_arch_x(-2050, -1918, 1410, 1795, 200, 320)
	_slab(-1990, -1978, 1580, 1650, 194, 202, "lamp", false)


# =============================================================================
# 4. BOMBSITE B, B BACK PLAT, B CAR, B DOORS & HIGH B WINDOW WITH SCAFFOLDING
# =============================================================================
func _b_site() -> void:
	# B Site main courtyard floor covering ALL of B Site, B Closet, B Car & Tunnel Exit (Z = +4 u!).
	_slab(-2215, -1320, 1595, 2885, -36, 4, "cobble", true)

	# B Bombsite Zone subtle apron (Z = +10 u, gentle beveled south edge -> matches CS2 +5..+14 u!).
	_slab(-1732, -1345, 2480, 2880, 0, 10, "cobble", true)
	_ramp_y(-1732, -1345, 2445, 2480, 4, 10, "stone_trim", true, true, 16.0)
	# Painted CS2 red B Bombsite zone border lines!
	_slab(-1722, -1355, 2485, 2496, 10.0, 11.2, "site_paint", false)
	_slab(-1722, -1355, 2858, 2869, 10.0, 11.2, "site_paint", false)
	_slab(-1722, -1711, 2485, 2869, 10.0, 11.2, "site_paint", false)
	_slab(-1366, -1355, 2485, 2869, 10.0, 11.2, "site_paint", false)

	# B BACK PLAT / FENCE (Z = +36 u, solid down to -20 u! Exact CS2 height & middle ramp L93!).
	_slab(-2215, -1732, 2445, 3145, -20, 36, "cobble", true)
	# Real CS2 Back Plat ramp in the MIDDLE (X=-1980..-1860, right beside Big Box!).
	_ramp_y(-1980, -1860, 2355, 2445, 4, 36, "stone_trim", true, true, 24.0)
	# Low stone parapet curbs framing Back Plat (L222, L223).
	_slab(-2137, -1980, 2445, 2464, 36, 58, "stone_trim", true)
	_slab(-1860, -1732, 2445, 2464, 36, 58, "stone_trim", true)
	_slab(-1750, -1732, 2445, 2875, 10, 58, "stone_trim", true)

	# Iconic B Site cover (exact SVG positions L164..L174, L196..L200):
	_crate(-1862, -1754, 2322, 2427, 4, 92, "crate_wood") # Big Box
	_crate(-1669, -1596, 2506, 2581, 10, 68, "crate_wood") # Default B plant box
	_crate(-1669, -1615, 2525, 2578, 68, 114, "crate_olive") # Double stack upper box
	_rot_slab(-1583, 2755, 10, 68, 68, 56, 24.0, "crate_wood", true) # Site angled box
	_crate(-2122, -2023, 2448, 2504, 36, 86, "crate_olive") # Back Plat south-west box
	_crate(-2121, -2027, 2823, 2889, 36, 94, "crate_wood") # Back Plat west box
	_crate(-1968, -1886, 3061, 3136, 36, 96, "crate_wood") # Far NW Back Plat corner
	_crate(-2007, -1928, 3008, 3059, 36, 76, "crate_olive")
	_crate(-1862, -1783, 1794, 1868, 4, 78, "crate_wood") # Tunnel-exit corner box
	_rot_slab(-1603, 1700, 4, 68, 68, 56, 42.0, "crate_olive", true) # B Closet box
	# B Car (exact SVG L174: detailed parked blue desert sedan watching B Tunnel Exit!).
	_car_prop(-1591, 1870, 4, 32.0, "metal_blue")
	# B Site steel barrels.
	_barrel_prop(-1369, 2377, 4, "barrel_red")
	_barrel_prop(-1369, 2341, 4, "barrel_blue")
	_barrel_prop(-1774, 2783, 36, "barrel_red")
	_barrel_prop(-1816, 2667, 36, "barrel_red")
	_barrel_prop(-1842, 2641, 36, "barrel_blue")

	# B DOORS (exact SVG L230, L231: Y=2110..2296, counter-angled leaves + smooth threshold!).
	_ramp_x(-1365, -1285, 2110, 2296, 4, 10, "cobble", true, true, 24.0)
	_slab(-1345.2, -1293.5, 2110.4, 2296.3, 150.0, 190.0, "sandstone", true)
	_slab(-1348.5, -1290.2, 2110.4, 2296.3, 150.0, 160.0, "stone_trim", false)
	_door_leaf(-1323.0, 2296.0, -1361.0, 2216.0, 4.0, 144.0)
	_door_leaf(-1322.0, 2109.0, -1280.0, 2195.0, 4.0, 144.0)

	# OPEN-TOP B WINDOW (exact CS2 U-shaped wall breach: Y=2649..2714, sill=+122 u, completely open sky above!).
	_slab(-1345.2, -1293.5, 2649.4, 2714.3, -20.0, 114.0, "sandstone", true)
	_slab(-1347.5, -1291.2, 2649.4, 2714.3, 114.0, 122.0, "stone_trim", true)
	# Inside B Site stepped window crates (L201, L202: +10 -> +58 -> +82 -> standing jump onto +122 sill!).
	_crate(-1486, -1395, 2586, 2666, 10, 58, "crate_wood")
	_crate(-1425, -1345, 2645, 2714, 10, 82, "crate_olive")
	# Outside B Window CT-Mid wooden scaffolding deck (+82 u) + smooth wooden ramp (+10 -> +82 u)!
	_slab(-1294, -1105, 2580, 2715, 70, 82, "crate_wood", true)
	# Wooden scaffolding posts beneath the deck (visual support, sitting cleanly on CT Mid +10 floor).
	for sx_post in [-1284, -1198, -1114]:
		_slab(sx_post - 4, sx_post + 4, 2582, 2592, 10, 72, "wood_beam", false)
		_slab(sx_post - 4, sx_post + 4, 2704, 2714, 10, 72, "wood_beam", false)
	# Exterior wooden approach ramp climbing smoothly from CT Mid West (+10 u at Y=2340) up to scaffolding (+82 u at Y=2580)!
	_ramp_y(-1294, -1155, 2340, 2580, 10, 82, "crate_wood", true, true, 14.0)
	# Tall Scaffolding Crate right beside the deck (exact SVG L160: +82 -> +134 u!).
	_crate(-1105, -1053, 2577, 2714, 10, 134, "crate_wood")

	_decal_sign("B", -1348, 2465, 175, 0.016, Color("#a33520"), 90.0)
	_decal_sign("B", -1660, 2870, 175, 0.016, Color("#a33520"), 0.0)


# =============================================================================
# 5. TOP MID, PALM, MID SLOPE, LOWER MID, XBOX, CATWALK, MID DOORS & CT MID
# =============================================================================
func _mid_and_catwalk() -> void:
	# Top Mid (X=-760..-126, Y=190..735, Z = +8 u, flush with Suicide +8 u & Mid Slope Y=735!).
	_slab(-760, -126, 190, 735, -40, 8, "sand_floor", true)
	# Palm Connector: slopes +8 -> +2 over X=-126..+118, then flat +2 u into Outside Long (zero step along Y=291!).
	_ramp_x(-126, 118, 240, 545, 8, 2, "sand_floor", true, true, 48.0)
	_slab(118, 520, 240, 545, -40, 2, "sand_floor", true)

	# Mid Slope (exact L67: X=-555..-243, Y=735..1303, smooth +8 u -> -120 u!).
	_ramp_y(-555, -243, 735, 1303, 8, -120, "sand_floor", true, true, 40.0)
	# Lower Mid flat floor (X=-625..-243, Y=1303..2055, Z = -120 u).
	_slab(-625, -243, 1303, 2055, -160, -120, "sand_floor", true)

	# CATWALK (high spine parallel to Mid at Z = +2 u; smooth ramp Y=735..785 sits flush outside Top Mid Y=735 -> zero snag!).
	_ramp_y(-243, -120, 735, 785, 8, 2, "cobble", true, true, 40.0)
	# Solid masonry deck down to -150 u so ZERO hollow cave underneath Catwalk!
	_slab(-243, -120, 785, 1545, -150, 2, "cobble", true)
	# Catwalk low west curb (exact L219: X=-243, Y=779..1380).
	_slab(-248, -234, 779, 1378, 2, 26, "stone_trim", true)
	# Catwalk east turn toward Short Stairs (X=-136..+515, Y=1305..1620 covers both north & south recesses!).
	_slab(-136, 515, 1305, 1620, -40, 2, "cobble", true)
	# SHORT NINJA CUBBY (authentic CS2 low pocket on east side of Short Stairs, Z = +2 u!).
	_slab(385, 515, 1620, 1770, -40, 2, "cobble", true)

	# XBOX (exact SVG L115: flush against Catwalk wall at X=-355..-243, Y=1384..1481!).
	# Lower Mid (-120) -> crouch-jump +62 u onto Xbox (-58) -> crouch-jump +60 u onto Catwalk (+2)!
	_crate(-355, -243, 1384, 1481, -120, -58, "crate_wood")
	# Small south step trim against Xbox (L116).
	_slab(-335, -243, 1372, 1384, -120, -96, "stone_trim", false)

	# MID DOORS (exact CS2 position Y=1624 & counter-angled leaves!).
	# Creates authentic narrow central sniper slit (X=-416, 38 u wide) AND effortless walk-through!
	_arch_x(-515, -318, 1600, 1650, 26, 248)
	_door_leaf(-513.0, 1626.0, -435.0, 1578.0, -120.0, 144.0)
	_door_leaf(-320.0, 1622.0, -397.0, 1670.0, -120.0, 144.0)

	# Top Mid & Catwalk iconic props (exact SVG L117..L120, L183..L184).
	_barrel_prop(-230, 570, 8, "barrel_red")
	_barrel_prop(-199, 570, 8, "barrel_blue")
	_crate(-650, -545, 654, 732, 8, 62, "crate_wood")
	_crate(426, 510, 1347, 1432, 2, 56, "crate_wood")

	# CT MID (wide lane north of Mid Doors connecting CT Spawn on east to B Doors on west).
	# East half + ALL of CT Spawn + under A Short Overpass in ONE continuous slab at Z = -120 u!
	_slab(-740, 530, 1985, 2580, -160, -120, "sand_floor", true)
	# West CT Mid slope climbing smoothly from -120 u (X=-740) up to +10 u (X=-1160)!
	_ramp_x(-1160, -740, 2040, 2580, 10, -120, "sand_floor", true, true, 40.0)
	# West CT Mid flat apron (starts flush at X=-1285 outside B Doors threshold ramp -> zero 6 u step!).
	_slab(-1285, -1160, 2040, 2720, -40, 10, "sand_floor", true)
	_slab(-1345, -1285, 2296, 2720, -40, 10, "sand_floor", true)
	_slab(-1345, -1285, 2040, 2110, -40, 10, "sand_floor", true)
	# Seal tiny triangular north corner X=-1160..-1052, Y=2580..2715 at +10 u seamlessly.
	_slab(-1160, -1050, 2570, 2720, -40, 10, "sand_floor", true)

	# CT Mid iconic props (exact SVG L153..L163):
	# Long teal/rust dumpster/van against CT Mid north wall (L159).
	_rot_slab(-465, 2506, -120, 240, 74, 84, -6.0, "metal_blue", true)
	_rot_slab(-465, 2506, -36, 246, 78, 6, -6.0, "metal_rust", false)
	# CT Mid boxes near B Doors (sitting cleanly on CT Mid +10 u west apron!).
	_crate(-1178, -1122, 2052, 2124, 10, 62, "crate_olive")
	_crate(-1122, -1046, 2052, 2120, 10, 72, "crate_wood")
	# CT Mid center & CT Spawn iconic angled crate (L154, L156, L153).
	_crate(-220, -148, 2220, 2300, -120, -64, "crate_wood")
	_crate(-146, -80, 1988, 2056, -120, -70, "crate_olive")
	_rot_slab(42, 2299, -120, 96, 96, 54, 42.0, "crate_olive", true)


# =============================================================================
# 6. CT SPAWN UNDERPASS, SHORT STAIRS, A SHORT OVERPASS (+96) & JULY 2024 BOOST
# =============================================================================
func _ct_spawn_and_short() -> void:
	# Watertight north & south walls beneath the A Short Overpass (stops at underside +68 u!).
	_slab(267, 535, 2565, 2605, -160, 70, "sandstone", true)
	_slab(280, 516, 2015, 2042, -160, 70, "sandstone", true)
	# East masonry pier under north end of A Short Overpass.
	_slab(512, 535, 2416, 2605, -160, 96, "sandstone", true)
	# Underpass ceiling stone ribs & warm CT Spawn lamp (clear headroom 188 u = 4.78 m!).
	for ry in [2100, 2260, 2460]:
		_slab(268, 525, ry - 10, ry + 10, 58, 70, "stone_trim", false)
	_slab(380, 420, 2320, 2400, 62, 69, "lamp", false)

	# SHORT STAIRS (authentic CS2 west-half stairs X=255..385, Y=1620..1815, +2 u -> +96 u!).
	_stairs_y(255.3, 385.0, 1620.0, 1815.0, 2.0, 96.0, 9, "stone_trim")
	# Dividing wall separating Short Stairs (+2..+96) from Ninja Cubby (X=385..515, Z=+2)!
	_slab(382, 396, 1755, 1815, 0, 96, "stone_trim", true)
	_slab(385, 515, 1765, 1785, 0, 96, "sandstone", true)

	# A SHORT OVERPASS DECK (Z = +96 u, underside +68 u -> 188 u = 4.78 m headroom!).
	# Split cleanly around Short Stairs opening (X=254..385 ends at Y=1815 -> ZERO step snag!).
	_slab(385, 527, 1770, 2416, 68, 96, "cobble", true)
	_slab(254, 385, 1815, 2416, 68, 96, "cobble", true)
	_slab(254, 527, 2416, 2786, 68, 96, "cobble", true)
	# Full-height solid Moroccan west wall along A Short Overpass (Z = +96..+385 u, CT Spawn open beneath -120..+68 u!).
	# Completely blocks ALL A Short / A Site / Goose sightlines toward CT Mid and B Doors (authentic CS2 Dust2!).
	_slab(251, 260, 2038, 2565, 66, 99, "stone_trim", false)
	_slab(256, 282, 2036, 2566, 96, 224, "sandstone", true)
	_slab(256, 282, 2036, 2566, 224, 385, "plaster", true)
	_slab(253, 285, 2040, 2562, 219, 228, "stone_trim", false)
	_slab(253, 285, 2040, 2562, 376, 390, "stone_trim", false)
	for wy: float in [2195.0, 2405.0]:
		_rot_slab(254.0, wy, 252.0, 42.0, 4.0, 62.0, 90.0, "window_dark", false)
		_rot_slab(254.0, wy, 247.0, 50.0, 7.0, 6.0, 90.0, "stone_trim", false)
		_rot_slab(254.0, wy, 314.0, 50.0, 7.0, 6.0, 90.0, "wood_beam", false)
	# Short corner crate near top of Short Stairs (exact SVG L138).
	_crate(428, 508, 1961, 2036, 96, 152, "crate_wood")

	# CT-TO-LONG ELEVATOR RAMP (exact CS2 L68: X=527..990 climbs smoothly -120 u -> 0 u!).
	_ramp_x(527, 990, 2015, 2416, -120, 0, "sand_floor", true, true, 40.0)
	# Flat Long Cross / Elevator floor (X=990..1260, Z = 0 u, flush with Long A & A Ramp!).
	_slab(990, 1260, 2015, 2315, -40, 0, "sand_floor", true)
	_slab(990, 1029, 2315, 2416, -40, 0, "sand_floor", true)
	# Support retaining walls beneath A Site Platform (L217; bump wall stops at Z=56 flush beneath cobble deck!).
	_slab(527, 1029, 2414, 2444, -160, 96, "sandstone", true)
	_slab(1029, 1260, 2315, 2444, -40, 56, "sandstone", true)
	# Iconic concrete drainage ribs along the south wall of Elevator Ramp (visible on CS2 radar!).
	for rx in range(565, 880, 44):
		_slab(rx, rx + 14, 2020, 2070, -118, -32, "stone_trim", false)

	# === CS2 JULY 2024 CT-TO-SHORT SOLO SELF-BOOST CRATES (exact L139..L143, layered CS2 cargo stack!) ===
	# Sits directly on the smooth Elevator Ramp against the north retaining wall (Y=2300..2416):
	# Ramp at X=810 is Z=-47 u -> jump +35 u onto Step 1 (-12 u) -> +37 u onto Step 2 (+25 u) ->
	# +42 u onto Tall Stack (+67 u, built as sandstone plinth + wooden crate + olive top crate!) -> +29 u onto A Short (+96 u)!
	_crate(725, 805, 2312, 2410, -120, -12, "crate_wood")
	_slab(628, 725, 2300, 2412, -120, -32, "stone_trim", true)
	_crate(628, 725, 2300, 2412, -32, 25, "crate_wood")
	_slab(538, 628, 2298, 2414, -120, -48, "stone_trim", true)
	_crate(538, 628, 2298, 2414, -48, 12, "crate_wood")
	_crate(538, 628, 2298, 2414, 12, 67, "crate_olive")
	_decal_sign("SHORT  ^", 625, 2412, 152, 0.007, Color("#613a20"), 180.0)


# =============================================================================
# 7. OUTSIDE LONG, LONG DOORS (BEDROOM), BLUE CONTAINER, PIT, LONG A, A RAMP & A SITE
# =============================================================================
func _long_and_a_site() -> void:
	# OUTSIDE LONG (X=92..785, Y=-445..+275, Z = +2 u; ends flush at Bedroom south ramp Y=275 -> zero 2 u step!).
	_slab(92, 785, -445, 275, -40, 2, "sand_floor", true)
	_slab(92, 515, 275, 310, -40, 2, "sand_floor", true)
	# Outside Long Car (exact SVG L137) & crates (L127, L128, L181).
	_car_prop(665, -59, 2, 76.0, "car_beige")
	_crate(118, 208, -164, -102, 2, 56, "crate_wood")
	_rot_slab(168, -49, 2, 68, 68, 46, 18.0, "crate_olive", true)
	_barrel_prop(138, 69, 2, "barrel_red")

	# LONG DOORS / BEDROOM (exact X=519..760, Y=295..755, Z = 0 u, 100% enclosed west & east!).
	_ramp_y(515, 765, 275, 310, 2, 0, "tunnel_floor", true, true, 32.0)
	_slab(515, 765, 310, 755, -40, 0, "tunnel_floor", true)
	# Bedroom roof + ceiling lamp + south/north Moroccan stone door archways!
	_slab(508, 772, 275, 775, 196, 268, "sandstone", true)
	_slab(620, 665, 500, 560, 190, 198, "lamp", false)
	_arch_x(550, 725, 275, 315, 140, 205)
	_arch_x(550, 725, 730, 775, 140, 205)
	# CS2 double wooden doors (wide open 58 u straight walk-through, angled authentic leaves!).
	_door_leaf(559.0, 299.0, 610.0, 344.0, 0.0, 138.0)
	_door_leaf(718.0, 299.0, 670.0, 252.0, 0.0, 138.0)
	_door_leaf(559.0, 743.0, 610.0, 790.0, 0.0, 138.0)
	_door_leaf(719.0, 748.0, 670.0, 700.0, 0.0, 138.0)
	# Bedroom inside corner crate stack (exact SVG L129..L132).
	_crate(680, 756, 597, 710, 0, 58, "crate_wood")
	_crate(702, 756, 635, 706, 58, 102, "crate_olive")

	# LONG CORNER & LONG A AVENUE & LONG CAR ALCOVE (Z = 0 u, flush with Pit/Pit Plat at Y=820!).
	_slab(495, 1274, 755, 1225, -40, 0, "sand_floor", true)
	_slab(1274, 1795, 820, 1225, -40, 0, "sand_floor", true)

	# BLUE CONTAINER (iconic CS2 Dust2 corrugated teal-blue container L133 + jump box L134!).
	_slab(712, 892, 1094, 1213, 0, 98, "metal_blue", true)
	_slab(708, 896, 1090, 1217, 94, 101, "metal_rust", false)
	_slab(708, 896, 1090, 1217, 0, 5, "metal_rust", false)
	_crate(901, 971, 1140, 1213, 0, 35, "crate_wood") # Exact CS2 Z=+35 u!
	_barrel_prop(830, 799, 0, "barrel_red")

	# PIT WEST SIDEWALK (X=945..1274, Y=195..760, Z = 0 u) & retaining curb (L220).
	_slab(945, 1274, 195, 760, -40, 0, "sand_floor", true)
	_slab(1262, 1278, 195, 775, -210, 16, "stone_trim", true)

	# PIT (exact CS2 Deep Pit Z = -182 u & smooth Pit Ramp -182 u -> 0 u!).
	_slab(1274, 1592, 180, 300, -218, -182, "sand_floor", true)
	_ramp_y(1274, 1592, 300, 820, -182, 0, "sand_floor", true, true, 36.0)
	# Pit west-edge cover crate (L135 / Pit cover).
	_crate(1278, 1326, 305, 375, -182, -124, "crate_wood")

	# PIT PLAT (exact CS2 Z = +56 u, retaining wall L221 & Pit Plat Stairs L95!).
	_slab(1588, 1604, 285, 780, -210, 62, "sandstone", true)
	_slab(1592, 1795, 285, 680, -210, 56, "cobble", true)
	_stairs_y(1592, 1795, 680, 820, 56, 0, 6, "stone_trim")

	# LONG A AVENUE & LONG CAR ALCOVE (X=1216..1810 covers Island Long-Mid east recesses; Car north bay Y=2240..2292!).
	_slab(1216, 1810, 1225, 2240, -40, 0, "sand_floor", true)
	_slab(1625, 1810, 2240, 2292, -40, 0, "sand_floor", true)
	# LONG CAR (exact SVG L136: detailed parked blue sedan watching Long A!).
	_car_prop(1692, 2033, 0, 105.0, "metal_blue")
	_crate(1715, 1788, 1006, 1032, 0, 32, "crate_wood")

	# A RAMP (exact CS2 L71: X=1260..1630, Y=2240..2840 climbs smoothly 0 u -> +128 u Goose!).
	_ramp_y(1260, 1630, 2240, 2840, 0, 128, "cobble", true, true, 48.0)
	# Solid masonry wedge underneath A Ramp so no gap from Long Cross or A Site.
	_slab(1260, 1280, 2240, 2840, -40, 0, "sandstone", true)

	# GOOSE BACK COURTYARD (exact CS2 Z = +128 u, +32 u ABOVE A Site platform!).
	_slab(1007, 1630, 2840, 3090, -20, 128, "cobble", true)
	# Smooth Goose -> A Site connector ramp (exact SVG paint-8: Y=2765..2840, +96 u -> +128 u!).
	_ramp_y(1007, 1260, 2765, 2840, 96, 128, "stone_trim", true, true, 32.0)

	# A SITE PLATFORM (exact CS2 Z = +96 u, including south bomb-zone bump L217!).
	_slab(527, 1260, 2416, 2765, 56, 96, "cobble", true)
	_slab(527, 1007, 2765, 2790, 56, 96, "cobble", true)
	_slab(1029, 1260, 2315, 2416, 56, 96, "cobble", true)
	# Iconic A Ramp concrete divider wall (L217: X=1246..1264, Y=2605..2820, top +148 u; Y=2315..2605 open drop!).
	_slab(1246, 1264, 2605, 2820, 60, 148, "stone_trim", true)

	# Painted CS2 red A Bombsite zone border lines (matching exact L-shaped bomb zone!).
	_slab(965, 1255, 2610, 2622, 96.0, 97.2, "site_paint", false)
	_slab(965, 977, 2425, 2622, 96.0, 97.2, "site_paint", false)
	_slab(965, 1035, 2425, 2437, 96.0, 97.2, "site_paint", false)
	_slab(1025, 1255, 2320, 2332, 96.0, 97.2, "site_paint", false)
	_slab(1243, 1255, 2320, 2622, 96.0, 97.2, "site_paint", false)

	# Iconic A Site & A Short cover crates & barrels (exact SVG L144..L152, L187..L195, L206):
	_rot_slab(1029, 2465, 96, 62, 66, 58, 10.0, "crate_wood", true) # Default A plant crate
	_rot_slab(1038, 2539, 96, 66, 68, 96, 8.0, "crate_olive", true) # Double stack behind Default
	_crate(1187, 1255, 2478, 2546, 96, 152, "crate_wood") # Single ramp-side crate
	_crate(575, 637, 2713, 2782, 96, 154, "crate_wood") # A Short north-wall crates
	_crate(642, 705, 2711, 2781, 96, 168, "crate_olive")
	_crate(264, 396, 2696, 2781, 96, 142, "crate_wood") # A Short NW barrels/box corner (L206)
	_barrel_prop(859, 2737, 96, "barrel_red")
	_barrel_prop(878, 2703, 96, "barrel_blue")
	_barrel_prop(769, 2449, 96, "barrel_red")
	_barrel_prop(729, 2449, 96, "barrel_red")
	_barrel_prop(552, 2560, 96, "barrel_blue")
	_barrel_prop(528, 2601, 96, "barrel_red")
	_barrel_prop(1295, 2839, 128, "barrel_red") # Goose barrels
	_barrel_prop(1339, 2847, 128, "barrel_blue")

	# Iconic A Site & Goose wall stencils!
	_decal_sign("A", 1180, 3074, 242, 0.019, Color("#96301d"), 0.0)
	_decal_sign("GOOSE", 1455, 3074, 212, 0.012, Color("#96301d"), 0.0)
	_decal_sign("A  SITE  ->", 1256, 1650, 142, 0.009, Color("#613a20"), -90.0)


# =============================================================================
# 8. MOROCCAN ARCHITECTURAL DETAILS: AWNINGS, ROOFTOP MASSES & DESERT SKYLINE
# =============================================================================
func _architectural_details() -> void:
	# Cantilevered wooden market awnings & shade pergolas (authentic CS2 Dust2 atmosphere!).
	_awning(-378, -260, -140, 120, 245, false) # Suicide / Top Mid shade awning
	_awning(-240, -130, 860, 1140, 235, false) # Catwalk sun canopy
	_awning(580, 820, 2660, 2775, 265, true) # A Short north-wall awning
	_awning(1480, 1610, 1250, 1520, 235, false) # Long A street awning
	_awning(-1920, -1580, 560, 690, 225, true) # Outside B Tunnels porch canopy
	_awning(-980, -700, 2450, 2565, 195, true) # CT Mid north market awning

	# Second-story Moroccan adobe terrace volumes on interior islands.
	_slab(-310, 40, -340, 180, 395, 485, "plaster_warm", false)
	_slab(-318, 48, -348, 188, 480, 492, "stone_trim", false)
	_slab(-240, 180, 1630, 1940, 375, 465, "plaster_pale", false)
	_slab(-248, 188, 1622, 1948, 460, 472, "stone_trim", false)
	_slab(580, 1150, 1300, 1940, 415, 515, "plaster", false)
	_slab(572, 1158, 1292, 1948, 510, 522, "stone_trim", false)
	_slab(-50, 410, 560, 1210, 415, 495, "plaster_pale", false)
	_slab(-58, 418, 552, 1218, 490, 502, "stone_trim", false)
	_slab(-1200, -680, 1620, 1980, 360, 445, "plaster_warm", false)
	_slab(-1208, -672, 1612, 1988, 440, 452, "stone_trim", false)
	_slab(-1240, -680, 100, 740, 380, 470, "plaster_pale", false)
	_slab(-1248, -672, 92, 748, 465, 477, "stone_trim", false)
	_slab(-900, -560, -580, 140, 380, 455, "plaster", false)
	_slab(-908, -552, -588, 148, 450, 462, "stone_trim", false)

	# Outer backing buildings & distant Moroccan skyline minarets / stepped rooftops (visual only).
	_slab(-3150, -2420, 2150, 3450, -120, 680, "skyline", false)
	_slab(-2960, -2680, 2520, 2800, 680, 910, "skyline", false) # West B Minaret
	_slab(1960, 2650, 2350, 3650, -120, 720, "skyline", false)
	_slab(2120, 2400, 2740, 3020, 720, 950, "skyline", false) # East A Goose Tower
	_slab(-750, 550, 3380, 4120, -120, 640, "skyline", false)
	_slab(1980, 2640, -100, 1250, -120, 590, "skyline", false)
	_slab(-2980, -2380, -1350, -150, -120, 580, "skyline", false)
	_slab(-1050, 550, -1980, -1360, -120, 630, "skyline", false)
