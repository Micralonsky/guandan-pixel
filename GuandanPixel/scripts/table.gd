extends Control
## 牌桌表现与交互层：像素桌面、手牌、四家出牌区、进贡还贡、AI 调度与联机同步

signal back_requested

const CARD_SCENE := preload("res://scenes/Card.tscn")
const SEAT_SCENE := preload("res://scenes/Seat.tscn")
const RESULT_OVERLAY_SCRIPT := preload("res://scripts/result_overlay.gd")
const GOLD := Color(1.0, 0.82, 0.4, 1.0)
const CYAN := Color(0.31, 0.80, 0.77, 1.0)
const CREAM := Color(0.97, 0.95, 0.88, 1.0)
const PINK := Color(1.0, 0.54, 0.70, 1.0)
const PANEL := Color(0.14, 0.14, 0.30, 0.96)
const BORDER := Color(0.31, 0.31, 0.54, 1.0)

var authority_mode: bool = true
var local_seat: int = 0
var my_hand: Array = []
var selected_ids: Array = []
var seats_cfg: Array = []
var _card_nodes: Array = []
var _seat_nodes: Array = []
var _fans: Array = []
var _hand_container: Control
var _top_label: Label
var _subtitle: Label
var _status: Label
var _tip_label: Label
var _sort_mode: int = 0
var _tribute_mode: String = ""     # "" / "tribute" / "return"
var _pending_turn_timer: float = 0.0
var _ai_delay: float = 0.85
var _peer_seats: Dictionary = {}
var _ui_atlas: Texture2D
var _card_atlas: Texture2D
var _avatar_atlas: Texture2D
var _result_overlay
var _btn_play: Button
var _btn_pass: Button
var _btn_hint: Button
var _btn_sort: Button
var _btn_back: Button
var _voice_toggle: Button
var _sfx_toggle: Button
var _bgm_toggle: Button
var _banner: Label
var _authority_connected: bool = false
var _client_my_turn: bool = false
var _client_last_play: Dictionary = {}
var _client_counts: Array = [27, 27, 27, 27]
var _client_finished: Array = [false, false, false, false]
var _client_level: int = 2


func _ready() -> void:
	_ui_atlas = load("res://assets/ui.png")
	_card_atlas = load("res://assets/cards.png")
	_avatar_atlas = load("res://assets/avatars.png")
	_build_ui()
	_connect_signals()
	PixelFX.shake_requested.connect(_on_shake)


func _make_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


