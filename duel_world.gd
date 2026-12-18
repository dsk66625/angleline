class_name DuelWorld
extends TrialWorld

## D/01 "FOLD" — a 1v1 duel arena. Every layout box is placed together with its
## 180° twin around the origin, so both players face identical geometry.
## Three routes connect the spawns: an open mid with a jumpable table, a tight
## counter-strafe corridor with a crouch-only duct, and a ramped high walkway
## with a jump gap. The practice range in TrialWorld is left untouched.
##
## Integration contract for the logic side:
##   SPAWNS / SPAWN_YAW below replace main.gd's SPAWN when this map is active.
##   Slot 0 hosts at +Z looking -Z (yaw 0); slot 1 joins at -Z looking +Z (yaw PI).

const MAP_ID := "D01"
const MAP_NAME := "FOLD"
const SPAWNS := [Vector3(0, 0.02, 14.5), Vector3(0, 0.02, -14.5)]
const SPAWN_YAW := [0.0, PI]
const TEAM_NAMES := ["A 阵营", "B 阵营"]
const TEAM_SPAWNS := [
	[
		Vector3(0.0, 0.02, 14.5), Vector3(-1.6, 0.02, 14.5), Vector3(1.6, 0.02, 14.5), Vector3(-3.2, 0.02, 14.5),
		Vector3(3.2, 0.02, 14.5), Vector3(-4.8, 0.02, 14.5), Vector3(4.8, 0.02, 14.5), Vector3(-6.4, 0.02, 14.5),
		Vector3(0.8, 0.02, 15.65), Vector3(-0.8, 0.02, 15.65), Vector3(2.4, 0.02, 15.65), Vector3(-2.4, 0.02, 15.65),
		Vector3(4.0, 0.02, 15.65), Vector3(-4.0, 0.02, 15.65), Vector3(5.6, 0.02, 15.65), Vector3(-5.6, 0.02, 15.65),
	],
	[
		Vector3(0.0, 0.02, -14.5), Vector3(1.6, 0.02, -14.5), Vector3(-1.6, 0.02, -14.5), Vector3(3.2, 0.02, -14.5),
		Vector3(-3.2, 0.02, -14.5), Vector3(4.8, 0.02, -14.5), Vector3(-4.8, 0.02, -14.5), Vector3(6.4, 0.02, -14.5),
		Vector3(-0.8, 0.02, -15.65), Vector3(0.8, 0.02, -15.65), Vector3(-2.4, 0.02, -15.65), Vector3(2.4, 0.02, -15.65),
		Vector3(-4.0, 0.02, -15.65), Vector3(4.0, 0.02, -15.65), Vector3(-5.6, 0.02, -15.65), Vector3(5.6, 0.02, -15.65),
	],
]
const TEAM_SPAWN_YAW := [0.0, PI]
const SPEC_VIEW := {"pos": Vector3(-7.5, 3.8, 11.5), "yaw": -0.58, "pitch": -0.26}
## Interior play space: x ±12.7, z ±16.7, wall height 4.5.
const BOUNDS := AABB(Vector3(-13.3, -0.5, -17.3), Vector3(26.6, 5.0, 34.6))


static func callout_at(pos: Vector3) -> String:
	if pos.z >= 12.0:
		return "A 阵营出生点"
	if pos.z <= -12.0:
		return "B 阵营出生点"
	if absf(pos.x) <= 3.3 and absf(pos.z) <= 3.3:
		return "中廊中心台"
	if pos.x >= 6.2:
		if pos.y >= 0.65:
			return "东侧高架"
		return "东侧斜坡"
	if pos.x <= -6.2:
		if absf(pos.z) >= 5.2 and absf(pos.z) <= 8.5:
			return "西侧低矮管道"
		return "西侧折廊"
	return "中廊"


func _ready() -> void:
	_palette()
	_lighting()
	_perimeter()
	_lanes()
	_mid()
	_corridor()
	_walkway()
	_spawn_zone()
	_skyline()
	_sightline_panels()
	_build_batches()


