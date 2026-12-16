class_name VmAvatar
extends Node3D

## CS2-proportioned 3rd-person default agent models (CT: SAS, T: Phoenix Connexion).
## All joints are driven by Cs2Hitbox.compute_pose() so visual anatomy stays
## millimeter-aligned with the 16 CS2 skeletal hitbox capsules while keeping the
## same ultra-lean single-surface-per-segment draw-call budget.

const U := Cs2Hitbox.U
const FACTION_T := 0
const FACTION_CT := 1
enum { PISTOL, RIFLE, KNIFE, AWP, M4A1S }

const THIGH := Cs2Hitbox.THIGH_LEN
const SHIN := Cs2Hitbox.SHIN_LEN
const UPPER_ARM := Cs2Hitbox.UPPER_ARM_LEN
const FOREARM := Cs2Hitbox.FOREARM_LEN

# CS2 Default CT (SAS) palette: dark navy-slate BDU, charcoal plate carrier, black S10 gas mask.
const CT_BDU := Color("#2e4459")
const CT_BDU_DARK := Color("#243648")
const CT_VEST := Color("#22272e")
const CT_POUCH := Color("#2d343d")
const CT_STRAPS := Color("#1a1e24")
const CT_HOOD := Color("#232a33")
const CT_MASK := Color("#191d22")
const CT_MASK_METAL := Color("#3d4650")
const CT_LENS := Color("#23313d")
const CT_PAD := Color("#1e232a")
const CT_BOOT := Color("#191c20")
const CT_SOLE := Color("#121417")
const CT_GLOVE := Color("#242930")

# CS2 Default T (Phoenix Connexion) palette: black knit balaclava, field olive jacket,
# charcoal-brown chest rig with coyote/tan pouches, earth-khaki cargo trousers, work boots.
const T_BALACLAVA := Color("#202226")
const T_BALA_RIB := Color("#2c2f35")
const T_SKIN := Color("#c89b79")
const T_EYE_RECESS := Color("#2a201c")
const T_JACKET := Color("#5b6147")
const T_JACKET_DARK := Color("#494f39")
const T_COLLAR := Color("#666b50")
const T_VEST := Color("#2b2723")
const T_POUCH := Color("#6b563f")
const T_STRAP := Color("#3a322a")
const T_BELT := Color("#3f3124")
const T_BUCKLE := Color("#7d6e54")
const T_PANTS := Color("#6c614e")
const T_PANTS_POCKET := Color("#5a5141")
const T_KNEE := Color("#3b352d")
const T_BOOT := Color("#342921")
const T_SOLE := Color("#1b1714")
const T_GLOVE := Color("#2e2823")

const GLASS := "glass"
const RUBBER := Color("#1c2025")
const EDGE := Color("#8c969a")

var _materials := VmGeo.mats()
var _faction: int = FACTION_CT
var _head := Node3D.new()
var _collar: MeshInstance3D
var _body: MeshInstance3D
var _aim := Node3D.new()
var _weapons: Array[MeshInstance3D] = []
var _m4_silencer: MeshInstance3D
var _thighs: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _sleeves: Array[MeshInstance3D] = []
var _forearms: Array[MeshInstance3D] = []
var _hands: Array[MeshInstance3D] = []
var _stance := -1.0
var _pitch_cached := 999.0
var _weapon := -1
var _swing: Tween
var _swing_angle := 0.0
var _pitch_source: Callable
var _heights: Vector2


func _init(team := Color("#67b4c2"), heights := Vector2(72, 54) * 0.0254,
		pitch_source := Callable(), faction: int = -1) -> void:
	name = "Avatar"
	_heights = heights
	_pitch_source = pitch_source
	if faction == FACTION_T or faction == FACTION_CT:
		_faction = faction
	else:
		# Warm team hue (T / Team A) -> CS2 Default Phoenix; Cool hue (CT / Team B) -> CS2 Default SAS.
		_faction = FACTION_T if team.r >= team.b else FACTION_CT
	set_physics_process(_pitch_source.is_valid())
	_head.name = "Head"
	add_child(_head)
	_aim.name = "Aim"
	add_child(_aim)
	_setup_materials()
	_build_head()
	_build_body()
	_build_limbs()
	_build_weapons()
	sync_pose(0.0, 0.0, 0.0, RIFLE)


func faction_id() -> int:
	return _faction


func _physics_process(_delta: float) -> void:
	if _pitch_source.is_valid():
		var p := float(_pitch_source.call())
		if absf(p - _pitch_cached) > 0.001:
			_apply_pitch(p)


