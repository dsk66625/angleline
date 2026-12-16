class_name Dust2Props
extends RefCounted

## Original low-poly batched procedural mesh builders for Dust2 landmarks:
##   - Sculpted Moroccan desert sedan (B Car, Long Car, Outside Long Car)
##   - Arched Moroccan date palm trees (curved trunk + 2-tier 3D fronds, zero alpha overdraw)
##   - Mosque cupola domes & minaret finials for Moroccan skyline
##   - Distant Atlas desert mountain silhouette ring (eliminates horizon void)
## All winding guaranteed outward-facing for Godot CW front-face convention.


class MeshBuf:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var use_colors := false

	func _init(with_colors: bool = false) -> void:
		use_colors = with_colors

	func push_tri(a: Vector3, b: Vector3, c: Vector3, outward_hint: Vector3 = Vector3.ZERO, col: Color = Color.WHITE) -> void:
		# Godot front face is CW viewed from outside -> outward normal is (c - a).cross(b - a).
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-10:
			return
		if outward_hint.length_squared() > 1e-8 and n.dot(outward_hint) < 0.0:
			var tmp := b
			b = c
			c = tmp
			n = -n
		n = n.normalized()
		verts.append(a)
		verts.append(b)
		verts.append(c)
		norms.append(n)
		norms.append(n)
		norms.append(n)
		if use_colors:
			colors.append(col)
			colors.append(col)
			colors.append(col)

	func push_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward_hint: Vector3 = Vector3.ZERO, col: Color = Color.WHITE) -> void:
		push_tri(a, b, c, outward_hint, col)
		push_tri(a, c, d, outward_hint, col)

	func push_box(center: Vector3, size: Vector3, col: Color = Color.WHITE) -> void:
		var hx := size.x * 0.5
		var hy := size.y * 0.5
		var hz := size.z * 0.5
		var p000 := center + Vector3(-hx, -hy, -hz)
		var p100 := center + Vector3(hx, -hy, -hz)
		var p010 := center + Vector3(-hx, hy, -hz)
		var p110 := center + Vector3(hx, hy, -hz)
		var p001 := center + Vector3(-hx, -hy, hz)
		var p101 := center + Vector3(hx, -hy, hz)
		var p011 := center + Vector3(-hx, hy, hz)
		var p111 := center + Vector3(hx, hy, hz)
		push_quad(p100, p110, p111, p101, Vector3.RIGHT, col)
		push_quad(p001, p011, p010, p000, Vector3.LEFT, col)
		push_quad(p010, p011, p111, p110, Vector3.UP, col)
		push_quad(p001, p000, p100, p101, Vector3.DOWN, col)
		push_quad(p001, p101, p111, p011, Vector3.BACK, col)
		push_quad(p100, p000, p010, p110, Vector3.FORWARD, col)

	func push_extruded_profile(pts: Array[Vector2], half_w_bot: float, half_w_top: float, y_min: float, y_max: float) -> void:
		var n := pts.size()
		var c2 := Vector2.ZERO
		for p in pts:
			c2 += p
		c2 /= float(n)
		var span := maxf(y_max - y_min, 0.01)
		var left_pts: Array[Vector3] = []
		var right_pts: Array[Vector3] = []
		for p in pts:
			var t := clampf((p.y - y_min) / span, 0.0, 1.0)
			var hw := lerpf(half_w_bot, half_w_top, t)
			left_pts.append(Vector3(p.x, p.y, -hw))
			right_pts.append(Vector3(p.x, p.y, hw))
		var c_hw := lerpf(half_w_bot, half_w_top, clampf((c2.y - y_min) / span, 0.0, 1.0))
		var c_left := Vector3(c2.x, c2.y, -c_hw)
		var c_right := Vector3(c2.x, c2.y, c_hw)
		for i in n:
			var j := (i + 1) % n
			push_tri(c_left, left_pts[i], left_pts[j], Vector3.FORWARD)
			push_tri(c_right, right_pts[i], right_pts[j], Vector3.BACK)
			var mid := (pts[i] + pts[j]) * 0.5
			var out_hint := Vector3(mid.x - c2.x, mid.y - c2.y, 0.0)
			push_quad(left_pts[i], right_pts[i], right_pts[j], left_pts[j], out_hint)

	func build() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		if use_colors and not colors.is_empty():
			arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		if not verts.is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Builds a sculpted low-poly Moroccan desert sedan matching exact Dust2 car footprint:
