class_name RelayPeer
extends MultiplayerPeerExtension
## Internet co-op: a MultiplayerPeer that sends everything through the relay server (relay/ in
## the repository, on Cloudflare) over one WebSocket, so phones on mobile data or behind any
## router reach each other without port forwarding. Godot's RPCs work over it unchanged; the
## host is peer 1, the others get ids from the relay.
##
## Host: open_host(url), then `code` holds the 6-digit game code the others type in.
## Join: open_join(url, code).
## Packets are batched and sent at most FLUSH_HZ times a second (one WebSocket frame each), which
## keeps the relay's message count, and so its free-plan use, low.

const FLUSH_HZ := 30.0
## Drop unreliable packets (positions, sent again and again) while this much is still waiting to
## go out, so a bad connection does not build up seconds of lag.
const BACKLOG_LIMIT := 48 * 1024
const PING_SECONDS := 20.0
const HEADER := 9

var code := ""
## Why the connection failed or ended, in words for the menu ("" if nobody said).
var error_text := ""

var _ws := WebSocketPeer.new()
var _status := CONNECTION_DISCONNECTED
var _id := 0
var _server := false
var _target := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _refuse := false
var _in: Array = []                  # [from, channel, mode, PackedByteArray]
var _out := PackedByteArray()
var _last_flush := 0
var _last_sent := 0
var _peers := {}                     # peer id -> true (host: the others; client: {1})
var _retries := 0
var _url := ""


func open_host(url: String) -> Error:
	_server = true
	_id = 1
	_url = url.trim_suffix("/")
	return _open(_url + "/host")


func open_join(url: String, game_code: String) -> Error:
	_server = false
	_id = 0
	code = game_code
	_url = url.trim_suffix("/")
	return _open("%s/join/%s" % [_url, game_code])


func _open(full: String) -> Error:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_ws.outbound_buffer_size = 1 << 20
	_ws.max_queued_packets = 4096
	var err := _ws.connect_to_url(full)
	_status = CONNECTION_CONNECTING if err == OK else CONNECTION_DISCONNECTED
	if err != OK:
		error_text = "Could not reach the co-op server (error %d)" % err
	return err


# --- MultiplayerPeer ---------------------------------------------------------------------------
func _poll() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			if _ws.was_string_packet():
				_control(pkt.get_string_from_utf8())
			else:
				_records(pkt)
		var now := Time.get_ticks_msec()
		if _status == CONNECTION_CONNECTED:
			if not _out.is_empty() and now - _last_flush >= int(1000.0 / FLUSH_HZ):
				_ws.send(_out, WebSocketPeer.WRITE_MODE_BINARY)
				_out = PackedByteArray()
				_last_flush = now
				_last_sent = now
			elif now - _last_sent > int(PING_SECONDS * 1000.0):
				_ws.send_text("ping")
				_last_sent = now
	elif st == WebSocketPeer.STATE_CLOSED:
		if error_text == "":
			var why := _ws.get_close_reason()
			if why != "" and why != "bye":
				error_text = why
			elif _status == CONNECTION_CONNECTING:
				error_text = "Could not reach the co-op server: check the internet connection"
			else:
				error_text = "Lost the connection to the co-op server"
		_drop_all()


func _control(text: String) -> void:
	if text == "pong":
		return
	var m: Variant = JSON.parse_string(text)
	if not m is Dictionary:
		return
	match str(m.get("t", "")):
		"welcome":
			_id = int(m.get("id", 0))
			code = str(m.get("code", code))
			_status = CONNECTION_CONNECTED
			_last_flush = Time.get_ticks_msec()
			_last_sent = _last_flush
			if not _server:
				_peers[1] = true
				peer_connected.emit(1)
		"join":
			var id := int(m.get("id", 0))
			if _server and id > 1 and not _peers.has(id):
				if _refuse:
					_ws.send_text(JSON.stringify({"t": "kick", "id": id}))
					return
				_peers[id] = true
				peer_connected.emit(id)
		"leave":
			var id := int(m.get("id", 0))
			if _peers.erase(id):
				peer_disconnected.emit(id)
		"error":
			var why := str(m.get("why", ""))
			if why == "retry" and _server and _retries < 3:
				_retries += 1                      # that random code was taken: try another
				_open(_url + "/host")
				return
			error_text = why


func _records(pkt: PackedByteArray) -> void:
	var at := 0
	while at + HEADER <= pkt.size():
		var from := pkt.decode_s32(at)
		var cm := pkt[at + 4]
		var n := pkt.decode_u32(at + 5)
		at += HEADER
		if at + n > pkt.size():
			break
		if _peers.has(from):
			_in.append([from, cm >> 2, cm & 3, pkt.slice(at, at + n)])
		at += n


func _drop_all() -> void:
	var was := _peers.keys()
	_peers.clear()
	_in.clear()
	_out = PackedByteArray()
	_status = CONNECTION_DISCONNECTED
	for id in was:
		peer_disconnected.emit(id)


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if _mode != TRANSFER_MODE_RELIABLE and _ws.get_current_outbound_buffered_amount() + _out.size() > BACKLOG_LIMIT:
		return OK                            # stale soon anyway: drop it
	var head := PackedByteArray()
	head.resize(HEADER)
	head.encode_s32(0, _target if _server else 1)
	head[4] = (_channel << 2) | (_mode & 3)
	head.encode_u32(5, buffer.size())
	_out.append_array(head)
	_out.append_array(buffer)
	return OK


func _get_available_packet_count() -> int:
	return _in.size()


func _get_packet_script() -> PackedByteArray:
	if _in.is_empty():
		return PackedByteArray()
	return _in.pop_front()[3]


func _get_packet_peer() -> int:
	return _in[0][0] if not _in.is_empty() else 0


func _get_packet_channel() -> int:
	return _in[0][1] if not _in.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return (_in[0][2] if not _in.is_empty() else TRANSFER_MODE_RELIABLE) as TransferMode


func _get_max_packet_size() -> int:
	return 1 << 20


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _server


func _is_server_relay_supported() -> bool:
	return false


func _set_refuse_new_connections(enable: bool) -> void:
	_refuse = enable


func _is_refusing_new_connections() -> bool:
	return _refuse


func _get_connection_status() -> ConnectionStatus:
	return _status


func _disconnect_peer(peer: int, _force: bool) -> void:
	if _server and _peers.erase(peer):
		_ws.send_text(JSON.stringify({"t": "kick", "id": peer}))
		peer_disconnected.emit(peer)


func _close() -> void:
	if _status != CONNECTION_DISCONNECTED and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if not _out.is_empty():
			_ws.send(_out, WebSocketPeer.WRITE_MODE_BINARY)
		_ws.close(1000, "bye")
	_peers.clear()
	_in.clear()
	_out = PackedByteArray()
	_status = CONNECTION_DISCONNECTED