## Add a box and its rotational twin. Boxes centred on the origin are added once.
func _sym(center: Vector3, size: Vector3, finish: String, solid: bool = false) -> void:
	_box(center, size, finish, solid)
	var twin := Vector3(-center.x, center.y, -center.z)
	if twin.distance_squared_to(center) > 0.0001:
		_box(twin, size, finish, solid)


func _sym_sign(caption: String, center: Vector3, height: float, tint: Color, rotation_y: float = 0.0) -> void:
	_sign(caption, center, height, tint, rotation_y)
	var twin := Vector3(-center.x, center.y, -center.z)
	if twin.distance_squared_to(center) > 0.0001:
		_sign(caption, twin, height, tint, rotation_y + PI)


## A walkable ramp rising toward -Z. center_top is the midpoint of the walking
## surface; the slab hangs thickness below it. The twin rises toward +Z.
func _ramp(center_top: Vector3, width: float, run: float, rise: float, finish: String) -> void:
	var angle := atan2(rise, run)
	var length := sqrt(run * run + rise * rise)
	var thickness := 0.3
	var size := Vector3(width, thickness, length)
	var basis := Basis(Vector3.RIGHT, angle)
	var center := center_top - (basis * Vector3.UP) * thickness * 0.5
	var transforms: Array = _boxes[finish]
	# Scale in ramp space to match the existing rotated BoxShape3D.
	transforms.append(Transform3D(basis.scaled_local(size), center))
	_ramp_body(center, basis, size, finish)
	var twin_center := Vector3(-center.x, center.y, -center.z)
	var twin_basis := Basis(Vector3.RIGHT, -angle)
	transforms.append(Transform3D(twin_basis.scaled_local(size), twin_center))
	_ramp_body(twin_center, twin_basis, size, finish)
	# Paint follows the inclined walking surface and both landings.
	var strip := Vector3(0.068, 0.009, length - 0.08)
	for edge: float in [-1.0, 1.0]:
		var local := Vector3(edge * (width * 0.5 - 0.11), 0.004, 0)
		var stripe := center_top + basis * local
		_boxes["yellow"].append(Transform3D(basis.scaled_local(strip), stripe))
		_boxes["yellow"].append(Transform3D(twin_basis.scaled_local(strip), Vector3(-stripe.x, stripe.y, -stripe.z)))


func _ramp_body(center: Vector3, basis: Basis, size: Vector3, finish: String = "floor") -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(basis, center)
	body.set_meta("surface", SpatialAudio.surface_for_finish(finish))
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


func _perimeter() -> void:
	_box(Vector3(0, -0.25, 0), Vector3(26.6, 0.5, 34.6), "floor", true)
	for x in [-13.0, 13.0]:
		_box(Vector3(x, 2.25, 0), Vector3(0.6, 4.5, 34.6), "concrete", true)
		_box(Vector3(x, 4.49, 0), Vector3(0.8, 0.2, 34.8), "charcoal")
		_box(Vector3(x * 0.977, 0.46, 0), Vector3(0.08, 0.92, 34.0), "steel")
		_box(Vector3(x * 0.977, 1.01, 0), Vector3(0.08, 0.10, 34.0), "yellow")
	for z in [-17.0, 17.0]:
		_box(Vector3(0, 2.25, z), Vector3(26.6, 4.5, 0.6), "concrete", true)
		_box(Vector3(0, 4.49, z), Vector3(26.8, 0.2, 0.8), "charcoal")
		_box(Vector3(0, 0.46, z * 0.982), Vector3(25.9, 0.92, 0.08), "steel")
	for x in [-12.62, 12.62]:
		for z in range(-15, 16, 6):
			_box(Vector3(x, 2.0, z), Vector3(0.24, 4.0, 0.32), "cream")


