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
const BLADE := Color("#394850")
const BLADE_EDGE := Color("#87999e")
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
	# CS2 reverse grip, solved with the same cylinder wrap as the guns: the fist
	# closes around the slim handle, palm / thumb side faces the camera, the
	# index loops the pommel ring, and the blade hook leaves the fist below the
	# pinky in the screen plane so its broad face always reads.
	# Confirmed default hold (idle-video-2.png, Hotspawn karambit video 6.0s):
	# handle across the palm pointing RIGHT, ring at the left/index end, claw
	# on the OUTER right side of the fist, concave edge down-left, tip
	# forward-right-down.
	var fwd := Vector3(0.82, -0.30, -0.55).normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	var solved := VmHands.wrap_pose(Vector3.ZERO, -fwd, -(Vector3.UP + side), -side, 0.0115, 0.15)
	var kpose: Dictionary = solved["pose"].duplicate()
	kpose["index"] = Vector2(kpose["index"].x, kpose["index"].y + 0.10)
	kpose["thumb"] = Vector2(-0.24, 1.65)
	if hands:
		# Opposition rotates the thumb across the grip and then folds the tip
		# onto the fingers. Keep the first joint live for the inspect release.
		var thumb_basis := Basis(Vector3.BACK, 1.44) * Basis(Vector3.UP, 0.10)
		var thumb_mount := Transform3D(thumb_basis, Vector3(0.031, -0.002, -0.023))
		var dip: Dictionary = solved["dip"].duplicate()
		dip["thumb"] = 0.48
		var rig := VmHands.build(mats, VmHands.RIGHT, kpose, {"middle": 2, "ring": 2, "pinky": 2, "thumb": 2},
			true, dip, 1.10, 0.34, false, thumb_mount)
		VmHands.place(rig, solved)
		VmHands.curl_all(rig, kpose)
		rig["root"].name = "HandFire"
		rig["rest_pose"] = kpose
		root.add_child(rig["root"])
		root.set_meta("handfire_rig", rig)
		# Left guard hand matching idle-video-2.png: enters from bottom-left at an
		# upward diagonal with gently arched fingers and thumb tucked forward-right.
		var lfinger := Vector3(0.68, 0.24, -0.69).normalized()
		var lz := -lfinger
		var lback := Vector3(-0.28, 0.88, 0.39).normalized()
		var ly := (lback - lz * lback.dot(lz)).normalized()
		var lx := ly.cross(lz).normalized()
		var lsolved := {
			"basis": Basis(lx, ly, lz),
			"origin": Vector3(-0.255, -0.022, -0.062),
			"pose": {
				"index": Vector2(0.22, 0.26),
				"middle": Vector2(0.28, 0.34),
				"ring": Vector2(0.36, 0.44),
				"pinky": Vector2(0.46, 0.54),
				"thumb": Vector2(0.18, 0.20),
			},
			"dip": {"index": 0.22, "middle": 0.26, "ring": 0.32, "pinky": 0.38, "thumb": 0.16},
		}
		var lthumb_mount := Transform3D(
			Basis(Vector3.UP, -0.22) * Basis(Vector3.RIGHT, 0.08),
			Vector3(0.032, -0.007, -0.026)
		)
		var lrig := VmHands.build(mats, VmHands.RIGHT, lsolved["pose"], {}, false,
			lsolved["dip"], 1.04, 0.36, false, lthumb_mount)
		VmHands.place(lrig, lsolved)
		lrig["root"].name = "HandSupport"
		lrig["rest_pose"] = lsolved["pose"]
		root.add_child(lrig["root"])
		root.set_meta("handsupport_rig", lrig)
	# Ring loops the index proximal phalanx; the handle runs through the fist
	# and shows only a stub below the pinky, joined to the ring by a pommel neck.
	var mcp: Vector3 = solved["origin"] + solved["basis"] * Vector3(0.026, 0.002, VmHands.KNUCKLE_Z)
	var prox: Vector3 = solved["basis"] * (Basis.from_euler(Vector3(-kpose["index"].x, 0, 0)) * Vector3(0, 0, -1))
	var finger_axis := prox.normalized()
	# Cant the rim around the handle, leaving the spin pivot on the index.
	var ring_axis := finger_axis.rotated(fwd, deg_to_rad(-13.0))
	var rim_side := (-fwd + Vector3.DOWN * 0.8).slide(finger_axis).normalized()
	# The index passes through one side of the opening, leaving a crescent of
	# daylight. Join the handle to the adjacent rim without crossing the hole.
	var ring_center := mcp + finger_axis * 0.020 + rim_side * 0.0030
	var ring_radius := 0.0145
	var knife := {}
	var ycol := (Vector3.UP - fwd * fwd.dot(Vector3.UP)).normalized()
	var hb := Basis(ycol.cross(fwd), ycol, fwd)
	VmGeo.loft(knife, VmGeo.MATTE, POLYMER, [
		Vector4(-0.023, 0.000, 0.004, 0.005), Vector4(-0.014, 0.000, 0.008, 0.009),
		Vector4(0.005, 0.001, 0.009, 0.011), Vector4(0.034, 0.001, 0.010, 0.012),
		Vector4(0.066, 0.000, 0.009, 0.010), Vector4(0.106, 0.001, 0.008, 0.012),
		Vector4(0.140, 0.002, 0.008, 0.011)], Vector3.ZERO, hb.get_euler(), 12, 0.77)
	var top := -fwd * 0.018
	var rim := ring_center + (top - ring_center).slide(ring_axis).normalized() * ring_radius
	var neck := rim - top
	var sb := Basis(Quaternion(Vector3.BACK, neck.normalized()))
	VmGeo.loft(knife, VmGeo.MATTE, POLYMER, [
		Vector4(0.0, 0.0, 0.0068, 0.0065), Vector4(neck.length() * 0.65, 0.0, 0.0048, 0.0055),
		Vector4(neck.length(), 0.0, 0.0036, 0.0040)], top, sb.get_euler(), 10)
	var ry := ring_axis
	var rx := ry.cross(Vector3(0, 0, 1))
	if rx.length() < 0.1:
		rx = ry.cross(Vector3(1, 0, 0))
	rx = rx.normalized()
	var rb := Basis(rx, ry, rx.cross(ry))
	VmGeo.torus(knife, VmGeo.METAL, STEEL, ring_radius, 0.0028, ring_center, rb.get_euler())
	# Claw as a crescent off the front-top of the handle: root steep, leveling
	# to a forward-up tip, concave edge down-left toward the ring (matches
	# idle-video-2.png: blade on the outer right of the fist).
	# Claw drawn in the screen plane off the handle's right end: a shallow
	# crescent up-right with the concave edge down toward the fist, so it reads
	# exactly like idle-video-2.png instead of vanishing behind the hand.
	var blade := {}
	_blade_faces(blade)
	VmHands._bake_parts(knife, blade, Transform3D(Basis.IDENTITY, fwd * 0.14 + ycol * 0.004))
	var knife_node := VmGeo.pivot_node(knife, mats, ring_center, "Knife")
	knife_node.set_meta("spin_axis", finger_axis)
	root.add_child(knife_node)
	root.set_meta("muzzle", Vector3.ZERO)
	return root