## length 4.42 m (+X forward), width 1.88 m (Z), total height 1.56 m (Y=0 at ground).
static func build_car_meshes() -> Dictionary:
	var body := MeshBuf.new(false)
	var glass := MeshBuf.new(false)
	var detail := MeshBuf.new(true)
	var c_trim := Color("#3a3733")
	var c_rubber := Color("#1e1f22")
	var c_hub := Color("#6a6864")

	var lower_prof: Array[Vector2] = [
		Vector2(-2.16, 0.30),
		Vector2(-2.12, 0.88),
		Vector2(-1.46, 0.96),
		Vector2(1.02, 0.96),
		Vector2(2.08, 0.84),
		Vector2(2.18, 0.56),
		Vector2(2.16, 0.28),
	]
	body.push_extruded_profile(lower_prof, 0.92, 0.86, 0.28, 0.96)

	var roof_prof: Array[Vector2] = [
		Vector2(-1.44, 0.94),
		Vector2(-0.98, 1.54),
		Vector2(0.56, 1.54),
		Vector2(1.06, 0.94),
	]
	glass.push_extruded_profile(roof_prof, 0.80, 0.68, 0.94, 1.54)

	body.push_box(Vector3(-0.21, 1.55, 0.0), Vector3(1.56, 0.06, 1.38))
	for side: float in [-1.0, 1.0]:
		var a_bot := Vector3(1.04, 0.95, side * 0.80)
		var a_top := Vector3(0.56, 1.54, side * 0.69)
		body.push_box((a_bot + a_top) * 0.5, Vector3(0.11, 0.62, 0.08))
		body.push_box(Vector3(-0.22, 1.24, side * 0.75), Vector3(0.10, 0.60, 0.08))
		var c_bot := Vector3(-1.38, 0.95, side * 0.80)
		var c_top := Vector3(-0.96, 1.54, side * 0.69)
		body.push_box((c_bot + c_top) * 0.5, Vector3(0.16, 0.62, 0.08))
		detail.push_box(Vector3(0.84, 1.00, side * 0.95), Vector3(0.14, 0.10, 0.16), c_trim)
		for ax: float in [-1.32, 1.36]:
			detail.push_box(Vector3(ax, 0.68, side * 0.91), Vector3(0.76, 0.06, 0.06), c_trim)

	detail.push_box(Vector3(2.22, 0.40, 0.0), Vector3(0.16, 0.22, 1.90), c_trim)
	detail.push_box(Vector3(-2.22, 0.42, 0.0), Vector3(0.16, 0.24, 1.90), c_trim)
	detail.push_box(Vector3(2.19, 0.66, 0.0), Vector3(0.06, 0.20, 0.92), c_trim)
	for side: float in [-1.0, 1.0]:
		glass.push_box(Vector3(2.17, 0.68, side * 0.66), Vector3(0.08, 0.16, 0.30))
		detail.push_box(Vector3(-2.15, 0.72, side * 0.68), Vector3(0.08, 0.16, 0.28), Color("#7d271c"))

	var segs := 14
	var wheel_r := 0.31
	var hub_r := 0.18
	var wheel_w := 0.24
	for ax: float in [-1.32, 1.36]:
		for side: float in [-1.0, 1.0]:
			var cz := side * 0.84
			var z_in := cz - wheel_w * 0.5
			var z_out := cz + wheel_w * 0.5
			var center_in := Vector3(ax, wheel_r, z_in)
			var center_out := Vector3(ax, wheel_r, z_out)
			var z_hub := cz + side * (wheel_w * 0.5 + 0.015)
			var hub_c := Vector3(ax, wheel_r, z_hub)
			for i in segs:
				var a0 := float(i) / float(segs) * TAU
				var a1 := float(i + 1) / float(segs) * TAU
				var p0_in := Vector3(ax + cos(a0) * wheel_r, wheel_r + sin(a0) * wheel_r, z_in)
				var p1_in := Vector3(ax + cos(a1) * wheel_r, wheel_r + sin(a1) * wheel_r, z_in)
				var p0_out := Vector3(ax + cos(a0) * wheel_r, wheel_r + sin(a0) * wheel_r, z_out)
				var p1_out := Vector3(ax + cos(a1) * wheel_r, wheel_r + sin(a1) * wheel_r, z_out)
				var radial := Vector3(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0.0)
				detail.push_quad(p0_in, p0_out, p1_out, p1_in, radial, c_rubber)
				detail.push_tri(center_in, p0_in, p1_in, Vector3.FORWARD, c_rubber)
				detail.push_tri(center_out, p0_out, p1_out, Vector3.BACK, c_rubber)
				var h0 := Vector3(ax + cos(a0) * hub_r, wheel_r + sin(a0) * hub_r, z_hub)
				var h1 := Vector3(ax + cos(a1) * hub_r, wheel_r + sin(a1) * hub_r, z_hub)
				detail.push_tri(hub_c, h0, h1, Vector3(0.0, 0.0, side), c_hub)

	return {
		"body": body.build(),
		"glass": glass.build(),
		"detail": detail.build(),
	}


