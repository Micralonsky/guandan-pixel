extends Control
## 开局大厅：模式选择（单机AI / 局域网 / 互联网）、座位与男女配音配置

signal start_local(config: Dictionary)
signal host_session(config: Dictionary)
signal join_session(mode: String, address: String, port: int, code: String)
signal status_message(text: String)

const PANEL_BG := Color(0.08, 0.08, 0.19, 0.97)
const PANEL_IN := Color(0.16, 0.16, 0.32, 1.0)
const BORDER := Color(0.31, 0.31, 0.54, 1.0)
const GOLD := Color(1.0, 0.82, 0.4, 1.0)
const CYAN := Color(0.31, 0.80, 0.77, 1.0)
const PINK := Color(1.0, 0.54, 0.70, 1.0)
const CREAM := Color(0.97, 0.95, 0.88, 1.0)

var mode: String = "solo"
var is_host: bool = true
var seats_cfg: Array = []
var _mode_btns: Dictionary = {}
var _seat_cards: Array = []
var _addr_edit: LineEdit
var _code_edit: LineEdit
var _relay_edit: LineEdit
var _info_label: Label
var _status_label: Label
var _mode_hint: Label
var _avatar_atlas: Texture2D
var _host_row: HBoxContainer
var _net_options: VBoxContainer
var _file_dialog: FileDialog
var _upload_seat: int = -1


func _ready() -> void:
	_avatar_atlas = load("res://assets/avatars.png")
	seats_cfg = [
		{"name": "你", "gender": "male", "is_ai": false, "voice_id": "male_a", "avatar": 0, "style": "steady"},
		{"name": "阿花", "gender": "female", "is_ai": true, "voice_id": "female_a", "avatar": 3, "style": "aggressive"},
		{"name": "老K", "gender": "male", "is_ai": true, "voice_id": "male_b", "avatar": 1, "style": "steady"},
		{"name": "小柚", "gender": "female", "is_ai": true, "voice_id": "female_b", "avatar": 4, "style": "bomber"},
	]
	_build_ui()
	_refresh_mode()