func _make_btn(text: String, w: int, h: int, accent: Color = GOLD) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_stylebox_override("normal", _make_style(PANEL, accent))
	b.add_theme_stylebox_override("hover", _make_style(accent.darkened(0.5), GOLD))
	b.add_theme_stylebox_override("pressed", _make_style(accent.darkened(0.7), GOLD))
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_font_size_override("font_size", 14)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _make_lbl(text: String, size: int = 14, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	return l


func _build_ui() -> void:
	# 顶栏
	var top := ColorRect.new()
	top.position = Vector2(0, 0)
	top.size = Vector2(960, 36)
	top.color = Color(0.05, 0.05, 0.13, 0.98)
	add_child(top)
	_top_label = _make_lbl("掼蛋像素局  |  逆时针出牌  |  第1局  |  当前级牌 2  |  等待开局", 14, GOLD)
	_top_label.position = Vector2(14, 8)
	add_child(_top_label)
	_voice_toggle = _make_btn("配音:开", 72, 26, CYAN)
	_voice_toggle.position = Vector2(668, 5)
	_voice_toggle.pressed.connect(func():
		Voice.enabled = not Voice.enabled
		_voice_toggle.text = "配音:开" if Voice.enabled else "配音:关")
	add_child(_voice_toggle)
	_sfx_toggle = _make_btn("音效:开", 72, 26, CYAN)
	_sfx_toggle.position = Vector2(746, 5)
	_sfx_toggle.pressed.connect(func():
		AudioFX.sfx_enabled = not AudioFX.sfx_enabled
		_sfx_toggle.text = "音效:开" if AudioFX.sfx_enabled else "音效:关")
	add_child(_sfx_toggle)
	_bgm_toggle = _make_btn("BGM:关", 72, 26, CYAN)
	_bgm_toggle.position = Vector2(824, 5)
	_bgm_toggle.pressed.connect(func():
		AudioFX.bgm_enabled = not AudioFX.bgm_enabled
		_bgm_toggle.text = "BGM:开" if AudioFX.bgm_enabled else "BGM:关")
	add_child(_bgm_toggle)
	_btn_back = _make_btn("大厅", 54, 26, BORDER)
	_btn_back.position = Vector2(900, 5)
	_btn_back.pressed.connect(func(): back_requested.emit())
	add_child(_btn_back)

	# 四个座位（按 0下 / 1右 / 2上 / 3左 的牌桌方位）
	var seat_rects := [
		Rect2(10, 400, 150, 128),   # 0 本座（左下角）
		Rect2(802, 128, 148, 116),  # 1 下家（右）
		Rect2(390, 42, 180, 100),   # 2 对家（上）
		Rect2(10, 128, 148, 116),   # 3 上家（左）
	]
	for i in range(4):
		var s: PixelSeat = SEAT_SCENE.instantiate()
		s.position = seat_rects[i].position
		s.size = seat_rects[i].size
		add_child(s)
		_seat_nodes.append(s)

	# 四方位出牌展示
	var fan_rects := [
		Rect2(330, 276, 300, 80),   # 0
		Rect2(640, 204, 140, 80),   # 1
		Rect2(330, 156, 300, 80),   # 2
		Rect2(180, 204, 140, 80),   # 3
	]
	for i in range(4):
		var f := _PlayedFan.new()
		f.position = fan_rects[i].position
		f.size = fan_rects[i].size
		f.atlas = _card_atlas
		add_child(f)
		_fans.append(f)

	# 中央牌型横幅
	_banner = _make_lbl("", 20, GOLD)
	_banner.position = Vector2(390, 232)
	_banner.size = Vector2(180, 30)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_banner)

	# 字幕条
	_subtitle = _make_lbl("", 15, CREAM)
	_subtitle.position = Vector2(220, 254)
	_subtitle.size = Vector2(520, 26)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_subtitle)

	# 手牌容器（80x112 大牌重叠排布）
	_hand_container = Control.new()
	_hand_container.position = Vector2(168, 400)
	_hand_container.size = Vector2(784, 132)
	add_child(_hand_container)

	# 操作按钮
	var bar_y := 364
	_btn_sort = _make_btn("整理 [S]", 86, 30, BORDER)
	_btn_hint = _make_btn("提示 [Enter]", 104, 30, CYAN)
	_btn_pass = _make_btn("不出 [Esc]", 100, 30, PINK)
	_btn_play = _make_btn("出牌 [Space]", 116, 30, GOLD)
	var btns := [_btn_sort, _btn_hint, _btn_pass, _btn_play]
	var bx := 176
	for b in btns:
		b.position = Vector2(bx, bar_y)
		add_child(b)
		bx += int(b.custom_minimum_size.x) + 10
	_btn_sort.pressed.connect(_on_sort)
	_btn_hint.pressed.connect(_on_hint)
	_btn_pass.pressed.connect(_on_pass)
	_btn_play.pressed.connect(_on_play)

	_status = _make_lbl("", 13, CYAN)
	_status.position = Vector2(620, 369)
	_status.size = Vector2(260, 32)
	add_child(_status)
	_tip_label = _make_lbl("无百搭 · 级牌最大（大王＞小王＞级牌＞A）", 12, PINK)
	_tip_label.position = Vector2(24, 378)
	add_child(_tip_label)

	# 结算 / 升级确认弹窗（最后添加，保证覆盖在最上层）
	_result_overlay = Control.new()
	_result_overlay.set_script(RESULT_OVERLAY_SCRIPT)
	_result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.size = Vector2(960, 540)
	add_child(_result_overlay)
	_result_overlay.action.connect(_on_result_action)


func _connect_signals() -> void:
	Voice.subtitle.connect(func(text: String, vid: String, gender: String):
		_subtitle.text = text)
	Net.message_received.connect(_on_net_message)


