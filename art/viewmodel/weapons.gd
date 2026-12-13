class_name VmWeapons
extends RefCounted

## First-person weapon models rebuilt against CS2 side-view references, with
## finger-level articulated hands (VmHands). Static geometry of each material
## merges into one vertex-coloured surface; only reload/fire-moving parts and
## live fingers stay separate nodes. Weapon forward -Z, up +Y, right +X, metres.
## Roots carry meta "muzzle"; hands are children named HandFire / HandSupport
## with meta "home" holding their rest transform.

const WOOD := Color("#513d2a")
const WOOD_LIGHT := Color("#654c37")
const BAKELITE := Color("#473b35")
const STEEL := Color("#4a555e")
const STEEL_DARK := Color("#333c44")
const PARKER := Color("#363e45")
const POLYMER := Color("#22282b")
const BLADE := Color("#4c5d68")
const BLADE_FULLER := Color("#36454f")
const BLADE_BEVEL := Color("#a8bcc6")
const BLADE_EDGE := Color("#ddebf2")
const BLADE_SWEDGE := Color("#7d939e")
const HANDLE_G10 := Color("#1e2327")
const HANDLE_LINER := Color("#748690")
const SUPPORT_JOINTS := {"index": 2, "middle": 2, "ring": 2, "pinky": 2, "thumb": 2}


static func materials() -> Dictionary:
	return VmGeo.mats()


static func _hand(materials: Dictionary, parent: Node3D, node_name: String, side: int, live: Dictionary, solved: Dictionary, dual := false, override := {}, moving_sleeve := false, sleeve_bend := Vector2.ZERO) -> Dictionary:
	var pose: Dictionary = solved["pose"].duplicate()
	for key in override:
		pose[key] = override[key]
	var rig := VmHands.build(materials, side, pose, live, dual, solved["dip"], 1.0,
		0.28 if moving_sleeve else 0.16, moving_sleeve, Transform3D.IDENTITY, sleeve_bend)
	VmHands.place(rig, solved)
	for key in override:
		VmHands.curl(rig, key, (override[key] as Vector2).x, (override[key] as Vector2).y)
	rig["root"].name = node_name
	rig["rest_pose"] = pose
	parent.add_child(rig["root"])
	parent.set_meta(node_name.to_lower() + "_rig", rig)
	return rig


## Bake broad, wavering grain into the stock and handguard vertex colours.
## The wood stays on the matte weapon surface, with no extra texture or pass.
static func _wood_tint(point: Vector3) -> Color:
	var fibre := point.y + point.x * 0.35 + 0.0035 * sin(point.z * 30.0 + point.x * 9.0)
	var wave := sin(fibre * 660.0 + 1.2 * sin(point.z * 12.0))
	var pore := smoothstep(0.38, 0.96, wave)
	var light := 0.94 - 0.22 * pore + 0.055 * sin(fibre * 210.0 - point.z * 13.0)
	return Color(light, light * (1.0 - 0.06 * pore), light * (1.0 - 0.09 * pore))


static func _wood(parts: Dictionary, color: Color, outline: Array[Vector4], power: float) -> void:
	var rings: Array[Vector4] = []
	for i in outline.size() - 1:
		var steps := ceili((outline[i + 1].x - outline[i].x) / 0.015)
		for j in steps:
			rings.append(outline[i].lerp(outline[i + 1], float(j) / steps))
	rings.append(outline[-1])
	VmGeo.loft(parts, VmGeo.MATTE, color, rings, Vector3.ZERO, Vector3.ZERO, 30, power, _wood_tint)


## The index lies at the top of the grip. In cross-section the knuckles sit
## between its right and front faces, and the fingertips turn onto its left face.
static func _right_grip(center: Vector3, tilt: float, radius: float) -> Dictionary:
	var axis := Vector3(0, cos(tilt), sin(tilt))
	var forward := Vector3(0, sin(tilt), -cos(tilt))
	var angle := deg_to_rad(44.0)
	var radial := Vector3.RIGHT * cos(angle) + forward * sin(angle)
	var tangent := -Vector3.RIGHT * sin(angle) + forward * cos(angle)
	return VmHands.wrap_pose(center, axis, -radial, tangent, radius, 0.0)


