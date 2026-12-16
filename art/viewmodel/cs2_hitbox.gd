class_name Cs2Hitbox
extends RefCounted

## Shared CS2 player skeleton pose & unified 16-capsule hitbox specification.
## Both VmAvatar (3rd-person visual model) and TrialFighter (authoritative bullet
## hit detection) evaluate this exact same pose so visual silhouette and server
## hitboxes stay millimeter-aligned across stand, crouch, yaw, pitch, and weapon.
##
## Coordinate convention (character local space, metres, 1 HU = 0.0254 m):
##   Origin (0, 0, 0) = center of feet on ground plane
##   -Z = forward (aim direction yaw = 0)
##   +Y = up (standing crown = 72 u = 1.8288 m, crouching crown = 54 u = 1.3716 m)
##   +X = character right

const U := 0.0254
const STAND_H := 72.0 * U
const DUCK_H := 54.0 * U

# Mirror TrialFighter hitgroup enum without circular preload.
const HIT_NONE := 0
const HIT_BODY := 1
const HIT_HEAD := 2
const HIT_LEG := 3
const HIT_STOMACH := 4

# Weapon slots matching VmAvatar visual slots: 0=PISTOL, 1=RIFLE, 2=KNIFE, 3=AWP, 4=M4A1S
const W_PISTOL := 0
const W_RIFLE := 1
const W_KNIFE := 2
const W_AWP := 3
const W_M4A1S := 4

# CS2 anatomical limb lengths (metres).
const THIGH_LEN := 16.8 * U     # 0.4267 m
const SHIN_LEN := 16.5 * U      # 0.4191 m
const UPPER_ARM_LEN := 11.4 * U # 0.2896 m
const FOREARM_LEN := 10.4 * U   # 0.2642 m

# CS2 standardized capsule radii (Source 2 unified agent hitbox baseline, Hammer units -> m).
const R_HEAD := 4.6 * U         # 0.1168 m (diameter 9.2 u / 23.4 cm, crown flush at 72/54 u)
const R_NECK := 2.6 * U         # 0.0660 m
const R_CHEST_UP := 5.0 * U     # 0.1270 m (clavicle/upper ribcage span ~18.8 u wide)
const R_CHEST_MID := 5.6 * U    # 0.1422 m
const R_STOMACH := 5.2 * U      # 0.1321 m
const R_PELVIS := 5.2 * U       # 0.1321 m
const R_ARM_UP := 3.3 * U       # 0.0838 m
const R_ARM_LO := 2.8 * U       # 0.0711 m
const R_LEG_UP := 4.5 * U       # 0.1143 m
const R_LEG_LO := 3.6 * U       # 0.0914 m
const R_FOOT := 2.5 * U         # 0.0635 m

const BROADPHASE_RADIUS := 0.64


static func visual_weapon_slot(fighter_weapon: int) -> int:
	if fighter_weapon >= 0 and fighter_weapon <= 2:
		return fighter_weapon
	if fighter_weapon == 6: # TrialFighter.AWP
		return W_AWP
	if fighter_weapon == 7: # TrialFighter.M4A1S
		return W_M4A1S
	return W_KNIFE


## Analytic two-bone IK bend joint (knee / elbow).
static func solve_ik(start: Vector3, end: Vector3, upper: float, lower: float, bend_hint: Vector3) -> Vector3:
	var line := end - start
	var dist := line.length()
	if dist < 0.0001:
		return start + bend_hint.normalized() * upper
	var clamped_dist := clampf(dist, absf(upper - lower) + 0.002, upper + lower - 0.002)
	var axis := line / dist
	var along := (upper * upper - lower * lower + clamped_dist * clamped_dist) / (2.0 * clamped_dist)
	var perp := bend_hint.slide(axis)
	if perp.length_squared() < 0.00001:
		perp = Vector3.FORWARD.slide(axis)
	return start + axis * along + perp.normalized() * sqrt(maxf(0.0, upper * upper - along * along))