func start_as_authority(cfg: Dictionary, seat: int = 0) -> void:
	authority_mode = true
	local_seat = seat
	seats_cfg = cfg["seats"].duplicate(true)
	if not _authority_connected:
		_authority_connected = true
		GameState.round_started.connect(_on_round_started)
		GameState.flipped.connect(func(starter: int, card: int):
			var r := GuandanRules.rank_of(card)
			var label: String = "小王" if r == 15 else ("大王" if r == 16 else str(GuandanRules.RANK_CHARS[r]))
			_subtitle.text = "翻牌 %s：%s 先出" % [label, seats_cfg[starter]["name"]])
		GameState.dealt.connect(_on_dealt)
		GameState.turn_changed.connect(_on_turn_changed)
		GameState.play_committed.connect(_on_play_committed)
		GameState.passed.connect(_on_passed)
		GameState.reported.connect(_on_reported)
		GameState.borrow_wind.connect(_on_borrow_wind)
		GameState.tribute_phase.connect(_on_tribute_phase)
		GameState.round_finished.connect(_on_round_finished)
		GameState.match_won.connect(_on_match_won)
	_setup_seats()
	GameState.start_match(cfg)


func start_as_client(cfg: Dictionary, seat: int) -> void:
	authority_mode = false
	local_seat = seat
	seats_cfg = cfg["seats"].duplicate(true)
	_setup_seats()


func _setup_seats() -> void:
	for i in range(4):
		if i < seats_cfg.size():
			_seat_nodes[i].setup(i, seats_cfg[i])


func _on_round_started(round_no: int, level: int) -> void:
	if _result_overlay != null:
		_result_overlay.hide_overlay()
	_top_label.text = "逆时针  |  第 %d 局  |  级牌 %s  |  %s" % [round_no, GuandanRules.RANK_CHARS[level],
		"房主权威" if authority_mode else "联机客户端"]
	AudioFX.play("deal")
	for f in _fans:
		f.clear()
	_banner.text = ""
	_clear_selection()
	if authority_mode:
		Net.send({"t": "round", "round_no": round_no, "level": level, "from_authority": true})


func _on_dealt(hands: Array) -> void:
	my_hand = hands[local_seat].duplicate()
	_rebuild_hand()
	for i in range(4):
		_seat_nodes[i].set_state(hands[i].size(), false, false)
	Voice.speak_seat(seats_cfg[local_seat], "deal", "%s：开始发牌" % seats_cfg[local_seat]["name"])
	if authority_mode:
		var counts := [hands[0].size(), hands[1].size(), hands[2].size(), hands[3].size()]
		for s in range(1, 4):
			if bool(seats_cfg[s].get("is_ai", false)):
				continue
			var msg := {"t": "deal", "hand": hands[s], "counts": counts,
				"to_seat": s, "from_authority": true}
			var peer: Object = _peer_seats.get(s, null)
			if Net.transport == "direct_server" and peer != null:
				Net.send(msg, peer)
			else:
				Net.send(msg)  # 中继广播，客户端按 to_seat 过滤


func _rebuild_hand() -> void:
	for c in _card_nodes:
		c.queue_free()
	_card_nodes.clear()
	if _sort_mode == 0:
		my_hand.sort_custom(GuandanRules._cmp_card)
	else:
		my_hand.sort_custom(func(a: int, b: int) -> bool:
			var sa := GuandanRules.suit_of(a)
			var sb := GuandanRules.suit_of(b)
			if sa != sb:
				return sa < sb
			return GuandanRules.rank_of(a) < GuandanRules.rank_of(b))
	var n := my_hand.size()
	var gap := mini(64.0, (760.0 - 80.0) / maxf(1.0, float(n - 1)))
	for i in range(n):
		var c: PixelCard = CARD_SCENE.instantiate()
		c.position = Vector2(i * gap, 12)
		c.set_card(my_hand[i])
		c.interactive = true
		c.card_clicked.connect(_on_card_clicked)
		_hand_container.add_child(c)
		_card_nodes.append(c)
	_refresh_selection_visual()


func _on_card_clicked(card: PixelCard) -> void:
	if _tribute_mode != "":
		_on_tribute_click(card.card_id)
		return
	if not _can_act():
		return
	var pos := selected_ids.find(card.card_id)
	if pos >= 0:
		selected_ids.remove_at(pos)
		card.set_selected(false)
	else:
		selected_ids.append(card.card_id)
		card.set_selected(true)
		PixelFX.play_effect("select", card.global_position + Vector2(20, 20))
	_refresh_tip()


func _refresh_selection_visual() -> void:
	for c in _card_nodes:
		var sel := selected_ids.has(c.card_id)
		c.set_selected(sel)
		c.z_index = 2 if sel else 0


