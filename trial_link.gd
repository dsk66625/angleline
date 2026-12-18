class_name TrialLink
extends Node

signal state_changed(message: String)
signal room_opened
signal room_closed
signal peer_joined(peer_id: int, player_name: String)
signal peer_left(peer_id: int)
signal peer_arrived
signal peer_departed
signal input_received(peer_id: int, command: Dictionary)
signal snapshot_received(state: Dictionary)
signal shot_received(event: Dictionary)
signal team_requested(peer_id: int, team: int)
signal room_notice(message: String)

const HOST_ID := 1
const Snapshot = preload("res://duel_snapshot.gd")
const DUEL_PROTOCOL := "Angleline/MP/8"
const VALID_MAPS := ["D01", "DUST2"]
const VALID_MODES := ["elim", "bomb"]
const MAX_PLAYERS := 16
const INPUT_BYTES := 24
# 32 × 24 = 768 bytes. WASD axes are signed bytes, the ten buttons share
# a word with the weapon slot. Aim retains both original 32-bit floats.
const INPUT_HISTORY := 32
const MAX_SEQUENCE := 2147483647
const MAX_SNAPSHOT_BYTES := 32768
const MAX_SHOT_BYTES := 4096
const MAX_NAME_LEN := 16
const BUTTONS := [&"jump", &"crouch", &"walk", &"fire", &"reload", &"fire_pressed", &"jump_held", &"fire_alt", &"use", &"drop_c4"]

var is_host := false
var active := false
var in_room := false
var remote_ready := false
var local_id := 0
var local_name := ""
var host_map_id := "D01"
var room_map_id := "D01"
var host_game_mode := "elim"
var room_game_mode := "elim"
var max_players := MAX_PLAYERS
var reserved_bot_slots := 0

var _peer: ENetMultiplayerPeer
var _peers: Dictionary = {}
var _pending_names: Dictionary = {}
var _sent_inputs: Array[PackedByteArray] = []
var _last_sent := -1
var _join_timeout := Timer.new()


static func sanitize_name(raw: String) -> String:
	var cleaned := raw.strip_edges()
	cleaned = cleaned.replace("|", "").replace(":", "").replace("\r", "").replace("\n", "").replace("\t", "")
	if cleaned.length() > MAX_NAME_LEN:
		cleaned = cleaned.substr(0, MAX_NAME_LEN)
	return cleaned.strip_edges()


func _ready() -> void:
	_join_timeout.one_shot = true
	_join_timeout.wait_time = 7.0
	add_child(_join_timeout)
	_join_timeout.timeout.connect(_on_join_timeout)
	var scene_api := multiplayer as SceneMultiplayer
	scene_api.auth_callback = _check_protocol
	scene_api.peer_authenticating.connect(_send_protocol)
	scene_api.peer_authentication_failed.connect(_protocol_failed)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func connected_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _peers.keys():
		ids.append(id)
	ids.sort()
	return ids


func peer_count() -> int:
	if not in_room:
		return 0
	return 1 + _peers.size() if is_host else 1


func set_host_map(map_id: String, game_mode: String = "") -> void:
	if map_id in VALID_MAPS:
		host_map_id = map_id
		room_map_id = map_id
	if not game_mode.is_empty() and game_mode in VALID_MODES:
		host_game_mode = game_mode if host_map_id == "DUST2" else "elim"
		room_game_mode = host_game_mode
	elif host_map_id != "DUST2":
		host_game_mode = "elim"
		room_game_mode = "elim"


func _send_protocol(id: int) -> void:
	# Let the guest introduce its protocol and nickname first.
	if not is_host:
		var payload := "%s|%s" % [DUEL_PROTOCOL, sanitize_name(local_name)]
		(multiplayer as SceneMultiplayer).send_auth(id, payload.to_utf8_buffer())


func _check_protocol(id: int, data: PackedByteArray) -> void:
	var scene_api := multiplayer as SceneMultiplayer
	if is_host:
		var text := data.get_string_from_utf8()
		var sep := text.find("|")
		var proto := text if sep < 0 else text.substr(0, sep)
		var guest_name := "" if sep < 0 else sanitize_name(text.substr(sep + 1))
		if proto != DUEL_PROTOCOL:
			state_changed.emit("有玩家的联机版本不同，已拒绝加入。")
			scene_api.disconnect_peer(id)
			return
		var occupied := 1 + _peers.size() + _pending_names.size() + reserved_bot_slots
		if occupied >= max_players:
			state_changed.emit("房间人数已达上限（%d 人），已拒绝新连接。" % max_players)
			scene_api.disconnect_peer(id)
			return
		_pending_names[id] = guest_name
		room_map_id = host_map_id
		room_game_mode = host_game_mode
		scene_api.send_auth(id, ("%s|%s|%s" % [DUEL_PROTOCOL, host_map_id, host_game_mode]).to_utf8_buffer())
		scene_api.complete_auth(id)
	else:
		var reply := data.get_string_from_utf8()
		var parts := reply.split("|")
		if parts.size() >= 2 and parts[0] == DUEL_PROTOCOL and parts[1] in VALID_MAPS:
			room_map_id = parts[1]
			var mode_candidate := parts[2] if parts.size() >= 3 else "elim"
			room_game_mode = mode_candidate if (room_map_id == "DUST2" and mode_candidate in VALID_MODES) else "elim"
			scene_api.complete_auth(id)
			return
		scene_api.disconnect_peer(id)