func _setup_materials() -> void:
	# Subtle CS2 "Boost Player Contrast" rim lift keeps dark SAS / Phoenix silhouettes
	# crisp inside shadowed corridors (D/01 & B Tunnels) without washing out Dust2 sunlight.
	var matte := _materials[VmGeo.MATTE] as StandardMaterial3D
	matte.roughness = 0.86
	matte.metallic = 0.04
	matte.rim_enabled = true
	matte.rim = 0.42
	matte.rim_tint = 0.35
	matte.emission_enabled = true
	matte.emission = Color("#20282e") if _faction == FACTION_CT else Color("#24221d")
	matte.emission_energy_multiplier = 0.14

	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.albedo_color = Color.WHITE
	glass.roughness = 0.16
	glass.metallic = 0.38
	glass.metallic_specular = 0.85
	glass.rim_enabled = true
	glass.rim = 0.55
	glass.rim_tint = 0.25
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[GLASS] = glass


func _mesh(parent: Node3D, label: String, parts: Dictionary) -> MeshInstance3D:
	var mesh := VmGeo.merge(parts, _materials)
	mesh.name = label
	parent.add_child(mesh)
	return mesh


## Cross sections ascend in Y; section.y is the offset toward the front (-Z).
func _rings(parts: Dictionary, colour: Color, sections: Array[Vector4],
		center := Vector3.ZERO, power := 0.88, sides := 12, rot := Vector3(-PI * 0.5, 0.0, 0.0)) -> void:
	VmGeo.loft(parts, VmGeo.MATTE, colour, sections, center, rot, sides, power)


func _pad(parts: Dictionary, colour: Color, size: Vector3, at: Vector3,
		tilt := Vector3.ZERO, finish := VmGeo.MATTE) -> void:
	VmGeo.bevel(parts, finish, colour, size, at, tilt, minf(size.x, size.y) * 0.22)


