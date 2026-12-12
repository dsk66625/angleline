class_name TrialLink
extends Node

signal state_changed(message: String)
signal peer_arrived
signal peer_departed
signal input_received(command: Dictionary)
signal snapshot_received(state: Dictionary)
signal shot_received(event: Dictionary)

const HOST_ID := 1
# Version 3 introduces selectable duel maps (D01 / DUST2) synchronized in auth.
const DUEL_PROTOCOL := "Angleline/Duel/3"
const VALID_MAPS := ["D01", "DUST2"]
const INPUT_BYTES := 28
# Up to a quarter second of input fits in one UDP datagram (32 × 28 = 896 bytes).
const INPUT_HISTORY := 32
const MAX_SEQUENCE := 2147483647
const MAX_SNAPSHOT_BYTES := 16384
const MAX_SHOT_BYTES := 2048
const BUTTONS := [&"jump", &"crouch", &"walk", &"fire", &"reload", &"fire_pressed", &"jump_held"]

var is_host := false
var active := false
var remote_ready := false
var host_map_id := "D01"
var room_map_id := "D01"
var _peer: ENetMultiplayerPeer
var _remote_id := 0
var _sent_inputs: Array[PackedByteArray] = []
var _last_sent := -1
var _last_received := -1
var _command_credit := float(INPUT_HISTORY)
var _credit_time_us := 0
var _join_timeout := Timer.new()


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


func _send_protocol(id: int) -> void:
	# Let the guest introduce its protocol. An old guest must never be asked
	# to parse a newer handshake before the host has checked its version.
	if not is_host:
		(multiplayer as SceneMultiplayer).send_auth(id, DUEL_PROTOCOL.to_ascii_buffer())


func _check_protocol(id: int, data: PackedByteArray) -> void:
	var scene_api := multiplayer as SceneMultiplayer
	if is_host:
		if data == DUEL_PROTOCOL.to_ascii_buffer():
			room_map_id = host_map_id
			scene_api.send_auth(id, ("%s:%s" % [DUEL_PROTOCOL, host_map_id]).to_ascii_buffer())
			scene_api.complete_auth(id)
			return
		state_changed.emit("双方的联机版本不同。房间继续等待。")
		scene_api.disconnect_peer(id)
	else:
		var reply := data.get_string_from_ascii()
		var prefix := DUEL_PROTOCOL + ":"
		if reply.begins_with(prefix):
			var candidate := reply.trim_prefix(prefix)
			if candidate in VALID_MAPS:
				room_map_id = candidate
				scene_api.complete_auth(id)
				return
		scene_api.disconnect_peer(id)


func _protocol_failed(_id: int) -> void:
	if not active:
		return
	var message := "联机握手未完成，请确认双方使用相同版本。"
	if is_host:
		state_changed.emit(message + " 房间继续等待。")
	else:
		# SceneMultiplayer is still polling this peer inside its authentication
		# signal. Release it after polling returns, unless the session changed.
		_finish_failed_handshake.call_deferred(_peer, message)


func _finish_failed_handshake(peer: ENetMultiplayerPeer, message: String) -> void:
	if _peer == peer and active and not remote_ready:
		_close_session(message)


func start_host(port: int, map_id: String = "D01") -> int:
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if active:
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, 1, 4)
	if result != OK:
		state_changed.emit("房间创建失败，请检查端口是否被占用。")
		return result
	_peer = peer
	active = true
	is_host = true
	host_map_id = map_id if map_id in VALID_MAPS else "D01"
	room_map_id = host_map_id
	multiplayer.multiplayer_peer = peer
	state_changed.emit("主机正在等待另一名玩家。")
	return OK


func join_host(address: String, port: int) -> int:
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
	multiplayer.multiplayer_peer = peer
	_join_timeout.start()
	state_changed.emit("正在连接房主……")
	return OK


func leave() -> void:
	if active:
		_close_session("已离开房间。")


func _close_session(message: String) -> void:
	_join_timeout.stop()
	var had_remote := remote_ready
	active = false
	is_host = false
	_reset_remote()
	if _peer != null:
		if multiplayer.multiplayer_peer == _peer:
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_peer.close()
		_peer = null
	if had_remote:
		peer_departed.emit()
	state_changed.emit(message)


func _reset_remote() -> void:
	remote_ready = false
	_remote_id = 0
	_sent_inputs.clear()
	_last_sent = -1
	_last_received = -1
	_command_credit = float(INPUT_HISTORY)
	_credit_time_us = Time.get_ticks_usec()


func _on_peer_connected(id: int) -> void:
	if active and is_host and not remote_ready and id > HOST_ID:
		_remote_id = id
		remote_ready = true
		_credit_time_us = Time.get_ticks_usec()
		state_changed.emit("另一名玩家已加入。")
		peer_arrived.emit()


func _on_peer_disconnected(id: int) -> void:
	if active and is_host and remote_ready and id == _remote_id:
		_reset_remote()
		peer_departed.emit()
		state_changed.emit("对方已离开，房间继续等待玩家。")