static func build_rifle(mats: Dictionary, hands := true, moving_sleeves := false) -> Node3D:
	var root := Node3D.new()
	root.name = "RifleAK"
	var parts := {}
	# Receiver, ribbed dust cover, rear sight leaf and mag well.
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.040, 0.063, 0.320), Vector3(0, -0.004, 0), Vector3.ZERO, 0.003)
	VmGeo.loft(parts, VmGeo.METAL, STEEL, [
		Vector4(-0.147, 0.031, 0.018, 0.013), Vector4(-0.132, 0.033, 0.0205, 0.019),
		Vector4(0.089, 0.033, 0.0205, 0.021), Vector4(0.143, 0.031, 0.020, 0.020),
		Vector4(0.155, 0.027, 0.018, 0.014)], Vector3.ZERO, Vector3.ZERO, 14, 0.86)
	for z: float in [-0.080, -0.010, 0.060]:
		VmGeo.loft(parts, VmGeo.METAL, PARKER, [
			Vector4(z - 0.0025, 0.033, 0.021, 0.0215), Vector4(z + 0.0025, 0.033, 0.021, 0.0215)],
			Vector3.ZERO, Vector3.ZERO, 14, 0.86)
	for side: float in [-1.0, 1.0]:
		# A stamped side recess, folded cover seam and pin heads catch the
		# light on the long, otherwise flat side seen during inspection.
		VmGeo.loft(parts, VmGeo.METAL, Color("#252c30"), [
			Vector4(-0.058, -0.012, 0.0007, 0.003), Vector4(-0.048, -0.012, 0.0014, 0.006),
			Vector4(-0.020, -0.012, 0.0014, 0.006), Vector4(-0.012, -0.012, 0.0007, 0.003)],
			Vector3(side * 0.0204, 0, 0), Vector3.ZERO, 8)
		VmGeo.bevel(parts, VmGeo.METAL, Color("#434d50"), Vector3(0.0018, 0.0025, 0.200),
			Vector3(side * 0.0200, 0.020, 0.010), Vector3.ZERO, 0.0007)
		for z: float in [-0.123, -0.091, 0.110]:
			VmGeo.cyl(parts, VmGeo.METAL, STEEL, 0.0038, 0.0024, Vector3(side * 0.020, 0.007, z), Vector3(0, 0, PI * 0.5), 8)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.030, 0.020, 0.030), Vector3(0, 0.052, -0.145), Vector3.ZERO, 0.004)
	VmGeo.box(parts, VmGeo.METAL, STEEL, Vector3(0.026, 0.006, 0.040), Vector3(0, 0.064, -0.135), Vector3(-0.10, 0, 0))
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.042, 0.030, 0.060), Vector3(0, -0.045, -0.020), Vector3.ZERO, 0.004)
	# Selector lever and mag catch on the right side.
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.004, 0.012, 0.095), Vector3(0.021, 0.012, 0.030))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.004, 0.020, 0.014), Vector3(0.021, -0.002, 0.075))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.006, 0.016, 0.012), Vector3(0.020, -0.040, 0.012))
	# Barrel, gas tube, cleaning rod, hooded front sight, slant brake.
	VmGeo.cyl(parts, VmGeo.METAL, STEEL, 0.008, 0.340, Vector3(0, 0.012, -0.330), Vector3(PI * 0.5, 0, 0), 10)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.007, 0.200, Vector3(0, 0.040, -0.260), Vector3(PI * 0.5, 0, 0), 8)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0025, 0.260, Vector3(0, -0.006, -0.330), Vector3(PI * 0.5, 0, 0), 6)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL, Vector3(0.020, 0.030, 0.022), Vector3(0, 0.028, -0.455), Vector3.ZERO, 0.003)
	VmGeo.torus(parts, VmGeo.METAL, STEEL, 0.011, 0.0025, Vector3(0, 0.048, -0.455), Vector3(PI * 0.5, 0, 0))
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.002, 0.020, Vector3(0, 0.046, -0.455), Vector3.ZERO, 6)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.010, 0.045, Vector3(0, 0.012, -0.520), Vector3(PI * 0.5 + 0.35, 0, 0), 10)
	# Wood handguards with palm swell and groove ribs, gas block cap.
	_wood(parts, WOOD, [
		Vector4(-0.355, -0.004, 0.020, 0.020), Vector4(-0.321, -0.005, 0.024, 0.021),
		Vector4(-0.260, -0.007, 0.026, 0.023), Vector4(-0.198, -0.007, 0.024, 0.022),
		Vector4(-0.165, -0.004, 0.020, 0.020)], 0.76)
	_wood(parts, WOOD_LIGHT, [
		Vector4(-0.335, 0.041, 0.014, 0.009), Vector4(-0.307, 0.043, 0.019, 0.014),
		Vector4(-0.216, 0.043, 0.018, 0.014), Vector4(-0.175, 0.040, 0.014, 0.009)], 1.0)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.040, 0.052, 0.018), Vector3(0, 0.012, -0.360), Vector3.ZERO, 0.004)
	# Trigger group, bakelite grip, wood stock and butt plate.
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.006, 0.070), Vector3(0, -0.072, 0.030))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.026, 0.006), Vector3(0, -0.060, -0.004))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.026, 0.006), Vector3(0, -0.060, 0.062))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.006, 0.020, 0.008), Vector3(0, -0.056, 0.020), Vector3(0.25, 0, 0))
	var grip_center := Vector3(0, -0.085, 0.075)
	VmGeo.loft(parts, VmGeo.MATTE, BAKELITE, [
		Vector4(-0.047, 0.002, 0.0165, 0.018), Vector4(-0.032, 0.000, 0.018, 0.019),
		Vector4(0.003, 0.000, 0.019, 0.019), Vector4(0.032, 0.001, 0.018, 0.018),
		Vector4(0.048, 0.003, 0.0195, 0.020)], grip_center, Vector3(PI * 0.5 + 0.30, 0, 0), 12, 0.76)
	_wood(parts, WOOD, [
		Vector4(0.147, -0.004, 0.018, 0.026), Vector4(0.174, 0.000, 0.019, 0.022),
		Vector4(0.205, -0.006, 0.018, 0.022), Vector4(0.238, -0.009, 0.019, 0.030),
		Vector4(0.302, -0.017, 0.021, 0.036), Vector4(0.355, -0.023, 0.022, 0.043)], 0.72)
	VmGeo.loft(parts, VmGeo.MATTE, STEEL_DARK, [
		Vector4(0.353, -0.023, 0.0226, 0.0435), Vector4(0.359, -0.023, 0.0226, 0.0435),
		Vector4(0.363, -0.023, 0.021, 0.042)], Vector3.ZERO, Vector3.ZERO, 14, 0.72)
	VmGeo.torus(parts, VmGeo.METAL, STEEL_DARK, 0.008, 0.002, Vector3(-0.020, -0.030, 0.300), Vector3(0, 0, PI * 0.5))
	root.add_child(VmGeo.merge(parts, mats))
	# Curved ribbed magazine, pivoted at the well.
	var mag := {}
	var well := Vector3(0, -0.040, -0.020)
	var mag_rot := Vector3(PI * 0.5, 0, 0)
	var stations: Array[Vector4] = [
		Vector4(0.000, 0.000, 0.017, 0.024), Vector4(0.046, -0.002, 0.018, 0.026),
		Vector4(0.096, -0.011, 0.018, 0.027), Vector4(0.144, -0.031, 0.017, 0.026),
		Vector4(0.180, -0.055, 0.016, 0.025)]
	VmGeo.loft(mag, VmGeo.METAL, STEEL_DARK, stations, well, mag_rot, 12, 0.35)
	for side: float in [-1.0, 1.0]:
		for offset: float in [-0.012, 0.0, 0.012]:
			var rib: Array[Vector4] = []
			for section in stations:
				rib.append(Vector4(section.x, section.y + offset, 0.0015, 0.0022))
			VmGeo.loft(mag, VmGeo.METAL, STEEL, rib, well + Vector3(side * 0.017, 0, 0), mag_rot, 6)
	VmGeo.bevel(mag, VmGeo.METAL, PARKER, Vector3(0.036, 0.006, 0.055),
		well + Vector3(0, -0.179, -0.055), Vector3.ZERO, 0.0025)
	var mag_node := VmGeo.pivot_node(mag, mats, well + Vector3(0, -0.082, -0.008), "Mag")
	mag_node.set_meta("home", mag_node.position)
	root.add_child(mag_node)
	# Charging handle on the right, reciprocates on fire and racks on reload.
	var handle := {}
	VmGeo.box(handle, VmGeo.METAL, STEEL_DARK, Vector3(0.014, 0.014, 0.030), Vector3(0.026, 0.030, 0))
	VmGeo.cyl(handle, VmGeo.METAL, STEEL, 0.005, 0.030, Vector3(0.016, 0.030, 0), Vector3(0, 0, PI * 0.5), 8)
	var handle_node := VmGeo.pivot_node(handle, mats, Vector3(0.026, 0.030, 0.100), "Handle")
	handle_node.set_meta("home", handle_node.position)
	root.add_child(handle_node)
	if hands:
		var fire_solve := _right_grip(grip_center, 0.30, 0.019)
		_hand(mats, root, "HandFire", VmHands.RIGHT, {"index": 2, "thumb": 2}, fire_solve, true, {"index": Vector2(0.50, 0.85)}, moving_sleeves)
		var sup_solve := VmHands.wrap_pose(Vector3(0, -0.006, -0.260), Vector3(0, 0, 1), Vector3(0.85, -0.5, 0), Vector3(0.5, 0.85, 0), 0.025)
		# The support forearm settles below the wrist that cups the handguard.
		var support := _hand(mats, root, "HandSupport", VmHands.LEFT, SUPPORT_JOINTS,
			sup_solve, true, {}, moving_sleeves, Vector2(-0.034, -0.042))
		_attach_spare(support, mag_node)
	var muzzle := Vector3(0, 0.012, -0.545)
	root.add_child(VmGeo.flash(mats, muzzle, 1.0))
	root.set_meta("muzzle", muzzle)
	return root


static func build_pistol(mats: Dictionary, hands := true, moving_sleeves := false) -> Node3D:
	var root := Node3D.new()
	root.name = "PistolUSP"
	var parts := {}
	# Frame, dust cover, grip with panels, trigger group, controls.
	VmGeo.bevel(parts, VmGeo.MATTE, POLYMER, Vector3(0.028, 0.030, 0.150), Vector3(0, -0.008, 0.010), Vector3.ZERO, 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, POLYMER, Vector3(0.036, 0.095, 0.036), Vector3(0, -0.062, 0.062), Vector3(0.26, 0, 0), 0.010)
	for side in [-1.0, 1.0]:
		VmGeo.box(parts, VmGeo.MATTE, Color("#2b3236"), Vector3(0.002, 0.070, 0.030), Vector3(side * 0.0155, -0.062, 0.062), Vector3(0.26, 0, 0))
		for i in 4:
			VmGeo.box(parts, VmGeo.MATTE, STEEL_DARK, Vector3(0.0025, 0.003, 0.032), Vector3(side * 0.016, -0.038 - i * 0.016, 0.056 + i * 0.004), Vector3(0.26, 0, 0))
	VmGeo.box(parts, VmGeo.MATTE, STEEL_DARK, Vector3(0.008, 0.006, 0.055), Vector3(0, -0.038, 0.005))
	VmGeo.box(parts, VmGeo.MATTE, STEEL_DARK, Vector3(0.008, 0.028, 0.006), Vector3(0, -0.026, -0.020))
	VmGeo.box(parts, VmGeo.MATTE, STEEL_DARK, Vector3(0.008, 0.028, 0.006), Vector3(0, -0.026, 0.032))
	VmGeo.sph(parts, VmGeo.MATTE, STEEL_DARK, 0.005, Vector3(0, -0.036, -0.018), 8, 5)
	VmGeo.box(parts, VmGeo.MATTE, STEEL_DARK, Vector3(0.006, 0.020, 0.008), Vector3(0, -0.026, 0.008), Vector3(0.20, 0, 0))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.003, 0.008, 0.030), Vector3(-0.0155, -0.002, 0.020))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.004, 0.012, 0.014), Vector3(-0.0155, 0.006, 0.055))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.014, 0.010), Vector3(0, 0.028, 0.082), Vector3(-0.3, 0, 0))
	# Suppressor: fluted body, base collar, perforated tip; tall front sight.
	VmGeo.cyl(parts, VmGeo.METAL, PARKER, 0.0145, 0.160, Vector3(0, 0.020, -0.185), Vector3(PI * 0.5, 0, 0), 12)
	for i in 6:
		var angle := TAU * i / 6.0
		VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0022, 0.120, Vector3(cos(angle) * 0.0142, 0.020 + sin(angle) * 0.0142, -0.180), Vector3(PI * 0.5, 0, 0), 6)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.016, 0.014, Vector3(0, 0.020, -0.112), Vector3(PI * 0.5, 0, 0), 12)
	for i in 8:
		var angle := TAU * i / 8.0
		VmGeo.cyl(parts, VmGeo.MATTE, Color("#15191c"), 0.0022, 0.004, Vector3(cos(angle) * 0.0125, 0.020 + sin(angle) * 0.0125, -0.252), Vector3(PI * 0.5, 0, 0), 6)
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.004, 0.014, 0.006), Vector3(0, 0.042, -0.095))
	root.add_child(VmGeo.merge(parts, mats))
	# Slide with rear serrations and ejection port; cycles on fire / reload.
	var slide := {}
	VmGeo.loft(slide, VmGeo.METAL, STEEL, [
		Vector4(-0.107, 0.020, 0.012, 0.014), Vector4(-0.101, 0.020, 0.014, 0.016),
		Vector4(0.040, 0.020, 0.014, 0.016), Vector4(0.073, 0.020, 0.015, 0.016),
		Vector4(0.079, 0.019, 0.013, 0.014)], Vector3.ZERO, Vector3.ZERO, 12, 0.42)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			VmGeo.bevel(slide, VmGeo.METAL, PARKER, Vector3(0.0022, 0.017, 0.0028),
				Vector3(side * 0.014, 0.020, 0.037 + i * 0.006), Vector3(0.19, 0, 0), 0.0005)
	VmGeo.bevel(slide, VmGeo.METAL, STEEL_DARK, Vector3(0.003, 0.013, 0.032), Vector3(0.013, 0.026, -0.012), Vector3.ZERO, 0.001)
	VmGeo.bevel(slide, VmGeo.METAL, PARKER, Vector3(0.021, 0.004, 0.010), Vector3(0, 0.036, 0.064), Vector3.ZERO, 0.001)
	for side: float in [-1.0, 1.0]:
		VmGeo.bevel(slide, VmGeo.METAL, STEEL_DARK, Vector3(0.006, 0.006, 0.008), Vector3(side * 0.007, 0.040, 0.064), Vector3.ZERO, 0.001)
	var slide_node := VmGeo.pivot_node(slide, mats, Vector3(0, 0.020, 0.020), "Slide")
	slide_node.set_meta("home", slide_node.position)
	root.add_child(slide_node)
	var mag := {}
	var grip_center := Vector3(0, -0.062, 0.062)
	var grip_rot := Vector3(0.26, 0, 0)
	var grip_basis := Basis.from_euler(grip_rot)
	VmGeo.bevel(mag, VmGeo.METAL, STEEL, Vector3(0.024, 0.091, 0.030), grip_center, grip_rot, 0.004)
	VmGeo.bevel(mag, VmGeo.MATTE, PARKER, Vector3(0.038, 0.008, 0.039),
		grip_center + grip_basis * Vector3(0, -0.049, 0), grip_rot, 0.003)
	var mag_node := VmGeo.pivot_node(mag, mats, grip_center, "Mag")
	mag_node.set_meta("home", mag_node.position)
	root.add_child(mag_node)
	if hands:
		var fire_solve := _right_grip(grip_center, 0.26, 0.018)
		_hand(mats, root, "HandFire", VmHands.RIGHT, {"index": 2, "thumb": 2}, fire_solve, true, {"index": Vector2(0.50, 0.85)}, moving_sleeves)
		var sup_solve := VmHands.wrap_pose(Vector3(0.004, -0.062, 0.052), Vector3(0, -0.966, -0.259), Vector3(1, 0, 0), Vector3(0, 0.259, -0.966), 0.044)
		var support := _hand(mats, root, "HandSupport", VmHands.LEFT, SUPPORT_JOINTS, sup_solve, true, {}, moving_sleeves)
		_attach_spare(support, mag_node)
	var muzzle := Vector3(0, 0.020, -0.268)
	root.add_child(VmGeo.flash(mats, muzzle, 0.55))
	root.set_meta("muzzle", muzzle)
	return root