func _protocol_failed(id: int) -> void:
	_pending_names.erase(id)
	if not active:
		return
	var message := "联机握手未完成，请确认双方使用相同版本。"
	if is_host:
		state_changed.emit(message + " 房间保持开放。")
	else:
		# SceneMultiplayer is still polling this peer inside its authentication
		# signal. Release it after polling returns, unless the session changed.
		_finish_failed_handshake.call_deferred(_peer, message)


func _finish_failed_handshake(peer: ENetMultiplayerPeer, message: String) -> void:
	if _peer == peer and active and not in_room:
		_close_session(message)


func start_host(port: int, map_id: String = "D01", player_name: String = "", capacity: int = MAX_PLAYERS, game_mode: String = "elim") -> int:
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if active:
		return ERR_ALREADY_IN_USE
	var resolved_cap := clampi(capacity, 2, MAX_PLAYERS)
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, resolved_cap - 1, 4)
	if result != OK:
		state_changed.emit("房间创建失败，请检查端口是否被占用。")
		return result
	_peer = peer
	active = true
	is_host = true
	in_room = true
	remote_ready = false
	local_id = HOST_ID
	local_name = sanitize_name(player_name)
	max_players = resolved_cap
	reserved_bot_slots = 0
	host_map_id = map_id if map_id in VALID_MAPS else "D01"
	room_map_id = host_map_id
	host_game_mode = game_mode if (host_map_id == "DUST2" and game_mode in VALID_MODES) else "elim"
	room_game_mode = host_game_mode
	_peers.clear()
	_pending_names.clear()
	multiplayer.multiplayer_peer = peer
	room_opened.emit()
	var mode_tag := " · 爆破模式" if host_game_mode == "bomb" else ""
	state_changed.emit("多人房间已开启（%s%s），等待玩家加入与选边。" % ["Dust2" if host_map_id == "DUST2" else "D/01", mode_tag])
	return OK


func pending_count() -> int:
	return _pending_names.size()


func ping_ms(id: int) -> int:
	if not is_host or not _peers.has(id) or _peer == null:
		return -1
	var peer := _peer.get_peer(id)
	if peer == null:
		return -1
	return roundi(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func join_host(address: String, port: int, player_name: String = "") -> int:
	address = address.strip_edges()
	if address.is_empty() or address.length() > 253 or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if active:
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port, 4)
	if result != OK:
		state_changed.emit("未能创建连接，请检查地址和端口。")
		return result
	_peer = peer
	active = true
	is_host = false
	in_room = false
	remote_ready = false
	local_id = 0
	local_name = sanitize_name(player_name)
	_sent_inputs.clear()
	_last_sent = -1
	multiplayer.multiplayer_peer = peer
	_join_timeout.start()
	state_changed.emit("正在连接房主……")
	return OK


func leave() -> void:
	if active:
		_close_session("已离开房间。")


func _close_session(message: String) -> void:
	_join_timeout.stop()
	var had_room := in_room
	var had_remote := remote_ready
	active = false
	is_host = false
	in_room = false
	remote_ready = false
	local_id = 0
	_peers.clear()
	_pending_names.clear()
	_sent_inputs.clear()
	_last_sent = -1
	if _peer != null:
		if multiplayer.multiplayer_peer == _peer:
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_peer.close()
		_peer = null
	if had_room:
		room_closed.emit()
	if had_remote:
		peer_departed.emit()
	state_changed.emit(message)


func _on_peer_connected(id: int) -> void:
	if active and _peer != null and (is_host or id == HOST_ID):
		# Loading a map and many avatars in the handshake can briefly inflate
		# RTT. Recover the unreliable send rate promptly when that burst ends.
		var transport := _peer.get_peer(id)
		if transport != null:
			transport.throttle_configure(1000, 4, 1)
			transport.ping_interval(250)
	if not (active and is_host and id > HOST_ID):
		return
	var guest_name: String = _pending_names.get(id, "")
	_pending_names.erase(id)
	_peers[id] = {
		"name": guest_name,
		"last_received": -1,
		"credit": float(INPUT_HISTORY),
		"credit_time_us": Time.get_ticks_usec(),
	}
	remote_ready = not _peers.is_empty()
	peer_joined.emit(id, guest_name)
	peer_arrived.emit()
	state_changed.emit("新玩家已加入（当前 %d 人）。" % (1 + _peers.size()))


