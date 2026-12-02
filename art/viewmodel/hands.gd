class_name VmHands
extends RefCounted

## Articulated gloved hands, finger level, placed by a cylinder-grip solver so
## geometry never intersects the held object. Canonical hand space: extended
## fingers -Z, palm faces -Y, thumb -X for RIGHT (+X LEFT). Curl is a positive
## radian applied as rotation.x = -curl (fingers fold toward the palm).
##
## wrap_pose() treats the grip as a cylinder (center, axis, radius). Finger
## phalanges become chords of a circle at radius + finger thickness, joint
## angles derived from chord turns, and the palm sits outside the cylinder.
## That makes penetration geometrically impossible in the solved pose.
##
## live maps finger -> joint count (2 = MCP+PIP nodes, 1 = MCP only); other
## fingers bake into the palm. dual=true also bakes a rest copy ("RestFingers")
## so idle costs one surface; set_live swaps to the joints during actions.

const RIGHT := 0
const LEFT := 1

const GLOVE := Color("#333738")
const GLOVE_PAD := Color("#494a44")
const GLOVE_TIP := Color("#363b39")
const CUFF := Color("#242a2e")
const SLEEVE := Color("#303a39")

const FINGERS := ["index", "middle", "ring", "pinky"]
const ROOT_X := {"index": -0.026, "middle": -0.009, "ring": 0.009, "pinky": 0.026}
const LEN := {
	"thumb": Vector3(0.028, 0.019, 0.015),
	"index": Vector3(0.030, 0.019, 0.015),
	"middle": Vector3(0.034, 0.022, 0.016),
	"ring": Vector3(0.031, 0.020, 0.015),
	"pinky": Vector3(0.024, 0.015, 0.013)}
const RADIUS := {"index": 0.0082, "middle": 0.0085, "ring": 0.0079, "pinky": 0.0069}
const KNUCKLE_Z := -0.066


static func pose_open() -> Dictionary:
	return {"index": Vector2(0.10, 0.14), "middle": Vector2(0.10, 0.14),
		"ring": Vector2(0.10, 0.14), "pinky": Vector2(0.10, 0.14),
		"thumb": Vector2(0.22, 0.18)}


## Solve a wrap around a cylinder. Returns {basis, origin, pose, dip} where dip
## is the baked DIP bend per finger. phi0 = how far the knuckle line sits from
## the palm direction toward the wrap direction.
static func wrap_pose(center: Vector3, axis: Vector3, palm_dir: Vector3, wrap_dir: Vector3, radius: float, phi0 := 0.35) -> Dictionary:
	var a := axis.normalized()
	var p := (palm_dir - a * palm_dir.dot(a)).normalized()
	var w := wrap_dir - a * wrap_dir.dot(a) - p * wrap_dir.dot(p)
	w = w.normalized()
	var reach := radius + 0.009
	var root_dir := -p * cos(phi0) + w * sin(phi0)
	var t0 := p * sin(phi0) + w * cos(phi0)
	var pose := {}
	var dip := {}
	for finger in FINGERS:
		var lengths: Vector3 = LEN[finger]
		var d1 := 2.0 * asin(clampf(lengths.x / (2.0 * reach), 0.0, 0.9))
		var d2 := 2.0 * asin(clampf(lengths.y / (2.0 * reach), 0.0, 0.9))
		var d3 := 2.0 * asin(clampf(lengths.z / (2.0 * reach), 0.0, 0.9))
		pose[finger] = Vector2(d1 * 0.5, (d1 + d2) * 0.5)
		dip[finger] = (d2 + d3) * 0.5
	pose["thumb"] = Vector2(0.30, 0.26)
	var origin := center + root_dir * reach + p * 0.002 + t0 * KNUCKLE_Z
	return {"basis": Basis(a, -p, -t0), "origin": origin, "pose": pose, "dip": dip}