## Compute full local-space skeleton pose used identically by VmAvatar and capsule hitboxes.
static func compute_pose(stance: float, pitch: float, visual_weapon: int = W_RIFLE,
		heights := Vector2(STAND_H, DUCK_H), knife_swing: float = 0.0) -> Dictionary:
	var s := clampf(stance, 0.0, 1.0)
	var h := lerpf(heights.x, heights.y, s)
	var aim_pitch := clampf(pitch, -0.65, 0.65)
	var head_pitch := clampf(pitch * 0.45, -0.35, 0.35)
	var torso_pitch := -lerpf(0.05, 0.32, s)
	# Subtle CS2 bladed combat stance yaw (left shoulder slightly forward when holding rifle/pistol).
	var torso_yaw := -0.12 if visual_weapon != W_KNIFE else -0.06

	# Head crown sits flush at h (72 u standing / 54 u crouching).
	var head_z := lerpf(-0.6, -2.6, s) * U
	var head_top := Vector3(0.0, h, head_z)
	var head_pivot := Vector3(0.0, h - 6.0 * U, head_z)
	var head_basis := Basis(Vector3.RIGHT, head_pitch)
	var head_lo := head_pivot + head_basis * Vector3(0.0, 0.0, -0.3 * U)
	var head_hi := head_pivot + head_basis * Vector3(0.0, 1.4 * U, 0.1 * U)

	# Spine & torso centers (anatomical CS2 standing & deep crouching squat layout).
	var hip_center := Vector3(0.0, lerpf(35.0, 19.6, s) * U, lerpf(0.5, 3.8, s) * U)
	var torso_basis := Basis(Vector3.UP, torso_yaw) * Basis(Vector3.RIGHT, torso_pitch)
	var pelvis_c := hip_center
	var stomach_c := Vector3(0.0, lerpf(40.6, 26.2, s) * U, lerpf(0.3, 2.2, s) * U)
	var chest_mid_c := Vector3(0.0, lerpf(49.0, 34.8, s) * U, lerpf(0.0, 0.4, s) * U)
	var chest_top_c := Vector3(0.0, lerpf(54.8, 39.2, s) * U, lerpf(-0.2, -1.0, s) * U)
	var neck_base := Vector3(0.0, lerpf(58.4, 41.2, s) * U, lerpf(-0.4, -1.8, s) * U)
	var neck_top := Vector3(0.0, h - 10.2 * U, head_z)

	# Bladed CS2 feet & legs (left foot slightly forward, right foot slightly rear).
	var ankle_l := Vector3(-5.2 * U, 4.2 * U, -3.0 * U)
	var ankle_r := Vector3(5.2 * U, 4.2 * U, 3.0 * U)
	var hip_l := hip_center + Vector3(-4.0 * U, -0.5 * U, -0.6 * U)
	var hip_r := hip_center + Vector3(4.0 * U, -0.5 * U, 0.6 * U)
	var knee_l := solve_ik(hip_l, ankle_l, THIGH_LEN, SHIN_LEN, Vector3(-0.18, 0.0, -1.0))
	var knee_r := solve_ik(hip_r, ankle_r, THIGH_LEN, SHIN_LEN, Vector3(0.18, 0.0, -1.0))

	# Upper aim assembly (shoulders, elbows, hands, weapon mount).
	var aim_pivot := Vector3(0.0, lerpf(54.8, 39.8, s) * U, lerpf(-0.2, -1.0, s) * U)
	var aim_basis := Basis(Vector3.RIGHT, aim_pitch)
	var shoulder_l_loc := Vector3(-7.4 * U, -0.4 * U, -0.8 * U)
	var shoulder_r_loc := Vector3(7.4 * U, -0.4 * U, 0.8 * U)

	var hand_r_loc := Vector3(0.112, -0.104, -0.242)
	var hand_l_loc := Vector3(0.064, -0.084, -0.428)
	var weapon_turn := 0.0
	if visual_weapon == W_PISTOL:
		hand_r_loc = Vector3(0.048, -0.064, -0.398)
		hand_l_loc = hand_r_loc + Vector3(-0.056, -0.014, 0.012)
	elif visual_weapon == W_KNIFE:
		hand_r_loc = shoulder_r_loc + Vector3(0.075, -0.112, -0.325).rotated(Vector3.UP, knife_swing)
		hand_l_loc = Vector3(-0.190, -0.072, -0.265)
		weapon_turn = knife_swing - 1.57

	var wrist_l_loc := hand_l_loc + Vector3(-0.012, -0.018, 0.036)
	var wrist_r_loc := hand_r_loc + Vector3(0.012, -0.018, 0.036)
	var elbow_l_loc := solve_ik(shoulder_l_loc, wrist_l_loc, UPPER_ARM_LEN, FOREARM_LEN, Vector3(-0.55, -1.0, 0.14))
	var elbow_r_loc := solve_ik(shoulder_r_loc, wrist_r_loc, UPPER_ARM_LEN, FOREARM_LEN, Vector3(0.55, -1.0, 0.14))

	return {
		"stance": s,
		"height": h,
		"aim_pitch": aim_pitch,
		"head_pitch": head_pitch,
		"torso_pitch": torso_pitch,
		"torso_yaw": torso_yaw,
		"torso_basis": torso_basis,
		"head_top": head_top,
		"head_pivot": head_pivot,
		"head_lo": head_lo,
		"head_hi": head_hi,
		"neck_base": neck_base,
		"neck_top": neck_top,
		"pelvis": pelvis_c,
		"stomach": stomach_c,
		"chest_mid": chest_mid_c,
		"chest_top": chest_top_c,
		"hip_l": hip_l,
		"hip_r": hip_r,
		"knee_l": knee_l,
		"knee_r": knee_r,
		"ankle_l": ankle_l,
		"ankle_r": ankle_r,
		"aim_pivot": aim_pivot,
		"aim_basis": aim_basis,
		"shoulder_l_loc": shoulder_l_loc,
		"shoulder_r_loc": shoulder_r_loc,
		"elbow_l_loc": elbow_l_loc,
		"elbow_r_loc": elbow_r_loc,
		"wrist_l_loc": wrist_l_loc,
		"wrist_r_loc": wrist_r_loc,
		"hand_l_loc": hand_l_loc,
		"hand_r_loc": hand_r_loc,
		"weapon_turn": weapon_turn,
		# World-of-character (actor local) arm joints for hitboxes:
		"shoulder_l": aim_pivot + aim_basis * shoulder_l_loc,
		"shoulder_r": aim_pivot + aim_basis * shoulder_r_loc,
		"elbow_l": aim_pivot + aim_basis * elbow_l_loc,
		"elbow_r": aim_pivot + aim_basis * elbow_r_loc,
		"hand_l": aim_pivot + aim_basis * hand_l_loc,
		"hand_r": aim_pivot + aim_basis * hand_r_loc,
	}