func _on_peer_disconnected(id: int) -> void:
	_pending_names.erase(id)
	if active and is_host and _peers.has(id):
		_peers.erase(id)
		remote_ready = not _peers.is_empty()
		peer_left.emit(id)
		state_changed.emit("一名玩家已离开房间（当前 %d 人）。" % (1 + _peers.size()))


func _on_connected() -> void:
	if active and not is_host and not in_room:
		_join_timeout.stop()
		in_room = true
		remote_ready = true
		local_id = multiplayer.get_unique_id()
		room_opened.emit()
		peer_arrived.emit()
		state_changed.emit("已加入房间，请选择阵营。")


func _on_connection_failed() -> void:
	if active and not is_host:
		_close_session("连接失败，请检查房主地址和端口。")


func _on_join_timeout() -> void:
	if active and not is_host and not in_room:
		_close_session("连接超时。请确认房间有空位，双方在同一局域网，并核对房主地址和 UDP 端口。")


func _on_server_disconnected() -> void:
	if active and not is_host:
		if in_room:
			_close_session("与房主的连接已断开。")
		else:
			_finish_failed_handshake.call_deferred(_peer, "联机握手未完成，请确认双方使用相同版本。")


# Repeat unacknowledged commands oldest first. Position, damage and hits travel from the host.
func send_input(command: Dictionary) -> void:
	if not in_room or is_host:
		return
	var seq: int = command.get("seq", -1)
	if seq <= _last_sent or seq > MAX_SEQUENCE:
		return
	var move: Vector2 = command.get("move", Vector2.ZERO)
	var yaw: float = command.get("yaw", 0.0)
	var pitch: float = command.get("pitch", 0.0)
	if not move.is_finite() or not is_finite(yaw) or not is_finite(pitch):
		return
	var encoded := PackedByteArray()
	encoded.resize(INPUT_BYTES)
	encoded.encode_u32(0, seq)
	encoded.encode_s8(4, roundi(127.0 * clampf(move.x, -1.0, 1.0)))
	encoded.encode_s8(5, roundi(127.0 * clampf(move.y, -1.0, 1.0)))
	encoded.encode_float(8, yaw)
	encoded.encode_float(12, pitch)
	var buttons := 0
	for i in BUTTONS.size():
		if command.get(BUTTONS[i], false):
			buttons |= 1 << i
	var slot := clampi(int(command.get("weapon", -1)), -1, TrialFighter.M4A1S)
	encoded.encode_u16(6, buttons | ((slot + 1) << BUTTONS.size()))
	encoded.encode_u32(16, command.get("epoch", 0))
	encoded.encode_u32(20, command.get("view_stamp", 0))
	_last_sent = seq
	_sent_inputs.append(encoded)
	if _sent_inputs.size() > INPUT_HISTORY:
		_sent_inputs.pop_front()
	var batch := PackedByteArray()
	for entry in _sent_inputs:
		batch.append_array(entry)
	_receive_inputs.rpc_id(HOST_ID, batch)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_inputs(batch: PackedByteArray) -> void:
	if not is_host or not in_room:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peers.has(sender):
		return
	if batch.is_empty() or batch.size() > INPUT_BYTES * INPUT_HISTORY or batch.size() % INPUT_BYTES != 0:
		return
	var pstate: Dictionary = _peers[sender]
	var now := Time.get_ticks_usec()
	var elapsed := float(now - int(pstate["credit_time_us"])) / 1000000.0
	pstate["credit"] = minf(float(INPUT_HISTORY), float(pstate["credit"]) + elapsed * float(Engine.physics_ticks_per_second) * 1.1)
	pstate["credit_time_us"] = now
	for offset in range(0, batch.size(), INPUT_BYTES):
		var seq := batch.decode_u32(offset)
		if seq <= int(pstate["last_received"]) or seq > MAX_SEQUENCE or float(pstate["credit"]) < 1.0:
			continue
		var move := Vector2(batch.decode_s8(offset + 4), batch.decode_s8(offset + 5)) / 127.0
		var buttons := batch.decode_u16(offset + 6)
		var yaw := batch.decode_float(offset + 8)
		var pitch := batch.decode_float(offset + 12)
		var weapon := (buttons >> BUTTONS.size()) - 1
		if not is_finite(yaw) or absf(yaw) > 100000.0 or not is_finite(pitch) or absf(pitch) > PI * 0.5 + 0.001:
			continue
		if weapon < -1 or weapon > TrialFighter.M4A1S:
			continue
		var command := {"seq": seq, "move": move.limit_length(1.0), "yaw": wrapf(yaw, -PI, PI), "pitch": pitch}
		command["epoch"] = batch.decode_u32(offset + 16)
		command["view_stamp"] = batch.decode_u32(offset + 20)
		if weapon >= 0:
			command["weapon"] = weapon
		for i in BUTTONS.size():
			command[BUTTONS[i]] = (buttons & (1 << i)) != 0
		pstate["credit"] = float(pstate["credit"]) - 1.0
		pstate["last_received"] = seq
		input_received.emit(sender, command)