func _clear_selection() -> void:
	selected_ids.clear()
	_refresh_selection_visual()
	_refresh_tip()


func _can_act() -> bool:
	if _result_overlay != null and _result_overlay.visible:
		return false
	if authority_mode:
		return GameState.phase == "playing" and GameState.current_turn == local_seat
	return _client_my_turn


func _on_turn_changed(seat: int, last_play: Dictionary) -> void:
	_update_turn_display(seat, last_play)
	if authority_mode:
		var is_ai := bool(seats_cfg[seat].get("is_ai", false))
		if is_ai:
			_pending_turn_timer = _ai_delay
		else:
			_pending_turn_timer = 0.0
			if seat == local_seat:
				Voice.speak_seat(seats_cfg[seat], "turn", "轮到你出牌了")
		broadcast_state()


func _update_turn_display(seat: int, last_play: Dictionary) -> void:
	for i in range(4):
		var cnt: int = int(GameState.hands[i].size()) if authority_mode else int(_client_counts[i])
		var fin: bool = bool(GameState.finish_order.has(i)) if authority_mode else bool(_client_finished[i])
		_seat_nodes[i].set_state(cnt, fin, seat == i)
	if last_play.is_empty():
		for f in _fans:
			f.clear()
		_banner.text = "自由出牌"
	else:
		_banner.text = GuandanRules.describe(last_play.get("interp", {}))
	var active := (seat == local_seat)
	_btn_play.disabled = not active
	_btn_pass.disabled = not active or last_play.is_empty()
	_btn_hint.disabled = not active
	_btn_sort.disabled = not active


func _process(delta: float) -> void:
	if authority_mode and _pending_turn_timer > 0:
		_pending_turn_timer -= delta
		if _pending_turn_timer <= 0:
			if GameState.phase == "playing" and bool(seats_cfg[GameState.current_turn].get("is_ai", false)):
				var s := GameState.current_turn
				Voice.speak_seat(seats_cfg[s], "think", "")
				GameState.ai_take_turn(s)


func _on_play_committed(seat: int, cards: Array, interp: Dictionary) -> void:
	_on_visual_play(seat, cards, interp)
	if authority_mode:
		Net.send({"t": "play", "seat": seat, "cards": cards, "from_authority": true,
			"interp": interp, "counts": _counts(), "finish_order": GameState.finish_order.duplicate()})
		Voice.speak_seat(seats_cfg[seat], _voice_line_for(interp), "")
		_pending_turn_timer = 0.0


func _on_visual_play(seat: int, cards: Array, interp: Dictionary) -> void:
	_seat_nodes[seat].show_play(cards, interp)
	for f in _fans:
		f.clear()
	_fans[seat].show_cards(cards)
	_banner.text = GuandanRules.describe(interp)
	var pos: Vector2 = (_fans[seat] as Control).global_position + Vector2(80, 28)
	var t := int(interp.get("type", 0))
	if t == GuandanRules.Type.JOKER_BOMB:
		PixelFX.play_effect("joker", pos)
	elif t == GuandanRules.Type.FLUSH_STRAIGHT:
		PixelFX.play_effect("flush", pos)
	elif t == GuandanRules.Type.BOMB:
		PixelFX.play_effect("bomb", pos)
	else:
		PixelFX.play_effect("play", pos)
	if seat == local_seat:
		my_hand = _remove_cards(my_hand, cards)
		_rebuild_hand()
		_clear_selection()


func _voice_line_for(interp: Dictionary) -> String:
	match int(interp.get("type", 0)):
		GuandanRules.Type.JOKER_BOMB:
			return "joker"
		GuandanRules.Type.FLUSH_STRAIGHT:
			return "flush"
		GuandanRules.Type.BOMB:
			return "bomb"
		_:
			return "play"


func _on_passed(seat: int) -> void:
	_seat_nodes[seat].show_play([], {})
	_fans[seat].clear()
	_banner.text = "%s 不出" % seats_cfg[seat]["name"]
	AudioFX.play("pass")
	Voice.speak_seat(seats_cfg[seat], "pass", "")
	if authority_mode:
		Net.send({"t": "pass", "seat": seat, "from_authority": true})