## Builds a graceful Moroccan date palm tree (height ~10.5 m, pure solid low-poly geometry -> zero alpha overdraw!).
static func build_palm_meshes() -> Dictionary:
	var trunk := MeshBuf.new(true)
	var fronds := MeshBuf.new(true)

	var rings := 9
	var sides := 7
	var total_h := 9.8
	var prev_ring: Array[Vector3] = []
	var prev_col := Color("#66533e")
	for r in rings + 1:
		var t := float(r) / float(rings)
		var y := t * total_h
		var sway_x := sin(t * PI * 0.72) * 0.72
		var sway_z := (1.0 - cos(t * PI * 0.55)) * 0.34
		var rad := lerpf(0.32, 0.14, pow(t, 0.85)) * (1.0 + (0.08 if r % 2 == 1 else -0.04))
		var cur_ring: Array[Vector3] = []
		var col := Color("#5f4c38").lerp(Color("#8c7456"), t)
		for s in sides:
			var ang := float(s) / float(sides) * TAU
			cur_ring.append(Vector3(sway_x + cos(ang) * rad, y, sway_z + sin(ang) * rad))
		if r > 0:
			var center_mid := Vector3(sway_x, y - total_h / float(rings) * 0.5, sway_z)
			var qcol := prev_col.lerp(col, 0.5)
			for s in sides:
				var ns := (s + 1) % sides
				var a := prev_ring[s]
				var b := prev_ring[ns]
				var c := cur_ring[ns]
				var d := cur_ring[s]
				var hint := (a + b + c + d) * 0.25 - center_mid
				hint.y = 0.0
				trunk.push_quad(a, b, c, d, hint, qcol)
		prev_ring = cur_ring
		prev_col = col

	var crown := Vector3(sin(PI * 0.72) * 0.72, total_h - 0.15, (1.0 - cos(PI * 0.55)) * 0.34)
	var tier_specs := [
		{"count": 7, "yaw_off": 0.0, "len": 3.45, "lift": 1.35, "drop": 1.45, "col_base": Color("#466135"), "col_tip": Color("#6d8448")},
		{"count": 6, "yaw_off": 0.45, "len": 3.05, "lift": 0.55, "drop": 2.05, "col_base": Color("#4b5f34"), "col_tip": Color("#8b7f4a")},
	]
	for tier in tier_specs:
		var count: int = tier["count"]
		var flen: float = tier["len"]
		var lift: float = tier["lift"]
		var drop: float = tier["drop"]
		var c0: Color = tier["col_base"]
		var c1: Color = tier["col_tip"]
		for f in count:
			var yaw: float = tier["yaw_off"] + float(f) / float(count) * TAU + sin(float(f) * 2.3) * 0.12
			var dir := Vector3(cos(yaw), 0.0, sin(yaw))
			var side := Vector3(-sin(yaw), 0.0, cos(yaw))
			var segs := 5
			var prev_c := crown
			var prev_l := crown
			var prev_r := crown
			for s in range(1, segs + 1):
				var t := float(s) / float(segs)
				var arch_y := lift * sin(t * PI * 0.75) - drop * (t * t)
				var w := maxf(sin(pow(t, 0.72) * PI) * 0.62, 0.05)
				var spine := crown + dir * (t * flen) + Vector3.UP * arch_y
				var droop_v := Vector3.DOWN * (w * 0.32)
				var pt_l := spine - side * w + droop_v
				var pt_r := spine + side * w + droop_v
				var col := c0.lerp(c1, t)
				if s == 1:
					fronds.push_tri(prev_c, pt_l, spine, Vector3.UP, col)
					fronds.push_tri(prev_c, spine, pt_r, Vector3.UP, col)
					fronds.push_tri(prev_c, spine, pt_l, Vector3.DOWN, col)
					fronds.push_tri(prev_c, pt_r, spine, Vector3.DOWN, col)
				else:
					fronds.push_quad(prev_c, prev_l, pt_l, spine, Vector3.UP, col)
					fronds.push_quad(prev_c, spine, pt_r, prev_r, Vector3.UP, col)
					fronds.push_quad(prev_c, spine, pt_l, prev_l, Vector3.DOWN, col)
					fronds.push_quad(prev_c, prev_r, pt_r, spine, Vector3.DOWN, col)
				prev_c = spine
				prev_l = pt_l
				prev_r = pt_r

	return {
		"trunk": trunk.build(),
		"fronds": fronds.build(),
	}


