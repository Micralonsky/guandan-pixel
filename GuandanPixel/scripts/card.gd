extends Control
class_name PixelCard
## 可复用扑克场景单元：从 cards.png 图集裁切 80x112 大像素牌面，支持选中抬起与点击信号

signal card_clicked(card: PixelCard)

@export var card_id: int = -1
@export var selected: bool = false
@export var face_down: bool = false
@export var interactive: bool = true

const CARD_W := 80.0
const CARD_H := 112.0
const ATLAS_COLS := 8
const BACK_SRC := Rect2(6 * 80, 6 * 112, 80, 112)

var _atlas: Texture2D


func _ready() -> void:
	_atlas = load("res://assets/cards.png")
	custom_minimum_size = Vector2(CARD_W, CARD_H)
	mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE
	queue_redraw()


func set_card(id: int, down: bool = false) -> void:
	card_id = id
	face_down = down
	queue_redraw()


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	queue_redraw()


func _src_rect() -> Rect2:
	if face_down or card_id < 0:
		return BACK_SRC
	var idx := GuandanRules.atlas_index(card_id)
	return Rect2(float(idx & 7) * CARD_W, float(idx >> 3) * CARD_H, CARD_W, CARD_H)


func _draw() -> void:
	if _atlas == null:
		return
	var lift := 18.0 if selected else 0.0
	# 像素硬边阴影
	draw_rect(Rect2(3.0, 4.0 - lift, CARD_W, CARD_H), Color(0.04, 0.04, 0.12, 0.75))
	if selected:
		draw_rect(Rect2(-4.0, -4.0 - lift, CARD_W + 8, CARD_H + 8), Color(1.0, 0.82, 0.4, 1.0))
		draw_rect(Rect2(-2.0, -2.0 - lift, CARD_W + 4, CARD_H + 4), Color(0.98, 0.55, 0.25, 1.0))
	draw_texture_rect_region(_atlas, Rect2(0.0, -lift, CARD_W, CARD_H), _src_rect())


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(self)
		accept_event()
