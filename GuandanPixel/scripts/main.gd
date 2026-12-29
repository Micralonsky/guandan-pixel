extends Node2D
## 入口：大厅 ↔ 牌桌切换、局域网/互联网建房与加入

@onready var lobby: Control = $Lobby
@onready var table: Control = $Table


func _ready() -> void:
	PixelFX.viewport_size = get_viewport_rect().size
	lobby.start_local.connect(_on_start_local)
	lobby.host_session.connect(_on_host_session)
	lobby.join_session.connect(_on_join_session)
	table.back_requested.connect(_on_back)
	Net.connected.connect(_on_net_connected)
	Net.disconnected.connect(_on_net_disconnected)
	_maybe_smoke()


## 命令行自测 / 演示：`godot --headless --path . --quit-after 900 -- --smoke`
func _maybe_smoke() -> void:
	if OS.get_cmdline_user_args().has("--verify"):
		add_child(load("res://scripts/selftest.gd").new())
		return
	if not OS.get_cmdline_user_args().has("--smoke"):
		return
	var cfg := {"mode": "solo", "start_level": 2, "seats": [
		{"name": "你", "gender": "male", "is_ai": true, "voice_id": "male_a", "avatar": 0, "style": "steady"},
		{"name": "阿花", "gender": "female", "is_ai": true, "voice_id": "female_a", "avatar": 3, "style": "aggressive"},
		{"name": "老K", "gender": "male", "is_ai": true, "voice_id": "male_b", "avatar": 1, "style": "steady"},
		{"name": "小柚", "gender": "female", "is_ai": true, "voice_id": "female_b", "avatar": 4, "style": "bomber"},
	]}
	_on_start_local(cfg)
	var t := Timer.new()
	t.wait_time = 2.0
	t.autostart = true
	t.timeout.connect(func():
		if GameState.phase == "round_end":
			table._on_result_action("continue")
			table._on_result_action("confirm")
		print("[SMOKE] round=%d level=%d phase=%s turn=%d counts=%s" % [
			GameState.round_no, GameState.level, GameState.phase, GameState.current_turn,
			str(GameState.hands.map(func(h: Array): return h.size()))]))
	add_child(t)


func _on_start_local(cfg: Dictionary) -> void:
	lobby.visible = false
	table.visible = true
	table.start_as_authority(cfg)


func _on_host_session(cfg: Dictionary) -> void:
	var ok := false
	if str(cfg["mode"]) == "lan":
		ok = Net.start_lan_host(7088)
	else:
		ok = Net.connect_relay(str(cfg.get("relay", "127.0.0.1")),
			str(cfg.get("room_code", "GUANDAN")), true, 7088)
	if not ok:
		lobby.set_status("创建房间失败：端口被占用或无法连接中继")
		AudioFX.play("pass")
		return
	lobby.visible = false
	table.visible = true
	table.start_as_authority(cfg)
	_ping_wait()


func _on_join_session(mode: String, address: String, port: int, code: String) -> void:
	var ok := false
	if mode == "lan":
		ok = Net.connect_lan(address, port)
	else:
		ok = Net.connect_relay(address, code, false, port)
	if not ok:
		lobby.set_status("连接失败：请检查地址、端口与防火墙设置")
		AudioFX.play("pass")
		return
	lobby.visible = false
	table.visible = true
	table.start_as_client({}, -1)


func _ping_wait() -> void:
	var mode := Net.transport
	if mode == "direct_server":
		Voice.speak("male_a", "deal", "房间已创建：%s:%d，等待其他玩家加入" % [Net.local_ip(), 7088])
	elif mode == "relay_host":
		Voice.speak("male_a", "deal", "房间码 %s 已开启，等待玩家加入" % Net.room_code)


func _on_net_connected(info: Dictionary) -> void:
	lobby.set_status("已连接：%s" % str(info))


func _on_net_disconnected(reason: String) -> void:
	lobby.set_status(reason)
	table.visible = false
	lobby.visible = true


func _on_back() -> void:
	Net.disconnect_all()
	table.visible = false
	lobby.visible = true
	AudioFX.play("hover")