func _make_style(bg: Color, border: Color, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.corner_radius_top_left = 0
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _make_button(text: String, w: int, h: int, accent: Color = CYAN) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_stylebox_override("normal", _make_style(PANEL_IN, accent, 2))
	b.add_theme_stylebox_override("hover", _make_style(accent.darkened(0.45), GOLD, 2))
	b.add_theme_stylebox_override("pressed", _make_style(accent.darkened(0.65), GOLD, 2))
	b.add_theme_stylebox_override("focus", _make_style(PANEL_IN, accent, 2))
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_font_size_override("font_size", 15)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _make_label(text: String, size: int = 14, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	return l


func _make_edit(placeholder: String, w: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(w, 30)
	e.add_theme_stylebox_override("normal", _make_style(Color(0.05, 0.05, 0.13), BORDER, 2))
	e.add_theme_stylebox_override("focus", _make_style(Color(0.05, 0.05, 0.13), GOLD, 2))
	e.add_theme_color_override("font_color", CREAM)
	e.add_theme_font_size_override("font_size", 14)
	return e


func def_panel(rect: Rect2, title: String) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", _make_style(PANEL_BG, BORDER, 3))
	var t := _make_label(title, 18, GOLD)
	t.position = Vector2(12, 8)
	p.add_child(t)
	var line := ColorRect.new()
	line.position = Vector2(10, 32)
	line.size = Vector2(rect.size.x - 20, 2)
	line.color = GOLD.darkened(0.35)
	p.add_child(line)
	return p


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.04, 0.11)
	add_child(bg)
	# 像素斜纹装饰
	for i in range(0, 960, 32):
		var d := ColorRect.new()
		d.position = Vector2(i, 0)
		d.size = Vector2(16, 540)
		d.color = Color(0.06, 0.06, 0.15)
		add_child(d)

	var title := _make_label("掼 蛋 像 素 局", 40, GOLD)
	title.position = Vector2(32, 10)
	add_child(title)
	var sub := _make_label("GUANDAN PIXEL  ·  TWO DECKS  ·  4 SEATS  ·  PIXEL FX", 13, CYAN)
	sub.position = Vector2(34, 60)
	add_child(sub)

	# 左侧模式面板
	var left := def_panel(Rect2(28, 90, 270, 404), "对战模式")
	add_child(left)
	var modes := [["solo", "单人 · AI 牌桌"], ["lan", "局域网对战"], ["internet", "互联网对战"]]
	for i in range(modes.size()):
		var b := _make_button(modes[i][1], 240, 40, GOLD if i == 0 else CYAN)
		b.position = Vector2(14, 46 + i * 48)
		b.pressed.connect(func(): _set_mode(modes[i][0]))
		left.add_child(b)
		_mode_btns[modes[i][0]] = b

	_host_row = HBoxContainer.new()
	_host_row.position = Vector2(14, 204)
	var host_b := _make_button("创建房间", 114, 32, GOLD)
	var join_b := _make_button("加入房间", 114, 32, CYAN)
	host_b.pressed.connect(func(): _set_host(true))
	join_b.pressed.connect(func(): _set_host(false))
	_host_row.add_child(host_b)
	_host_row.add_child(join_b)
	left.add_child(_host_row)

	_net_options = VBoxContainer.new()
	_net_options.position = Vector2(14, 246)
	_net_options.custom_minimum_size = Vector2(242, 120)
	_net_options.add_theme_constant_override("separation", 8)
	var addr_row := HBoxContainer.new()
	addr_row.add_child(_make_label("地址", 13, CREAM))
	_addr_edit = _make_edit("192.168.1.10", 168)
	addr_row.add_child(_addr_edit)
	_net_options.add_child(addr_row)
	var code_row := HBoxContainer.new()
	code_row.add_child(_make_label("房号", 13, CREAM))
	_code_edit = _make_edit("GUANDAN", 168)
	code_row.add_child(_code_edit)
	_net_options.add_child(code_row)
	var relay_row := HBoxContainer.new()
	relay_row.add_child(_make_label("中继", 13, CREAM))
	_relay_edit = _make_edit("127.0.0.1", 168)
	_net_options.add_child(relay_row)
	left.add_child(_net_options)

	_mode_hint = _make_label("", 12, CYAN)
	_mode_hint.position = Vector2(14, 368)
	_mode_hint.size = Vector2(242, 30)
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_mode_hint)

	# 右侧座位配置面板
	var right := def_panel(Rect2(314, 90, 618, 404), "座位与 AI 配置（性别决定配音）")
	add_child(right)
	for i in range(4):
		var card := _build_seat_card(i)
		card.position = Vector2(12 + i * 149, 46)
		right.add_child(card)
		_seat_cards.append(card)
		_refresh_seat(i)

	_info_label = _make_label("", 13, PINK)
	_info_label.position = Vector2(12, 362)
	_info_label.size = Vector2(594, 34)
	right.add_child(_info_label)
	_refresh_seat(0)

	# 底部按钮
	var start_b := _make_button("开 始 牌 局", 220, 46, GOLD)
	start_b.position = Vector2(314, 500)
	start_b.pressed.connect(_on_start_pressed)
	add_child(start_b)
	var quit_b := _make_button("退出", 90, 46, BORDER)
	quit_b.position = Vector2(842, 500)
	quit_b.pressed.connect(func(): get_tree().quit())
	add_child(quit_b)
	_status_label = _make_label("提示：点头像换内置款，或上传本地图片", 13, CREAM)
	_status_label.size = Vector2(276, 30)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.position = Vector2(32, 512)
	add_child(_status_label)
	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp ; 图片文件"])
	_file_dialog.use_native_dialog = true
	_file_dialog.title = "选择本地头像图片"
	_file_dialog.file_selected.connect(_on_avatar_file_selected)
	add_child(_file_dialog)


func _build_seat_card(idx: int) -> Panel:
	var p := Panel.new()
	p.size = Vector2(142, 308)
	p.add_theme_stylebox_override("panel", _make_style(Color(0.11, 0.11, 0.24), BORDER, 2))
	var header := _make_label("座位 %d · %s" % [idx + 1, "下家" if idx == 1 else ("对家" if idx == 2 else ("上家" if idx == 3 else "本座"))], 13, GOLD)
	header.position = Vector2(8, 6)
	p.add_child(header)
	var av := _AvatarPreview.new()
	av.position = Vector2(39, 30)
	av.atlas = _avatar_atlas
	av.avatar_clicked.connect(func():
		seats_cfg[idx]["avatar"] = (int(seats_cfg[idx]["avatar"]) + 1) % 6
		seats_cfg[idx]["avatar_b64"] = ""
		_refresh_seat(idx)
		AudioFX.play("select"))
	p.add_child(av)
	var name_e := _make_edit("昵称", 122)
	name_e.position = Vector2(10, 104)
	name_e.max_length = 10
	name_e.caret_blink = true
	name_e.select_all_on_focus = false
	p.add_child(name_e)
	var gender_b := _make_button("男", 58, 28, PINK)
	gender_b.position = Vector2(10, 142)
	p.add_child(gender_b)
	var role_b := _make_button("真人", 58, 28, CYAN)
	role_b.position = Vector2(74, 142)
	p.add_child(role_b)
	var style_b := _make_button("稳健", 122, 28, BORDER)
	style_b.position = Vector2(10, 178)
	p.add_child(style_b)
	var voice_l := _make_label("配音：男声·云希", 12, CYAN)
	voice_l.position = Vector2(10, 214)
	voice_l.size = Vector2(124, 30)
	voice_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(voice_l)
	var tag_l := _make_label("", 12, PINK)
	tag_l.position = Vector2(10, 244)
	tag_l.size = Vector2(124, 28)
	tag_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(tag_l)
	var upload_b := _make_button("上传本地图片 ↑", 122, 24, CYAN)
	upload_b.position = Vector2(10, 276)
	upload_b.add_theme_font_size_override("font_size", 12)
	upload_b.pressed.connect(func(): _open_avatar_upload(idx))
	p.add_child(upload_b)

	name_e.text_changed.connect(func(txt: String):
		seats_cfg[idx]["name"] = txt.substr(0, 10)
		_refresh_seat(idx))
	gender_b.pressed.connect(func():
		var g := str(seats_cfg[idx]["gender"])
		seats_cfg[idx]["gender"] = "female" if g == "male" else "male"
		_apply_gender_voice(idx, false)
		_refresh_seat(idx)
		AudioFX.play("select")
		Voice.speak(str(seats_cfg[idx]["voice_id"]), "play", "%s：我出牌" % seats_cfg[idx]["name"], str(seats_cfg[idx]["gender"])))
	role_b.pressed.connect(func():
		seats_cfg[idx]["is_ai"] = not bool(seats_cfg[idx]["is_ai"])
		_refresh_seat(idx)
		AudioFX.play("select"))
	style_b.pressed.connect(func():
		var styles := ["steady", "aggressive", "bomber"]
		var cur := styles.find(str(seats_cfg[idx]["style"]))
		seats_cfg[idx]["style"] = styles[(cur + 1) % 3]
		_apply_gender_voice(idx, false)
		_refresh_seat(idx)
		AudioFX.play("hover"))

	p.set_meta("avatar", av)
	p.set_meta("name_edit", name_e)
	p.set_meta("gender_btn", gender_b)
	p.set_meta("role_btn", role_b)
	p.set_meta("style_btn", style_b)
	p.set_meta("voice_label", voice_l)
	p.set_meta("tag_label", tag_l)
	return p


class _AvatarPreview extends Control:
	signal avatar_clicked
	var atlas: Texture2D
	var custom_tex: Texture2D
	var avatar_index: int = 0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _draw() -> void:
		draw_rect(Rect2(-2, -2, 68, 68), Color(1.0, 0.82, 0.4))
		if custom_tex != null:
			draw_texture_rect(custom_tex, Rect2(0, 0, 64, 64), false)
		elif atlas != null:
			draw_texture_rect_region(atlas, Rect2(0, 0, 64, 64), Rect2(float(avatar_index * 32), 0, 32, 32))
		# 右下角小箭头，提示可点击换头像 / 还原
		draw_rect(Rect2(52, 52, 14, 14), Color(0.06, 0.06, 0.16))
		draw_rect(Rect2(52, 52, 14, 2), Color(0.31, 0.80, 0.77))
		draw_rect(Rect2(52, 52, 2, 14), Color(0.31, 0.80, 0.77))
		draw_rect(Rect2(56, 58, 7, 2), Color(0.31, 0.80, 0.77))
		draw_rect(Rect2(61, 56, 2, 2), Color(0.31, 0.80, 0.77))
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			avatar_clicked.emit()
			accept_event()
	func set_avatar(i: int) -> void:
		avatar_index = clampi(i, 0, 5)
		queue_redraw()
	func set_custom_tex(t: Texture2D) -> void:
		custom_tex = t
		queue_redraw()


func _open_avatar_upload(idx: int) -> void:
	_upload_seat = idx
	if _file_dialog != null:
		_file_dialog.popup_centered(Vector2i(700, 460))


func _on_avatar_file_selected(path: String) -> void:
	if _upload_seat < 0 or _upload_seat >= seats_cfg.size():
		return
	var b64 := AvatarUtil.pixel_b64_from_file(path)
	if b64.is_empty():
		_status_label.text = "图片读取失败，请选择 PNG / JPG / WebP 图片"
		AudioFX.play("pass")
		return
	seats_cfg[_upload_seat]["avatar_b64"] = b64
	_refresh_seat(_upload_seat)
	_status_label.text = "%s：已上传头像（32×32 像素化）" % seats_cfg[_upload_seat]["name"]
	AudioFX.play("select")


func _apply_gender_voice(idx: int, reset_avatar: bool = false) -> void:
	var g := str(seats_cfg[idx]["gender"])
	var st := str(seats_cfg[idx]["style"])
	var base := 0 if g == "male" else 3
	var sub := 0
	if g == "male":
		sub = 1 if st != "steady" else 0
	else:
		sub = 1 if st == "bomber" else 0
	if reset_avatar:
		seats_cfg[idx]["avatar"] = base + sub
	seats_cfg[idx]["voice_id"] = (
		"male_a" if (g == "male" and sub == 0) else
		"male_b" if g == "male" else
		"female_a" if sub == 0 else "female_b")


func _refresh_seat(idx: int) -> void:
	var p: Panel = _seat_cards[idx]
	var cfg: Dictionary = seats_cfg[idx]
	_apply_gender_voice(idx, false)
	var av: _AvatarPreview = p.get_meta("avatar")
	av.set_avatar(int(cfg["avatar"]))
	av.set_custom_tex(AvatarUtil.texture_from_b64(str(cfg.get("avatar_b64", ""))))
	var ne: LineEdit = p.get_meta("name_edit")
	# 正在输入时不要回写文本，否则光标会被重置到末尾、输入被截断回滚
	if not ne.has_focus() and ne.text != str(cfg["name"]):
		ne.text = str(cfg["name"])
	var gb: Button = p.get_meta("gender_btn")
	gb.text = "男" if str(cfg["gender"]) == "male" else "女"
	var rb: Button = p.get_meta("role_btn")
	rb.text = "AI" if bool(cfg["is_ai"]) else "真人"
	var sb: Button = p.get_meta("style_btn")
	var style_cn := {"steady": "性格：稳健", "aggressive": "性格：激进", "bomber": "性格：炸弹狂"}
	sb.text = str(style_cn.get(str(cfg["style"]), "性格：稳健"))
	sb.disabled = not bool(cfg["is_ai"])
	var vl: Label = p.get_meta("voice_label")
	vl.text = "配音：%s" % ("女声·晓晓/晓伊" if str(cfg["gender"]) == "female" else "男声·云希/云健")
	var tl: Label = p.get_meta("tag_label")
	if not str(cfg.get("avatar_b64", "")).is_empty():
		tl.text = "自定义头像 · 点击头像还原"
	else:
		tl.text = ("AI 自动出牌" if bool(cfg["is_ai"]) else "由开局人操作") + " · 内置 %d/6" % (int(cfg["avatar"]) + 1)
	if _info_label != null:
		_info_label.text = "当前配置：%d 真人 + %d AI（开局人可自由调整；无真人时也可全部设为 AI 观战）" % [
			4 - _ai_count(), _ai_count()]


func _ai_count() -> int:
	var n := 0
	for c in seats_cfg:
		if bool(c.get("is_ai", false)):
			n += 1
	return n


func _set_mode(m: String) -> void:
	mode = m
	_refresh_mode()
	AudioFX.play("select")


func _set_host(v: bool) -> void:
	is_host = v
	_refresh_mode()
	AudioFX.play("select")


func _refresh_mode() -> void:
	for k in _mode_btns.keys():
		var b: Button = _mode_btns[k]
		b.add_theme_stylebox_override("normal", _make_style(PANEL_IN, GOLD if k == mode else BORDER, 2))
	_host_row.visible = mode != "solo"
	_net_options.visible = mode != "solo"
	_code_edit.visible = mode == "internet"
	_relay_edit.visible = mode == "internet"
	_addr_edit.visible = mode == "lan" or (mode == "internet" and is_host)
	match mode:
		"solo":
			_mode_hint.text = "本机直接开局，AI 自动出牌并带男女配音。"
			_addr_edit.placeholder_text = ""
		"lan":
			_mode_hint.text = "房间主监听 7088 端口，同一 Wi-Fi 下输入房主 IP 加入。"
			_addr_edit.placeholder_text = "房主局域网 IP" if not is_host else "房主IP（创建时自动显示）"
			if is_host and _addr_edit.text.is_empty():
				_addr_edit.text = Net.local_ip()
		"internet":
			_mode_hint.text = "通过公网中继转发，需在 VPS 运行 DedicatedServer.tscn。"
			_code_edit.placeholder_text = "6位房间码，如 GUANDAN"
			_relay_edit.placeholder_text = "公网中继 IP 或域名"


func _on_start_pressed() -> void:
	var cfg := {
		"mode": mode,
		"is_host": is_host,
		"seats": seats_cfg.duplicate(true),
		"start_level": 2,
	}
	AudioFX.play("play")
	match mode:
		"solo":
			start_local.emit(cfg)
		"lan":
			if is_host:
				host_session.emit(cfg)
			else:
				var addr := _addr_edit.text.strip_edges()
				if addr.is_empty():
					_status_label.text = "请填写房主的局域网 IP"
					return
				join_session.emit("lan", addr, 7088, "")
		"internet":
			var relay := _relay_edit.text.strip_edges()
			var code := _code_edit.text.strip_edges().to_upper()
			if relay.is_empty():
				relay = "127.0.0.1"
			if code.is_empty():
				code = "GUANDAN"
			if is_host:
				cfg["relay"] = relay
				cfg["room_code"] = code
				host_session.emit(cfg)
			else:
				join_session.emit("internet", relay, 7088, code)


func set_status(text: String) -> void:
	_status_label.text = text