## Build the 16 CS2 skeletal hitbox capsules in character-local coordinates.
## Priority tiers match CS2 bullet penetration inside one player:
##   3 = Head/Neck (always wins if bullet passes through raised arm/hand into head)
##   2 = Torso (Chest / Stomach / Pelvis — overrides arms if bullet passes through arm into torso)
##   1 = Limbs (Arms / Legs / Feet)
static func capsules(pose: Dictionary) -> Array[Dictionary]:
	var tb: Basis = pose["torso_basis"]
	var rx := tb.x # Character right axis with slight bladed stance twist
	var pelvis_c: Vector3 = pose["pelvis"]
	var stom_c: Vector3 = pose["stomach"]
	var chest_mid_c: Vector3 = pose["chest_mid"]
	var chest_top_c: Vector3 = pose["chest_top"]
	var al: Vector3 = pose["ankle_l"]
	var ar: Vector3 = pose["ankle_r"]

	return [
		# 1-2. Head & Neck (Priority 3 -> HIT_HEAD)
		{"name": "head_0", "a": pose["head_lo"], "b": pose["head_hi"], "r": R_HEAD, "hitgroup": HIT_HEAD, "prio": 3},
		{"name": "neck_0", "a": pose["neck_base"], "b": pose["neck_top"], "r": R_NECK, "hitgroup": HIT_HEAD, "prio": 3},
		# 3-4. Upper & Mid Chest (Priority 2 -> HIT_BODY 1.0x)
		{"name": "spine_3", "a": chest_top_c - rx * (4.4 * U), "b": chest_top_c + rx * (4.4 * U), "r": R_CHEST_UP, "hitgroup": HIT_BODY, "prio": 2},
		{"name": "spine_2", "a": chest_mid_c - rx * (1.8 * U), "b": chest_mid_c + rx * (1.8 * U), "r": R_CHEST_MID, "hitgroup": HIT_BODY, "prio": 2},
		# 5-6. Stomach & Pelvis (Priority 2 -> HIT_STOMACH 1.25x)
		{"name": "spine_1", "a": stom_c - rx * (2.5 * U), "b": stom_c + rx * (2.5 * U), "r": R_STOMACH, "hitgroup": HIT_STOMACH, "prio": 2},
		{"name": "pelvis", "a": pelvis_c - rx * (3.2 * U), "b": pelvis_c + rx * (3.2 * U), "r": R_PELVIS, "hitgroup": HIT_STOMACH, "prio": 2},
		# 7-10. Arms (Priority 1 -> HIT_BODY 1.0x; never blocks Head or Stomach behind arms)
		{"name": "arm_upper_L", "a": pose["shoulder_l"], "b": pose["elbow_l"], "r": R_ARM_UP, "hitgroup": HIT_BODY, "prio": 1},
		{"name": "arm_upper_R", "a": pose["shoulder_r"], "b": pose["elbow_r"], "r": R_ARM_UP, "hitgroup": HIT_BODY, "prio": 1},
		{"name": "arm_lower_L", "a": pose["elbow_l"], "b": pose["hand_l"], "r": R_ARM_LO, "hitgroup": HIT_BODY, "prio": 1},
		{"name": "arm_lower_R", "a": pose["elbow_r"], "b": pose["hand_r"], "r": R_ARM_LO, "hitgroup": HIT_BODY, "prio": 1},
		# 11-16. Thighs, Shins & Boots (Priority 1 -> HIT_LEG 0.75x unarmored)
		{"name": "leg_upper_L", "a": pose["hip_l"], "b": pose["knee_l"], "r": R_LEG_UP, "hitgroup": HIT_LEG, "prio": 1},
		{"name": "leg_upper_R", "a": pose["hip_r"], "b": pose["knee_r"], "r": R_LEG_UP, "hitgroup": HIT_LEG, "prio": 1},
		{"name": "leg_lower_L", "a": pose["knee_l"], "b": al, "r": R_LEG_LO, "hitgroup": HIT_LEG, "prio": 1},
		{"name": "leg_lower_R", "a": pose["knee_r"], "b": ar, "r": R_LEG_LO, "hitgroup": HIT_LEG, "prio": 1},
		{"name": "foot_L", "a": Vector3(al.x, R_FOOT, al.z + 1.8 * U), "b": Vector3(al.x, R_FOOT, al.z - 5.2 * U), "r": R_FOOT, "hitgroup": HIT_LEG, "prio": 1},
		{"name": "foot_R", "a": Vector3(ar.x, R_FOOT, ar.z + 1.8 * U), "b": Vector3(ar.x, R_FOOT, ar.z - 5.2 * U), "r": R_FOOT, "hitgroup": HIT_LEG, "prio": 1},
	]