## Builds a Moroccan mosque dome cupola (unit radius = 1, height = 1.25 with finial spire).
static func build_dome_mesh() -> ArrayMesh:
	var buf := MeshBuf.new(false)
	var segs := 14
	var rings := 6
	for r in rings:
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var a0 := t0 * PI * 0.5
		var a1 := t1 * PI * 0.5
		var r0 := cos(a0)
		var r1 := cos(a1)
		var y0 := sin(a0) * 1.05
		var y1 := sin(a1) * 1.05
		for s in segs:
			var p0 := float(s) / float(segs) * TAU
			var p1 := float(s + 1) / float(segs) * TAU
			var v00 := Vector3(cos(p0) * r0, y0, sin(p0) * r0)
			var v10 := Vector3(cos(p1) * r0, y0, sin(p1) * r0)
			var v01 := Vector3(cos(p0) * r1, y1, sin(p0) * r1)
			var v11 := Vector3(cos(p1) * r1, y1, sin(p1) * r1)
			var hint := Vector3(cos((p0 + p1) * 0.5), 0.6, sin((p0 + p1) * 0.5))
			if r == rings - 1:
				buf.push_tri(v00, v10, Vector3(0.0, 1.05, 0.0), hint)
			else:
				buf.push_quad(v00, v10, v11, v01, hint)
	buf.push_box(Vector3(0.0, 1.22, 0.0), Vector3(0.08, 0.38, 0.08))
	return buf.build()