## The inserted and carried copies have exactly the same mesh and local origin.
static func _attach_spare(support: Dictionary, seated: Node3D) -> void:
	var spare := seated.duplicate(0) as Node3D
	spare.name = "MagSpare"
	spare.visible = false
	support["root"].add_child(spare)
	spare.position = Vector3(0.0, -0.030, -0.070)
	spare.rotation = Vector3(0, 0, PI * 0.5)
	spare.set_meta("home", spare.position)


static func build_knife(mats: Dictionary, hands := true) -> Node3D:
	var root := Node3D.new()
	root.name = "KnifeKarambit"
	# Authentic CS2 Karambit Silat reverse-grip idle pose (matched to 4K CS2 reference):
	# - Right fist sits pronated with the 4 dorsal knuckles facing UP & slightly toward camera.
	# - Forearm enters cleanly at ~42 deg from lower-right; pommel ring peeks on the left edge
	#   of the index knuckle; sculpted 3-groove G-10 handle exits the pinky side to the right.
	# - Blade lies coplanar with the full-tang ring & palm plane (concave edge facing the
	#   curled fingers, flat playside facing dorsal/camera, spin axis = dorsal normal), which
	#   makes Idle, Draw spin, Upright Playside Inspect, and Open-Palm Backside Inspect all
	#   emerge from ONE single physically accurate rigid-body grip!
	var dorsal := Vector3(0.04, 0.82, 0.57).normalized()
	var forearm := Vector3(0.46, -0.44, 0.77).normalized()
	forearm = (forearm - dorsal * forearm.dot(dorsal)).normalized()
	var fwd := dorsal.cross(forearm).normalized()
	var solved := VmHands.wrap_pose(Vector3.ZERO, -fwd, -dorsal, -forearm, 0.0132, 0.22)
	var kpose: Dictionary = solved["pose"].duplicate()
	kpose["index"] = Vector2(kpose["index"].x * 0.94, kpose["index"].y + 0.10)
	kpose["thumb"] = Vector2(-0.18, 1.58)
	if hands:
		var thumb_basis := Basis(Vector3.BACK, 1.48) * Basis(Vector3.UP, 0.24)
		var thumb_mount := Transform3D(thumb_basis, Vector3(0.030, -0.001, -0.024))
		var dip: Dictionary = solved["dip"].duplicate()
		dip["thumb"] = 0.54
		var rig := VmHands.build(mats, VmHands.RIGHT, kpose, {"middle": 2, "ring": 2, "pinky": 2, "thumb": 2},
			true, dip, 1.12, 0.38, false, thumb_mount)
		VmHands.place(rig, solved)
		VmHands.curl_all(rig, kpose)
		rig["root"].name = "HandFire"
		rig["rest_pose"] = kpose
		root.add_child(rig["root"])
		root.set_meta("handfire_rig", rig)
		# Authentic CS2 LEFT martial-arts guard hand (VmHands.LEFT with det=-1 matching VmHands.LEFT
		# local -X thumb/index anatomy): enters from bottom-left at ~25 deg, dorsal knuckles tilted
		# up-left, index & middle extended confidently toward center, thumb splayed down-right in
		# CS2's unmistakable open-V guard silhouette!
		var lfinger := Vector3(0.76, 0.24, -0.60).normalized()
		var lz := -lfinger
		var lback := Vector3(-0.28, 0.84, 0.46).normalized()
		var ly := (lback - lz * lback.dot(lz)).normalized()
		var lx := -ly.cross(lz).normalized() # det=-1 maps VmHands.LEFT (-X index/thumb) to INNER-RIGHT!
		var lsolved := {
			"basis": Basis(lx, ly, lz),
			"origin": Vector3(-0.172, 0.004, 0.016),
			"pose": {
				"index": Vector2(0.08, 0.10),
				"middle": Vector2(0.14, 0.16),
				"ring": Vector2(0.28, 0.34),
				"pinky": Vector2(0.42, 0.48),
				"thumb": Vector2(0.14, 0.16),
			},
			"dip": {"index": 0.10, "middle": 0.14, "ring": 0.24, "pinky": 0.32, "thumb": 0.12},
		}
		# Splay left thumb forward & down-right (toward -X inner-right) for CS2's iconic V-gap!
		var lthumb_mount := Transform3D(
			Basis(Vector3.UP, 0.42) * Basis(Vector3.RIGHT, -0.22) * Basis(Vector3.BACK, 0.22),
			Vector3(-0.032, -0.008, -0.024)
		)
		var lrig := VmHands.build(mats, VmHands.LEFT, lsolved["pose"], {}, false,
			lsolved["dip"], 1.12, 0.38, false, lthumb_mount)
		VmHands.place(lrig, lsolved)
		lrig["root"].name = "HandSupport"
		lrig["rest_pose"] = lsolved["pose"]
		root.add_child(lrig["root"])
		root.set_meta("handsupport_rig", lrig)

	# Coplanar CS2 full-tang blade/handle/ring plane aligned directly with the right hand:
	# +X (fwd) along handle from index->pinky, +Y (k_up) toward curled fingers & concave edge,
	# +Z (k_norm) along dorsal normal (playside normal & index-finger spin axis!).
	var k_norm: Vector3 = solved["basis"].y.normalized()
	var k_fwd := (fwd - k_norm * fwd.dot(k_norm)).normalized()
	var k_up := k_norm.cross(k_fwd).normalized()
	var kbasis := Basis(k_fwd, k_up, k_norm)
	root.set_meta("idle_triad", kbasis)

	# Pommel finger ring loops right around the index finger proximal phalanx, coplanar with
	# the handle & blade so it peeks subtly at the left edge of the index knuckle in idle and
	# spins cleanly in-plane during Draw & Inspect!
	var mcp: Vector3 = solved["origin"] + solved["basis"] * Vector3(0.026, 0.002, VmHands.KNUCKLE_Z)
	var prox: Vector3 = solved["basis"] * (Basis.from_euler(Vector3(-kpose["index"].x, 0, 0)) * Vector3(0, 0, -1))
	var raw_ring := mcp + prox.normalized() * 0.018
	# Project ring center onto the handle/blade plane (k_norm = 0) so full tang is dead straight.
	var ring_center := raw_ring - k_norm * raw_ring.dot(k_norm)
	var ring_axis := k_norm
	var ring_radius := 0.0138
	var knife := {}

	# 1. Ergonomic CS2 curved handle tucked snugly inside the fist so the 3 finger grooves sit
	#    directly under the curled fingers and the blade heel emerges cleanly from the pinky side!
	var handle_shift := -k_fwd * 0.022
	var handle_geo := {}
	_karambit_handle_faces(handle_geo)
	VmHands._bake_parts(knife, handle_geo, Transform3D(kbasis, handle_shift))

	# 2. Tapered full-tang steel neck joining the upper handle cleanly into the pommel finger ring.
	var neck_start := handle_shift - k_fwd * 0.016 - k_up * 0.002
	var neck_rim := ring_center + (neck_start - ring_center).slide(ring_axis).normalized() * (ring_radius - 0.001)
	var neck := neck_rim - neck_start
	var sb := Basis(Quaternion(Vector3.BACK, neck.normalized()))
	VmGeo.loft(knife, VmGeo.BLADE_METAL, HANDLE_LINER, [
		Vector4(0.0, 0.0, 0.0070, 0.0062),
		Vector4(neck.length() * 0.55, 0.0, 0.0054, 0.0052),
		Vector4(neck.length(), 0.0, 0.0042, 0.0042)], neck_start, sb.get_euler(), 12)

	# 3. High-res beveled steel pommel finger ring + subtle inner chamfer band (coplanar with kbasis!).
	var rb := Basis(k_fwd, k_norm, -k_up)
	VmGeo.torus(knife, VmGeo.BLADE_METAL, BLADE_BEVEL, ring_radius, 0.0029, ring_center, rb.get_euler(), 24, 14)
	VmGeo.torus(knife, VmGeo.BLADE_METAL, BLADE_FULLER, ring_radius + 0.0019, 0.0010, ring_center, rb.get_euler(), 24, 10)

	# 4. Iconic CS2 sweeping tiger-claw crescent blade emerging cleanly from the curved handle heel!
	var blade := {}
	_blade_faces(blade)
	# Bolster meets the handle end at x = 0.124, y = -0.004 in kbasis space.
	VmHands._bake_parts(knife, blade, Transform3D(kbasis, handle_shift + k_fwd * 0.124 - k_up * 0.004))

	var knife_node := VmGeo.pivot_node(knife, mats, ring_center, "Knife")
	knife_node.set_meta("spin_axis", ring_axis)
	root.add_child(knife_node)
	root.set_meta("muzzle", Vector3.ZERO)
	return root