func _on_reported(seat: int, remaining: int) -> void:
	_seat_nodes[seat].set_reported(true)
	var line := "%s 报牌：还剩 %d 张" % [seats_cfg[seat]["name"], remaining]
	_subtitle.text = line
	Voice.speak_seat(seats_cfg[seat], "report", line)
	AudioFX.play("tribute")
	if authority_mode:
		Net.send({"t": "reported", "seat": seat, "remaining": remaining, "from_authority": true})


func _on_borrow_wind(seat: int, from_seat: int) -> void:
	var line := "%s 借风出牌（%s 走完无人压）" % [seats_cfg[seat]["name"], seats_cfg[from_seat]["name"]]
	_subtitle.text = line
	Voice.speak_seat(seats_cfg[seat], "borrow", line)
	AudioFX.play("select")
	if authority_mode:
		Net.send({"t": "borrow", "seat": seat, "from_seat": from_seat, "from_authority": true})


func _on_play() -> void:
	if not _can_act() or selected_ids.is_empty():
		return
	var last := GameState.last_play if authority_mode else _client_last_play
	var interp := Rules.validate_play(selected_ids, last, GameState.level if authority_mode else _client_level)
	if interp.is_empty():
		_status.text = "牌型不合法或压不过上家！"
		AudioFX.play("pass")
		return
	if authority_mode:
		if not GameState.apply_play(local_seat, selected_ids):
			return
	else:
		Net.send({"t": "play", "cards": selected_ids})
	_clear_selection()


func _on_pass() -> void:
	if not _can_act():
		return
	if authority_mode:
		GameState.apply_pass(local_seat)
	else:
		Net.send({"t": "pass"})
	_clear_selection()


func _on_hint() -> void:
	if not _can_act():
		return
	var last := GameState.last_play if authority_mode else _client_last_play
	var ctx := {"level": GameState.level if authority_mode else _client_level,
		"seat": local_seat, "style": str(seats_cfg[local_seat].get("style", "steady")),
		"hands_count": _counts(), "last_owner": GameState.last_owner if authority_mode else -1}
	var move := AI.decide(my_hand, last, ctx)
	if move["cards"].is_empty():
		_status.text = "AI 建议：不出"
		AudioFX.play("pass")
	else:
		selected_ids = move["cards"].duplicate()
		_refresh_selection_visual()
		_status.text = "AI 建议：%s" % GuandanRules.describe(move["interp"])
		AudioFX.play("select")


func _on_sort() -> void:
	_sort_mode = (_sort_mode + 1) % 2
	_rebuild_hand()
	AudioFX.play("hover")


func _refresh_tip() -> void:
	if selected_ids.is_empty():
		_tip_label.text = "当前打 %d · 无百搭 · 级牌最大" % (GameState.level if authority_mode else _client_level)
		return
	var interps := Rules.analyze(selected_ids, GameState.level if authority_mode else _client_level)
	if interps.is_empty():
		_tip_label.text = "当前选择：不成牌型"
	else:
		var names: Array[String] = []
		for p in interps:
			var cn := GuandanRules.describe(p)
			if not names.has(cn):
				names.append(cn)
		_tip_label.text = "当前选择：" + " / ".join(names.slice(0, 3))


# ---------- 进贡 / 还贡 ----------
func _on_tribute_phase(info: Dictionary) -> void:
	var phase := str(info.get("phase", ""))
	if phase == "resist":
		_subtitle.text = "%s：抗贡！抓到两张大王" % seats_cfg[int(info["from"])]["name"]
		Voice.speak_seat(seats_cfg[int(info["from"])], "resist", _subtitle.text)
		AudioFX.play("tribute")
		return
	var actor := int(info.get("from", -1)) if phase == "tribute" else int(info.get("to", -1))
	_subtitle.text = "%s → %s %s" % [seats_cfg[int(info["from"])]["name"],
		seats_cfg[int(info["to"])]["name"], "进贡" if phase == "tribute" else "还贡"]
	Voice.speak_seat(seats_cfg[int(info["from"])], "tribute" if phase == "tribute" else "return", _subtitle.text)
	AudioFX.play("tribute")
	if authority_mode:
		Net.send({"t": "tribute", "info": info, "from_authority": true})
	if actor == local_seat:
		_tribute_mode = "TRIBUTE" if phase == "tribute" else "RETURN"
		_status.text = "请点击一张牌完成进贡" if phase == "tribute" else "请点击一张 ≤10 的牌还贡"
	else:
		_tribute_mode = ""