## Builds a 1x1x1 unit cube where EVERY face maps full [0, 1] x [0, 1] UVs upright
## (unlike Godot's BoxMesh which splits faces across a 3x2 UV atlas!) with exact tangents.
static func build_unit_uv_box() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tans := PackedFloat32Array()
	# Each face: [v_tl, v_tr, v_br, v_bl, normal, tangent] (CW from outside: tl->tr->br, tl->br->bl)
	var h := 0.5
	var faces := [
		# +Z (South face)
		[Vector3(-h, h, h), Vector3(h, h, h), Vector3(h, -h, h), Vector3(-h, -h, h), Vector3.BACK, Vector3.RIGHT],
		# -Z (North face)
		[Vector3(h, h, -h), Vector3(-h, h, -h), Vector3(-h, -h, -h), Vector3(h, -h, -h), Vector3.FORWARD, Vector3.LEFT],
		# +X (East face)
		[Vector3(h, h, h), Vector3(h, h, -h), Vector3(h, -h, -h), Vector3(h, -h, h), Vector3.RIGHT, Vector3.FORWARD],
		# -X (West face)
		[Vector3(-h, h, -h), Vector3(-h, h, h), Vector3(-h, -h, h), Vector3(-h, -h, -h), Vector3.LEFT, Vector3.BACK],
		# +Y (Top face)
		[Vector3(-h, h, -h), Vector3(h, h, -h), Vector3(h, h, h), Vector3(-h, h, h), Vector3.UP, Vector3.RIGHT],
		# -Y (Bottom face)
		[Vector3(-h, -h, h), Vector3(h, -h, h), Vector3(h, -h, -h), Vector3(-h, -h, -h), Vector3.DOWN, Vector3.RIGHT],
	]
	var face_uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var tri_idx := [0, 1, 2, 0, 2, 3]
	for f in faces:
		var n: Vector3 = f[4]
		var t: Vector3 = f[5]
		for k in tri_idx:
			verts.append(f[k])
			norms.append(n)
			uvs.append(face_uvs[k])
			tans.append(t.x)
			tans.append(t.y)
			tans.append(t.z)
			tans.append(-1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TANGENT] = tans
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Builds a distant sunlit Atlas desert mountain range silhouette ring (175..225 m radius, zero void horizon!).
static func build_mountain_ring_mesh() -> ArrayMesh:
	var buf := MeshBuf.new(true)
	var segs := 64
	var r_inner := 180.0
	var r_outer := 235.0
	var base_y := -22.0
	var c_base := Color("#a89a84")
	var c_peak := Color("#9a856b")
	var c_shadow := Color("#837563")
	var c_floor := Color("#aa9b82")
	var floor_y := -8.5
	var center_pt := Vector3(0.0, floor_y, 0.0)
	for i in segs:
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var h0 := 15.0 + 11.0 * sin(a0 * 3.0 + 0.4) + 7.0 * cos(a0 * 7.0 - 1.1) + 4.0 * sin(a0 * 13.0 + 2.2)
		var h1 := 15.0 + 11.0 * sin(a1 * 3.0 + 0.4) + 7.0 * cos(a1 * 7.0 - 1.1) + 4.0 * sin(a1 * 13.0 + 2.2)
		var f0 := Vector3(cos(a0) * r_inner, floor_y, sin(a0) * r_inner)
		var f1 := Vector3(cos(a1) * r_inner, floor_y, sin(a1) * r_inner)
		var p0 := Vector3(cos(a0) * r_outer, h0, sin(a0) * r_outer)
		var p1 := Vector3(cos(a1) * r_outer, h1, sin(a1) * r_outer)
		# Desert horizon floor skirt well below Deep Pit (-4.6 m) so aerial view has seamless desert floor!
		buf.push_tri(center_pt, f0, f1, Vector3.UP, c_floor)
		var inward := Vector3(-cos((a0 + a1) * 0.5), 0.25, -sin((a0 + a1) * 0.5))
		var sun_side := clampf(inward.dot(Vector3(0.55, 0.35, 0.45)) * 0.5 + 0.5, 0.0, 1.0)
		var ridge_col := c_shadow.lerp(c_peak, sun_side)
		buf.push_quad(f0, f1, p1, p0, inward, c_base.lerp(ridge_col, 0.60))
	return buf.build()