func _build_head() -> void:
	# Head origin is Cs2Hitbox head_pivot (y = height - 6.0 u).
	# Cranium crown sits cleanly at y = +6.0 u (+0.1524 m -> exact 72 u / 54 u hull top!),
	# jaw/chin sits at y = -4.6 u (-0.1168 m -> exact CS2 head_0 capsule bottom!).
	var shell := {}
	var top_y := 6.0 * U   # +0.1524 m (exact crown)
	var bot_y := -4.6 * U  # -0.1168 m (chin)

	if _faction == FACTION_CT:
		# --- CS2 DEFAULT CT (SAS): Dark balaclava hood + tactical headset + S10 rubber gas mask + left filter canister ---
		# Fuller, realistic human-head + hood cranium silhouette matching R_HEAD = 4.6 u cleanly.
		_rings(shell, CT_HOOD, [
			Vector4(bot_y, 0.012, 0.064, 0.074),
			Vector4(-0.084, 0.014, 0.086, 0.100),
			Vector4(-0.028, 0.008, 0.102, 0.114),
			Vector4(0.032, 0.002, 0.108, 0.118),
			Vector4(0.088, -0.004, 0.104, 0.113),
			Vector4(0.128, -0.008, 0.084, 0.094),
			Vector4(top_y, -0.008, 0.044, 0.052),
		], Vector3.ZERO, 0.94, 14)

		# Subtle hood crown fold + dual low-profile tactical comms earcups & over-head strap!
		_rings(shell, CT_STRAPS, [
			Vector4(0.044, -0.002, 0.110, 0.119),
			Vector4(0.064, -0.002, 0.109, 0.117),
		], Vector3.ZERO, 0.92, 14)
		for side: float in [-1.0, 1.0]:
			_pad(shell, CT_MASK, Vector3(0.032, 0.072, 0.068), Vector3(side * 0.102, 0.006, 0.008), Vector3(0.0, 0.0, side * 0.08))
			_pad(shell, CT_MASK_METAL, Vector3(0.014, 0.036, 0.036), Vector3(side * 0.114, 0.006, 0.008))

		# S10 black rubber respirator facepiece + sculpted fierce brow hood overhang.
		_pad(shell, CT_HOOD.darkened(0.12), Vector3(0.168, 0.036, 0.052), Vector3(0.0, 0.044, -0.092), Vector3(0.16, 0.0, 0.0))
		_pad(shell, CT_MASK, Vector3(0.158, 0.094, 0.052), Vector3(0.0, -0.008, -0.096), Vector3(0.08, 0.0, 0.0))
		# Tapered central triangular snout / voice emitter.
		VmGeo.cyl(shell, VmGeo.MATTE, CT_MASK, 0.038, 0.058, Vector3(0.0, -0.064, -0.120), Vector3(PI * 0.5 + 0.28, 0.0, 0.0), 10, 0.026)
		VmGeo.cyl(shell, VmGeo.MATTE, CT_MASK_METAL, 0.024, 0.014, Vector3(0.0, -0.070, -0.146), Vector3(PI * 0.5 + 0.28, 0.0, 0.0), 10, 0.022)
		# Lower chin exhale valve housing.
		_pad(shell, CT_MASK, Vector3(0.046, 0.038, 0.042), Vector3(0.0, -0.094, -0.106), Vector3(0.32, 0.0, 0.0))

		# Iconic S10 smoke-tinted eyepieces tucked cleanly under the rubber brow ridge (fierce, realistic SAS look!).
		for side: float in [-1.0, 1.0]:
			var lens_pos := Vector3(side * 0.044, 0.008, -0.113)
			var lens_rot := Vector3(PI * 0.5 + 0.08, -side * 0.24, side * 0.08)
			VmGeo.cyl(shell, VmGeo.MATTE, CT_STRAPS, 0.030, 0.018, lens_pos, lens_rot, 12, 0.028)
			VmGeo.cyl(shell, GLASS, CT_LENS, 0.024, 0.010, lens_pos + Vector3(side * 0.002, 0.0, -0.008), lens_rot, 12, 0.023)
			# Upper brow rim cutting slightly across top of eyepiece for tactical squint silhouette.
			_pad(shell, CT_MASK, Vector3(0.062, 0.016, 0.022), Vector3(side * 0.045, 0.032, -0.114), Vector3(0.10, -side * 0.24, -side * 0.14))
			# Side cheek rubber harness straps wrapping back toward hood.
			_pad(shell, CT_STRAPS, Vector3(0.026, 0.022, 0.098), Vector3(side * 0.094, -0.024, -0.046), Vector3(0.0, -side * 0.12, 0.0))

		# Iconic PROTRUDING CIRCULAR LEFT-CHEEK FILTER CANISTER tucked naturally to left jaw.
		var can_rot := Vector3(PI * 0.5 + 0.26, 0.62, 0.0)
		VmGeo.cyl(shell, VmGeo.MATTE, CT_MASK, 0.038, 0.052, Vector3(-0.074, -0.064, -0.114), can_rot, 12, 0.037)
		VmGeo.cyl(shell, VmGeo.MATTE, CT_MASK_METAL, 0.040, 0.010, Vector3(-0.088, -0.072, -0.132), can_rot, 12, 0.039)
		VmGeo.cyl(shell, VmGeo.MATTE, CT_MASK, 0.020, 0.018, Vector3(0.066, -0.064, -0.106), Vector3(PI * 0.5 + 0.2, -0.5, 0.0), 10)
	else:
		# --- CS2 DEFAULT T (PHOENIX CONNEXION): Iconic black knit balaclava ski mask with realistic skin eye cutout ---
		_rings(shell, T_BALACLAVA, [
			Vector4(bot_y, 0.014, 0.062, 0.072),
			Vector4(-0.082, 0.016, 0.084, 0.098),
			Vector4(-0.026, 0.010, 0.100, 0.112),
			Vector4(0.032, 0.004, 0.106, 0.116),
			Vector4(0.088, -0.003, 0.102, 0.112),
			Vector4(0.128, -0.008, 0.082, 0.092),
			Vector4(top_y, -0.008, 0.044, 0.052),
		], Vector3.ZERO, 0.94, 14)

		# Sculpted knit brow ridge, cheek frames, and nose/mouth fabric contours.
		_pad(shell, T_BALA_RIB, Vector3(0.134, 0.020, 0.028), Vector3(0.0, 0.036, -0.101), Vector3(0.12, 0.0, 0.0))
		_pad(shell, T_BALA_RIB, Vector3(0.130, 0.018, 0.026), Vector3(0.0, -0.014, -0.102), Vector3(-0.08, 0.0, 0.0))
		_pad(shell, T_BALA_RIB, Vector3(0.048, 0.046, 0.030), Vector3(0.0, -0.048, -0.101), Vector3(-0.14, 0.0, 0.0))

		# Natural warm skin-toned eye cutout framed smoothly inside the black knit opening.
		_pad(shell, T_SKIN.darkened(0.06), Vector3(0.106, 0.032, 0.024), Vector3(0.0, 0.010, -0.103))
		_pad(shell, T_SKIN.darkened(0.22), Vector3(0.102, 0.012, 0.018), Vector3(0.0, 0.021, -0.106))
		_pad(shell, T_SKIN.darkened(0.10), Vector3(0.018, 0.026, 0.020), Vector3(0.0, 0.006, -0.109))
		for side: float in [-1.0, 1.0]:
			_pad(shell, T_EYE_RECESS, Vector3(0.032, 0.012, 0.014), Vector3(side * 0.031, 0.011, -0.111), Vector3(0.0, -side * 0.16, -side * 0.06))
			_pad(shell, T_BALACLAVA, Vector3(0.040, 0.010, 0.016), Vector3(side * 0.032, 0.024, -0.111), Vector3(0.0, -side * 0.16, -side * 0.14))

	_mesh(_head, "Shell", shell)

	# Deep-seated balaclava/hood neck & collar base flaring cleanly into the upper chest (ZERO neck gap in stand or crouch!).
	var neck := {}
	var col_neck := CT_HOOD if _faction == FACTION_CT else T_BALACLAVA
	_rings(neck, col_neck, [
		Vector4(-0.258, 0.002, 0.124, 0.102),
		Vector4(-0.205, 0.004, 0.098, 0.086),
		Vector4(-0.148, 0.008, 0.076, 0.072),
		Vector4(-0.098, 0.012, 0.068, 0.066),
	], Vector3.ZERO, 0.94, 12)
	_collar = _mesh(_head, "Collar", neck)