func _on_tribute_click(card_id: int) -> void:
	if _tribute_mode == "":
		return
	var ok := false
	if authority_mode:
		if _tribute_mode == "TRIBUTE":
			ok = GameState.apply_tribute(local_seat, card_id)
		else:
			ok = GameState.apply_return(local_seat, card_id)
	else:
		Net.send({"t": "tribute" if _tribute_mode == "TRIBUTE" else "return",
			"seat": local_seat, "card": card_id})
		ok = true
	if ok:
		_tribute_mode = ""
		_status.text = ""
		_clear_selection()


# ---------- 结算 / 升级确认 ----------
func _show_result(res: Dictionary, decided: bool) -> void:
	if _result_overlay == null or res.is_empty():
		return
	var customs: Array = []
	for s in _seat_nodes:
		customs.append((s as PixelSeat).get_custom_avatar())
	_result_overlay.show_result(res, seats_cfg, _avatar_atlas, customs, decided,
		res.get("remaining", []), _card_atlas)


func _on_round_finished(result: Dictionary) -> void:
	# 牌桌出牌区同步亮出未打完的手牌（结算弹窗内另有完整列表）
	var remaining: Array = result.get("remaining", [])
	for i in range(mini(4, remaining.size())):
		var left: Array = remaining[i]
		if not left.is_empty():
			_fans[i].show_cards(left)
	var gain := int(result["levels_gained"])
	_status.text = "本局结束：%s 队 +%d 级" % ["上家/下家" if int(result["winner_team"]) == 1 else "本座/对家", gain]
	PixelFX.play_effect("win" if bool(result.get("passed_a", false)) else "levelup", Vector2(480, 220))
	var win_team := int(result["winner_team"])
	var line := "win" if win_team == local_seat % 2 else "lose"
	Voice.speak_seat(seats_cfg[local_seat], line, _status.text)
	if authority_mode:
		Net.send({"t": "result", "result": result, "from_authority": true})
	_show_result(result, authority_mode)


func _on_result_action(action_id: String) -> void:
	match action_id:
		"continue":
			_result_overlay.set_mode("levelup")
			AudioFX.play("select")
		"back":
			_result_overlay.set_mode("summary")
			AudioFX.play("hover")
		"confirm":
			_result_overlay.hide_overlay()
			if authority_mode:
				AudioFX.play("play")
				GameState.start_round()
		"rematch":
			_result_overlay.hide_overlay()
			if authority_mode:
				GameState.level = 2
				GameState.round_no = 1
				GameState.last_round_result = {}
				GameState.start_round()
			AudioFX.play("play")
		"end":
			_result_overlay.hide_overlay()
			if authority_mode and Net.transport != "offline":
				Net.send({"t": "back", "from_authority": true})
			back_requested.emit()


func _on_match_won(winner_team: int, result: Dictionary) -> void:
	PixelFX.play_effect("win", Vector2(480, 220))
	_status.text = "过 A 获胜！%s 队赢得整场" % ["本座/对家" if winner_team == 0 else "上家/下家"]
	Voice.speak_seat(seats_cfg[local_seat], "win", _status.text)
	if authority_mode:
		Net.send({"t": "win", "winner_team": winner_team, "result": result, "from_authority": true})


# ---------- 联机同步 ----------
func _counts() -> Array:
	if authority_mode:
		return [GameState.hands[0].size(), GameState.hands[1].size(),
			GameState.hands[2].size(), GameState.hands[3].size()]
	return _client_counts


func broadcast_state() -> void:
	if not authority_mode:
		return
	Net.send({"t": "turn", "seat": GameState.current_turn, "from_authority": true,
		"last_play": GameState.last_play, "counts": _counts(),
		"phase": GameState.phase, "level": GameState.level,
		"finish_order": GameState.finish_order.duplicate()})


func _on_net_message(msg: Dictionary, from_peer: Object) -> void:
	if authority_mode:
		_handle_authority_message(msg, from_peer)
		return
	_handle_client_message(msg)