## Sculpted CS2 Karambit ergonomic curved handle:
## Full-tang brushed steel liner + 3 finger grooves (choils) + contoured G-10 polymer scales
## with subtle grip ribbing, recessed steel Torx screws, and spine jimping notches.
static func _karambit_handle_faces(parts: Dictionary) -> void:
	# Stations along handle X (-0.022 pommel neck -> 0.128 blade bolster):
	# Subtle continuous CS2 C-curve arch (convex palm-spine dips smoothly in the middle,
	# concave finger-groove side carries 3 sculpted choils flowing straight into the talon).
	var h_sec: Array[Vector4] = [
		Vector4(-0.022,  0.0065, -0.0065, 0.0048),
		Vector4(-0.006,  0.0110, -0.0102, 0.0072),
		Vector4( 0.010,  0.0068, -0.0145, 0.0080), # Groove 1 dip
		Vector4( 0.026,  0.0118, -0.0180, 0.0084), # Ridge 1
		Vector4( 0.044,  0.0068, -0.0205, 0.0086), # Groove 2 dip (C-arch belly)
		Vector4( 0.062,  0.0112, -0.0212, 0.0086), # Ridge 2
		Vector4( 0.080,  0.0055, -0.0205, 0.0084), # Groove 3 dip
		Vector4( 0.098,  0.0105, -0.0188, 0.0082), # Front finger guard lip
		Vector4( 0.114,  0.0088, -0.0162, 0.0074), # Steel bolster transition
		Vector4( 0.128,  0.0072, -0.0135, 0.0062), # Heel junction into blade
	]
	# Inner exposed brushed-steel full-tang spine liner (slightly taller along spine & grooves, thinner in Z).
	_extrude_contoured_strip(parts, VmGeo.BLADE_METAL, HANDLE_LINER, BLADE_FULLER, h_sec, 0.0012, 0.62)
	# Sculpted dark matte G-10 polymer grip scales wrapped over the tang (leaving steel liner glinting along edges!).
	var scale_sec: Array[Vector4] = []
	for i in range(1, h_sec.size() - 1):
		var s := h_sec[i]
		scale_sec.append(Vector4(s.x, s.y - 0.0018, s.z + 0.0018, s.w + 0.0014))
	_extrude_contoured_strip(parts, VmGeo.MATTE, HANDLE_G10, Color("#15191c"), scale_sec, 0.0, 1.0)
	# Subtle textured grip ridges & recessed steel Torx screws following the C-curve arch!
	for side: float in [-1.0, 1.0]:
		for screw: Vector2 in [Vector2(0.016, -0.0038), Vector2(0.056, -0.0055), Vector2(0.094, -0.0044)]:
			VmGeo.cyl(parts, VmGeo.BLADE_METAL, BLADE_BEVEL, 0.0029, 0.0016,
				Vector3(screw.x, screw.y, side * 0.0094), Vector3(PI * 0.5, 0.0, 0.0), 10)
			VmGeo.cyl(parts, VmGeo.MATTE, Color("#121518"), 0.0013, 0.0019,
				Vector3(screw.x, screw.y, side * 0.0096), Vector3(PI * 0.5, 0.0, 0.0), 6)
		for gx: float in [0.028, 0.036, 0.044, 0.066, 0.074, 0.082]:
			VmGeo.box(parts, VmGeo.MATTE, Color("#293035"), Vector3(0.0032, 0.011, 0.0012),
				Vector3(gx, -0.0052, side * 0.0096), Vector3(0.0, 0.0, -0.18))
	# Steel bolster collar & spine thumb-jimping serrations right before the blade.
	for jx: float in [0.106, 0.111, 0.116, 0.121]:
		VmGeo.box(parts, VmGeo.BLADE_METAL, BLADE_BEVEL, Vector3(0.0026, 0.0022, 0.0068),
			Vector3(jx, -0.0164, 0.0))


## Build a closed 6-rail contoured bar (used for the Karambit steel tang & G-10 grip scales).
static func _extrude_contoured_strip(parts: Dictionary, mat_key: String, col_face: Color, col_edge: Color, sections: Array[Vector4], expand_y: float, z_scale: float) -> void:
	var rails: Array[PackedVector3Array] = []
	for s in sections:
		var y_top := s.y + expand_y
		var y_bot := s.z - expand_y
		var z_full := s.w * z_scale
		var z_cham := z_full * 0.62
		var y_mid_t := lerpf(y_bot, y_top, 0.80)
		var y_mid_b := lerpf(y_bot, y_top, 0.20)
		rails.append(PackedVector3Array([
			Vector3(s.x, y_top, -z_cham), Vector3(s.x, y_mid_t, -z_full),
			Vector3(s.x, y_mid_b, -z_full), Vector3(s.x, y_bot, -z_cham),
			Vector3(s.x, y_bot,  z_cham), Vector3(s.x, y_mid_b,  z_full),
			Vector3(s.x, y_mid_t,  z_full), Vector3(s.x, y_top,  z_cham)]))
	var n := 8
	for side in n:
		var next := (side + 1) % n
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in sections.size() - 1:
			var a := rails[i][side]
			var b := rails[i][next]
			var c := rails[i + 1][next]
			var d := rails[i + 1][side]
			_blade_triangle(strip, a, c, b)
			_blade_triangle(strip, a, d, c)
		var col := col_face if side in [1, 5] else col_edge
		VmGeo._add(parts, mat_key, strip.commit(), Vector3.ZERO, Vector3.ZERO, col)
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(1, n - 1):
		_blade_triangle(caps, rails[0][0], rails[0][j], rails[0][j + 1])
		_blade_triangle(caps, rails[-1][0], rails[-1][j + 1], rails[-1][j])
	VmGeo._add(parts, mat_key, caps.commit(), Vector3.ZERO, Vector3.ZERO, col_edge)