## Local-space wrap used for fist / magazine hold (curl axis = canonical X).
static func fist_pose(center := Vector3(0, -0.030, -0.070), radius := 0.017) -> Dictionary:
	return wrap_pose(center, Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1), radius, 0.5)


static func build(materials: Dictionary, side: int, pose: Dictionary, live: Dictionary, dual := false, dip := {}, bulk := 1.0, sleeve_len := 0.16, moving_sleeve := false, thumb_mount := Transform3D.IDENTITY, sleeve_bend := Vector2.ZERO) -> Dictionary:
	var mirror := -1.0 if side == RIGHT else 1.0
	var root := Node3D.new()
	root.name = "HandR" if side == RIGHT else "HandL"
	var palm := {}
	VmGeo.loft(palm, VmGeo.MATTE, GLOVE, [
		Vector4(-0.070, 0.003, 0.031, 0.008), Vector4(-0.061, 0.006, 0.039, 0.014),
		Vector4(-0.042, 0.007, 0.039, 0.016), Vector4(-0.020, 0.005, 0.033, 0.017),
		Vector4(0.000, 0.003, 0.027, 0.016), Vector4(0.028, 0.000, 0.023, 0.019)])
	# Back of the glove has a separate fabric panel and four contoured knuckle pads.
	VmGeo.loft(palm, VmGeo.MATTE, GLOVE_PAD, [
		Vector4(-0.055, 0.018, 0.027, 0.004), Vector4(-0.042, 0.021, 0.032, 0.005),
		Vector4(-0.022, 0.019, 0.024, 0.005), Vector4(-0.008, 0.016, 0.015, 0.003)])
	var thenar := Vector3(mirror * -0.025, -0.002, -0.017)
	VmGeo.loft(palm, VmGeo.MATTE, GLOVE_PAD, [
		Vector4(-0.019, 0.0, 0.009, 0.007), Vector4(-0.005, 0.0, 0.014, 0.012),
		Vector4(0.015, 0.0, 0.008, 0.008)], thenar, Vector3(0, mirror * 0.38, 0))
	for finger in FINGERS:
		var radius: float = RADIUS[finger]
		var knuckle := Vector3(mirror * ROOT_X[finger], 0.012, -0.058)
		VmGeo.loft(palm, VmGeo.MATTE, GLOVE_PAD, [
			Vector4(-0.007, 0.0, radius * 0.66, 0.004), Vector4(0.0, 0.002, radius, 0.008),
			Vector4(0.012, 0.001, radius * 0.58, 0.004)], knuckle, Vector3.ZERO, 8)
	VmGeo.loft(palm, VmGeo.MATTE, CUFF, [
		Vector4(0.006, 0.002, 0.026, 0.021), Vector4(0.012, 0.002, 0.029, 0.023),
		Vector4(0.029, 0.001, 0.028, 0.024), Vector4(0.034, 0.001, 0.026, 0.022)])
	VmGeo.bevel(palm, VmGeo.MATTE, GLOVE_PAD, Vector3(0.028, 0.005, 0.014),
		Vector3(mirror * 0.010, 0.023, 0.019), Vector3(0, mirror * 0.17, 0), 0.002)
	if thumb_mount != Transform3D.IDENTITY:
		# The exposed thumb side of the knife glove joins the thumb pad to the
		# metacarpals. The diagonal fastening follows the contour of the hand.
		VmGeo.loft(palm, VmGeo.MATTE, GLOVE, [
			Vector4(-0.026, 0.000, 0.007, 0.007), Vector4(-0.017, 0.003, 0.013, 0.014),
			Vector4(0.001, 0.004, 0.014, 0.015), Vector4(0.016, 0.002, 0.010, 0.012),
			Vector4(0.025, 0.000, 0.005, 0.007)], Vector3(0.029, -0.003, -0.031),
			Vector3(0.08, -0.13, 0), 12)
		VmGeo.loft(palm, VmGeo.MATTE, CUFF, [
			Vector4(-0.008, 0.0, 0.036, 0.0188), Vector4(-0.006, 0.0, 0.037, 0.0200),
			Vector4(0.006, 0.0, 0.034, 0.0192), Vector4(0.008, 0.0, 0.033, 0.0180)],
			Vector3(0.002, 0.005, -0.025), Vector3(0.10, -0.14, 0), 16, 0.83)
		VmGeo.cyl(palm, VmGeo.MATTE, GLOVE_PAD, 0.0055, 0.0025, Vector3(0.0375, 0.007, -0.020),
			Vector3(0, 0, PI * 0.5), 12)
	var sleeve := {}
	var wrist := Vector3(0, 0.001, 0.025)
	# Narrow welt at the cuff, a loose fold below it and a fuller elbow.
	VmGeo.loft(sleeve, VmGeo.MATTE, SLEEVE, [
		Vector4(-0.006, 0.0, 0.021, 0.019), Vector4(0.008, 0.0, 0.026, 0.024),
		Vector4(sleeve_len * 0.11, -0.001, 0.030, 0.027), Vector4(sleeve_len * 0.16, 0.0, 0.027, 0.024),
		Vector4(sleeve_len * 0.23, 0.002, 0.033, 0.029), Vector4(sleeve_len * 0.32, 0.001, 0.035, 0.031),
		Vector4(sleeve_len * 0.40, 0.000, 0.033, 0.029), Vector4(sleeve_len * 0.49, -0.002, 0.039, 0.033),
		Vector4(sleeve_len * 0.58, -0.001, 0.037, 0.031), Vector4(sleeve_len * 0.76, 0.003, 0.042, 0.036),
		Vector4(sleeve_len, 0.001, 0.046, 0.039)], Vector3.ZERO, Vector3.ZERO, 14, 0.88,
		Callable(), _drape_sleeve.bind(sleeve_len))
	var sleeve_node: MeshInstance3D
	if moving_sleeve:
		sleeve_node = VmGeo.merge(sleeve, materials)
		if sleeve_bend != Vector2.ZERO:
			_add_cradle_shape(sleeve_node, sleeve_len, sleeve_bend)
		sleeve_node.name = "Forearm"
		sleeve_node.material_override = materials[VmGeo.CLOTH]
		sleeve_node.position = wrist
		root.add_child(sleeve_node)
	else:
		_bake_parts(palm, sleeve, Transform3D(Basis.IDENTITY, wrist))
	var nodes := {}
	var rest_parts := {}
	for finger: String in ["index", "middle", "ring", "pinky", "thumb"]:
		var thumb := finger == "thumb"
		var curl: Vector2 = pose.get(finger, Vector2(0.10, 0.14))
		var bend: float = dip.get(finger, 0.30)
		var root_pos := Vector3(mirror * -0.033, -0.003, -0.021) if thumb else Vector3(mirror * ROOT_X[finger], 0.002, KNUCKLE_Z)
		var joints: int = live.get(finger, 0)
		var mount := Basis.IDENTITY
		if thumb:
			if thumb_mount == Transform3D.IDENTITY:
				mount = Basis(Vector3.UP, mirror * -0.85)
			else:
				mount = thumb_mount.basis
				root_pos = thumb_mount.origin
		var mcp_tf := Transform3D(mount * Basis(Vector3.RIGHT, -curl.x), root_pos)
		var pip_tf := Transform3D(Basis.from_euler(Vector3(-curl.y, 0, 0)), Vector3(0, 0, -LEN[finger].x))
		var prox := {}
		_prox(prox, finger, bulk)
		var dist := {}
		_dist(dist, finger, bend, bulk)
		if joints == 0 or dual:
			var baked := palm if joints == 0 else rest_parts
			_bake_parts(baked, prox, mcp_tf)
			_bake_parts(baked, dist, mcp_tf * pip_tf)
		if joints == 0:
			continue
		var mcp := Node3D.new()
		mcp.name = finger.capitalize() + "MCP"
		mcp.transform = mcp_tf
		if thumb:
			mcp.set_meta("thumb_basis", mount)
		root.add_child(mcp)
		var pip_node: Node3D
		if joints == 2:
			pip_node = Node3D.new()
			pip_node.name = finger.capitalize() + "PIP"
			pip_node.transform = pip_tf
			mcp.add_child(pip_node)
			pip_node.add_child(VmGeo.merge(dist, materials))
		else:
			_bake_parts(prox, dist, pip_tf)
		mcp.add_child(VmGeo.merge(prox, materials))
		nodes[finger] = [mcp, pip_node]
	var rest_node: MeshInstance3D
	if dual and not rest_parts.is_empty():
		rest_node = VmGeo.merge(rest_parts, materials)
		rest_node.name = "RestFingers"
		root.add_child(rest_node)
	root.add_child(VmGeo.merge(palm, materials))
	var rig := {"root": root, "nodes": nodes, "side": side, "rest": rest_node,
		"forearm": sleeve_node, "sleeve_length": sleeve_len}
	set_live(rig, false)
	return rig


