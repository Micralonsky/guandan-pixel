extends Node
## 联机层：局域网直连（房主 TCPServer）与互联网房间码中继（dedicated_server.gd）
## 权威逻辑始终在房主侧，客户端只发送意图并接收状态快照。

signal connected(seat_or_info: Dictionary)
signal disconnected(reason: String)
signal message_received(msg: Dictionary, from_peer: Object)
signal client_joined(peer: Object)
signal client_left(peer: Object)

const DEFAULT_PORT := 7088

var is_authority: bool = true
var transport: String = "offline"   # offline / direct_server / direct_client / relay_host / relay_client
var room_code: String = ""
var _server: TCPServer
var _clients: Array = []            # Array[StreamPeerTCP]，仅 direct_server 使用
var _peer: StreamPeerTCP            # direct_client / relay_* 使用
var _lines: Dictionary = {}         # Object -> String（按行缓冲）


func _ready() -> void:
	_server = TCPServer.new()


func _process(_delta: float) -> void:
	if transport == "direct_server":
		_accept_clients()
		_poll_clients()
	elif _peer != null:
		_poll_peer(_peer)


func _accept_clients() -> void:
	while _server.is_listening() and _server.is_connection_available():
		var p := _server.take_connection()
		if p == null:
			continue
		_clients.append(p)
		_lines[p] = ""
		client_joined.emit(p)


func _poll_clients() -> void:
	for i in range(_clients.size() - 1, -1, -1):
		var p: StreamPeerTCP = _clients[i]
		if p == null or p.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_lines.erase(p)
			_clients.remove_at(i)
			client_left.emit(p)
			continue
		_read_lines(p, p)


func _poll_peer(p: StreamPeerTCP) -> void:
	if p.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		var was := transport
		_teardown()
		disconnected.emit("与服务器断开连接 (%s)" % was)
		return
	_read_lines(p, null)


func _read_lines(p: StreamPeerTCP, sender: Object) -> void:
	var avail := p.get_available_bytes()
	if avail <= 0:
		return
	var res := p.get_data(avail)
	if res[0] != OK:
		return
	var chunk := str(res[1].get_string_from_utf8())
	var buf: String = str(_lines.get(p, "")) + chunk
	var parts := buf.split("\n", false)
	_lines[p] = parts[-1] if parts.size() > 0 else ""
	for i in range(parts.size() - 1):
		var line := parts[i].strip_edges()
		if line.is_empty():
			continue
		var parsed = JSON.parse_string(line)
		if parsed is Dictionary:
			message_received.emit(parsed, sender)


## 局域网房主：监听本机端口
func start_lan_host(port: int = DEFAULT_PORT) -> bool:
	_teardown()
	var err := _server.listen(port, "0.0.0.0")
	if err != OK:
		return false
	transport = "direct_server"
	is_authority = true
	connected.emit({"role": "host", "port": port, "ip": local_ip()})
	return true


## 局域网玩家：直连房主 IP
func connect_lan(host: String, port: int = DEFAULT_PORT) -> bool:
	_teardown()
	var p := StreamPeerTCP.new()
	var err := p.connect_to_host(host, port)
	if err != OK:
		return false
	_peer = p
	_lines[p] = ""
	transport = "direct_client"
	is_authority = false
	connected.emit({"role": "client", "host": host, "port": port})
	return true


## 互联网房主：连接中继并注册房间码
func connect_relay(relay_host: String, code: String, as_host: bool, port: int = DEFAULT_PORT) -> bool:
	_teardown()
	var p := StreamPeerTCP.new()
	if p.connect_to_host(relay_host, port) != OK:
		return false
	_peer = p
	_lines[p] = ""
	room_code = code.to_upper()
	transport = "relay_host" if as_host else "relay_client"
	is_authority = as_host
	_send_raw({"t": "relay_join", "room": room_code, "role": "host" if as_host else "client"})
	connected.emit({"role": "host" if as_host else "client", "relay": relay_host, "room": room_code})
	return true


## 统一发送；direct_server 模式下可指定单个目标，否则广播/发给中继
func send(msg: Dictionary, target: Object = null) -> void:
	match transport:
		"direct_server":
			if target != null:
				_send_to_peer(target, msg)
			else:
				for p in _clients:
					_send_to_peer(p, msg)
		"direct_client", "relay_host", "relay_client":
			_send_raw(msg)
		_:
			pass


func _send_to_peer(p: Object, msg: Dictionary) -> void:
	var peer := p as StreamPeerTCP
	if peer == null or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	var bytes := (JSON.stringify(msg) + "\n").to_utf8_buffer()
	peer.put_data(bytes)


func _send_raw(msg: Dictionary) -> void:
	if _peer == null or _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	_peer.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())


func close_client(p: Object) -> void:
	var peer := p as StreamPeerTCP
	if peer != null:
		peer.disconnect_from_host()
		_clients.erase(peer)
		_lines.erase(peer)


func _teardown() -> void:
	if _server.is_listening():
		_server.stop()
	for p in _clients:
		if p != null:
			p.disconnect_from_host()
	_clients.clear()
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	_lines.clear()
	transport = "offline"
	is_authority = true


func disconnect_all() -> void:
	_teardown()
	disconnected.emit("已退出房间")


static func local_ip() -> String:
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10."):
			return ip
		if ip.begins_with("172."):
			var parts := ip.split(".")
			if parts.size() == 4 and int(parts[1]) >= 16 and int(parts[1]) <= 31:
				return ip
	return "127.0.0.1"