## Three rails on each face let the dark spine and the brighter cutting bevel
## follow the same crescent. Section ends and both long edges are closed.
static func _blade_faces(parts: Dictionary) -> void:
	# (x, upper Y, lower Y, thickness at ridge)
	var sections: Array[Vector4] = [
		Vector4(0.000, 0.005, -0.013, 0.0038), Vector4(0.014, 0.008, -0.016, 0.0038),
		Vector4(0.029, 0.009, -0.015, 0.0036), Vector4(0.044, 0.011, -0.010, 0.0034),
		Vector4(0.058, 0.014, -0.003, 0.0029), Vector4(0.069, 0.019, 0.006, 0.0022),
		Vector4(0.077, 0.026, 0.016, 0.0013), Vector4(0.081, 0.032, 0.030, 0.00045)]
	var rails: Array[PackedVector3Array] = []
	for s in sections:
		var ridge := lerpf(s.z, s.y, 0.38)
		rails.append(PackedVector3Array([Vector3(s.x, s.y, -s.w * 0.56), Vector3(s.x, ridge, -s.w),
			Vector3(s.x, s.z, -s.w * 0.08), Vector3(s.x, s.z, s.w * 0.08),
			Vector3(s.x, ridge, s.w), Vector3(s.x, s.y, s.w * 0.56)]))
	# Cross section travels from the back face to the edge, then back up the front.
	for side in 6:
		var next := (side + 1) % 6
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in sections.size() - 1:
			var a := rails[i][side]
			var b := rails[i][next]
			var c := rails[i + 1][next]
			var d := rails[i + 1][side]
			_blade_triangle(strip, a, c, b)
			_blade_triangle(strip, a, d, c)
		var col := BLADE_EDGE if side in [1, 2, 3] else BLADE
		VmGeo._add(parts, VmGeo.METAL, strip.commit(), Vector3.ZERO, Vector3.ZERO, col)
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(1, 5):
		_blade_triangle(caps, rails[0][0], rails[0][j], rails[0][j + 1])
		_blade_triangle(caps, rails[-1][0], rails[-1][j + 1], rails[-1][j])
	VmGeo._add(parts, VmGeo.METAL, caps.commit(), Vector3.ZERO, Vector3.ZERO, BLADE)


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
	]
	return out