func send_team_frame(id: int, common: PackedByteArray, ack: int, personal: Dictionary) -> void:
	if is_host and in_room and _peers.has(id) and not common.is_empty():
		_receive_team_frame.rpc_id(id, common, ack, Snapshot.personal(personal))


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_team_frame(common: PackedByteArray, ack: int, own: PackedByteArray) -> void:
	if not _accept_host_packet(common, Snapshot.MAX_RAW):
		return
	var decoded := Snapshot.decode(common, ack, own)
	if decoded.is_empty():
		return
	_accept_snapshot(decoded)


func send_snapshot_to(peer_id: int, state: Dictionary) -> void:
	if not (is_host and in_room and _peers.has(peer_id)):
		return
	var raw := var_to_bytes(state)
	if raw.size() <= MAX_SNAPSHOT_BYTES:
		_receive_snapshot.rpc_id(peer_id, raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size())


func send_snapshot(state: Dictionary) -> void:
	for peer_id in connected_peer_ids():
		send_snapshot_to(peer_id, state)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_snapshot(payload: PackedByteArray, raw_size: int) -> void:
	if raw_size <= 0 or raw_size > MAX_SNAPSHOT_BYTES or not _accept_host_packet(payload, MAX_SNAPSHOT_BYTES):
		return
	var raw := payload.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		return
	var decoded: Variant = bytes_to_var(raw)
	if decoded is Dictionary:
		_accept_snapshot(decoded)


func _accept_snapshot(decoded: Dictionary) -> void:
	var ack: int = decoded.get("ack", -1)
	while not _sent_inputs.is_empty() and _sent_inputs[0].decode_u32(0) <= ack:
		_sent_inputs.pop_front()
	snapshot_received.emit(decoded)


func send_shot_to(peer_id: int, event: Dictionary) -> void:
	if not (is_host and in_room and _peers.has(peer_id)):
		return
	var payload := var_to_bytes(event)
	if payload.size() <= MAX_SHOT_BYTES:
		_receive_shot.rpc_id(peer_id, payload)


func broadcast_shot(event: Dictionary, exclude_peer: int = 0) -> void:
	if not (is_host and in_room) or _peers.is_empty():
		return
	var payload := var_to_bytes(event)
	if payload.size() > MAX_SHOT_BYTES:
		return
	for peer_id: int in _peers.keys():
		if peer_id != exclude_peer:
			_receive_shot.rpc_id(peer_id, payload)


func send_shot(event: Dictionary) -> void:
	broadcast_shot(event)


@rpc("authority", "call_remote", "reliable", 3)
func _receive_shot(payload: PackedByteArray) -> void:
	if not _accept_host_packet(payload, MAX_SHOT_BYTES):
		return
	var decoded: Variant = bytes_to_var(payload)
	if decoded is Dictionary:
		shot_received.emit(decoded)


func send_team_request(team: int) -> void:
	if not in_room or is_host:
		return
	if team < -1 or team > 1:
		return
	_receive_team_request.rpc_id(HOST_ID, team)


@rpc("any_peer", "call_remote", "reliable", 3)
func _receive_team_request(team: int) -> void:
	if not (is_host and in_room):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _peers.has(sender) or team < -1 or team > 1:
		return
	team_requested.emit(sender, team)


func broadcast_notice(message: String) -> void:
	if not (is_host and in_room) or _peers.is_empty():
		return
	var trimmed := message.substr(0, 120)
	for peer_id: int in _peers.keys():
		_receive_notice.rpc_id(peer_id, trimmed)


@rpc("authority", "call_remote", "reliable", 3)
func _receive_notice(message: String) -> void:
	if in_room and not is_host and multiplayer.get_remote_sender_id() == HOST_ID:
		room_notice.emit(message)


func _accept_host_packet(payload: PackedByteArray, limit: int) -> bool:
	return in_room and not is_host and multiplayer.get_remote_sender_id() == HOST_ID and not payload.is_empty() and payload.size() <= limit
