class_name SpatialAudio
extends RefCounted

## Godot provides positional panning. These buses add directional filtering,
## distance curves and approximate acoustic occlusion on static map geometry.

const BUS_MASTER := &"SFX_Master"
const BUS_DIRECT := &"SFX_Direct"
const BUS_REAR := &"SFX_Rear"
const BUS_ABOVE := &"SFX_Above"
const BUS_BELOW := &"SFX_Below"
const BUS_CORNER := &"SFX_Corner"
const BUS_OCC1 := &"SFX_Occ1"
const BUS_OCC2 := &"SFX_Occ2"
const BUS_REAR_OCC := &"SFX_RearOcc"

const ALL_BUSES: Array[StringName] = [
	BUS_MASTER,
	BUS_DIRECT,
	BUS_REAR,
	BUS_ABOVE,
	BUS_BELOW,
	BUS_CORNER,
	BUS_OCC1,
	BUS_OCC2,
	BUS_REAR_OCC,
]

## unit is the -3 dB distance before the outer fade. db is the close-range trim.
## The player volume is applied AFTER all 3D processing and peak limiting.
const PROFILES := {
	"footstep": {"unit": 4.4, "max": 28.5, "db": 1.5, "cutoff": 12500.0, "pan": 1.62, "occ_scale": 1.00},
	"landing": {"unit": 4.8, "max": 31.0, "db": 0.0, "cutoff": 12000.0, "pan": 1.62, "occ_scale": 1.00},
	"knife": {"unit": 2.6, "max": 16.5, "db": -1.0, "cutoff": 13000.0, "pan": 1.65, "occ_scale": 1.00},
	"mech": {"unit": 2.8, "max": 18.5, "db": -2.0, "cutoff": 13000.0, "pan": 1.65, "occ_scale": 1.00},
	"impact": {"unit": 4.0, "max": 18.0, "db": -1.0, "cutoff": 12500.0, "pan": 1.62, "occ_scale": 1.00},
	"plate": {"unit": 14.0, "max": 50.0, "db": 1.0, "cutoff": 14000.0, "pan": 1.58, "occ_scale": 1.00},
	"pass": {"unit": 1.6, "max": 3.0, "db": 0.0, "cutoff": 14500.0, "pan": 1.52, "occ_scale": 1.00},
	"shot_suppressed": {"unit": 5.2, "max": 35.0, "db": -1.0, "cutoff": 11500.0, "pan": 1.58, "occ_scale": 0.90},
	"shot_rifle": {"unit": 13.5, "max": 90.0, "db": -3.0, "cutoff": 13500.0, "pan": 1.55, "occ_scale": 0.68},
	"shot_awp": {"unit": 21.0, "max": 135.0, "db": -5.0, "cutoff": 13000.0, "pan": 1.52, "occ_scale": 0.58},
	"utility": {"unit": 8.0, "max": 58.0, "db": 0.5, "cutoff": 11500.0, "pan": 1.58, "occ_scale": 0.82},
	"c4": {"unit": 11.0, "max": 78.0, "db": 1.5, "cutoff": 12000.0, "pan": 1.58, "occ_scale": 0.70},
}

## Map visual finish tags to 5 tactical footstep surface categories.
const SURFACE_SAND := &"sand"
const SURFACE_TUNNEL := &"tunnel"
const SURFACE_WOOD := &"wood"
const SURFACE_METAL := &"metal"
const SURFACE_CONCRETE := &"concrete"


static func surface_for_finish(finish: String) -> StringName:
	match finish:
		"sand_floor":
			return SURFACE_SAND
		"tunnel_floor":
			return SURFACE_TUNNEL
		"crate_wood", "crate_olive", "scaff_wood", "wood_door", "wood_beam":
			return SURFACE_WOOD
		"metal_blue", "barrel_red", "barrel_blue", "steel", "rubber":
			return SURFACE_METAL
		_:
			return SURFACE_CONCRETE


static func ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS_MASTER) < 0:
		var m_idx := _add_bus(BUS_MASTER, &"Master")
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.release = 0.08
		AudioServer.add_bus_effect(m_idx, lim)

	if AudioServer.get_bus_index(BUS_DIRECT) < 0:
		_add_bus(BUS_DIRECT, BUS_MASTER)

	if AudioServer.get_bus_index(BUS_REAR) < 0:
		# Pinna front-back acoustic shadow: outer ear attenuates >4 kHz from behind while keeping distance loud & honest.
		var idx := _add_bus(BUS_REAR, BUS_MASTER)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 4200.0
		lp.resonance = 0.52
		lp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, lp)
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(2, 1.2)  # 320 Hz preserves perceived closeness behind head
		eq.set_band_gain_db(4, -4.0) # 3.2 kHz pinna notch
		eq.set_band_gain_db(5, -7.5) # 10 kHz rear air shadow
		AudioServer.add_bus_effect(idx, eq)

	if AudioServer.get_bus_index(BUS_ABOVE) < 0:
		# Psychoacoustic overhead cue (Catwalk / A Site / East Walkway): crisp highs, lighter low-end.
		var idx := _add_bus(BUS_ABOVE, BUS_MASTER)
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = 220.0
		hp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, hp)
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(1, -3.5) # 100 Hz tighter
		eq.set_band_gain_db(4, 2.0)  # 3.2 kHz overhead clarity
		eq.set_band_gain_db(5, 3.8)  # 10 kHz upper pinna brightness
		AudioServer.add_bus_effect(idx, eq)

	if AudioServer.get_bus_index(BUS_BELOW) < 0:
		# Psychoacoustic underfoot cue (Pit / Lower Mid / Suicide): warmer chest/floor lows, darker air.
		var idx := _add_bus(BUS_BELOW, BUS_MASTER)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 3900.0
		lp.resonance = 0.52
		lp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, lp)
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(2, 3.2)  # 320 Hz grounded floor resonance
		eq.set_band_gain_db(4, -2.2) # 3.2 kHz softer
		eq.set_band_gain_db(5, -5.5) # 10 kHz dimmed
		AudioServer.add_bus_effect(idx, eq)

	if AudioServer.get_bus_index(BUS_CORNER) < 0:
		# Partial corner diffraction (just around doorway/cover): light HF shading, zero bunker muffling.
		var idx := _add_bus(BUS_CORNER, BUS_MASTER)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 4400.0
		lp.resonance = 0.50
		lp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, lp)

	if AudioServer.get_bus_index(BUS_OCC1) < 0:
		# Single-wall occlusion (classic CS2 behind-wall clarity + clear low-pass cue).
		var idx := _add_bus(BUS_OCC1, BUS_MASTER)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 1900.0
		lp.resonance = 0.52
		lp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, lp)

	if AudioServer.get_bus_index(BUS_OCC2) < 0:
		# Deep / multi-wall occlusion (thick masonry or multiple rooms away).
		var idx := _add_bus(BUS_OCC2, BUS_MASTER)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 920.0
		lp.resonance = 0.50
		lp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, lp)

	if AudioServer.get_bus_index(BUS_REAR_OCC) < 0:
		# Combined behind-head + occluded wall cue.
		var idx := _add_bus(BUS_REAR_OCC, BUS_MASTER)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 1250.0
		lp.resonance = 0.50
		lp.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(idx, lp)


static func _add_bus(bus_name: StringName, send_to: StringName) -> int:
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, send_to)
	return idx


static func set_volume(percent: int) -> void:
	var bus := AudioServer.get_bus_index(BUS_MASTER)
	AudioServer.set_bus_volume_db(bus, linear_to_db(clampi(percent, 1, 100) * 0.01))
	AudioServer.set_bus_mute(bus, percent <= 0)


static func detect_surface(space: PhysicsDirectSpaceState3D, feet_pos: Vector3) -> StringName:
	if space == null:
		return SURFACE_CONCRETE
	var from := feet_pos + Vector3.UP * 0.28
	var to := feet_pos - Vector3.UP * 0.55
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var col: Object = hit.get("collider", null)
		if col != null and col.has_meta("surface"):
			return StringName(col.get_meta("surface"))
	return SURFACE_CONCRETE


## Multi-ray occlusion + corner diffraction evaluator on world geometry (layer 1).
## Returns:
##   0.0 = open direct line-of-sight
##   0.5 = partial corner diffraction (direct ray blocked, <=0.65m edge peek is open)
##   1.0 = single wall occlusion (obstacle span < 2.2m)
##   2.0 = deep / multi-wall occlusion (thick masonry >= 2.2m or multiple walls)
static func evaluate_occlusion(space: PhysicsDirectSpaceState3D, listener_pos: Vector3, source_pos: Vector3, lift: float = 0.35) -> float:
	if space == null:
		return 0.0
	# Lift foot-level origins slightly so floor grazing rays don't self-hit the ground slab.
	var src := source_pos + Vector3.UP * lift
	var delta := src - listener_pos
	var dist := delta.length()
	if dist < 0.75:
		return 0.0
	var dir := delta / dist
	var q_fwd := PhysicsRayQueryParameters3D.create(listener_pos, src, 1)
	var hit_fwd := space.intersect_ray(q_fwd)
	if hit_fwd.is_empty():
		return 0.0

	# Corner diffraction probes: check 4 orthogonal offsets (+/-0.68m) around the sound source
	# so an enemy peeking just behind a doorway or crate edge sounds "around the corner",
	# not muffled like a concrete bunker.
	var ref_up := Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var side := dir.cross(ref_up).normalized()
	var up := side.cross(dir).normalized()
	var probe_r := minf(0.68, dist * 0.30)
	for offset: Vector3 in [side * probe_r, -side * probe_r, up * probe_r, -up * (probe_r * 0.5)]:
		var p_src := src + offset
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(listener_pos, p_src, 1)).is_empty():
			# Confirm the probe point itself is in the same open pocket as the source (not across a wall).
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(src, p_src, 1)).is_empty():
				return 0.5

	# Distinguish 1 thin wall vs thick/multi-wall occlusion via reverse raycast span.
	var hit_rev := space.intersect_ray(PhysicsRayQueryParameters3D.create(src, listener_pos, 1))
	if hit_rev.is_empty():
		return 1.0
	var p_enter: Vector3 = hit_fwd["position"]
	var p_exit: Vector3 = hit_rev["position"]
	var span := p_enter.distance_to(p_exit)
	if span >= 2.2:
		return 2.0
	# Also test if a second separate wall sits inside the remaining gap (enter -> exit).
	if span > 0.35:
		var mid_a := p_enter + dir * 0.14
		var mid_b := p_exit - dir * 0.14
		if mid_a.distance_to(mid_b) > 0.25:
			var mid_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid_a, mid_b, 1))
			if not mid_hit.is_empty():
				return 2.0
	return 1.0


static func resolve(
	space: PhysicsDirectSpaceState3D,
	listener_xform: Transform3D,
	origin: Vector3,
	category: String = "footstep",
	ear_height: float = TrialFighter.STAND_EYE,
	cached_occlusion: float = -1.0,
) -> Dictionary:
	var prof: Dictionary = PROFILES.get(category, PROFILES["footstep"])
	var listener_pos := listener_xform.origin
	var delta := origin - listener_pos
	var dist := delta.length()
	# A running player's feet are naturally ~1.6 m below the listener's ears.
	# Compare floors for strides, keeping the real origin for range and panning.
	var motion := category == "footstep" or category == "landing"
	var height := delta.y + ear_height if motion or category == "c4" else delta.y
	var flat := Vector2(delta.x, delta.z)
	var lateral := listener_xform.basis.x
	var right := Vector2(lateral.x, lateral.z).normalized()
	var dir := flat.normalized()
	var fwd_dot := dir.dot(Vector2(right.y, -right.x))
	var right_dot := right.dot(dir)
	var elev_deg := rad_to_deg(atan2(height, maxf(flat.length(), 0.001)))
	var occ := cached_occlusion
	if occ < 0.0:
		var lift := 0.35 if motion else (0.10 if category in ["utility", "c4"] else 0.0)
		occ = evaluate_occlusion(space, listener_pos, origin, lift)
	var occ_scale: float = float(prof["occ_scale"])

	var bus := BUS_DIRECT
	var cue_db := 0.0
	if occ >= 1.5:
		bus = BUS_OCC2
		cue_db = -8.0 * occ_scale
	elif occ >= 0.8:
		bus = BUS_REAR_OCC if fwd_dot < -0.25 else BUS_OCC1
		cue_db = (-4.5 if fwd_dot < -0.25 else -3.2) * occ_scale
	elif occ >= 0.25:
		bus = BUS_CORNER
		cue_db = -1.4 * occ_scale
	else:
		# Clear line of sight: apply elevation cue first when noticeably above/below,
		# otherwise pinna front-vs-back spectral cue.
		if height >= 1.50 and elev_deg >= 14.0:
			bus = BUS_ABOVE
			cue_db = -0.3
		elif height <= -1.50 and elev_deg <= -14.0:
			bus = BUS_BELOW
			cue_db = -0.4
		elif fwd_dot < -0.18:
			bus = BUS_REAR
			cue_db = -0.8

	# Smooth edge rolloff across the outer 28% of max_distance so footsteps never hard-cut.
	var max_d: float = float(prof["max"])
	# Smooth, bounded inverse distance. At zero separation this remains finite
	# and does not erase differences between a muffled and a clear source.
	var ratio := dist / float(prof["unit"])
	var distance_db := linear_to_db(1.0 / sqrt(1.0 + ratio * ratio))
	var edge_db := 0.0
	if dist > max_d * 0.72:
		var frac := clampf((dist - max_d * 0.72) / maxf(max_d * 0.28, 0.01), 0.0, 1.0)
		edge_db = -28.0 * frac * frac

	# Natural atmospheric high-frequency air absorption over distance.
	var base_cutoff: float = float(prof["cutoff"])
	var air_cutoff := lerpf(base_cutoff, 2800.0, clampf(dist / maxf(max_d, 1.0), 0.0, 1.0))

	return {
		"category": category,
		"bus": bus,
		"occlusion": occ,
		"distance": dist,
		"forward_dot": fwd_dot,
		"right_dot": right_dot,
		"elev_deg": elev_deg,
		"db_offset": float(prof["db"]) + distance_db + cue_db + edge_db,
		"listener": listener_pos,
		"unit_size": float(prof["unit"]),
		"max_distance": max_d,
		"panning_strength": float(prof["pan"]),
		"cutoff_hz": air_cutoff,
	}


static func configure_voice(voice: AudioStreamPlayer3D, info: Dictionary) -> void:
	voice.bus = info["bus"]
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	voice.unit_size = float(info["unit_size"])
	voice.max_distance = float(info["max_distance"])
	voice.panning_strength = float(info["panning_strength"])
	voice.attenuation_filter_cutoff_hz = float(info["cutoff_hz"])
	voice.attenuation_filter_db = -18.0
	voice.volume_db = float(info["db_offset"])
	voice.set_meta("spatial_category", info["category"])
	voice.set_meta("occlusion", info["occlusion"])
	voice.set_meta("ray_origin", info["listener"])


## Smoothly track listener head rotation and movement on currently playing 3D voices
## (e.g., turning around during a 0.8s AK/AWP gunshot tail or C4 beep).
static func track_voice(
	voice: AudioStreamPlayer3D,
	space: PhysicsDirectSpaceState3D,
	listener_xform: Transform3D,
	ear_height: float,
) -> void:
	if not voice.playing:
		return
	var category := String(voice.get_meta("spatial_category", "footstep"))
	# One-shots stay at the point of emission. Turning the head changes the
	# directional bus but cannot change obstruction by the static map.
	var ray_origin: Vector3 = voice.get_meta("ray_origin")
	var cached := -1.0
	if ray_origin.distance_squared_to(listener_xform.origin) < 0.0025:
		cached = float(voice.get_meta("occlusion"))
	var info := resolve(space, listener_xform, voice.global_position, category, ear_height, cached)
	if cached < 0.0:
		voice.set_meta("ray_origin", listener_xform.origin)
		voice.set_meta("occlusion", info["occlusion"])
	if voice.bus != info["bus"]:
		voice.bus = info["bus"]
	voice.attenuation_filter_cutoff_hz = lerpf(voice.attenuation_filter_cutoff_hz, float(info["cutoff_hz"]), 0.45)
	voice.volume_db = lerpf(voice.volume_db, float(info["db_offset"]), 0.65)


## Keep the attack of a nearby step, reload or fuse beep when many automatic
## weapons overlap. Recycle quiet/distant tails first, then the oldest equal.
static func _priority(category: String, db: float, age: float) -> float:
	var bonus := 0.0
	match category:
		"c4": bonus = 16.0
		"footstep", "landing": bonus = 12.0
		"mech", "knife": bonus = 6.0
		"pass": bonus = 7.0
		"impact": bonus = -7.0
	return db + bonus - minf(maxf(age - 0.06, 0.0) * 50.0, 24.0)


static func pick_voice(pool: Array[AudioStreamPlayer3D], cursor: int, info: Dictionary) -> int:
	var selected := -1
	var lowest := _priority(info["category"], info["db_offset"], 0.0)
	for n in pool.size():
		var i := (cursor + n) % pool.size()
		var v := pool[i]
		if not v.playing:
			return i
		var score := _priority(v.get_meta("spatial_category"), v.volume_db, v.get_playback_position())
		if score < lowest or (selected < 0 and score == lowest):
			selected = i
			lowest = score
	return selected
