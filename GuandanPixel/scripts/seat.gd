extends Control
class_name PixelSeat
## 可复用座位场景单元：像素头像、身份信息、剩余牌数、语音气泡与出牌展示

signal seat_clicked(index: int)

@export var seat_index: int = 0

var cfg: Dictionary = {}
var card_count: int = 27
var finished: bool = false
var is_turn: bool = false
var played_cards: Array = []
var played_interp: Dictionary = {}
var reported: bool = false   ## 已报牌（剩余 ≤10 张）
var bubble_text: String = ""
var bubble_timer: float = 0.0
var _avatar_atlas: Texture2D
var _card_atlas: Texture2D
var _custom_avatar: Texture2D
var _custom_b64: String = ""
var _pulse: float = 0.0

@onready var name_label: Label = $NameLabel
@onready var count_label: Label = $CountLabel
@onready var bubble_label: Label = $BubbleLabel
@onready var type_label: Label = $TypeLabel


func _ready() -> void:
	_avatar_atlas = load("res://assets/avatars.png")
	_card_atlas = load("res://assets/cards.png")
	mouse_filter = MOUSE_FILTER_STOP
	_refresh_labels()


func setup(index: int, seat_cfg: Dictionary) -> void:
	seat_index = index
	cfg = seat_cfg.duplicate(true)
	var b64 := str(cfg.get("avatar_b64", ""))
	if b64 != _custom_b64:
		_custom_b64 = b64
		_custom_avatar = AvatarUtil.texture_from_b64(b64) if not b64.is_empty() else null
	_refresh_labels()
	queue_redraw()


func _process(delta: float) -> void:
	_pulse += delta * 5.0
	if bubble_timer > 0:
		bubble_timer -= delta
		if bubble_timer <= 0:
			bubble_label.visible = false
			bubble_text = ""
	if is_turn:
		queue_redraw()


func _refresh_labels() -> void:
	if name_label == null:
		return
	var nm := str(cfg.get("name", "玩家%d" % (seat_index + 1))).substr(0, 6)
	var tag := "AI" if bool(cfg.get("is_ai", false)) else "你"
	name_label.text = "%s · %s" % [nm, tag]
	_refresh_count()


func _refresh_count() -> void:
	if count_label == null:
		return
	if finished:
		count_label.text = "喝茶 · 已完牌"
	elif reported and card_count <= 10:
		count_label.text = "报牌 %d 张" % card_count
	else:
		count_label.text = "%d 张" % card_count


func set_state(count: int, finished_flag: bool, active: bool) -> void:
	card_count = count
	finished = finished_flag
	is_turn = active
	if count > 10 or finished_flag:
		reported = false
	_refresh_count()
	queue_redraw()


func set_reported(v: bool = true) -> void:
	reported = v
	_refresh_count()


func get_custom_avatar() -> Texture2D:
	return _custom_avatar


func show_play(cards: Array, interp: Dictionary) -> void:
	played_cards = cards.duplicate()
	played_cards.sort_custom(GuandanRules._cmp_card)
	played_interp = interp.duplicate()
	if type_label != null:
		type_label.text = GuandanRules.describe(interp) if not interp.is_empty() else ""
	queue_redraw()


func clear_play() -> void:
	played_cards.clear()
	played_interp = {}
	if type_label != null:
		type_label.text = ""
	queue_redraw()


func show_bubble(text: String, duration: float = 2.2) -> void:
	bubble_text = text
	bubble_timer = duration
	if bubble_label != null:
		bubble_label.text = text
		bubble_label.visible = true


func _draw() -> void:
	var w := size.x
	var h := size.y
	# 座位底板
	var border := Color(0.98, 0.82, 0.4, 1.0) if is_turn else Color(0.21, 0.21, 0.39, 1.0)
	if is_turn:
		border.a = 0.65 + 0.35 * sin(_pulse)
	draw_rect(Rect2(0, 0, w, h), Color(0.07, 0.07, 0.17, 0.9))
	draw_rect(Rect2(0, 0, w, 3), border)
	draw_rect(Rect2(0, h - 3, w, 3), border)
	draw_rect(Rect2(0, 0, 3, h), border)
	draw_rect(Rect2(w - 3, 0, 3, h), border)

	# 头像 48x48
	var gender := str(cfg.get("gender", "male"))
	var av := int(cfg.get("avatar", 0 if gender == "male" else 3))
	av = clampi(av, 0, 5)
	if _custom_avatar != null:
		draw_texture_rect(_custom_avatar, Rect2(7, 10, 48, 48), false)
	elif _avatar_atlas != null:
		var src := Rect2(float(av * 32), 0, 32, 32)
		draw_texture_rect_region(_avatar_atlas, Rect2(7, 10, 48, 48), src)
	draw_rect(Rect2(6, 9, 50, 50), Color(0.98, 0.82, 0.4, 1.0), false, 2.0)

	# 先打完的头像叠加「喝茶」徽章，表示不再参与当前牌局
	if finished:
		var tea_gold := Color(0.98, 0.82, 0.4, 1.0)
		draw_rect(Rect2(7, 10, 48, 48), Color(0.07, 0.05, 0.12, 0.45))
		draw_rect(Rect2(5, 40, 52, 18), Color(0.11, 0.07, 0.14, 0.96))
		draw_rect(Rect2(5, 40, 52, 2), tea_gold)
		draw_rect(Rect2(5, 56, 52, 2), tea_gold)
		draw_rect(Rect2(5, 40, 2, 18), tea_gold)
		draw_rect(Rect2(55, 40, 2, 18), tea_gold)
		var cup := ["10000001", "11111111", "10111101", "10111101",
			"10111101", "01111110", "00111100", "01111110"]
		for r in range(cup.size()):
			for cc in range(cup[r].length()):
				if cup[r][cc] == '1':
					draw_rect(Rect2(9 + cc, 45 + r, 1, 1), Color(0.97, 0.95, 0.88, 1.0))
		draw_string(ThemeDB.fallback_font, Vector2(20, 54), "喝茶", 0, -1, 11, tea_gold)

	# 出牌 fan（56x80 大牌重叠展示）
	if not played_cards.is_empty() and _card_atlas != null:
		var n := mini(played_cards.size(), 10)
		var cw := 52.0
		var ch := 72.0
		var step := mini(34.0, (w - 24.0) / maxf(1.0, float(n - 1)))
		var start_x := (w - (step * (n - 1) + cw)) * 0.5
		var y := h - ch - 6.0
		for i in range(n):
			var c := int(played_cards[i])
			draw_texture_rect_region(_card_atlas, Rect2(start_x + i * step, y, cw, ch), _card_rect(c))


func _card_rect(card_id: int) -> Rect2:
	var cw := 80.0
	var ch := 112.0
	var idx := GuandanRules.atlas_index(card_id)
	return Rect2(float(idx & 7) * cw, float(idx >> 3) * ch, cw, ch)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		seat_clicked.emit(seat_index)
		accept_event()