func _build_body() -> void:
	# Body origin is Cs2Hitbox pelvis (y = 35.0 u stand / 23.2 u crouch).
	var vest := {}
	if _faction == FACTION_CT:
		# --- CS2 DEFAULT CT (SAS): Navy-slate athletic torso + charcoal plate carrier, 3 rifle mag pouches, radio & rear pack ---
		_rings(vest, CT_BDU, [
			Vector4(-0.095, 0.004, 0.148, 0.110),
			Vector4(0.000, 0.002, 0.172, 0.122),
			Vector4(0.145, 0.004, 0.162, 0.116),
			Vector4(0.320, 0.010, 0.204, 0.128),
			Vector4(0.475, 0.014, 0.228, 0.124),
			Vector4(0.542, 0.014, 0.184, 0.108),
			Vector4(0.588, 0.012, 0.114, 0.094),
		], Vector3.ZERO, 0.86, 14)

		# Heavy charcoal-black tactical plate carrier / vest torso wrap.
		_rings(vest, CT_VEST, [
			Vector4(0.105, 0.004, 0.176, 0.134),
			Vector4(0.180, 0.008, 0.192, 0.144),
			Vector4(0.405, 0.014, 0.206, 0.144),
			Vector4(0.505, 0.016, 0.178, 0.122),
		], Vector3.ZERO, 0.80, 12)

		# Contoured front & back ballistic SAPI armor plates.
		_pad(vest, CT_VEST.lightened(0.06), Vector3(0.248, 0.270, 0.044), Vector3(0.0, 0.345, -0.144), Vector3(-0.06, 0.0, 0.0))
		_pad(vest, CT_VEST.lightened(0.04), Vector3(0.256, 0.290, 0.052), Vector3(0.0, 0.340, 0.138), Vector3(-0.08, 0.0, 0.0))
		# Compact tight rear assault/hydration carrier pack (authentic SAS silhouette).
		_pad(vest, CT_POUCH, Vector3(0.214, 0.260, 0.072), Vector3(0.0, 0.320, 0.184), Vector3(-0.06, 0.0, 0.0))
		_pad(vest, CT_STRAPS, Vector3(0.188, 0.022, 0.076), Vector3(0.0, 0.370, 0.186))
		_pad(vest, CT_STRAPS, Vector3(0.188, 0.022, 0.076), Vector3(0.0, 0.260, 0.186))

		# Upper chest admin/radio pouch + shoulder comms mic & short whip antenna.
		_pad(vest, CT_POUCH, Vector3(0.158, 0.084, 0.034), Vector3(0.0, 0.408, -0.168), Vector3(-0.06, 0.0, 0.0))
		_pad(vest, CT_STRAPS, Vector3(0.044, 0.080, 0.036), Vector3(-0.120, 0.430, -0.150), Vector3(-0.08, 0.15, 0.0))
		VmGeo.cyl(vest, VmGeo.MATTE, CT_STRAPS, 0.005, 0.115, Vector3(-0.130, 0.518, -0.138), Vector3(-0.12, 0.0, 0.08), 6)

		# Triple vertical STANAG/M4 rifle magazine pouches across lower front abdomen.
		for mx: float in [-0.088, 0.0, 0.088]:
			_pad(vest, CT_POUCH, Vector3(0.072, 0.128, 0.048), Vector3(mx, 0.210, -0.166))
			_pad(vest, CT_STRAPS, Vector3(0.064, 0.026, 0.052), Vector3(mx, 0.258, -0.167))

		# Shoulder armor straps & steel buckle clips.
		for side: float in [-1.0, 1.0]:
			_pad(vest, CT_STRAPS, Vector3(0.060, 0.032, 0.154), Vector3(side * 0.142, 0.532, 0.004), Vector3(0.06, 0.0, -side * 0.22))
			_pad(vest, CT_MASK_METAL, Vector3(0.040, 0.032, 0.020), Vector3(side * 0.130, 0.468, -0.130), Vector3(-0.14, 0.0, -side * 0.10))
			_pad(vest, CT_POUCH, Vector3(0.048, 0.102, 0.094), Vector3(side * 0.186, 0.076, -0.008))

		# Tactical duty belt + buckle.
		_rings(vest, CT_STRAPS, [
			Vector4(0.030, 0.002, 0.180, 0.134),
			Vector4(0.088, 0.002, 0.180, 0.134),
		], Vector3.ZERO, 0.84, 12)
		_pad(vest, CT_MASK_METAL, Vector3(0.066, 0.044, 0.022), Vector3(0.0, 0.059, -0.140))
	else:
		# --- CS2 DEFAULT T (PHOENIX CONNEXION): Earth-khaki pants pelvis + field olive jacket + charcoal-brown chest rig ---
		# Lower pelvis/hips in MATCHING T_PANTS color below the belt (clean trousers transition, zero green crotch!).
		_rings(vest, T_PANTS, [
			Vector4(-0.098, 0.004, 0.150, 0.112),
			Vector4(0.000, 0.002, 0.174, 0.124),
			Vector4(0.056, 0.002, 0.176, 0.126),
		], Vector3.ZERO, 0.86, 14)

		# Upper torso in rugged field-olive utility jacket starting at the waist belt!
		_rings(vest, T_JACKET, [
			Vector4(0.052, 0.003, 0.174, 0.124),
			Vector4(0.145, 0.004, 0.166, 0.120),
			Vector4(0.320, 0.010, 0.206, 0.130),
			Vector4(0.475, 0.014, 0.228, 0.124),
			Vector4(0.542, 0.014, 0.184, 0.108),
			Vector4(0.588, 0.012, 0.116, 0.096),
		], Vector3.ZERO, 0.86, 14)

		# Upturned field jacket collar wrapping seamlessly around the black balaclava neck!
		_rings(vest, T_COLLAR, [
			Vector4(0.548, 0.012, 0.124, 0.102),
			Vector4(0.598, 0.012, 0.108, 0.092),
		], Vector3.ZERO, 0.90, 12)

		# Dark charcoal-brown Kevlar tactical chest rig (leaves olive shoulders & sleeves clearly readable!).
		_rings(vest, T_VEST, [
			Vector4(0.108, 0.006, 0.176, 0.136),
			Vector4(0.185, 0.010, 0.190, 0.142),
			Vector4(0.395, 0.014, 0.194, 0.140),
			Vector4(0.475, 0.016, 0.164, 0.120),
		], Vector3.ZERO, 0.80, 12)

		# Front Kevlar panel & rear canvas rig.
		_pad(vest, T_VEST.lightened(0.05), Vector3(0.234, 0.250, 0.042), Vector3(0.0, 0.330, -0.142), Vector3(-0.06, 0.0, 0.0))
		_pad(vest, T_VEST.lightened(0.04), Vector3(0.242, 0.270, 0.052), Vector3(0.0, 0.325, 0.136), Vector3(-0.08, 0.0, 0.0))
		_pad(vest, T_STRAP, Vector3(0.196, 0.215, 0.058), Vector3(0.0, 0.310, 0.174), Vector3(-0.06, 0.0, 0.0))

		# Iconic weathered coyote-tan AK magazine pouches across lower front & upper utility pocket.
		for mx: float in [-0.086, 0.0, 0.086]:
			_pad(vest, T_POUCH, Vector3(0.072, 0.132, 0.050), Vector3(mx, 0.205, -0.164))
			_pad(vest, T_STRAP, Vector3(0.074, 0.036, 0.054), Vector3(mx, 0.252, -0.166))
		_pad(vest, T_POUCH.darkened(0.12), Vector3(0.124, 0.074, 0.034), Vector3(-0.025, 0.400, -0.162), Vector3(-0.06, 0.0, 0.0))

		# Crossed dark webbing shoulder straps & canvas side pouches.
		for side: float in [-1.0, 1.0]:
			_pad(vest, T_STRAP, Vector3(0.054, 0.028, 0.150), Vector3(side * 0.134, 0.526, 0.004), Vector3(0.06, 0.0, -side * 0.22))
			_pad(vest, T_STRAP, Vector3(0.042, 0.180, 0.028), Vector3(side * 0.120, 0.394, -0.146), Vector3(-0.10, 0.0, -side * 0.12))
			_pad(vest, T_POUCH.darkened(0.16), Vector3(0.048, 0.098, 0.092), Vector3(side * 0.186, 0.074, -0.006))

		# Rugged leather utility belt & brass/steel buckle.
		_rings(vest, T_BELT, [
			Vector4(0.028, 0.002, 0.182, 0.136),
			Vector4(0.086, 0.002, 0.182, 0.136),
		], Vector3.ZERO, 0.84, 12)
		_pad(vest, T_BUCKLE, Vector3(0.064, 0.044, 0.022), Vector3(0.0, 0.057, -0.142))

	_body = _mesh(self, "Vest", vest)