## High-definition 16-station CS2 Karambit tiger-claw crescent blade:
## Sweeps cleanly outward-upward with broad heel, distinct hollow-grind bevel ridge,
## acid-toned flat/fuller, upper swedge chamfer, and razor-sharp curved needle tip.
static func _blade_faces(parts: Dictionary) -> void:
	# Each station: Vector4(x, upper_concave_edge_Y, lower_convex_spine_Y, half_thickness_at_ridge)
	# Authentic CS2 stout sweeping tiger-claw crescent: broad heel, full-bodied curve,
	# and a solid menacing talon tip (never hair-thin!).
	var sections: Array[Vector4] = [
		Vector4(0.000,  0.0094, -0.0150, 0.0044),
		Vector4(0.011,  0.0116, -0.0188, 0.0044), # Sharpening choil heel swell
		Vector4(0.024,  0.0124, -0.0198, 0.0043),
		Vector4(0.038,  0.0140, -0.0184, 0.0041),
		Vector4(0.052,  0.0170, -0.0150, 0.0038),
		Vector4(0.066,  0.0215, -0.0100, 0.0034),
		Vector4(0.079,  0.0276, -0.0030, 0.0029),
		Vector4(0.090,  0.0352,  0.0055, 0.0024),
		Vector4(0.100,  0.0438,  0.0158, 0.0019),
		Vector4(0.107,  0.0526,  0.0274, 0.0015),
		Vector4(0.111,  0.0608,  0.0400, 0.0011),
		Vector4(0.1125, 0.0674,  0.0522, 0.00080),
		Vector4(0.1118, 0.0718,  0.0626, 0.00048),
		Vector4(0.1095, 0.0742,  0.0734, 0.00018), # Stout crisp curved CS2 talon point
	]
	# 8-rail faceted hollow-grind profile:
	# 0: -Z spine top -> 1: -Z flat/ridge -> 2: -Z hollow bevel -> 3: razor edge (-0.05w)
	# -> 4: razor edge (+0.05w) -> 5: +Z hollow bevel -> 6: +Z flat/ridge -> 7: +Z spine top
	var rails: Array[PackedVector3Array] = []
	for s in sections:
		var spine := s.z
		var edge := s.y
		var swedge := lerpf(spine, edge, 0.16)
		var grind_ridge := lerpf(spine, edge, 0.56)
		var micro_bevel := lerpf(spine, edge, 0.90)
		rails.append(PackedVector3Array([
			Vector3(s.x, spine,       -s.w * 0.52),
			Vector3(s.x, swedge,      -s.w * 0.92),
			Vector3(s.x, grind_ridge, -s.w * 1.00),
			Vector3(s.x, micro_bevel, -s.w * 0.24),
			Vector3(s.x, edge,         0.0),
			Vector3(s.x, micro_bevel,  s.w * 0.24),
			Vector3(s.x, grind_ridge,  s.w * 1.00),
			Vector3(s.x, swedge,       s.w * 0.92),
			Vector3(s.x, spine,        s.w * 0.52),
		]))
	var rail_count := 9
	# Side colors craft unmistakable CS2 brushed-steel hollow-grind contrast:
	# [0] -Z swedge, [1] -Z dark flat, [2] -Z gleaming hollow grind, [3] -Z razor micro-edge,
	# [4] +Z razor micro-edge, [5] +Z gleaming hollow grind, [6] +Z dark flat, [7] +Z swedge, [8] spine back
	var side_colors := [
		BLADE_SWEDGE, BLADE, BLADE_BEVEL, BLADE_EDGE,
		BLADE_EDGE, BLADE_BEVEL, BLADE, BLADE_SWEDGE, BLADE_FULLER,
	]
	for side in rail_count:
		var next := (side + 1) % rail_count
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in sections.size() - 1:
			var a := rails[i][side]
			var b := rails[i][next]
			var c := rails[i + 1][next]
			var d := rails[i + 1][side]
			_blade_triangle(strip, a, c, b)
			_blade_triangle(strip, a, d, c)
		VmGeo._add(parts, VmGeo.BLADE_METAL, strip.commit(), Vector3.ZERO, Vector3.ZERO, side_colors[side])
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(1, rail_count - 1):
		_blade_triangle(caps, rails[0][0], rails[0][j], rails[0][j + 1])
		_blade_triangle(caps, rails[-1][0], rails[-1][j + 1], rails[-1][j])
	VmGeo._add(parts, VmGeo.BLADE_METAL, caps.commit(), Vector3.ZERO, Vector3.ZERO, BLADE_FULLER)


static func _blade_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	for point in [a, c, b]:
		tool.set_normal(normal)
		tool.add_vertex(point)