func _handle_authority_message(msg: Dictionary, from_peer: Object) -> void:
	if bool(msg.get("from_authority", false)):
		return  # 中继会回环房主自己的广播，忽略
	var t := str(msg.get("t", ""))
	match t:
		"hello":
			var free_seat := -1
			for i in range(1, 4):
				if not bool(seats_cfg[i].get("claimed", false)):
					free_seat = i
					break
			if free_seat < 0:
				Net.send({"t": "error", "msg": "房间已满"}, from_peer)
				return
			seats_cfg[free_seat]["name"] = str(msg.get("name", "玩家%d" % (free_seat + 1))).substr(0, 10)
			seats_cfg[free_seat]["is_ai"] = false
			seats_cfg[free_seat]["gender"] = str(msg.get("gender", "male"))
			seats_cfg[free_seat]["voice_id"] = str(msg.get("voice_id", "male_b"))
			seats_cfg[free_seat]["claimed"] = true
			_peer_seats[from_peer] = free_seat
			_setup_seats()
			Net.send({"t": "welcome", "seat": free_seat, "seats": seats_cfg}, from_peer)
			Net.send({"t": "room_update", "seats": seats_cfg, "from_authority": true})
		"deal_request":
			var s := clampi(int(msg.get("seat", -1)), 0, 3)
			var msg_d := {"t": "deal", "hand": GameState.hands[s],
				"counts": _counts(), "to_seat": s, "from_authority": true}
			var peer: Object = _peer_seats.get(s, null)
			if Net.transport == "direct_server" and peer != null:
				Net.send(msg_d, peer)
			else:
				Net.send(msg_d)
		"play":
			GameState.apply_play(int(msg.get("seat", -1)), msg.get("cards", []))
			broadcast_state()
		"pass":
			GameState.apply_pass(int(msg.get("seat", -1)))
			broadcast_state()
		"tribute":
			GameState.apply_tribute(int(msg.get("seat", -1)), int(msg.get("card", -1)))
		"return":
			GameState.apply_return(int(msg.get("seat", -1)), int(msg.get("card", -1)))
		_:
			pass