func _build_limbs() -> void:
	var is_ct := _faction == FACTION_CT
	var pant_col := CT_BDU if is_ct else T_PANTS
	var pant_pkt := CT_BDU_DARK if is_ct else T_PANTS_POCKET
	var knee_col := CT_PAD if is_ct else T_KNEE
	var sleeve_col := CT_BDU if is_ct else T_JACKET
	var cuff_col := CT_BDU_DARK if is_ct else T_JACKET_DARK
	var glove_col := CT_GLOVE if is_ct else T_GLOVE
	var boot_col := CT_BOOT if is_ct else T_BOOT
	var sole_col := CT_SOLE if is_ct else T_SOLE
	var strap_col := CT_STRAPS if is_ct else T_STRAP

	var pose0 := Cs2Hitbox.compute_pose(0.0, 0.0, RIFLE, _heights)
	var ankles: Array[Vector3] = [pose0["ankle_l"] as Vector3, pose0["ankle_r"] as Vector3]

	var boots := {}
	for side_index in 2:
		var side := -1.0 if side_index == 0 else 1.0
		var suffix := "L" if side_index == 0 else "R"
		var foot_ground: Vector3 = ankles[side_index] * Vector3(1.0, 0.0, 1.0)

		# Sculpted combat boot (heavy lugged sole + rounded toe vamp + laced ankle shaft flat on y = 0.0).
		_rings(boots, sole_col, [
			Vector4(0.000, 0.046, 0.062, 0.124),
			Vector4(0.024, 0.046, 0.063, 0.125),
		], foot_ground, 0.86, 12)
		_rings(boots, boot_col, [
			Vector4(0.024, 0.044, 0.060, 0.120),
			Vector4(0.064, 0.040, 0.057, 0.106),
			Vector4(0.098, 0.012, 0.056, 0.072),
			Vector4(0.158, 0.002, 0.058, 0.062),
		], foot_ground, 0.90, 12)
		# Toe cap reinforcement & boot collar lip.
		_pad(boots, sole_col.lightened(0.06), Vector3(0.094, 0.036, 0.064), foot_ground + Vector3(0.0, 0.042, -0.104))

		# Anatomical tapered thigh (matches R_LEG_UP = 0.114 m).
		var thigh := {}
		_rings(thigh, pant_col, [
			Vector4(-THIGH - 0.022, 0.0, 0.074, 0.076),
			Vector4(-0.290, 0.006, 0.088, 0.095),
			Vector4(-0.130, 0.008, 0.106, 0.110),
			Vector4(0.046, 0.0, 0.100, 0.102),
		], Vector3.ZERO, 0.92, 12)
		if side_index == 1 and is_ct:
			# Iconic SAS right-thigh black drop-leg tactical holster + dual leg straps!
			_pad(thigh, CT_VEST, Vector3(0.042, 0.152, 0.098), Vector3(0.094, -0.185, -0.008))
			_rings(thigh, strap_col, [Vector4(-0.235, 0.004, 0.097, 0.103), Vector4(-0.212, 0.004, 0.099, 0.105)], Vector3.ZERO, 0.92, 12)
			_rings(thigh, strap_col, [Vector4(-0.152, 0.006, 0.107, 0.111), Vector4(-0.130, 0.006, 0.108, 0.112)], Vector3.ZERO, 0.92, 12)
		else:
			# Side BDU/cargo thigh pocket.
			_pad(thigh, pant_pkt, Vector3(0.032, 0.142, 0.106), Vector3(side * 0.092, -0.188, -0.004))
		_thighs.append(_mesh(self, "Thigh" + suffix, thigh))

		# Anatomical tapered shin / bloused calf (matches R_LEG_LO = 0.091 m) + sleek fitted knee pad.
		var shin := {}
		_rings(shin, pant_col, [
			Vector4(-SHIN, 0.0, 0.056, 0.058),
			Vector4(-0.295, 0.0, 0.072, 0.074),
			Vector4(-0.155, -0.006, 0.080, 0.085),
			Vector4(0.036, 0.0, 0.079, 0.081),
		], Vector3.ZERO, 0.92, 12)
		_pad(shin, knee_col, Vector3(0.104, 0.110, 0.034), Vector3(0.0, -0.032, -0.068))
		_rings(shin, strap_col, [Vector4(-0.074, -0.004, 0.082, 0.085), Vector4(-0.054, -0.004, 0.083, 0.086)], Vector3.ZERO, 0.92, 12)
		_shins.append(_mesh(self, "Shin" + suffix, shin))

		# Upper arm sleeve tucked smoothly into the shoulder socket (ZERO floating dome seam!).
		var sleeve := {}
		_rings(sleeve, sleeve_col, [
			Vector4(-UPPER_ARM - 0.015, 0.0, 0.058, 0.060),
			Vector4(-0.175, 0.0, 0.069, 0.073),
			Vector4(-0.072, 0.0, 0.081, 0.084),
			Vector4(0.010, 0.0, 0.074, 0.078),
			Vector4(0.036, 0.0, 0.048, 0.056),
		], Vector3.ZERO, 0.94, 12)
		_pad(sleeve, cuff_col, Vector3(0.024, 0.080, 0.066), Vector3(side * 0.070, -0.118, 0.0))
		_sleeves.append(_mesh(_aim, "Sleeve" + suffix, sleeve))

		# Forearm sleeve (matches R_ARM_LO = 0.071 m) with elbow guard & wrist cuff.
		var forearm := {}
		_rings(forearm, sleeve_col, [
			Vector4(-FOREARM, 0.0, 0.042, 0.042),
			Vector4(-0.160, 0.0, 0.056, 0.058),
			Vector4(-0.062, 0.0, 0.066, 0.068),
			Vector4(0.022, 0.0, 0.058, 0.060),
		], Vector3.ZERO, 0.92, 12)
		_pad(forearm, knee_col, Vector3(0.072, 0.082, 0.036), Vector3(0.0, -0.024, 0.052))
		_rings(forearm, strap_col, [Vector4(-0.248, 0.0, 0.048, 0.048), Vector4(-0.214, 0.0, 0.052, 0.052)], Vector3.ZERO, 0.92, 12)
		_forearms.append(_mesh(_aim, "Forearm" + suffix, forearm))

		# Tactical gloved hand.
		var hand := {}
		_pad(hand, glove_col, Vector3(0.078, 0.082, 0.098), Vector3.ZERO, Vector3(-0.12, 0.0, side * 0.08))
		_pad(hand, strap_col if is_ct else T_SKIN.darkened(0.15), Vector3(0.020, 0.056, 0.072), Vector3(side * 0.036, 0.006, -0.006))
		_hands.append(_mesh(_aim, "Hand" + suffix, hand))

	_mesh(self, "Boots", boots)