static func build_grenade(mats: Dictionary, is_smoke: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "SmokeGrenade" if is_smoke else "Flashbang"
	var body := {}
	var body_col := Color("#4e5a47") if is_smoke else Color("#535a61")
	var band_col := Color("#dce1de") if is_smoke else Color("#58c4e0")
	var cap_col := STEEL
	# Cylindrical tactical canister (loft along local Y).
	var h := 0.072 if is_smoke else 0.064
	var r := 0.028 if is_smoke else 0.024
	VmGeo.loft(body, VmGeo.MATTE, body_col, [
		Vector4(-h, 0.0, r * 0.85, r * 0.85), Vector4(-h + 0.008, 0.0, r, r),
		Vector4(h - 0.008, 0.0, r, r), Vector4(h, 0.0, r * 0.85, r * 0.85)],
		Vector3.ZERO, Vector3(-PI * 0.5, 0.0, 0.0), 16)
	# Identification stripe band above the finger grip so Flash (cyan) vs Smoke (white) reads at a glance.
	VmGeo.loft(body, VmGeo.MATTE, band_col, [
		Vector4(0.018, 0.0, r + 0.0014, r + 0.0014),
		Vector4(0.044, 0.0, r + 0.0014, r + 0.0014)],
		Vector3.ZERO, Vector3(-PI * 0.5, 0.0, 0.0), 16)
	# Top fuse collar, safety spoon lever, and gold pull-pin ring.
	VmGeo.bevel(body, VmGeo.METAL, cap_col, Vector3(0.022, 0.024, 0.022), Vector3(0.0, h + 0.012, 0.0), Vector3.ZERO, 0.003)
	VmGeo.bevel(body, VmGeo.METAL, Color("#889296"), Vector3(0.010, 0.066, 0.005), Vector3(0.0, h - 0.014, r + 0.005), Vector3(0.08, 0.0, 0.0), 0.0015)
	VmGeo.torus(body, VmGeo.METAL, Color("#d4b464"), 0.013, 0.0024, Vector3(-0.020, h + 0.014, -0.002), Vector3(0.0, 0.25, 0.0))
	var mesh := VmGeo.merge(body, mats)
	mesh.name = "Canister"
	root.add_child(mesh)
	# Upright right-hand canister grip (reuses _right_grip convention so forearm exits bottom-right cleanly).
	var solve := _right_grip(Vector3(0.0, -0.018, 0.0), 0.14, r * 0.96)
	_hand(mats, root, "HandFire", VmHands.RIGHT, {"index": 2, "thumb": 2}, solve, true, {"thumb": Vector2(0.18, 0.42)}, true)
	# Left support hand poised cleanly on the lower-left ready to pull the safety ring (never crosses right forearm).
	var lfinger := Vector3(0.76, 0.34, -0.55).normalized()
	var lz := -lfinger
	var lback := Vector3(-0.30, 0.88, 0.36).normalized()
	var ly := (lback - lz * lback.dot(lz)).normalized()
	var lx := ly.cross(lz).normalized()
	var lsolve := {
		"basis": Basis(lx, ly, lz),
		"origin": Vector3(-0.185, -0.032, -0.012),
		"pose": {
			"index": Vector2(0.32, 0.48),
			"middle": Vector2(0.42, 0.56),
			"ring": Vector2(0.52, 0.64),
			"pinky": Vector2(0.60, 0.72),
			"thumb": Vector2(0.24, 0.30),
		},
		"dip": {"index": 0.30, "middle": 0.38, "ring": 0.46, "pinky": 0.52, "thumb": 0.22},
	}
	_hand(mats, root, "HandSupport", VmHands.LEFT, {}, lsolve, true, {}, true)
	root.set_meta("muzzle", Vector3.ZERO)
	return root


static func build_c4(mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "C4Pack"
	var body := {}
	# Olive-tan demolition charge block + tape bands + keypad screen + blinking red LED.
	VmGeo.bevel(body, VmGeo.MATTE, Color("#7d745a"), Vector3(0.165, 0.056, 0.108), Vector3.ZERO, Vector3.ZERO, 0.006)
	for sx: float in [-0.048, 0.048]:
		VmGeo.bevel(body, VmGeo.MATTE, Color("#303638"), Vector3(0.022, 0.060, 0.112), Vector3(sx, 0.0, 0.0), Vector3.ZERO, 0.002)
	# Digital keypad housing on top face.
	VmGeo.bevel(body, VmGeo.MATTE, PARKER, Vector3(0.088, 0.014, 0.074), Vector3(0.0, 0.032, 0.004), Vector3.ZERO, 0.002)
	VmGeo.bevel(body, VmGeo.MATTE, Color("#9ec493"), Vector3(0.068, 0.004, 0.022), Vector3(0.0, 0.039, -0.016), Vector3.ZERO, 0.001)
	# Red status LED + keypad grid buttons + booster wire.
	VmGeo.bevel(body, VmGeo.MATTE, Color("#e83832"), Vector3(0.012, 0.008, 0.012), Vector3(0.032, 0.041, -0.028), Vector3.ZERO, 0.002)
	for row in 3:
		for col in 3:
			VmGeo.bevel(body, VmGeo.MATTE, Color("#566064"), Vector3(0.013, 0.005, 0.010),
				Vector3(-0.022 + col * 0.022, 0.040, 0.006 + row * 0.014), Vector3.ZERO, 0.001)
	VmGeo.bevel(body, VmGeo.METAL, Color("#c44634"), Vector3(0.006, 0.006, 0.058), Vector3(-0.060, 0.030, -0.010), Vector3(0.0, 0.25, 0.0), 0.001)
	var mesh := VmGeo.merge(body, mats)
	mesh.name = "Pack"
	root.add_child(mesh)
	var rsolve := VmHands.wrap_pose(Vector3(0.085, -0.012, 0.015), Vector3(0.0, -0.25, -0.96).normalized(),
		Vector3(-1, 0, 0), Vector3(0, 1, 0), 0.026, 0.22)
	_hand(mats, root, "HandFire", VmHands.RIGHT, {}, rsolve, true, {}, true)
	var lsolve := VmHands.wrap_pose(Vector3(-0.085, -0.012, 0.015), Vector3(0.0, -0.25, -0.96).normalized(),
		Vector3(1, 0, 0), Vector3(0, 1, 0), 0.026, 0.22)
	_hand(mats, root, "HandSupport", VmHands.LEFT, {}, lsolve, true, {}, true)
	root.set_meta("muzzle", Vector3.ZERO)
	return root


static func build_awp(mats: Dictionary, hands := true, moving_sleeves := false) -> Node3D:
	var root := Node3D.new()
	root.name = "SniperAWP"
	var parts := {}
	var awp_green := Color("#465a3c")
	var awp_green_dark := Color("#33422c")
	var scope_body := Color("#1c2125")
	var scope_lens := Color("#0d2538")
	var scope_glint := Color("#2c688a")
	# Iconic Arctic Warfare Police olive-drab chassis, forend & thumbhole sniper stock.
	VmGeo.bevel(parts, VmGeo.MATTE, awp_green, Vector3(0.046, 0.068, 0.360), Vector3(0.0, -0.012, -0.025), Vector3.ZERO, 0.006)
	VmGeo.bevel(parts, VmGeo.MATTE, awp_green, Vector3(0.042, 0.044, 0.250), Vector3(0.0, -0.014, -0.310), Vector3.ZERO, 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, awp_green_dark, Vector3(0.044, 0.012, 0.220), Vector3(0.0, -0.036, -0.305), Vector3.ZERO, 0.002)
	# Folded bipod legs tucked under the forend.
	for side: float in [-1.0, 1.0]:
		VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0055, 0.210, Vector3(side * 0.022, -0.042, -0.320), Vector3(PI * 0.5, 0.0, 0.0), 8)
		VmGeo.bevel(parts, VmGeo.MATTE, POLYMER, Vector3(0.012, 0.016, 0.022), Vector3(side * 0.022, -0.044, -0.210), Vector3.ZERO, 0.002)
	# Rear thumbhole buttstock, cheek riser & rubber recoil pad.
	VmGeo.bevel(parts, VmGeo.MATTE, awp_green, Vector3(0.040, 0.036, 0.220), Vector3(0.0, -0.004, 0.245), Vector3(-0.04, 0.0, 0.0), 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, awp_green, Vector3(0.036, 0.026, 0.200), Vector3(0.0, -0.088, 0.240), Vector3(0.05, 0.0, 0.0), 0.004)
	VmGeo.bevel(parts, VmGeo.MATTE, awp_green, Vector3(0.040, 0.110, 0.058), Vector3(0.0, -0.046, 0.345), Vector3.ZERO, 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, POLYMER, Vector3(0.044, 0.024, 0.115), Vector3(0.0, 0.022, 0.245), Vector3.ZERO, 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, POLYMER, Vector3(0.042, 0.112, 0.020), Vector3(0.0, -0.046, 0.382), Vector3.ZERO, 0.004)
	# Pistol grip & trigger guard.
	var grip_center := Vector3(0.0, -0.082, 0.095)
	VmGeo.loft(parts, VmGeo.MATTE, awp_green_dark, [
		Vector4(-0.046, 0.002, 0.017, 0.019), Vector4(-0.024, 0.0, 0.019, 0.020),
		Vector4(0.024, 0.0, 0.019, 0.020), Vector4(0.048, 0.003, 0.020, 0.021)],
		grip_center, Vector3(PI * 0.5 + 0.28, 0.0, 0.0), 12, 0.76)
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.010, 0.006, 0.072), Vector3(0.0, -0.074, 0.046))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.010, 0.028, 0.006), Vector3(0.0, -0.060, 0.012))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.006, 0.022, 0.008), Vector3(0.0, -0.056, 0.036), Vector3(0.24, 0.0, 0.0))
	# Heavy matte-black receiver, fluted free-float sniper barrel & slotted muzzle brake.
	VmGeo.bevel(parts, VmGeo.MATTE, scope_body, Vector3(0.042, 0.046, 0.300), Vector3(0.0, 0.032, -0.015), Vector3.ZERO, 0.004)
	VmGeo.bevel(parts, VmGeo.METAL, PARKER, Vector3(0.024, 0.012, 0.250), Vector3(0.0, 0.058, -0.025), Vector3.ZERO, 0.002)
	VmGeo.cyl(parts, VmGeo.MATTE, Color("#242a2e"), 0.0125, 0.540, Vector3(0.0, 0.026, -0.425), Vector3(PI * 0.5, 0.0, 0.0), 12)
	VmGeo.bevel(parts, VmGeo.METAL, PARKER, Vector3(0.026, 0.022, 0.062), Vector3(0.0, 0.026, -0.715), Vector3.ZERO, 0.003)
	for sl: float in [-0.700, -0.716, -0.732]:
		VmGeo.box(parts, VmGeo.MATTE, Color("#151a1d"), Vector3(0.028, 0.012, 0.007), Vector3(0.0, 0.026, sl))
	# Telescopic Sniper Scope: matte-black mount rings, tube, turrets, ocular bell & visible optical glass lens!
	for rz: float in [-0.115, 0.045]:
		VmGeo.bevel(parts, VmGeo.MATTE, POLYMER, Vector3(0.032, 0.040, 0.024), Vector3(0.0, 0.082, rz), Vector3.ZERO, 0.003)
	VmGeo.cyl(parts, VmGeo.MATTE, scope_body, 0.017, 0.300, Vector3(0.0, 0.098, -0.045), Vector3(PI * 0.5, 0.0, 0.0), 14)
	VmGeo.cyl(parts, VmGeo.MATTE, scope_body, 0.0235, 0.072, Vector3(0.0, 0.098, 0.116), Vector3(PI * 0.5, 0.0, 0.0), 14)
	VmGeo.torus(parts, VmGeo.MATTE, POLYMER, 0.0215, 0.0032, Vector3(0.0, 0.098, 0.151), Vector3(PI * 0.5, 0.0, 0.0))
	VmGeo.cyl(parts, VmGeo.METAL, scope_lens, 0.0185, 0.004, Vector3(0.0, 0.098, 0.1545), Vector3(PI * 0.5, 0.0, 0.0), 14)
	VmGeo.torus(parts, VmGeo.METAL, scope_glint, 0.0145, 0.0014, Vector3(0.0, 0.098, 0.1568), Vector3(PI * 0.5, 0.0, 0.0))
	VmGeo.loft(parts, VmGeo.MATTE, scope_body, [
		Vector4(-0.270, 0.098, 0.028, 0.028), Vector4(-0.210, 0.098, 0.028, 0.028),
		Vector4(-0.175, 0.098, 0.018, 0.018)], Vector3.ZERO, Vector3.ZERO, 14)
	VmGeo.cyl(parts, VmGeo.METAL, scope_lens, 0.024, 0.004, Vector3(0.0, 0.098, -0.272), Vector3(PI * 0.5, 0.0, 0.0), 14)
	# Scope elevation & windage turrets.
	VmGeo.cyl(parts, VmGeo.METAL, PARKER, 0.011, 0.022, Vector3(0.0, 0.120, -0.035), Vector3.ZERO, 10)
	VmGeo.cyl(parts, VmGeo.METAL, PARKER, 0.010, 0.020, Vector3(0.022, 0.098, -0.035), Vector3(0.0, 0.0, PI * 0.5), 10)
	root.add_child(VmGeo.merge(parts, mats))

	# Detachable 5-round box magazine, pivoted cleanly at the well.
	var mag := {}
	var well := Vector3(0.0, -0.050, -0.065)
	VmGeo.bevel(mag, VmGeo.METAL, STEEL_DARK, Vector3(0.034, 0.095, 0.076), well + Vector3(0.0, -0.044, 0.0), Vector3.ZERO, 0.003)
	VmGeo.bevel(mag, VmGeo.MATTE, POLYMER, Vector3(0.038, 0.010, 0.082), well + Vector3(0.0, -0.094, 0.0), Vector3.ZERO, 0.002)
	var mag_node := VmGeo.pivot_node(mag, mats, well + Vector3(0.0, -0.046, 0.0), "Mag")
	mag_node.set_meta("home", mag_node.position)
	root.add_child(mag_node)

	# Bolt handle on the right side (lifts & pulls back during the 1.455s bolt cycle and reload rack!).
	var handle := {}
	VmGeo.cyl(handle, VmGeo.METAL, STEEL, 0.0045, 0.042, Vector3(0.020, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5), 8)
	VmGeo.sph(handle, VmGeo.METAL, STEEL_DARK, 0.0105, Vector3(0.044, -0.006, 0.0), 10, 6)
	var handle_node := VmGeo.pivot_node(handle, mats, Vector3(0.022, 0.034, 0.095), "Handle")
	handle_node.set_meta("home", handle_node.position)
	root.add_child(handle_node)

	if hands:
		var fire_solve := _right_grip(grip_center, 0.28, 0.020)
		_hand(mats, root, "HandFire", VmHands.RIGHT, {"index": 2, "thumb": 2}, fire_solve, true, {"index": Vector2(0.50, 0.85)}, moving_sleeves)
		var sup_solve := VmHands.wrap_pose(Vector3(0.0, -0.022, -0.235), Vector3(0, 0, 1), Vector3(0.85, -0.5, 0), Vector3(0.5, 0.85, 0), 0.026)
		var support := _hand(mats, root, "HandSupport", VmHands.LEFT, SUPPORT_JOINTS,
			sup_solve, true, {}, moving_sleeves, Vector2(-0.034, -0.042))
		_attach_spare(support, mag_node)

	var muzzle := Vector3(0.0, 0.026, -0.755)
	root.add_child(VmGeo.flash(mats, muzzle, 1.45))
	root.set_meta("muzzle", muzzle)
	return root