## Lane dividers at x ±6 with a 6 m central gap, 1.6 m doorways at |z| 6.2..7.8
## and open ends beyond |z| 10.5. Doorway lintels hang at 2.4 m.
func _lanes() -> void:
	for x in [-6.0, 6.0]:
		_sym(Vector3(x, 1.5, 4.6), Vector3(0.6, 3.0, 3.2), "concrete", true)
		_sym(Vector3(x, 1.5, 9.15), Vector3(0.6, 3.0, 2.7), "concrete", true)
		_sym(Vector3(x, 3.06, 4.6), Vector3(0.72, 0.12, 3.3), "charcoal")
		_sym(Vector3(x, 3.06, 9.15), Vector3(0.72, 0.12, 2.8), "charcoal")
		_sym(Vector3(x, 2.7, 7.0), Vector3(0.66, 0.6, 1.6), "steel", true)
		_sym(Vector3(x * 0.945, 2.7, 7.0), Vector3(0.05, 0.5, 1.5), "yellow")
		_sym(Vector3(x, 2.40, 7.0), Vector3(0.28, 0.022, 1.18), "lamp")
		var yaw := PI * 0.5 if x < 0 else -PI * 0.5
		_sym_sign("LOW" if x < 0 else "HIGH", Vector3(x * 0.94, 2.7, 7.0), 0.224, BLUE_INK, yaw)
		for z in [4.6, 9.15]:
			var length := 3.2 if z < 6.0 else 2.7
			_sym(Vector3(x, 0.23, z), Vector3(0.616, 0.46, length - 0.014), "steel")
			_sym(Vector3(x, 0.48, z), Vector3(0.618, 0.055, length - 0.014), "yellow")
			_sym(Vector3(x, 2.73, z), Vector3(0.624, 0.11, length - 0.014), "teal")
		_sym(Vector3(x, 1.43, 10.505), Vector3(0.54, 2.78, 0.035), "steel")
		_sym(Vector3(x, 2.35, 10.53), Vector3(0.54, 0.41, 0.03), "yellow")
		_sym_sign("L" if x < 0 else "H", Vector3(x, 2.35, 10.553), 0.27, BLUE_INK)


func _mid() -> void:
	# Central table: 0.70 m, a comfortable standing jump from any side.
	_box(Vector3(0, 0.35, 0), Vector3(4.6, 0.7, 4.6), "steel", true)
	_sym(Vector3(0, 0.66, 2.32), Vector3(4.64, 0.12, 0.06), "yellow")
	_sym(Vector3(2.32, 0.66, 0), Vector3(0.06, 0.12, 4.64), "yellow")
	# Diagonal cover on the table: crouch hides (eye 1.87 < 1.95), stand peeks.
	_sym(Vector3(1.35, 1.325, 1.35), Vector3(1.7, 1.25, 0.6), "teal", true)
	_sym(Vector3(1.35, 1.99, 1.35), Vector3(1.78, 0.08, 0.68), "charcoal")
	# Staggered screen walls break the spawn-to-spawn sightline and bend mid
	# into an S. The east gap (1.5 m) links mid to the high-line ground floor.
	_sym(Vector3(1.9, 1.1, 8.0), Vector3(4.6, 2.2, 0.5), "cream", true)
	_sym(Vector3(1.9, 2.24, 8.0), Vector3(4.7, 0.08, 0.58), "charcoal")
	_sym(Vector3(1.9, 0.31, 8.0), Vector3(4.59, 0.62, 0.526), "steel")
	_sym(Vector3(1.9, 0.68, 8.0), Vector3(4.59, 0.09, 0.53), "yellow")
	_sym_sign("MID/01", Vector3(1.9, 1.48, 8.26), 0.49, BLUE_INK)
	_sym_sign("< LOW", Vector3(0.95, 0.34, 8.27), 0.181, WHITE_INK)
	_sym_sign("HIGH >", Vector3(2.85, 0.34, 8.27), 0.181, WHITE_INK)
	for x in [0.064, 3.736]:
		_sym(Vector3(x, 1.45, 8.26), Vector3(0.070, 1.42, 0.034), "deep")
		_sym(Vector3(x, 1.946, 8.28), Vector3(0.07, 0.24, 0.012), "orange")
	# Head-glitch crates: crouch eye 1.17 hides behind 1.2 m, stand peeks.
	_sym(Vector3(3.4, 0.6, 4.6), Vector3(1.2, 1.2, 1.2), "cream", true)
	_sym(Vector3(-3.4, 0.6, 4.6), Vector3(1.2, 1.2, 1.2), "cream", true)
	_sym(Vector3(3.4, 1.24, 4.6), Vector3(1.26, 0.08, 1.26), "charcoal")
	_sym(Vector3(-3.4, 1.24, 4.6), Vector3(1.26, 0.08, 1.26), "charcoal")
	for x in [-3.4, 3.4]:
		for z in [-4.6, 4.6]:
			_case_trim(Vector3(x, 0.6, z), Vector3(1.2, 1.2, 1.2))
	_sym_sign("01", Vector3(1.35, 1.32, 1.665), 0.45, WHITE_INK)
	_sym(Vector3(1.35, 0.86, 1.659), Vector3(1.68, 0.081, 0.026), "orange")
	for x in [-1.81, -0.91, 0.0, 0.91, 1.81]:
		_sym(Vector3(x, 0.3, 2.31), Vector3(0.58, 0.12, 0.03), "gasket")
		_sym(Vector3(2.31, 0.3, x), Vector3(0.03, 0.12, 0.58), "gasket")
	for z in [-3.1, 3.1]:
		_box(Vector3(0, 0.012, z), Vector3(6.4, 0.024, 0.1), "chalk")
	for x in [-3.1, 3.1]:
		_box(Vector3(x, 0.012, 0), Vector3(0.1, 0.024, 6.4), "chalk")