func _build_weapons() -> void:
	# Third-person silhouettes anchored cleanly in the holding right hand.
	var pistol := {}
	_pad(pistol, RUBBER, Vector3(0.042, 0.126, 0.070), Vector3(0, 0.0, 0.004), Vector3(-0.17, 0, 0))
	_pad(pistol, VmWeapons.STEEL, Vector3(0.048, 0.044, 0.220), Vector3(0, 0.064, -0.058))
	_pad(pistol, RUBBER, Vector3(0.040, 0.028, 0.150), Vector3(0, 0.032, -0.056))
	_pad(pistol, Color("#202429"), Vector3(0.032, 0.032, 0.165), Vector3(0, 0.062, -0.240)) # USP-S silencer!
	_weapons.append(_mesh(_aim, "Pistol", pistol))

	var rifle := {}
	_pad(rifle, Color("#24282c"), Vector3(0.054, 0.070, 0.276), Vector3(0, 0.070, -0.045))
	_pad(rifle, Color("#704c2f"), Vector3(0.050, 0.076, 0.210), Vector3(0, 0.046, 0.176), Vector3(-0.096, 0, 0))
	_pad(rifle, Color("#5b3e26"), Vector3(0.048, 0.118, 0.056), Vector3(0, 0.0, 0.0), Vector3(-0.20, 0, 0))
	_pad(rifle, Color("#7c5534"), Vector3(0.058, 0.064, 0.188), Vector3(0, 0.064, -0.233))
	_pad(rifle, VmWeapons.STEEL, Vector3(0.028, 0.030, 0.250), Vector3(0, 0.072, -0.415))
	_pad(rifle, Color("#24282c"), Vector3(0.034, 0.080, 0.024), Vector3(0, 0.095, -0.460))
	_pad(rifle, Color("#3a3e42"), Vector3(0.044, 0.126, 0.074), Vector3(0, -0.020, -0.090), Vector3(0.16, 0, 0))
	_pad(rifle, Color("#3a3e42"), Vector3(0.044, 0.088, 0.072), Vector3(0, -0.110, -0.122), Vector3(0.48, 0, 0))
	_weapons.append(_mesh(_aim, "Rifle", rifle))

	var knife := {}
	_pad(knife, RUBBER, Vector3(0.034, 0.042, 0.136), Vector3(0, 0, -0.01), Vector3(0.23, 0, 0))
	VmGeo.torus(knife, VmGeo.MATTE, EDGE, 0.026, 0.007, Vector3(0, -0.010, 0.070), Vector3(0, 0, PI * 0.5), 14, 8)
	VmGeo.extrude_z(knife, VmGeo.MATTE, Color("#9bb0b8"), PackedVector2Array([
		Vector2(0.0, -0.016), Vector2(0.048, -0.026), Vector2(0.095, -0.048),
		Vector2(0.132, -0.082), Vector2(0.158, -0.128), Vector2(0.156, -0.074),
		Vector2(0.130, -0.028), Vector2(0.082, 0.010), Vector2(0.0, 0.024)]), 0.012, Vector3(0, 0.016, -0.068), Vector3(0, PI * 0.5, 0))
	_weapons.append(_mesh(_aim, "Knife", knife))

	var awp := {}
	_pad(awp, Color("#465a3c"), Vector3(0.054, 0.070, 0.458), Vector3(0, 0.062, -0.080))
	_pad(awp, Color("#3a4b32"), Vector3(0.048, 0.076, 0.228), Vector3(0, 0.042, 0.194), Vector3(-0.07, 0, 0))
	_pad(awp, RUBBER, Vector3(0.048, 0.116, 0.056), Vector3(0, 0.0, 0.0), Vector3(-0.20, 0, 0))
	_pad(awp, VmWeapons.STEEL_DARK, Vector3(0.026, 0.028, 0.420), Vector3(0, 0.076, -0.490))
	_pad(awp, VmWeapons.STEEL, Vector3(0.036, 0.032, 0.066), Vector3(0, 0.076, -0.710))
	_pad(awp, RUBBER, Vector3(0.040, 0.040, 0.288), Vector3(0, 0.126, -0.055))
	_pad(awp, Color("#3a3e42"), Vector3(0.042, 0.092, 0.080), Vector3(0, -0.012, -0.105))
	_weapons.append(_mesh(_aim, "Awp", awp))

	var m4 := {}
	var m4_body := Color("#262d33")
	var m4_poly := Color("#1c2126")
	_pad(m4, m4_body, Vector3(0.052, 0.068, 0.272), Vector3(0, 0.066, -0.040))
	_pad(m4, m4_body, Vector3(0.028, 0.036, 0.192), Vector3(0, 0.116, -0.032))
	_pad(m4, m4_poly, Vector3(0.046, 0.086, 0.202), Vector3(0, 0.050, 0.188), Vector3(-0.04, 0, 0))
	_pad(m4, RUBBER, Vector3(0.046, 0.116, 0.054), Vector3(0, 0.0, 0.0), Vector3(-0.22, 0, 0))
	_pad(m4, m4_poly, Vector3(0.052, 0.054, 0.198), Vector3(0, 0.064, -0.255))
	_pad(m4, VmWeapons.STEEL_DARK, Vector3(0.022, 0.024, 0.188), Vector3(0, 0.070, -0.435))
	_pad(m4, VmWeapons.STEEL_DARK, Vector3(0.028, 0.080, 0.032), Vector3(0, 0.098, -0.390))
	_pad(m4, VmWeapons.STEEL, Vector3(0.036, 0.128, 0.064), Vector3(0, -0.032, -0.078))
	var m4_mesh := _mesh(_aim, "M4", m4)
	var m4_sil := {}
	_pad(m4_sil, Color("#20252a"), Vector3(0.036, 0.036, 0.232), Vector3(0, 0.070, -0.628))
	_m4_silencer = _mesh(m4_mesh, "Silencer", m4_sil)
	_weapons.append(m4_mesh)