## Exact closed-form ray vs capsule intersection (returns entry distance t >= 0 or -1.0 on miss).
static func ray_capsule_t(ro: Vector3, rd: Vector3, pa: Vector3, pb: Vector3, r: float, max_t: float) -> float:
	var ba := pb - pa
	var oa := ro - pa
	var baba := ba.dot(ba)
	if baba < 0.000001:
		# Degenerate sphere fallback.
		var b_s := oa.dot(rd)
		var c_s := oa.dot(oa) - r * r
		if c_s <= 0.0:
			return 0.0
		if b_s > 0.0:
			return -1.0
		var disc_s := b_s * b_s - c_s
		if disc_s < 0.0:
			return -1.0
		var t_s := -b_s - sqrt(disc_s)
		return t_s if (t_s >= 0.0 and t_s <= max_t) else -1.0

	var bard := ba.dot(rd)
	var baoa := ba.dot(oa)
	var rdoa := rd.dot(oa)
	var oaoa := oa.dot(oa)

	# Check if ray origin starts already inside the capsule.
	var h0 := clampf(baoa / baba, 0.0, 1.0)
	if (oa - ba * h0).length_squared() <= r * r:
		return 0.0

	var a := baba - bard * bard
	var b := baba * rdoa - baoa * bard
	var c := baba * oaoa - baoa * baoa - r * r * baba
	var disc := b * b - a * c
	if disc >= 0.0 and a > 0.0000001:
		var t := (-b - sqrt(disc)) / a
		var y := baoa + t * bard
		if y > 0.0 and y < baba:
			return t if (t >= 0.0 and t <= max_t) else -1.0
		# Check nearest hemispherical cap.
		var oc := oa if y <= 0.0 else (ro - pb)
		var bc := rd.dot(oc)
		var cc := oc.dot(oc) - r * r
		var dc := bc * bc - cc
		if dc >= 0.0:
			var tc := -bc - sqrt(dc)
			if tc >= 0.0 and tc <= max_t:
				return tc
		return -1.0

	# Ray parallel to capsule axis: check both hemispherical caps directly.
	var best := -1.0
	for cap in [pa, pb]:
		var oc := ro - (cap as Vector3)
		var bc := rd.dot(oc)
		var cc := oc.dot(oc) - r * r
		var dc := bc * bc - cc
		if dc >= 0.0:
			var tc := -bc - sqrt(dc)
			if tc >= 0.0 and tc <= max_t and (best < 0.0 or tc < best):
				best = tc
	return best


