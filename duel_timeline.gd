extends RefCounted

## Both endpoints interpolate the same two published poses. The server only
## samples this history for hitscan. It never moves physics bodies backwards.
const HZ := 128.0
const MAX_REWIND := 20 # 156.25 ms including interpolation and command queuing.
const SUBTICKS := 16
const TELEPORT_SQ := 2.5 * 2.5
const RETENTION := MAX_REWIND + 4

var _ticks: Array[int] = []
var _frames: Array[Dictionary] = []
var _epoch := -1
var _clock := -1.0
var _speed := 1.0
var _extra_delay := 0.0
var _arrival := 0.0
var before: Dictionary = {}
var after: Dictionary = {}
var weight := 0.0


func clear() -> void:
	_ticks.clear()
	_frames.clear()
	_epoch = -1
	_clock = -1.0
	_speed = 1.0
	_extra_delay = 0.0
	_arrival = 0.0
	before = {}
	after = {}


func forget(id: int) -> void:
	for frame in _frames:
		frame.erase(id)


func push(tick: int, epoch: int, proxies: Dictionary, stride: int = 0) -> void:
	if _epoch != epoch:
		clear()
		_epoch = epoch
	if not _ticks.is_empty() and tick <= _ticks.back():
		return
	if not _ticks.is_empty():
		var previous: Dictionary = _frames.back()
		for id: int in proxies:
			if not previous.has(id):
				continue
			var old: Array = previous[id]
			var now: Array = proxies[id]
			if old[6] != now[6] or old[7] != now[7] or (old[0] as Vector3).distance_squared_to(now[0]) > TELEPORT_SQ:
				forget(id)
		# The guest runs a continuous playback clock instead of restarting a
		# fixed-duration lerp on every packet. Absorb short bursts, never predict
		# past an obstacle, and catch up immediately after a long interruption.
		if stride > 0:
			var gap := tick - int(_ticks.back())
			var jitter := minf(absf(_arrival - gap), 4.0)
			_extra_delay = lerpf(_extra_delay, jitter, 0.15 if jitter > _extra_delay else 0.04)
			var delay := float(stride) + minf(3.0, 1.35 * _extra_delay)
			var drift := tick - delay - _clock
			if drift > 5.0:
				_clock = tick - delay
			_speed = clampf(1.0 + 0.08 * drift, 0.85, 1.2)
	_arrival = 0.0
	if _clock < 0.0:
		_clock = tick
	_ticks.append(tick)
	_frames.append(proxies)
	while _ticks.size() > 2 and int(_ticks[1]) < tick - RETENTION:
		_ticks.pop_front()
		_frames.pop_front()


func can_interpolate(id: int) -> bool:
	return _frames.size() > 1 and _frames[-2].has(id)


func advance(dt: float) -> bool:
	if _ticks.is_empty():
		return false
	_arrival += dt * HZ
	_clock = minf(float(_ticks.back()), _clock + dt * HZ * _speed)
	return _seek(_clock)


func view_stamp() -> int:
	return maxi(0, roundi(_clock * SUBTICKS))


func rewind(stamp: int, tick: int, epoch: int, ping_ms: int) -> bool:
	# A guest supplies only a time, never an origin, victim or damage. Allow
	# measured round trip + a small jitter/interpolation allowance, with a hard
	# cap even on a stalled connection. Reject stale and unpublished times.
	var at := float(stamp) / SUBTICKS
	var limit := mini(MAX_REWIND, 8 + ceili(maxi(0, ping_ms) * HZ / 1000.0))
	if stamp <= 0 or epoch != _epoch or at > tick or tick - at > limit + 4:
		return false
	# Clip small spikes at the same hard boundary. A 1 ms overrun should
	# not change the shot from a 156 ms rewind to no compensation at all.
	return _seek(maxf(at, tick - limit))


func _seek(at: float) -> bool:
	if _ticks.is_empty() or at < _ticks.front() or at > _ticks.back():
		return false
	var i := _ticks.size() - 1
	while i > 0 and _ticks[i] > at:
		i -= 1
	var j := mini(i + 1, _ticks.size() - 1)
	before = _frames[i]
	after = _frames[j]
	weight = 0.0 if i == j else (at - _ticks[i]) / float(_ticks[j] - _ticks[i])
	return true


func pose(id: int) -> Array:
	# Never bridge a death, new life, team change, teleport or late join.
	if not before.has(id) or not after.has(id):
		return []
	var a: Array = before[id]
	var b: Array = after[id]
	if not a[6] or not b[6]:
		return []
	return [(a[0] as Vector3).lerp(b[0], weight), lerp_angle(a[1], b[1], weight),
		lerpf(a[2], b[2], weight), lerpf(a[3], b[3], weight), a[4]]