func _handle_client_message(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"welcome":
			local_seat = int(msg.get("seat", 0))
			seats_cfg = msg.get("seats", seats_cfg).duplicate(true)
			_setup_seats()
			_status.text = "已加入房间，座位 %d" % (local_seat + 1)
			Net.send({"t": "deal_request", "seat": local_seat})
		"room_update":
			seats_cfg = msg.get("seats", seats_cfg).duplicate(true)
			_setup_seats()
		"match":
			seats_cfg = msg.get("config", {}).get("seats", seats_cfg).duplicate(true)
			_setup_seats()
		"round":
			if _result_overlay != null:
				_result_overlay.hide_overlay()
			_client_level = int(msg.get("level", 2))
			_top_label.text = "逆时针  |  第 %d 局  |  级牌 %s  |  联机对战" % [int(msg.get("round_no", 1)),
				GuandanRules.RANK_CHARS[_client_level]]
			for f in _fans:
				f.clear()
		"deal":
			if msg.has("to_seat") and int(msg["to_seat"]) != local_seat:
				return
			my_hand = msg.get("hand", []).duplicate()
			_client_counts = msg.get("counts", [27, 27, 27, 27]).duplicate()
			_client_finished = [false, false, false, false]
			_rebuild_hand()
			AudioFX.play("deal")
		"turn":
			_client_counts = msg.get("counts", _client_counts).duplicate()
			_client_finished = []
			var fo: Array = msg.get("finish_order", [])
			for i in range(4):
				_client_finished.append(fo.has(i))
			_client_level = int(msg.get("level", _client_level))
			_client_last_play = msg.get("last_play", {})
			_client_my_turn = int(msg.get("seat", -1)) == local_seat
			_update_turn_display(int(msg.get("seat", 0)), _client_last_play)
			if _client_my_turn:
				Voice.speak_seat(seats_cfg[local_seat], "turn", "轮到你出牌了")
		"play":
			var s := int(msg.get("seat", 0))
			var cards: Array = msg.get("cards", [])
			var interp: Dictionary = msg.get("interp", {})
			_client_counts = msg.get("counts", _client_counts).duplicate()
			var fo: Array = msg.get("finish_order", [])
			_client_finished = [fo.has(0), fo.has(1), fo.has(2), fo.has(3)]
			_on_visual_play(s, cards, interp)
			Voice.speak_seat(seats_cfg[s], _voice_line_for(interp), "")
			_update_turn_display(GameState.current_turn if authority_mode else -1, _client_last_play)
		"pass":
			_on_passed(int(msg.get("seat", 0)))
		"reported":
			_seat_nodes[int(msg.get("seat", 0))].set_reported(true)
			_on_reported(int(msg.get("seat", 0)), int(msg.get("remaining", 0)))
		"borrow":
			_on_borrow_wind(int(msg.get("seat", 0)), int(msg.get("from_seat", 0)))
		"tribute":
			_on_tribute_phase(msg.get("info", {}))
		"result":
			var r: Dictionary = msg.get("result", {})
			_status.text = "本局结束：+ %d 级" % int(r.get("levels_gained", 0))
			PixelFX.play_effect("win" if bool(r.get("passed_a", false)) else "levelup", Vector2(480, 220))
			_show_result(r, false)
		"win":
			PixelFX.play_effect("win", Vector2(480, 220))
			_status.text = "过 A 获胜！%s 队赢得整场" % ["本座/对家" if int(msg.get("winner_team", 0)) == 0 else "上家/下家"]
			if _result_overlay == null or _result_overlay.mode == "":
				_show_result(msg.get("result", {}), false)
		"back":
			if _result_overlay != null:
				_result_overlay.hide_overlay()
			back_requested.emit()
		"error":
			_status.text = "服务器：%s" % msg.get("msg", "")


func _remove_cards(hand: Array, cards: Array) -> Array:
	var out := hand.duplicate()
	for c in cards:
		out.erase(int(c))
	return out


func _on_shake(strength: float, duration: float) -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	for s in _seat_nodes:
		var base: Vector2 = (s as Control).position
		tween.tween_property(s, "position", base + Vector2(randf_range(-strength, strength), randf_range(-strength, strength)), duration * 0.25)
		tween.tween_property(s, "position", base, duration * 0.75).set_delay(duration * 0.25)


func _draw() -> void:
	# 像素牌桌底纹平铺（从 ui.png 取 32x32 纹理块）
	if _ui_atlas != null:
		for y in range(36, 540, 32):
			for x in range(0, 960, 32):
				draw_texture_rect_region(_ui_atlas, Rect2(x, y, 32, 32), Rect2(64, 32, 32, 32))
	# 中央像素椭圆牌桌
	var cx := 480.0
	var cy := 276.0
	for ring in range(6):
		var rw := 560.0 - ring * 14.0
		var rh := 290.0 - ring * 8.0
		var col := Color(0.10 + ring * 0.015, 0.11 + ring * 0.015, 0.24 + ring * 0.02, 1.0)
		draw_rect(Rect2(cx - rw * 0.5, cy - rh * 0.5, rw, rh), col)
	draw_rect(Rect2(170, 148, 620, 212), Color(0.08, 0.09, 0.20, 0.85))
	draw_rect(Rect2(170, 148, 620, 3), GOLD.darkened(0.4))
	draw_rect(Rect2(170, 357, 620, 3), GOLD.darkened(0.4))
	# 手牌托盘
	draw_rect(Rect2(168, 400, 784, 132), Color(0.06, 0.06, 0.15, 0.95))
	draw_rect(Rect2(168, 400, 784, 3), GOLD.darkened(0.35))


class _PlayedFan extends Control:
	var atlas: Texture2D
	var cards: Array = []
	func show_cards(cs: Array) -> void:
		cards = cs.duplicate()
		cards.sort_custom(GuandanRules._cmp_card)
		queue_redraw()
	func clear() -> void:
		cards.clear()
		queue_redraw()
	func _draw() -> void:
		if atlas == null or cards.is_empty():
			return
		var n := mini(cards.size(), 10)
		var cw := 56.0
		var ch := 80.0
		var gap := mini(40.0, (size.x - cw) / maxf(1.0, float(n - 1)))
		var sx := (size.x - (gap * (n - 1) + cw)) * 0.5
		var sy := (size.y - ch) * 0.5
		for i in range(n):
			var src := _src(int(cards[i]))
			draw_texture_rect_region(atlas, Rect2(sx + i * gap, sy, cw, ch), src)
	func _src(id: int) -> Rect2:
		var cw := 80.0
		var ch := 112.0
		var idx := GuandanRules.atlas_index(id)
		return Rect2(float(idx & 7) * cw, float(idx >> 3) * ch, cw, ch)