static func capsule_normal(pt: Vector3, pa: Vector3, pb: Vector3) -> Vector3:
	var ba := pb - pa
	var baba := ba.dot(ba)
	var h := clampf((pt - pa).dot(ba) / baba, 0.0, 1.0) if baba > 0.000001 else 0.0
	var n := pt - (pa + ba * h)
	var len_sq := n.length_squared()
	return n / sqrt(len_sq) if len_sq > 0.0000001 else Vector3.UP


## Intersect a world-space ray with all 16 CS2 capsules of a fighter.
## Returns empty Dictionary on miss, or {t, position, normal, hitgroup, bone} on hit.
static func intersect_world_ray(origin: Vector3, dir: Vector3, max_dist: float,
		fighter_pos: Vector3, yaw: float, pitch: float, stance: float, fighter_weapon: int) -> Dictionary:
	var h := lerpf(STAND_H, DUCK_H, clampf(stance, 0.0, 1.0))
	# Fast broadphase bounding sphere around fighter center (rejects 99% of misses in ~5 ops).
	var center := fighter_pos + Vector3(0.0, h * 0.5, 0.0)
	var oc := origin - center
	var b_bp := oc.dot(dir)
	var r_bp := h * 0.54 + 0.35
	var c_bp := oc.dot(oc) - r_bp * r_bp
	if c_bp > 0.0:
		if b_bp > 0.0:
			return {}
		var disc_bp := b_bp * b_bp - c_bp
		if disc_bp < 0.0:
			return {}
		var t_bp := -b_bp - sqrt(disc_bp)
		if t_bp > max_dist:
			return {}

	# Transform ray into character local space (inverse yaw around fighter_pos).
	var inv_rot := Basis(Vector3.UP, -yaw)
	var ro := inv_rot * (origin - fighter_pos)
	var rd := (inv_rot * dir).normalized()

	var pose := compute_pose(stance, pitch, visual_weapon_slot(fighter_weapon))
	var caps := capsules(pose)

	var best_prio := 0
	var best_t := max_dist + 1.0
	var best_cap: Dictionary = {}

	for cap in caps:
		var t := ray_capsule_t(ro, rd, cap["a"], cap["b"], cap["r"], max_dist)
		if t < 0.0:
			continue
		var prio: int = cap["prio"]
		# CS2 intra-player hit priority: Head(3) > Torso(2) > Limbs(1); within same tier, closest entry wins.
		if prio > best_prio or (prio == best_prio and t < best_t):
			best_prio = prio
			best_t = t
			best_cap = cap

	if best_cap.is_empty():
		return {}

	var local_pt := ro + rd * best_t
	var local_n := capsule_normal(local_pt, best_cap["a"], best_cap["b"])
	var fwd_rot := Basis(Vector3.UP, yaw)
	return {
		"t": best_t,
		"position": fighter_pos + fwd_rot * local_pt,
		"normal": (fwd_rot * local_n).normalized(),
		"hitgroup": int(best_cap["hitgroup"]),
		"bone": String(best_cap["name"]),
	}


