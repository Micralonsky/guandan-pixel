extends Control
class_name ResultOverlay
## 局末结算 / 升级确认 / 过 A 获胜 弹窗
## 显示头游/二游/三游/末游、喝茶状态、未打出的牌、下一局进贡提示，
## 由玩家选择「继续」→ 查看升级与下一局级牌 → 确认后再开新局。

signal action(action_id: String)

const GOLD := Color(1.0, 0.82, 0.4, 1.0)
const CYAN := Color(0.31, 0.80, 0.77, 1.0)
const CREAM := Color(0.97, 0.95, 0.88, 1.0)
const PINK := Color(1.0, 0.54, 0.70, 1.0)
const GREEN := Color(0.42, 0.80, 0.47, 1.0)
const SHADOW := Color(0.59, 0.57, 0.69, 1.0)
const PANEL_HI := Color(0.31, 0.31, 0.54, 1.0)

var mode: String = ""          # "" / "summary" / "levelup" / "won"
var result: Dictionary = {}
var seats: Array = []
var avatar_atlas: Texture2D
var cards_atlas: Texture2D
var custom_avatars: Array = []
var remaining_hands: Array = []
var can_decide: bool = true
var _tribute_lines: Array[String] = []
var _buttons: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func hide_overlay() -> void:
	mode = ""
	visible = false
	queue_redraw()


func show_result(res: Dictionary, seat_cfgs: Array, atlas: Texture2D,
		customs: Array, decided: bool, remaining: Array = [], card_atlas: Texture2D = null) -> void:
	result = res.duplicate(true)
	seats = seat_cfgs.duplicate(true)
	avatar_atlas = atlas
	cards_atlas = card_atlas
	custom_avatars = customs.duplicate()
	remaining_hands = remaining.duplicate(true)
	if remaining_hands.is_empty() and res.has("remaining"):
		remaining_hands = (res["remaining"] as Array).duplicate(true)
	can_decide = decided
	var order: Array = res.get("finish_order", [0, 1, 2, 3])
	_tribute_lines = _build_tribute_lines(order, seats)
	mode = "won" if bool(res.get("passed_a", false)) else "summary"
	visible = true
	queue_redraw()


func set_mode(m: String) -> void:
	mode = m
	queue_redraw()


static func _build_tribute_lines(order: Array, seat_cfgs: Array) -> Array[String]:
	var lines: Array[String] = []
	if order.size() < 4 or seat_cfgs.size() < 4:
		return lines
	var dbl := int(order[2]) % 2 == int(order[3]) % 2
	var n3 := str(seat_cfgs[int(order[3])].get("name", "玩家"))
	var n0 := str(seat_cfgs[int(order[0])].get("name", "玩家"))
	lines.append("%s → %s 进贡最大牌" % [n3, n0])
	if dbl:
		var n2 := str(seat_cfgs[int(order[2])].get("name", "玩家"))
		var n1 := str(seat_cfgs[int(order[1])].get("name", "玩家"))
		lines.append("%s → %s 进贡最大牌" % [n2, n1])
	lines.append("双下：两张贡牌较大者先出" if dbl else "单下：进贡者先出")
	lines.append("若进贡方合计抓到两张大王可抗贡；红桃级牌不进贡")
	return lines