func _on_connected() -> void:
	if active and not is_host and not remote_ready:
		_join_timeout.stop()
		_remote_id = HOST_ID
		remote_ready = true
		state_changed.emit("已连接房主。")
		peer_arrived.emit()


func _on_connection_failed() -> void:
	if active and not is_host:
		_close_session("连接失败，请检查房主地址和端口。")


func _on_join_timeout() -> void:
	if active and not is_host and not remote_ready:
		_close_session("连接超时。请确认房间有空位，双方在同一局域网，并核对房主地址和 UDP 端口。")


func _on_server_disconnected() -> void:
	if active and not is_host:
		if remote_ready:
			_close_session("与房主的连接已断开。")
		else:
			_finish_failed_handshake.call_deferred(_peer, "联机握手未完成，请确认双方使用相同版本。")


# Repeat unacknowledged commands oldest first. Position, damage and hits travel from the host.
func send_input(command: Dictionary) -> void:
	if not remote_ready or is_host:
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
	encoded.encode_float(4, move.x)
	encoded.encode_float(8, move.y)
	encoded.encode_float(12, yaw)
	encoded.encode_float(16, pitch)
	var buttons := 0
	for i in BUTTONS.size():
		if command.get(BUTTONS[i], false):
			buttons |= 1 << i
	encoded.encode_u16(20, buttons)
	encoded.encode_s16(22, clampi(int(command.get("weapon", -1)), -1, TrialFighter.KNIFE))
	encoded.encode_u32(24, command.get("epoch", 0))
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
	if not is_host or not remote_ready or multiplayer.get_remote_sender_id() != _remote_id:
		return
	if batch.is_empty() or batch.size() > INPUT_BYTES * INPUT_HISTORY or batch.size() % INPUT_BYTES != 0:
		return
	var now := Time.get_ticks_usec()
	var elapsed := float(now - _credit_time_us) / 1000000.0
	_command_credit = minf(float(INPUT_HISTORY), _command_credit + elapsed * float(Engine.physics_ticks_per_second) * 1.1)
	_credit_time_us = now
	for offset in range(0, batch.size(), INPUT_BYTES):
		var seq := batch.decode_u32(offset)
		if seq <= _last_received or seq > MAX_SEQUENCE or _command_credit < 1.0:
			continue
		var move := Vector2(batch.decode_float(offset + 4), batch.decode_float(offset + 8))
		var yaw := batch.decode_float(offset + 12)
		var pitch := batch.decode_float(offset + 16)
		var weapon := batch.decode_s16(offset + 22)
		if not move.is_finite() or absf(move.x) > 1.01 or absf(move.y) > 1.01:
			continue
		if not is_finite(yaw) or absf(yaw) > 100000.0 or not is_finite(pitch) or absf(pitch) > PI * 0.5 + 0.001:
			continue
		if weapon < -1 or weapon > TrialFighter.KNIFE:
			continue
		var command := {"seq": seq, "move": move.limit_length(1.0), "yaw": wrapf(yaw, -PI, PI), "pitch": pitch}
		command["epoch"] = batch.decode_u32(offset + 24)
		if weapon >= 0:
			command["weapon"] = weapon
		var buttons := batch.decode_u16(offset + 20)
		for i in BUTTONS.size():
			command[BUTTONS[i]] = (buttons & (1 << i)) != 0
		_command_credit -= 1.0
		_last_received = seq
		input_received.emit(command)


func send_snapshot(state: Dictionary) -> void:
	if is_host and remote_ready:
		var raw := var_to_bytes(state)
		if raw.size() <= MAX_SNAPSHOT_BYTES:
			_receive_snapshot.rpc_id(_remote_id, raw.compress(FileAccess.COMPRESSION_FASTLZ), raw.size())


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_snapshot(payload: PackedByteArray, raw_size: int) -> void:
	if raw_size <= 0 or raw_size > MAX_SNAPSHOT_BYTES or not _accept_host_packet(payload, MAX_SNAPSHOT_BYTES):
		return
	var raw := payload.decompress(raw_size, FileAccess.COMPRESSION_FASTLZ)
	if raw.size() != raw_size:
		return
	var decoded: Variant = bytes_to_var(raw)
	if decoded is Dictionary:
		var ack: int = decoded.get("ack", -1)
		while not _sent_inputs.is_empty() and _sent_inputs[0].decode_u32(0) <= ack:
			_sent_inputs.pop_front()
		snapshot_received.emit(decoded)


func send_shot(event: Dictionary) -> void:
	if is_host and remote_ready:
		var payload := var_to_bytes(event)
		if payload.size() <= MAX_SHOT_BYTES:
			_receive_shot.rpc_id(_remote_id, payload)


@rpc("authority", "call_remote", "reliable", 3)
func _receive_shot(payload: PackedByteArray) -> void:
	if not _accept_host_packet(payload, MAX_SHOT_BYTES):
		return
	var decoded: Variant = bytes_to_var(payload)
	if decoded is Dictionary:
		shot_received.emit(decoded)


func _accept_host_packet(payload: PackedByteArray, limit: int) -> bool:
	return remote_ready and not is_host and multiplayer.get_remote_sender_id() == HOST_ID and not payload.is_empty() and payload.size() <= limit