## Tight corridor on each player's left: three staggered baffles for
## counter-strafe peeks, plus a crouch-only duct on the wall side. The doorway
## beside the duct offers a standing route into mid instead.
func _corridor() -> void:
	_sym(Vector3(-11.1, 1.1, 12.0), Vector3(3.2, 2.2, 0.8), "teal", true)
	_sym(Vector3(-7.9, 1.1, 8.5), Vector3(3.2, 2.2, 0.8), "teal", true)
	_sym(Vector3(-11.1, 1.1, 5.0), Vector3(3.2, 2.2, 0.8), "teal", true)
	_sym(Vector3(-11.1, 2.24, 12.0), Vector3(3.3, 0.08, 0.88), "charcoal")
	_sym(Vector3(-7.9, 2.24, 8.5), Vector3(3.3, 0.08, 0.88), "charcoal")
	_sym(Vector3(-11.1, 2.24, 5.0), Vector3(3.3, 0.08, 0.88), "charcoal")
	# Orange corner marks make the peek edges readable at speed.
	_sym(Vector3(-9.48, 1.1, 12.0), Vector3(0.05, 2.2, 0.82), "orange")
	_sym(Vector3(-9.52, 1.1, 8.5), Vector3(0.05, 2.2, 0.82), "orange")
	_sym(Vector3(-9.48, 1.1, 5.0), Vector3(0.05, 2.2, 0.82), "orange")
	# Duct: underside 1.50 m — crouch hull 1.37 m fits, stand hull 1.83 m does not.
	_sym(Vector3(-10.85, 1.9, 6.8), Vector3(3.7, 0.8, 1.2), "steel", true)
	_sym(Vector3(-9.15, 0.75, 6.8), Vector3(0.3, 1.5, 0.3), "cream", true)
	_sym(Vector3(-10.85, 1.505, 6.8), Vector3(2.2, 0.02, 0.26), "lamp")
	_sym(Vector3(-10.85, 2.34, 6.8), Vector3(3.78, 0.08, 1.28), "charcoal")
	_sym_sign("LOW / LINE", Vector3(-10.85, 1.9, 7.423), 0.297, WHITE_INK)
	_sym(Vector3(-10.85, 1.538, 7.406), Vector3(3.7, 0.076, 0.022), "yellow")
	# The baffles keep their pale reverse liners. On approach, the sequential
	# marks and chevrons indicate which edge to peek around.
	var baffles := [Vector3(-11.1, 1.1, 12.0), Vector3(-7.9, 1.1, 8.5), Vector3(-11.1, 1.1, 5.0)]
	for i in baffles.size():
		var p: Vector3 = baffles[i]
		var towards := -1.0 if i == 1 else 1.0
		_sym(p + Vector3(0, -0.97, 0.404), Vector3(3.16, 0.26, 0.029), "trim")
		_sym(p + Vector3(1.36 * towards, 0, 0.407), Vector3(0.15, 2.17, 0.035), "orange")
		_sym_sign("L/0%d" % (i + 1), p + Vector3(-0.35 * towards, 0.32, 0.413), 0.37, WHITE_INK)
		_sym_sign("<<" if i == 1 else ">>", p + Vector3(0.74 * towards, -0.39, 0.413), 0.264, AMBER_INK)
		for y in [0.75, 0.84, 0.93]:
			_sym(p + Vector3(-0.92 * towards, y, 0.407), Vector3(0.66, 0.041, 0.026), "trim")
	for z in [14.5, 10.2, 6.8, 3.4, 1.0]:
		_sym(Vector3(-9.5, 0.012, z), Vector3(0.09, 0.024, 0.7), "chalk")


