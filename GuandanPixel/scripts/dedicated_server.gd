extends Node
## 互联网对战中继服务器（可用 `godot --headless --path <工程> res://scenes/DedicatedServer.tscn` 启动）
## 仅按房间码转发 JSON 行，不解析牌局逻辑；权威在房主客户端。

const DEFAULT_PORT := 7088
var _server := TCPServer.new()
var _peers: Array = []
var _rooms: Dictionary = {}      # peer -> room_code
var _names: Dictionary = {}


func _ready() -> void:
	var port := DEFAULT_PORT
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.split("=")[1])
	var err := _server.listen(port, "0.0.0.0")
	if err != OK:
		push_error("Relay listen failed on port %d: %d" % [port, err])
		get_tree().quit(1)
		return
	print("[GuandanRelay] listening 0.0.0.0:%d" % port)


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		var p := _server.take_connection()
		_peers.append(p)
		_rooms[p] = ""
		print("[GuandanRelay] new connection, total=%d" % _peers.size())
	for i in range(_peers.size() - 1, -1, -1):
		var p: StreamPeerTCP = _peers[i]
		if p == null or p.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_leave(p)
			continue
		var avail := p.get_available_bytes()
		if avail <= 0:
			continue
		var res := p.get_data(avail)
		if res[0] != OK:
			_leave(p)
			continue
		var text := str(res[1].get_string_from_utf8())
		var buf: String = str(_names.get(p, "")) + text
		var lines := buf.split("\n", false)
		_names[p] = lines[-1] if lines.size() > 0 else ""
		for j in range(lines.size() - 1):
			_handle_line(p, lines[j].strip_edges())


func _handle_line(p: StreamPeerTCP, line: String) -> void:
	if line.is_empty():
		return
	var obj = JSON.parse_string(line)
	if not (obj is Dictionary):
		return
	var room: String = str(_rooms.get(p, ""))
	if str(obj.get("t", "")) == "relay_join" and room.is_empty():
		room = str(obj.get("room", "GUEST")).to_upper().substr(0, 12)
		_rooms[p] = room
		var count := 0
		for other in _peers:
			if _rooms.get(other, "") == room:
				count += 1
		_send(p, {"t": "relay_ok", "room": room, "role": obj.get("role", "client"), "players": count})
		print("[GuandanRelay] %s joined room %s (players=%d)" % [obj.get("role", "?"), room, count])
		return
	if room.is_empty():
		_send(p, {"t": "error", "msg": "请先加入房间"})
		return
	# 原样转发给同房间其他连接
	for other in _peers:
		if other != p and _rooms.get(other, "") == room and other.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			other.put_data((line + "\n").to_utf8_buffer())


func _send(p: StreamPeerTCP, msg: Dictionary) -> void:
	if p.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		p.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())


func _leave(p: StreamPeerTCP) -> void:
	var room: String = str(_rooms.get(p, ""))
	p.disconnect_from_host()
	_peers.erase(p)
	_rooms.erase(p)
	_names.erase(p)
	if not room.is_empty():
		for other in _peers:
			if _rooms.get(other, "") == room:
				_send(other, {"t": "peer_left", "room": room})
	print("[GuandanRelay] connection left, total=%d" % _peers.size())