## Bias the fabric folds across the arm while keeping the wrist attachment round.
static func _drape_sleeve(point: Vector3, length: float) -> Vector3:
	var t := clampf(point.z / length, 0.0, 1.0)
	var weight := smoothstep(0.02, 0.20, t) * (1.0 - smoothstep(0.72, 1.0, t))
	var theta := atan2(point.y, point.x)
	point.z += length * 0.085 * weight * sin(theta + t * 6.0)
	var drape := 1.0 + weight * (0.06 * cos(theta * 3.0 - t * 4.0) + 0.04 * cos(theta * 2.0 + t * 6.0))
	return Vector3(point.x * drape, point.y * drape, point.z)


## One morph on the rifle support sleeve. Both shapes share the cuff and elbow.
static func _add_cradle_shape(sleeve: MeshInstance3D, length: float, bend: Vector2) -> void:
	var base := sleeve.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = base[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = base[Mesh.ARRAY_NORMAL].duplicate()
	for i in positions.size():
		var t := clampf(positions[i].z / length, 0.0, 1.0)
		var offset := bend * (4.0 * t * (1.0 - t))
		positions[i] += Vector3(offset.x, offset.y, 0)
		var slope := bend * (4.0 * (1.0 - 2.0 * t) / length)
		var n := normals[i]
		n.z -= slope.dot(Vector2(n.x, n.y))
		normals[i] = n.normalized()
	var cradle := []
	cradle.resize(Mesh.ARRAY_MAX)
	cradle[Mesh.ARRAY_VERTEX] = positions
	cradle[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape("Cradle")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, [cradle])
	sleeve.mesh = mesh


## The cuff follows the wrist. The cloth reaches the same offscreen elbow when
## the hand moves to another grip or the weapon rolls during inspection.
static func aim_forearm(rig: Dictionary, elbow_world: Vector3) -> void:
	var sleeve: MeshInstance3D = rig["forearm"]
	if sleeve == null:
		return
	var wrist: Node3D = rig["root"]
	if sleeve.get_blend_shape_count() > 0:
		var home: Transform3D = wrist.get_meta("home")
		# The first 7 cm of travel uncurl the sleeve before the magazine arrives.
		var cradle := 1.0 - smoothstep(0.0, 0.07, wrist.position.distance_to(home.origin))
		if not is_equal_approx(sleeve.get_blend_shape_value(0), cradle):
			sleeve.set_blend_shape_value(0, cradle)
	var to_elbow := wrist.to_local(elbow_world) - sleeve.position
	var length := to_elbow.length()
	if length < 0.001:
		return
	var align := Basis(Quaternion(Vector3.BACK, to_elbow / length))
	sleeve.basis = align.scaled_local(Vector3(1.0, 1.0, length / float(rig["sleeve_length"])))


static func _prox(parts: Dictionary, finger: String, bulk: float) -> void:
	var length: float = LEN[finger].x
	var radius: float = RADIUS.get(finger, 0.0092) * bulk
	VmGeo.loft(parts, VmGeo.MATTE, GLOVE, [
		Vector4(-length - radius * 0.18, 0.0, radius * 0.77, radius * 0.74),
		Vector4(-length * 0.72, 0.0, radius * 0.86, radius * 0.85),
		Vector4(-length * 0.20, radius * 0.08, radius, radius),
		Vector4(radius * 0.35, 0.0, radius * 0.83, radius * 0.80)],
		Vector3.ZERO, Vector3.ZERO, 8, 0.85)


static func _dist(parts: Dictionary, finger: String, bend: float, bulk: float) -> void:
	var lengths: Vector3 = LEN[finger]
	var radius: float = RADIUS.get(finger, 0.0092) * bulk
	VmGeo.loft(parts, VmGeo.MATTE, GLOVE, [
		Vector4(-lengths.y - radius * 0.23, 0.0, radius * 0.74, radius * 0.70),
		Vector4(-lengths.y * 0.55, 0.0, radius * 0.84, radius * 0.83),
		Vector4(0.0, radius * 0.08, radius * 0.92, radius * 0.95),
		Vector4(radius * 0.38, 0.0, radius * 0.73, radius * 0.71)],
		Vector3.ZERO, Vector3.ZERO, 8)
	VmGeo.loft(parts, VmGeo.MATTE, GLOVE_TIP, [
		Vector4(-lengths.z - radius * 0.27, 0.0, radius * 0.26, radius * 0.22),
		Vector4(-lengths.z * 0.86, -radius * 0.05, radius * 0.68, radius * 0.56),
		Vector4(-lengths.z * 0.44, 0.0, radius * 0.81, radius * 0.72),
		Vector4(radius * 0.26, 0.0, radius * 0.75, radius * 0.69)],
		Vector3(0, 0, -lengths.y), Vector3(-bend, 0, 0), 8)


static func _bake_parts(target: Dictionary, source: Dictionary, tf: Transform3D) -> void:
	for key in source:
		if not target.has(key):
			target[key] = []
		for entry in source[key]:
			target[key].append([entry[0], tf * entry[1], entry[2]])


## Place a built hand by a solved wrap (see wrap_pose).
static func place(rig: Dictionary, solved: Dictionary) -> void:
	rig["root"].transform = Transform3D(solved["basis"], solved["origin"])
	rig["root"].set_meta("home", rig["root"].transform)
	curl_all(rig, solved["pose"])


static func curl(rig: Dictionary, finger: String, mcp: float, pip: float) -> void:
	var pair: Array = rig["nodes"].get(finger, [])
	if pair.is_empty():
		return
	var mcp_node: Node3D = pair[0]
	if finger == "thumb":
		var mount: Basis = mcp_node.get_meta("thumb_basis")
		mcp_node.basis = mount * Basis(Vector3.RIGHT, -mcp)
	else:
		mcp_node.rotation.x = -mcp
	if pair[1] != null:
		(pair[1] as Node3D).rotation.x = -pip


static func curl_all(rig: Dictionary, pose: Dictionary) -> void:
	for finger in pose:
		var c: Vector2 = pose[finger]
		curl(rig, finger, c.x, c.y)


static func blend(rig: Dictionary, from: Dictionary, to: Dictionary, t: float) -> void:
	for finger in rig["nodes"]:
		var a: Vector2 = from.get(finger, Vector2(0.10, 0.14))
		var b: Vector2 = to.get(finger, Vector2(0.10, 0.14))
		curl(rig, finger, lerpf(a.x, b.x, t), lerpf(a.y, b.y, t))


static func set_live(rig: Dictionary, live: bool) -> void:
	var rest: MeshInstance3D = rig.get("rest")
	if rest == null:
		return
	rest.visible = not live
	for finger in rig["nodes"]:
		(rig["nodes"][finger][0] as Node3D).visible = live