## Ray vs axis-aligned standing/crouching movement hull (used for CS2 forgiving knife traces).
static func intersect_world_hull(origin: Vector3, dir: Vector3, max_dist: float,
		fighter_pos: Vector3, stance: float, hit_from_inside: bool = true) -> Dictionary:
	var h := lerpf(STAND_H, DUCK_H, clampf(stance, 0.0, 1.0))
	var half_w := 16.0 * U
	var bmin := fighter_pos + Vector3(-half_w, 0.0, -half_w)
	var bmax := fighter_pos + Vector3(half_w, h, half_w)
	var tmin := 0.0
	var tmax := max_dist
	var hit_axis := 0
	var hit_sign := 1.0
	for axis in 3:
		var o := origin[axis]
		var d := dir[axis]
		if absf(d) < 0.000001:
			if o < bmin[axis] or o > bmax[axis]:
				return {}
		else:
			var inv_d := 1.0 / d
			var t1 := (bmin[axis] - o) * inv_d
			var t2 := (bmax[axis] - o) * inv_d
			var sgn := -1.0
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
				sgn = 1.0
			if t1 > tmin:
				tmin = t1
				hit_axis = axis
				hit_sign = sgn
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return {}
	if tmin == 0.0 and not hit_from_inside:
		return {}
	var n := Vector3.ZERO
	n[hit_axis] = hit_sign
	return {
		"t": tmin,
		"position": origin + dir * tmin,
		"normal": n if tmin > 0.0 else -dir,
	}


## Build a debug translucent wireframe/capsule mesh visualizing all 16 CS2 hitboxes (QA tool only).
static func build_debug_overlay(pose: Dictionary) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var colors := {
		HIT_HEAD: Color(1.0, 0.22, 0.22, 0.95),
		HIT_BODY: Color(0.25, 0.95, 0.35, 0.90),
		HIT_STOMACH: Color(1.0, 0.85, 0.15, 0.90),
		HIT_LEG: Color(0.30, 0.72, 1.0, 0.90),
	}
	for cap in capsules(pose):
		var pa: Vector3 = cap["a"]
		var pb: Vector3 = cap["b"]
		var r: float = cap["r"]
		var col: Color = colors[int(cap["hitgroup"])]
		var axis := pb - pa
		var length := axis.length()
		var up := axis / length if length > 0.0001 else Vector3.UP
		var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var x_ax := up.cross(ref).normalized()
		var z_ax := up.cross(x_ax).normalized()
		var segs := 16
		# Draw 2 end rings + 4 meridian lines + 2 hemispherical arches on each cap.
		for center in [pa, pb]:
			for i in segs:
				var a0 := TAU * float(i) / float(segs)
				var a1 := TAU * float(i + 1) / float(segs)
				st.set_color(col)
				st.add_vertex((center as Vector3) + (x_ax * cos(a0) + z_ax * sin(a0)) * r)
				st.set_color(col)
				st.add_vertex((center as Vector3) + (x_ax * cos(a1) + z_ax * sin(a1)) * r)
		for k in 4:
			var ang := PI * 0.5 * float(k)
			var rad_dir := x_ax * cos(ang) + z_ax * sin(ang)
			st.set_color(col)
			st.add_vertex(pa + rad_dir * r)
			st.set_color(col)
			st.add_vertex(pb + rad_dir * r)
		for plane_dir: Vector3 in [x_ax, z_ax]:
			for cap_idx in 2:
				var c: Vector3 = pa if cap_idx == 0 else pb
				var pole: Vector3 = -up if cap_idx == 0 else up
				var arc_segs := 8
				for i in arc_segs:
					var t0 := PI * float(i) / float(arc_segs)
					var t1 := PI * float(i + 1) / float(arc_segs)
					var p0: Vector3 = c + (plane_dir * cos(t0) + pole * sin(t0)) * r
					var p1: Vector3 = c + (plane_dir * cos(t1) + pole * sin(t1)) * r
					st.set_color(col)
					st.add_vertex(p0)
					st.set_color(col)
					st.add_vertex(p1)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst
