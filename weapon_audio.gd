extends RefCounted

## Read the fighter's clock on forward simulation steps only. Neither rollback
## replay nor the render frame rate schedules sounds or changes weapon state.
const Fighter := preload("res://fighter.gd")
enum { MAG_OUT, MAG_IN, RACK, BOLT }
const STRIKES := {
	"concrete": [preload("res://audio/impact_stone_1.wav"), preload("res://audio/impact_stone_2.wav")],
	"wood": [preload("res://audio/impact_wood_1.wav"), preload("res://audio/impact_wood_2.wav")],
	"metal": [preload("res://audio/impact_metal_1.wav"), preload("res://audio/impact_metal_2.wav")],
	"sand": [preload("res://audio/impact_sand_1.wav"), preload("res://audio/impact_sand_2.wav")],
	"plate": [preload("res://audio/impact_plate_1.wav"), preload("res://audio/impact_plate_2.wav")],
	"pass": [preload("res://audio/impact_pass_1.wav"), preload("res://audio/impact_pass_2.wav")],
}
const RELOAD := {
	Fighter.PISTOL: [preload("res://audio/reload_usp_out.wav"), preload("res://audio/reload_usp_in.wav"), preload("res://audio/reload_usp_rack.wav")],
	Fighter.RIFLE: [preload("res://audio/reload_ak_out.wav"), preload("res://audio/reload_ak_in.wav"), preload("res://audio/reload_ak_rack.wav")],
	Fighter.M4A1S: [preload("res://audio/reload_m4_out.wav"), preload("res://audio/reload_m4_in.wav"), preload("res://audio/reload_m4_rack.wav")],
	Fighter.AWP: [preload("res://audio/reload_awp_out.wav"), preload("res://audio/reload_awp_in.wav"), preload("res://audio/reload_awp_rack.wav")],
}
# VmRig._reload_hands: the insertion sound starts 4% before the latch closes.
const PISTOL_TIMES := [0.12, 0.70, 0.86]
const LONG_GUN_TIMES := [0.18, 0.68, 0.84]
var _reload_cursor := {}
var _bolt_pending := {}


func clear() -> void:
	_reload_cursor.clear()
	_bolt_pending.clear()


func forget(peer_id: int) -> void:
	_reload_cursor.erase(peer_id)
	_bolt_pending.erase(peer_id)


func advance(actor: TrialFighter, shot: Dictionary) -> int:
	var id := actor.peer_id
	var slot := actor.weapon
	if not actor.alive or not Fighter.is_gun(slot):
		forget(id)
		return -1
	if actor.reloading > 0.0:
		_bolt_pending.erase(id)
		var progress := 1.0 - actor.reloading / float(Fighter.RELOAD_DURATION[slot])
		var times := PISTOL_TIMES if slot == Fighter.PISTOL else LONG_GUN_TIMES
		var cursor: Vector2i = _reload_cursor.get(id, Vector2i(slot, 0))
		if cursor.x != slot:
			cursor = Vector2i(slot, 0)
			_reload_cursor.erase(id)
		var next := cursor.y
		# A correction spanning multiple cues must not play them all at once.
		while next < times.size() and progress >= times[next]:
			next += 1
		if next > cursor.y:
			_reload_cursor[id] = Vector2i(slot, next)
			return next - 1
		return -1
	_reload_cursor.erase(id)
	if slot != Fighter.AWP:
		_bolt_pending.erase(id)
	elif shot.get("weapon", -1) == Fighter.AWP and actor.rounds[slot] > 0:
		_bolt_pending[id] = actor.shots
	elif _bolt_pending.has(id) and actor.cooldown <= float(Fighter.FIRE_CYCLE[slot]) - 0.28:
		var valid := int(_bolt_pending[id]) == actor.shots
		_bolt_pending.erase(id)
		if valid:
			return BOLT
	return -1


static func stream_for(slot: int, cue: int) -> AudioStream:
	if slot == Fighter.AWP and cue == BOLT:
		return preload("res://audio/awp_bolt.wav")
	if RELOAD.has(slot) and cue >= MAG_OUT and cue <= RACK:
		return RELOAD[slot][cue]
	return null


## Project onto the finite, unobstructed shot segment. A line ending in
## front of the listener, or passing behind solid cover, is not a near miss.
static func closest_pass(space: PhysicsDirectSpaceState3D, ear: Vector3, start: Vector3, end: Vector3) -> Vector3:
	var path := end - start
	var length := path.length()
	if length < 2.5:
		return Vector3.INF
	var dir := path / length
	var along := (ear - start).dot(dir)
	if along < 2.0 or along > length - 0.35:
		return Vector3.INF
	var point := start + dir * along
	var gap := point.distance_squared_to(ear)
	if gap > 1.7 * 1.7 or gap < 0.01:
		return Vector3.INF
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ear, point, 1)).is_empty():
		return Vector3.INF
	return point