static func build_m4a1s(mats: Dictionary, hands := true, moving_sleeves := false) -> Node3D:
	var root := Node3D.new()
	root.name = "RifleM4A1S"
	var parts := {}
	var m4_upper := Color("#23292f")
	var m4_lower := Color("#1d2228")
	var m4_poly := Color("#161a1e")
	var m4_rib := Color("#252c33")
	var m4_dark := Color("#0f1215")
	var m4_bolt := Color("#65727e")

	# Upper & lower anodized matte-charcoal AR-15 receivers + flared magwell + steel pins.
	VmGeo.bevel(parts, VmGeo.MATTE, m4_upper, Vector3(0.038, 0.033, 0.262), Vector3(0.0, 0.028, -0.008), Vector3.ZERO, 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_lower, Vector3(0.036, 0.042, 0.230), Vector3(0.0, -0.007, -0.002), Vector3.ZERO, 0.004)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_lower, Vector3(0.040, 0.038, 0.078), Vector3(0.0, -0.036, -0.058), Vector3.ZERO, 0.004)
	for pz: float in [-0.104, 0.094]:
		VmGeo.cyl(parts, VmGeo.METAL, STEEL, 0.0040, 0.040, Vector3(0.0, 0.004, pz), Vector3(0.0, 0.0, PI * 0.5), 8)
	# Right side: ejection port recess, gleaming steel bolt carrier, open dust cover, brass deflector, forward assist.
	VmGeo.box(parts, VmGeo.MATTE, m4_dark, Vector3(0.004, 0.015, 0.068), Vector3(0.0185, 0.028, -0.032))
	VmGeo.box(parts, VmGeo.METAL, m4_bolt, Vector3(0.0026, 0.011, 0.054), Vector3(0.0193, 0.028, -0.034))
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.004, 0.011, 0.066), Vector3(0.0215, 0.014, -0.032), Vector3(0.0, 0.0, -0.35), 0.001)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_upper, Vector3(0.012, 0.017, 0.020), Vector3(0.022, 0.027, 0.020), Vector3(0.0, -0.30, 0.0), 0.002)
	VmGeo.cyl(parts, VmGeo.MATTE, m4_upper, 0.0066, 0.044, Vector3(0.023, 0.020, 0.064), Vector3(PI * 0.5, 0.16, 0.0), 10)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL, 0.0074, 0.008, Vector3(0.0265, 0.020, 0.088), Vector3(PI * 0.5, 0.16, 0.0), 10)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL, Vector3(0.004, 0.010, 0.016), Vector3(0.0195, -0.022, -0.022), Vector3.ZERO, 0.001)
	# Left side: fire selector lever, ping-pong bolt catch paddle & magwell fence ribs.
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0062, 0.005, Vector3(-0.019, -0.010, 0.056), Vector3(0.0, 0.0, PI * 0.5), 8)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL, Vector3(0.004, 0.0055, 0.022), Vector3(-0.021, -0.010, 0.048), Vector3(0.18, 0.0, 0.0), 0.001)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL, Vector3(0.005, 0.022, 0.012), Vector3(-0.020, 0.006, -0.022), Vector3.ZERO, 0.0015)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_rib, Vector3(0.003, 0.005, 0.068), Vector3(-0.0195, -0.024, -0.058), Vector3.ZERO, 0.001)

	# Iconic CS2 M4A1-S fixed A2 carry handle (sleek anodized matte charcoal with crisp open tunnel & low-profile rear aperture).
	VmGeo.bevel(parts, VmGeo.MATTE, m4_upper, Vector3(0.022, 0.040, 0.028), Vector3(0.0, 0.062, -0.106), Vector3(0.28, 0.0, 0.0), 0.003)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_upper, Vector3(0.024, 0.040, 0.032), Vector3(0.0, 0.062, 0.098), Vector3(-0.18, 0.0, 0.0), 0.003)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_upper, Vector3(0.022, 0.012, 0.232), Vector3(0.0, 0.081, -0.005), Vector3.ZERO, 0.0025)
	for side: float in [-1.0, 1.0]:
		VmGeo.bevel(parts, VmGeo.MATTE, m4_lower, Vector3(0.004, 0.013, 0.018), Vector3(side * 0.0105, 0.086, 0.100), Vector3.ZERO, 0.001)
	VmGeo.torus(parts, VmGeo.METAL, STEEL, 0.0040, 0.0013, Vector3(0.0, 0.087, 0.102), Vector3(PI * 0.5, 0.0, 0.0), 10, 6)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0062, 0.006, Vector3(0.0155, 0.081, 0.100), Vector3(0.0, 0.0, PI * 0.5), 10)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0095, 0.005, Vector3(0.0, 0.068, 0.106), Vector3.ZERO, 10)

	# Conical delta ring + classic cylindrical ribbed carbine handguard + cooling vent dimples.
	VmGeo.loft(parts, VmGeo.METAL, STEEL_DARK, [
		Vector4(-0.160, 0.022, 0.023, 0.023), Vector4(-0.146, 0.022, 0.0255, 0.0255),
		Vector4(-0.136, 0.022, 0.022, 0.022)], Vector3.ZERO, Vector3.ZERO, 14)
	VmGeo.loft(parts, VmGeo.MATTE, m4_poly, [
		Vector4(-0.350, 0.022, 0.0215, 0.0215), Vector4(-0.338, 0.022, 0.0240, 0.0240),
		Vector4(-0.172, 0.022, 0.0248, 0.0248), Vector4(-0.160, 0.022, 0.0232, 0.0232)],
		Vector3.ZERO, Vector3.ZERO, 16)
	for i in 7:
		var rz := -0.180 - float(i) * 0.0245
		VmGeo.torus(parts, VmGeo.MATTE, m4_rib, 0.0240, 0.0022, Vector3(0.0, 0.022, rz), Vector3(PI * 0.5, 0.0, 0.0), 16, 6)
		if i < 6:
			VmGeo.cyl(parts, VmGeo.MATTE, m4_dark, 0.0032, 0.003, Vector3(0.0, 0.0462, rz - 0.012), Vector3.ZERO, 6)
			VmGeo.cyl(parts, VmGeo.MATTE, m4_dark, 0.0032, 0.003, Vector3(0.0, -0.0022, rz - 0.012), Vector3.ZERO, 6)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0222, 0.010, Vector3(0.0, 0.022, -0.354), Vector3(PI * 0.5, 0.0, 0.0), 14)

	# Classic A-frame triangular front sight tower, bayonet lug, front sling swivel, barrel & A2 birdcage flash hider.
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.012, 0.048, Vector3(0.0, 0.024, -0.388), Vector3(PI * 0.5, 0.0, 0.0), 10)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.012, 0.056, 0.013), Vector3(0.0, 0.056, -0.376), Vector3(-0.22, 0.0, 0.0), 0.002)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.012, 0.056, 0.013), Vector3(0.0, 0.056, -0.402), Vector3(0.18, 0.0, 0.0), 0.002)
	VmGeo.bevel(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.018, 0.010, 0.024), Vector3(0.0, 0.082, -0.390), Vector3.ZERO, 0.002)
	for side: float in [-1.0, 1.0]:
		VmGeo.box(parts, VmGeo.METAL, STEEL, Vector3(0.003, 0.018, 0.012), Vector3(side * 0.0085, 0.094, -0.390))
	VmGeo.cyl(parts, VmGeo.METAL, STEEL, 0.0018, 0.014, Vector3(0.0, 0.092, -0.390), Vector3.ZERO, 6)
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.010, 0.016, 0.024), Vector3(0.0, 0.006, -0.392))
	VmGeo.torus(parts, VmGeo.METAL, STEEL, 0.0085, 0.002, Vector3(0.0, -0.006, -0.390), Vector3(0.0, PI * 0.5, 0.0), 10, 6)
	# Exposed carbine barrel + slotted A2 birdcage flash hider (clearly visible when suppressor is detached!).
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0085, 0.145, Vector3(0.0, 0.024, -0.422), Vector3(PI * 0.5, 0.0, 0.0), 10)
	VmGeo.cyl(parts, VmGeo.METAL, PARKER, 0.0112, 0.048, Vector3(0.0, 0.024, -0.514), Vector3(PI * 0.5, 0.0, 0.0), 10)
	VmGeo.cyl(parts, VmGeo.MATTE, m4_dark, 0.0062, 0.004, Vector3(0.0, 0.024, -0.5385), Vector3(PI * 0.5, 0.0, 0.0), 8)
	for i in 5:
		var ang := -0.7 + float(i) * 0.35 * PI
		VmGeo.box(parts, VmGeo.MATTE, m4_dark, Vector3(0.003, 0.004, 0.022),
			Vector3(cos(ang) * 0.0105, 0.024 + sin(ang) * 0.0105, -0.516), Vector3(0.0, 0.0, ang))

	# Trigger group, A2 pistol grip with finger ridge, buffer tube & sleek collapsible M4 carbine stock.
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.005, 0.068), Vector3(0.0, -0.056, 0.022))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.026, 0.006), Vector3(0.0, -0.043, -0.010))
	VmGeo.box(parts, VmGeo.METAL, STEEL_DARK, Vector3(0.008, 0.026, 0.006), Vector3(0.0, -0.043, 0.054))
	VmGeo.box(parts, VmGeo.METAL, STEEL, Vector3(0.005, 0.020, 0.007), Vector3(0.0, -0.040, 0.020), Vector3(0.28, 0.0, 0.0))
	var grip_center := Vector3(0.0, -0.076, 0.080)
	VmGeo.loft(parts, VmGeo.MATTE, m4_poly, [
		Vector4(-0.046, 0.002, 0.016, 0.018), Vector4(-0.020, 0.000, 0.018, 0.020),
		Vector4(0.016, 0.001, 0.018, 0.020), Vector4(0.048, 0.003, 0.019, 0.021)],
		grip_center, Vector3(PI * 0.5 + 0.34, 0.0, 0.0), 12, 0.76)
	VmGeo.cyl(parts, VmGeo.METAL, STEEL_DARK, 0.0175, 0.012, Vector3(0.0, 0.020, 0.128), Vector3(PI * 0.5, 0.0, 0.0), 12)
	VmGeo.cyl(parts, VmGeo.MATTE, m4_upper, 0.0148, 0.215, Vector3(0.0, 0.020, 0.236), Vector3(PI * 0.5, 0.0, 0.0), 12)
	# Collapsible CAR-15 / M4 buttstock with connected adjustment housing, angled sling strut & ribbed buttpad.
	VmGeo.bevel(parts, VmGeo.MATTE, m4_poly, Vector3(0.036, 0.044, 0.160), Vector3(0.0, 0.014, 0.282), Vector3(-0.04, 0.0, 0.0), 0.005)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_poly, Vector3(0.030, 0.078, 0.064), Vector3(0.0, -0.028, 0.330), Vector3(0.04, 0.0, 0.0), 0.004)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_rib, Vector3(0.024, 0.026, 0.088), Vector3(0.0, -0.012, 0.254), Vector3.ZERO, 0.003)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_rib, Vector3(0.022, 0.016, 0.094), Vector3(0.0, -0.036, 0.284), Vector3(0.42, 0.0, 0.0), 0.003)
	VmGeo.bevel(parts, VmGeo.MATTE, m4_dark, Vector3(0.034, 0.108, 0.018), Vector3(0.0, -0.016, 0.365), Vector3.ZERO, 0.003)
	root.add_child(VmGeo.merge(parts, mats))

	# Signature long matte-black cylindrical suppressor (separate Node3D for RMB unscrew/screw choreography!).
	var sil := {}
	var sil_home := Vector3(0.0, 0.024, -0.502)
	VmGeo.cyl(sil, VmGeo.METAL, STEEL_DARK, 0.0190, 0.024, sil_home + Vector3(0.0, 0.0, -0.012), Vector3(PI * 0.5, 0.0, 0.0), 14)
	VmGeo.cyl(sil, VmGeo.MATTE, Color("#1a1f24"), 0.0172, 0.204, sil_home + Vector3(0.0, 0.0, -0.124), Vector3(PI * 0.5, 0.0, 0.0), 16)
	for sz: float in [-0.026, -0.078, -0.168, -0.222]:
		VmGeo.torus(sil, VmGeo.METAL, Color("#343e47"), 0.0173, 0.0014, sil_home + Vector3(0.0, 0.0, sz), Vector3(PI * 0.5, 0.0, 0.0), 16, 6)
	VmGeo.cyl(sil, VmGeo.METAL, PARKER, 0.0160, 0.006, sil_home + Vector3(0.0, 0.0, -0.227), Vector3(PI * 0.5, 0.0, 0.0), 16)
	VmGeo.cyl(sil, VmGeo.MATTE, Color("#0d1013"), 0.0065, 0.004, sil_home + Vector3(0.0, 0.0, -0.230), Vector3(PI * 0.5, 0.0, 0.0), 10)
	var sil_node := VmGeo.pivot_node(sil, mats, sil_home, "Silencer")
	sil_node.set_meta("home", sil_node.position)
	root.add_child(sil_node)

	# Iconic straight 20-round aluminum STANAG box magazine.
	var mag := {}
	var well := Vector3(0.0, -0.044, -0.058)
	VmGeo.bevel(mag, VmGeo.METAL, Color("#2f3740"), Vector3(0.026, 0.118, 0.058), well + Vector3(0.0, -0.056, 0.0), Vector3.ZERO, 0.003)
	for side: float in [-1.0, 1.0]:
		for oz: float in [-0.014, 0.012]:
			VmGeo.box(mag, VmGeo.METAL, Color("#444e59"), Vector3(0.002, 0.092, 0.006), well + Vector3(side * 0.0132, -0.052, oz))
	VmGeo.bevel(mag, VmGeo.MATTE, Color("#1b2025"), Vector3(0.030, 0.008, 0.064), well + Vector3(0.0, -0.116, 0.0), Vector3.ZERO, 0.002)
	var mag_node := VmGeo.pivot_node(mag, mats, well + Vector3(0.0, -0.058, 0.0), "Mag")
	mag_node.set_meta("home", mag_node.position)
	root.add_child(mag_node)

	# Iconic rear AR-15 T-handle charging handle (trimmed dark parkerized steel; pulled straight back on reload rack).
	var handle := {}
	var h_home := Vector3(0.0, 0.040, 0.129)
	VmGeo.bevel(handle, VmGeo.MATTE, Color("#262d34"), Vector3(0.044, 0.009, 0.014), h_home, Vector3.ZERO, 0.002)
	VmGeo.box(handle, VmGeo.METAL, STEEL_DARK, Vector3(0.009, 0.008, 0.024), h_home + Vector3(0.0, 0.0, -0.013))
	VmGeo.bevel(handle, VmGeo.METAL, STEEL_DARK, Vector3(0.007, 0.011, 0.016), h_home + Vector3(-0.022, 0.0, -0.003), Vector3(0.0, 0.20, 0.0), 0.0015)
	var handle_node := VmGeo.pivot_node(handle, mats, h_home, "Handle")
	handle_node.set_meta("home", handle_node.position)
	root.add_child(handle_node)

	if hands:
		var fire_solve := _right_grip(grip_center, 0.34, 0.019)
		_hand(mats, root, "HandFire", VmHands.RIGHT, {"index": 2, "thumb": 2}, fire_solve, true, {"index": Vector2(0.50, 0.85)}, moving_sleeves)
		var sup_solve := VmHands.wrap_pose(Vector3(0.0, 0.018, -0.252), Vector3(0, 0, 1), Vector3(0.85, -0.5, 0), Vector3(0.5, 0.85, 0), 0.0245)
		var support := _hand(mats, root, "HandSupport", VmHands.LEFT, SUPPORT_JOINTS,
			sup_solve, true, {}, moving_sleeves, Vector2(-0.034, -0.042))
		_attach_spare(support, mag_node)

	var muzzle_sil := Vector3(0.0, 0.024, -0.742)
	var muzzle_raw := Vector3(0.0, 0.024, -0.552)
	var flash_sil := VmGeo.flash(mats, muzzle_sil, 0.36)
	flash_sil.name = "Flash"
	root.add_child(flash_sil)
	var flash_raw := VmGeo.flash(mats, muzzle_raw, 1.05)
	flash_raw.name = "FlashUnsilenced"
	root.add_child(flash_raw)
	root.set_meta("muzzle", muzzle_sil)
	root.set_meta("muzzle_unsilenced", muzzle_raw)
	return root


static func build_all() -> Array[Node3D]:
	var mats := materials()
	var out: Array[Node3D] = [
		build_pistol(mats, true, true),
		build_rifle(mats, true, true),
		build_knife(mats),
		build_grenade(mats, false),
		build_grenade(mats, true),
		build_c4(mats),
		build_awp(mats, true, true),
		build_m4a1s(mats, true, true),
	]
	return out