func _txt(pos: Vector2, s: String, size: int, col: Color,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(ThemeDB.fallback_font, pos, s, align, width, size, col)


func _box(x: float, y: float, w: float, h: float, border: Color, fill: Color) -> void:
	draw_rect(Rect2(x, y, w, h), fill)
	draw_rect(Rect2(x, y, w, 2), border)
	draw_rect(Rect2(x, y + h - 2, w, 2), border)
	draw_rect(Rect2(x, y, 2, h), border)
	draw_rect(Rect2(x + w - 2, y, 2, h), border)
	draw_rect(Rect2(x + 3, y + 3, w - 6, 2), Color(1, 1, 1, 0.08))
	for nx in [x + 3, x + w - 6]:
		for ny in [y + 3, y + h - 6]:
			draw_rect(Rect2(nx, ny, 3, 3), GOLD)


func _add_btn(id: String, x: float, y: float, w: float, h: float,
		label: String, accent: Color, enabled: bool = true) -> void:
	_buttons.append({"id": id, "rect": Rect2(x, y, w, h), "text": label,
		"accent": accent, "enabled": enabled})
	var border := accent if enabled else Color(0.27, 0.27, 0.40)
	var bg := PANEL_HI if enabled else Color(0.15, 0.15, 0.27)
	_box(x, y, w, h, border, bg)
	_txt(Vector2(x, y + h * 0.5 + 5), label, 14,
		CREAM if enabled else Color(0.53, 0.53, 0.66),
		HORIZONTAL_ALIGNMENT_CENTER, w)


func _draw() -> void:
	if mode == "":
		return
	_buttons.clear()
	draw_rect(Rect2(0, 0, 960, 540), Color(0.02, 0.02, 0.07, 0.84))
	_box(100, 28, 760, 484, GOLD, Color(0.07, 0.07, 0.16, 0.99))
	var title := "升级确认" if mode == "levelup" else (
		"过 A 获胜！" if mode == "won" else "第 %d 局结算" % int(result.get("round_no", 1)))
	_txt(Vector2(100, 64), title, 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, 760)

	if mode == "levelup":
		_draw_levelup()
		return
	_draw_ranks()
	_draw_remaining()
	if mode == "won":
		var win_team := int(result.get("winner_team", 0))
		var who := "我方" if win_team == 0 else "对方"
		_txt(Vector2(100, 380), "%s打过 A，赢得整场！" % who, 16, GOLD,
			HORIZONTAL_ALIGNMENT_CENTER, 760)
		_add_btn("rematch", 250, 446, 200, 40, "再来一场", GOLD, can_decide)
		_add_btn("end", 510, 446, 200, 40, "结束", PANEL_HI, true)
		return
	_draw_tribute_box()
	_add_btn("continue", 250, 446, 200, 40, "继续", GOLD, can_decide)
	_add_btn("end", 510, 446, 200, 40, "结束", PANEL_HI, true)
	if not can_decide:
		_txt(Vector2(100, 430), "等待房主点击继续", 12, PINK,
			HORIZONTAL_ALIGNMENT_CENTER, 760)


func _draw_levelup() -> void:
	var order: Array = result.get("finish_order", [0, 1, 2, 3])
	var winner := int(result.get("winner_team", 0))
	var nm := str(seats[int(order[0])].get("name", "玩家")) if seats.size() > int(order[0]) else "玩家"
	var who := "我方" if winner == 0 else "对方"
	_txt(Vector2(100, 108), "头游：%s（%s）" % [nm, who], 15, CYAN,
		HORIZONTAL_ALIGNMENT_CENTER, 760)
	var old_lv := int(result.get("old_level", 2))
	var new_lv := int(result.get("new_level", 2))
	var gain := int(result.get("levels_gained", 0))
	_txt(Vector2(100, 156), "本局升级：%s → %s（升 %d 级）" % [
		GuandanRules.RANK_CHARS[old_lv], GuandanRules.RANK_CHARS[new_lv], gain],
		18, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 760)
	_box(220, 196, 520, 150, PANEL_HI, Color(0.05, 0.05, 0.12, 0.96))
	_txt(Vector2(220, 240), "下一局打 %s" % GuandanRules.RANK_CHARS[new_lv], 24, GOLD,
		HORIZONTAL_ALIGNMENT_CENTER, 520)
	var dbl := (_tribute_lines.size() >= 2 and str(_tribute_lines[1]).contains("进贡"))
	_txt(Vector2(220, 280), "双下 · 两人进贡" if dbl else "单下 · 末游进贡", 14, PINK,
		HORIZONTAL_ALIGNMENT_CENTER, 520)
	if _tribute_lines.size() > 0:
		_txt(Vector2(220, 304), _tribute_lines[0], 12, CREAM,
			HORIZONTAL_ALIGNMENT_CENTER, 520)
	if dbl and _tribute_lines.size() > 1:
		_txt(Vector2(220, 324), _tribute_lines[1], 12, CREAM,
			HORIZONTAL_ALIGNMENT_CENTER, 520)
	_add_btn("confirm", 250, 446, 200, 40, "确认，开始下一局", GOLD, can_decide)
	_add_btn("back", 510, 446, 200, 40, "返回结算", PANEL_HI, can_decide)
	if not can_decide:
		_txt(Vector2(100, 430), "等待房主确认后自动进入下一局", 12, PINK,
			HORIZONTAL_ALIGNMENT_CENTER, 760)


func _draw_ranks() -> void:
	var order: Array = result.get("finish_order", [0, 1, 2, 3])
	var winner := int(result.get("winner_team", 0))
	var rank_names := ["头游", "二游", "三游", "末游"]
	var rank_cols := [GOLD, CYAN, GREEN, PINK]
	for i in range(4):
		if order.size() <= i or seats.size() <= int(order[i]):
			continue
		var s_idx := int(order[i])
		var s: Dictionary = seats[s_idx]
		var ry := 98.0 + i * 36.0
		var av := clampi(int(s.get("avatar", 0)), 0, 5)
		var tex: Texture2D = custom_avatars[s_idx] if s_idx < custom_avatars.size() else null
		if tex != null:
			draw_texture_rect(tex, Rect2(184, ry - 14, 30, 30), false)
		elif avatar_atlas != null:
			draw_texture_rect_region(avatar_atlas, Rect2(av * 32, 0, 32, 32),
				Rect2(184, ry - 14, 30, 30))
		draw_rect(Rect2(182, ry - 16, 34, 34), GOLD, false, 2.0)
		if i < 3:
			draw_rect(Rect2(184, ry - 14, 30, 30), Color(0.07, 0.05, 0.12, 0.45))
			draw_rect(Rect2(182, ry + 2, 34, 14), Color(0.11, 0.07, 0.14, 0.96))
			draw_rect(Rect2(182, ry + 2, 34, 2), GOLD)
			draw_rect(Rect2(182, ry + 14, 34, 2), GOLD)
			_txt(Vector2(182, ry + 13), "喝茶", 10, GOLD,
				HORIZONTAL_ALIGNMENT_CENTER, 34)
		_txt(Vector2(232, ry + 4), rank_names[i], 14, rank_cols[i])
		_txt(Vector2(292, ry + 4), str(s.get("name", "玩家")), 13, CREAM)
		_txt(Vector2(418, ry + 4), "头游队" if s_idx % 2 == winner else "对方队", 12, CYAN)
		_txt(Vector2(528, ry + 4), "喝茶 · 已完牌" if i < 3 else "未走完 · 亮出余牌",
			12, GOLD if i < 3 else SHADOW)


func _draw_remaining() -> void:
	_box(120, 236, 720, 108, PANEL_HI, Color(0.05, 0.05, 0.12, 0.96))
	_txt(Vector2(132, 252), "未打出的牌（按点数升序）", 12, GOLD)
	var row := 0
	for s in range(mini(4, remaining_hands.size())):
		var cards: Array = remaining_hands[s]
		if cards.is_empty():
			continue
		var ry := 266.0 + row * 34.0
		var nm := str(seats[s].get("name", "玩家")) if s < seats.size() else "玩家%d" % (s + 1)
		_txt(Vector2(132, ry + 24), "%s · 剩 %d 张" % [nm, cards.size()], 11, PINK)
		var sorted_cards: Array = cards.duplicate()
		sorted_cards.sort_custom(GuandanRules._cmp_card)
		for k in range(sorted_cards.size()):
			var cx := 250.0 + k * 22.0
			if cx + 24.0 > 830.0:
				break
			if cards_atlas != null:
				var idx := GuandanRules.atlas_index(int(sorted_cards[k]))
				var src := Rect2(float(idx & 7) * 80.0, float(idx >> 3) * 112.0, 80.0, 112.0)
				draw_texture_rect_region(cards_atlas, src, Rect2(cx, ry, 24, 34))
		row += 1
	if row == 0:
		_txt(Vector2(132, 292), "四家均已出完", 12, CREAM)


func _draw_tribute_box() -> void:
	_box(120, 350, 720, 86, PANEL_HI, Color(0.05, 0.05, 0.12, 0.96))
	_txt(Vector2(132, 366), "下一局进贡提示", 12, GOLD)
	for k in range(mini(_tribute_lines.size(), 4)):
		_txt(Vector2(132, 386 + k * 15), _tribute_lines[k], 11,
			PINK if k == 3 else CREAM)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var p := get_local_mouse_position()
	for i in range(_buttons.size() - 1, -1, -1):
		var b: Dictionary = _buttons[i]
		if not bool(b["enabled"]):
			continue
		if (b["rect"] as Rect2).has_point(p):
			action.emit(str(b["id"]))
			accept_event()
			return
	accept_event()