func _link(node: Node3D, start: Vector3, end: Vector3) -> void:
	node.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, (end - start).normalized())), start)


func _apply_pitch(pitch: float) -> void:
	_pitch_cached = pitch
	_aim.rotation.x = clampf(pitch, -0.65, 0.65)
	_head.rotation.x = clampf(pitch * 0.45, -0.35, 0.35)


func sync_pose(yaw: float, pitch: float, stance: float, weapon: int, m4_silenced: bool = true) -> void:
	rotation.y = yaw
	var visual_weapon := Cs2Hitbox.visual_weapon_slot(weapon)
	var weapon_changed := _weapon != visual_weapon
	var stance_changed := not is_equal_approx(_stance, stance)
	if weapon_changed:
		_weapon = visual_weapon
		if _swing:
			_swing.kill()
			_swing = null
		_swing_angle = 0.0
		for i in _weapons.size():
			_weapons[i].visible = i == visual_weapon
	if stance_changed or weapon_changed:
		_stance = stance
		var pose := Cs2Hitbox.compute_pose(stance, pitch, visual_weapon, _heights, _swing_angle)
		_head.position = pose["head_pivot"]
		# Collar stays deep-seated in the chest in both standing and crouching (zero gap standing, zero clip crouching).
		_collar.position.y = lerpf(0.0, 0.020, clampf(stance, 0.0, 1.0))
		_body.position = pose["pelvis"]
		_body.basis = pose["torso_basis"]
		_aim.position = pose["aim_pivot"]
		_link(_thighs[0], pose["hip_l"], pose["knee_l"])
		_link(_thighs[1], pose["hip_r"], pose["knee_r"])
		_link(_shins[0], pose["knee_l"], pose["ankle_l"])
		_link(_shins[1], pose["knee_r"], pose["ankle_r"])
		_apply_grip_from_pose(pose)
	_apply_pitch(pitch)
	if _m4_silencer != null:
		_m4_silencer.visible = m4_silenced


func _apply_grip_from_pose(pose: Dictionary) -> void:
	var right: Vector3 = pose["hand_r_loc"]
	var left: Vector3 = pose["hand_l_loc"]
	var turn: float = pose["weapon_turn"]
	_weapons[_weapon].position = right
	_weapons[_weapon].rotation.y = turn
	_link(_sleeves[0], pose["shoulder_l_loc"], pose["elbow_l_loc"])
	_link(_sleeves[1], pose["shoulder_r_loc"], pose["elbow_r_loc"])
	_link(_forearms[0], pose["elbow_l_loc"], pose["wrist_l_loc"])
	_link(_forearms[1], pose["elbow_r_loc"], pose["wrist_r_loc"])
	_hands[0].position = left
	_hands[0].rotation.y = 0.0
	_hands[1].position = right
	_hands[1].rotation.y = turn


func _pose_grip(swing_angle: float) -> void:
	_swing_angle = swing_angle
	var pose := Cs2Hitbox.compute_pose(_stance, _pitch_cached, _weapon, _heights, swing_angle)
	_apply_grip_from_pose(pose)


func swing_knife() -> void:
	if _weapon != KNIFE:
		return
	if _swing:
		_swing.kill()
	_pose_grip(-0.6)
	_swing = create_tween()
	_swing.tween_method(_pose_grip, -0.6, 0.85, 0.10)
	_swing.tween_method(_pose_grip, 0.85, 0.0, 0.19)
