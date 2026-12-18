extends RefCounted

## MP/8. Serialize the world once per tick, not once per recipient. Each packet
## is self-contained so a missing packet never invalidates the next snapshot.
## Ordered fields keep the names out of the hot path without rounding any
## physics values (including sub-tick recoil times).
const MAX_RAW := 32768
const MAX_SELF := 2048
const ROOM := ["mode", "game_mode", "phase", "map", "win_score", "bot_diff", "round",
	"epoch", "score", "winner", "remaining", "kills", "bomb"]
const MEMBER := ["id", "name", "team", "is_bot", "bot_diff", "alive", "hp", "kills",
	"assists", "damage", "deaths", "spawn_index", "respawn_ticks", "ping_ms"]
const SELF := ["position", "velocity", "yaw", "pitch", "stance", "grounded", "weapon",
	"primary_weapon", "zoom_level", "scope_settle", "bolt_rescope", "m4_silenced",
	"silencer_timer", "silencer_target", "rounds", "grenades", "has_c4", "fire_inaccuracy",
	"accuracy_recovery_shots", "cooldown", "reloading", "streak", "shots", "recoil",
	"rifle_recoil", "m4_recoil", "fire_held", "fire_alt_held", "knife_rapid"]
const RECOIL := ["angle", "velocity", "time", "last_shot", "index"]


static func _row(keys: Array, data: Dictionary) -> Array:
	var values := []
	values.resize(keys.size())
	for i in keys.size():
		values[i] = data.get(keys[i], -1)
	return values


static func _unpack(keys: Array, values: Array) -> Dictionary:
	var fields := {}
	for i in keys.size():
		fields[keys[i]] = values[i]
	return fields


static func world(tick: int, stride: int, duel: Dictionary, proxies: Dictionary, util: Dictionary) -> PackedByteArray:
	var roster := []
	for entry: Dictionary in duel.players.values():
		roster.append(_row(MEMBER, entry))
	var raw := var_to_bytes([tick, stride, _row(ROOM, duel), roster, proxies, util])
	if raw.size() > MAX_RAW:
		return PackedByteArray()
	var result := PackedByteArray()
	result.resize(2)
	result.encode_u16(0, raw.size())
	result.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return result


static func personal(state: Dictionary) -> PackedByteArray:
	if state.is_empty():
		return PackedByteArray()
	var row := _row(SELF, state)
	for i in [24, 25]:
		row[i] = _row(RECOIL, row[i])
	var raw := var_to_bytes(row)
	var result := PackedByteArray()
	result.resize(2)
	result.encode_u16(0, raw.size())
	result.append_array(raw.compress(FileAccess.COMPRESSION_FASTLZ))
	return result


static func _read(payload: PackedByteArray, limit: int, format: int) -> Array:
	if payload.size() < 3 or payload.size() > limit:
		return []
	var size := payload.decode_u16(0)
	if size <= 0 or size > limit:
		return []
	var raw := payload.slice(2).decompress(size, format)
	if raw.size() != size:
		return []
	var decoded: Variant = bytes_to_var(raw)
	return decoded if decoded is Array else []


static func decode(shared: PackedByteArray, ack: int, own: PackedByteArray) -> Dictionary:
	var data := _read(shared, MAX_RAW, FileAccess.COMPRESSION_ZSTD)
	if data.size() != 6 or not data[2] is Array or data[2].size() != ROOM.size() or not data[3] is Array:
		return {}
	if not data[4] is Dictionary or not data[5] is Dictionary or data[3].size() > 16:
		return {}
	var duel := _unpack(ROOM, data[2])
	duel["players"] = {}
	for entry in data[3]:
		if not entry is Array or entry.size() != MEMBER.size():
			return {}
		duel.players[entry[0]] = _unpack(MEMBER, entry)
	var snap := {"tick": data[0], "stride": data[1], "duel": duel,
		"proxies": data[4], "util": data[5], "ack": ack}
	if not own.is_empty():
		var row := _read(own, MAX_SELF, FileAccess.COMPRESSION_FASTLZ)
		if row.size() != SELF.size():
			return {}
		for i in [24, 25]:
			if not row[i] is Array or row[i].size() != RECOIL.size():
				return {}
			row[i] = _unpack(RECOIL, row[i])
		snap["self"] = _unpack(SELF, row)
	return snap