## High walkway on each player's right: a 19.3° ramp to a 1.05 m deck, a 1.8 m
## jump gap, crenellated parapet (crouch hides, stand shoots over) and an open
## drop end overlooking mid. The deck end also carries a 26 m cross-map
## sightline to the enemy spawn — intentional reward for taking the high route.
func _walkway() -> void:
	_ramp(Vector3(11.2, 0.525, 13.9), 2.6, 3.0, 1.05, "steel")
	_sym(Vector3(10.85, 0.975, 9.5), Vector3(3.7, 0.15, 5.8), "steel", true)
	_sym(Vector3(10.85, 0.975, 2.4), Vector3(3.7, 0.15, 4.8), "steel", true)
	_sym(Vector3(9.02, 0.99, 9.5), Vector3(0.05, 0.2, 5.8), "charcoal")
	_sym(Vector3(9.02, 0.99, 2.4), Vector3(0.05, 0.2, 4.8), "charcoal")
	_sym(Vector3(10.85, 1.058, 4.73), Vector3(3.66, 0.016, 0.12), "yellow")
	_sym(Vector3(10.85, 1.058, 6.67), Vector3(3.66, 0.016, 0.12), "yellow")
	_sym(Vector3(10.85, 1.058, 0.08), Vector3(3.66, 0.016, 0.12), "yellow")
	for z in [1.0, 4.2, 7.2, 11.8]:
		_sym(Vector3(9.2, 0.45, z), Vector3(0.24, 0.9, 0.24), "charcoal", true)
	# Parapet tops at 2.35 m: crouch eye on deck 2.24 m hides, stand 2.70 m peeks.
	# Shooting gaps are 1.2 m wide at z 2.0..3.2 and 8.6..9.6.
	for span in [[1.15, 1.7], [3.85, 1.3], [7.8, 1.6], [10.6, 2.0]]:
		var z: float = span[0]
		var run: float = span[1]
		_sym(Vector3(9.15, 1.7, z), Vector3(0.3, 1.3, run), "concrete", true)
		_sym(Vector3(9.15, 2.307, z), Vector3(0.32, 0.094, run - 0.006), "yellow")
		_sym(Vector3(9.15, 1.182, z), Vector3(0.32, 0.255, run - 0.006), "steel")
	_sym_sign("HIGH / LINE", Vector3(12.63, 2.6, 6.0), 0.411, BLUE_INK, -PI * 0.5)
	for offset in [0.0, 1.9, 5.0, 7.3]:
		_sym(Vector3(11.92, 1.055, 2.3 + offset), Vector3(0.086, 0.01, 1.4), "chalk")


func _spawn_zone() -> void:
	_sym(Vector3(3.0, 0.6, 12.2), Vector3(1.4, 1.2, 1.0), "cream", true)
	_sym(Vector3(3.0, 1.24, 12.2), Vector3(1.46, 0.08, 1.06), "charcoal")
	for side in [-1.0, 1.0]:
		_case_trim(Vector3(3.0 * side, 0.6, 12.2 * side), Vector3(1.4, 1.2, 1.0))
	# Team accents: A (host, +Z) orange, B (guest, -Z) mint.
	_box(Vector3(0, 0.012, 16.1), Vector3(8.0, 0.024, 0.3), "orange")
	_box(Vector3(0, 0.012, -16.1), Vector3(8.0, 0.024, 0.3), "mint")
	_box(Vector3(0, 1.0, 16.66), Vector3(8.0, 0.5, 0.06), "orange")
	_box(Vector3(0, 1.0, -16.66), Vector3(8.0, 0.5, 0.06), "mint")
	for z in [14.5, -14.5]:
		_box(Vector3(0, 0.013, z - 0.7), Vector3(1.6, 0.026, 0.08), "chalk")
		_box(Vector3(0, 0.013, z + 0.7), Vector3(1.6, 0.026, 0.08), "chalk")
		_box(Vector3(-0.7, 0.013, z), Vector3(0.08, 0.026, 1.6), "chalk")
		_box(Vector3(0.7, 0.013, z), Vector3(0.08, 0.026, 1.6), "chalk")
	_sym(Vector3(0, 3.11, 16.64), Vector3(8.0, 1.98, 0.142), "deep")
	_sym_sign("D/01  FOLD", Vector3(0, 3.376, 16.534), 0.636, WHITE_INK, PI)
	_sign("A / SPAWN", Vector3(0, 2.51, 16.534), 0.313, AMBER_INK, PI)
	_sign("B / SPAWN", Vector3(0, 2.51, -16.534), 0.313, Color("#96f1de"))
	for side in [-1, 1]:
		var tint := "orange" if side == 1 else "mint"
		for x in [-3.86, 3.86]:
			_box(Vector3(x, 3.11, 16.55 * side), Vector3(0.27, 1.98, 0.04), tint)
			_box(Vector3(x, 0.008, 14.1 * side), Vector3(0.081, 0.016, 3.76), tint)
		_yard.lettering("A" if side == 1 else "B", Vector3(0, 0.008, 14.5 * side), 0.89,
			WHITE_INK, 0.0 if side == 1 else PI, true)


func _skyline() -> void:
	var port := Dockyard.new()
	for side in [-1.0, 1.0]:
		port.shed(Vector3(-20 * side, 5.0, -10 * side), Vector3(8, 10, 14))
		port.shed(Vector3(20 * side, 4.0, -5 * side), Vector3(7, 8, 9), Dockyard.DECK)
		port.crane(Vector3(5 * side, 0, -44 * side), -side, 13.8)
		port.floodlights(Vector3(14.8 * side, 0, -16 * side))
	port.build(self)


## Matte liners in the eye-height part of the wall, shared by both spawns.
## A small emission term keeps the same grey readable on the sunless side.
func _sightline_panels() -> void:
	var liner := StandardMaterial3D.new()
	liner.albedo_color = Color("#72858c")
	liner.roughness = 0.96
	liner.emission_enabled = true
	liner.emission = Color("#b1bab6")
	liner.emission_energy_multiplier = 0.31
	_materials["liner"] = liner
	_boxes["liner"] = []
	# Back walls at the ends of the outer lanes. Leave the spawn markings clear.
	for x in [-9.45, 9.45]:
		_sym(Vector3(x, 1.48, 16.68), Vector3(6.12, 1.38, 0.026), "liner", false)
	# In a crouched peek the staggered baffles themselves obscure the end wall.
	# Cover both crouch and standing head/torso heights on the shaded baffle faces.
	for z in [4.589, 11.589]:
		_sym(Vector3(-10.58, 1.38, z), Vector3(2.05, 1.48, 0.018), "liner", false)
	_sym(Vector3(-7.90, 1.38, 8.089), Vector3(2.96, 1.48, 0.018), "liner", false)
	_sym(Vector3(-9.15, 1.06, 6.641), Vector3(0.28, 0.88, 0.016), "liner", false)
	# Fold the finish around both ends of the mid screens.
	for x in [-0.21, 4.01]:
		for z in [7.741, 8.259]:
			_sym(Vector3(x, 1.53, z), Vector3(0.38, 1.22, 0.016), "liner", false)
	for x in [-0.408, 4.208]:
		_sym(Vector3(x, 1.53, 8.0), Vector3(0.014, 1.22, 0.53), "liner", false)
	# The deck raises the opponent's head by 1.05 m against the long side wall.
	_sym(Vector3(12.68, 2.56, 6.2), Vector3(0.026, 1.38, 12.4), "liner", false)
