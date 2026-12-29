extends CanvasLayer
## Balatro 风格像素特效层：CanvasLayer 挂载全屏 Control 绘制子节点
## 提供像素粒子、冲击波、震屏请求、飘字与倍率计数

signal shake_requested(strength: float, duration: float)

const FONT5X7 := {
	"A": ["01110","10001","10001","11111","10001","10001","10001"],
	"B": ["11110","10001","10001","11110","10001","10001","11110"],
	"C": ["01111","10000","10000","10000","10000","10000","01111"],
	"D": ["11110","10001","10001","10001","10001","10001","11110"],
	"E": ["11111","10000","10000","11110","10000","10000","11111"],
	"F": ["11111","10000","10000","11110","10000","10000","10000"],
	"G": ["01111","10000","10000","10111","10001","10001","01110"],
	"H": ["10001","10001","10001","11111","10001","10001","10001"],
	"I": ["11111","00100","00100","00100","00100","00100","11111"],
	"J": ["00111","00010","00010","00010","10010","10010","01100"],
	"K": ["10001","10010","10100","11000","10100","10010","10001"],
	"L": ["10000","10000","10000","10000","10000","10000","11111"],
	"M": ["10001","11011","10101","10101","10001","10001","10001"],
	"N": ["10001","11001","10101","10011","10001","10001","10001"],
	"O": ["01110","10001","10001","10001","10001","10001","01110"],
	"P": ["11110","10001","10001","11110","10000","10000","10000"],
	"Q": ["01110","10001","10001","10001","10101","10010","01101"],
	"R": ["11110","10001","10001","11110","10100","10010","10001"],
	"S": ["01111","10000","10000","01110","00001","00001","11110"],
	"T": ["11111","00100","00100","00100","00100","00100","00100"],
	"U": ["10001","10001","10001","10001","10001","10001","01110"],
	"V": ["10001","10001","10001","10001","10001","01010","00100"],
	"W": ["10001","10001","10001","10101","10101","11011","10001"],
	"X": ["10001","10001","01010","00100","01010","10001","10001"],
	"Y": ["10001","10001","01010","00100","00100","00100","00100"],
	"Z": ["11111","00001","00010","00100","01000","10000","11111"],
	"0": ["01110","10011","10101","10101","11001","10001","01110"],
	"1": ["00100","01100","00100","00100","00100","00100","01110"],
	"2": ["01110","10001","00001","00010","00100","01000","11111"],
	"3": ["11110","00001","00001","01110","00001","00001","11110"],
	"4": ["00010","00110","01010","10010","11111","00010","00010"],
	"5": ["11111","10000","11110","00001","00001","10001","01110"],
	"6": ["01110","10000","10000","11110","10001","10001","01110"],
	"7": ["11111","00001","00010","00100","01000","01000","01000"],
	"8": ["01110","10001","10001","01110","10001","10001","01110"],
	"9": ["01110","10001","10001","01111","00001","00001","01110"],
	"!": ["00100","00100","00100","00100","00100","00000","00100"],
	"+": ["00000","00100","00100","11111","00100","00100","00000"],
	"-": ["00000","00000","00000","11111","00000","00000","00000"],
	":": ["00000","00100","00100","00000","00100","00100","00000"],
	" ": ["00000","00000","00000","00000","00000","00000","00000"],
}

var _particles: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var flash_alpha: float = 0.0
var combo_mult: int = 1
var combo_timer: float = 0.0
var viewport_size: Vector2 = Vector2(960, 540)
var _drawer: Control


func _ready() -> void:
	var d := _FXDrawer.new()
	d.fx = self
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(d)
	_drawer = d


func _process(delta: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) <= 0.0:
			_particles.remove_at(i)
			continue
		p["pos"] = p["pos"] + p["vel"] * delta
		p["vel"].y += 260.0 * delta
		p["vel"] *= 0.985

	for i in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		w["life"] = float(w["life"]) - delta
		if float(w["life"]) <= 0.0:
			_waves.remove_at(i)
			continue
		w["radius"] = float(w["radius"]) + float(w["speed"]) * delta

	for i in range(_popups.size() - 1, -1, -1):
		var q: Dictionary = _popups[i]
		q["life"] = float(q["life"]) - delta
		if float(q["life"]) <= 0.0:
			_popups.remove_at(i)
			continue
		q["pos"].y -= 32.0 * delta

	flash_alpha = maxf(0.0, flash_alpha - delta * 2.6)
	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_mult = 1
	if _drawer != null:
		_drawer.queue_redraw()


func burst(pos: Vector2, color: Color, count: int = 14, speed: float = 130.0) -> void:
	for i in range(count):
		var ang := randf() * TAU
		var spd := speed * randf_range(0.35, 1.25)
		var life := randf_range(0.35, 0.75)
		_particles.append({
			"pos": pos + Vector2(randf_range(-8, 8), randf_range(-8, 8)),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 40.0),
			"life": life,
			"max_life": life,
			"color": color,
			"size": randi_range(2, 5),
		})


func popup(pos: Vector2, text: String, color: Color = Color(1.0, 0.82, 0.4), scale: int = 3) -> void:
	_popups.append({"pos": pos, "text": text, "color": color, "life": 1.1, "max_life": 1.1, "scale": scale})


func add_combo(amount: int = 1) -> void:
	combo_mult = mini(12, combo_mult + amount)
	combo_timer = 2.8


func play_effect(kind: String, pos: Vector2) -> void:
	match kind:
		"select":
			burst(pos, Color(0.98, 0.82, 0.4), 5, 70.0)
			AudioFX.play("select")
		"play":
			burst(pos, Color(0.31, 0.80, 0.77), 14, 120.0)
			add_combo(1)
			AudioFX.play("combo", {"level": combo_mult})
		"pass":
			AudioFX.play("pass")
		"bomb":
			burst(pos, Color(1.0, 0.62, 0.27), 60, 290.0)
			burst(pos, Color(1.0, 0.90, 0.55), 32, 190.0)
			_waves.append({"center": pos, "radius": 12.0, "speed": 620.0,
					"life": 0.45, "max_life": 0.45, "color": Color(1.0, 0.82, 0.4)})
			flash_alpha = 0.7
			add_combo(3)
			popup(pos + Vector2(-60, -48), "BOMB!", Color(1.0, 0.82, 0.4), 4)
			shake_requested.emit(12.0, 0.45)
			AudioFX.play("bomb")
		"flush":
			burst(pos, Color(0.31, 0.80, 0.77), 44, 230.0)
			_waves.append({"center": pos, "radius": 10.0, "speed": 480.0,
					"life": 0.40, "max_life": 0.40, "color": Color(0.31, 0.80, 0.77)})
			popup(pos + Vector2(-52, -44), "FLUSH!", Color(0.31, 0.80, 0.77), 3)
			shake_requested.emit(7.0, 0.3)
			AudioFX.play("flush")
		"joker":
			burst(pos, Color(0.63, 0.42, 0.84), 80, 320.0)
			burst(pos, Color(1.0, 0.82, 0.4), 48, 240.0)
			flash_alpha = 0.9
			popup(pos + Vector2(-60, -52), "JOKER!", Color(1.0, 0.82, 0.4), 4)
			shake_requested.emit(18.0, 0.6)
			AudioFX.play("joker")
		"levelup":
			burst(Vector2(480, 220), Color(1.0, 0.82, 0.4), 50, 230.0)
			popup(Vector2(380, 190), "LEVEL UP!", Color(1.0, 0.82, 0.4), 4)
			AudioFX.play("levelup")
		"win":
			burst(Vector2(480, 220), Color(1.0, 0.82, 0.4), 90, 280.0)
			popup(Vector2(360, 190), "WIN!", Color(0.31, 0.80, 0.77), 5)
			AudioFX.play("win")


class _FXDrawer extends Control:
	var fx: Node

	func _draw() -> void:
		if fx == null:
			return
		for w in fx._waves:
			var ratio: float = clampf(float(w["life"]) / float(w["max_life"]), 0.0, 1.0)
			var col: Color = w["color"]
			col.a = ratio * 0.95
			var r: float = float(w["radius"])
			for i in range(28):
				var ang := TAU * i / 28.0
				var x := floori(float(w["center"].x) + cos(ang) * r)
				var y := floori(float(w["center"].y) + sin(ang) * r)
				draw_rect(Rect2(x, y, 6, 6), col)

		for p in fx._particles:
			var ratio: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
			var col: Color = p["color"]
			col.a = ratio
			var sz: int = int(p["size"])
			draw_rect(Rect2(floori(p["pos"].x), floori(p["pos"].y), sz, sz), col)

		for q in fx._popups:
			var alpha: float = clampf(float(q["life"]) / float(q["max_life"]), 0.0, 1.0)
			var col: Color = q["color"]
			col.a = alpha
			_bm(str(q["text"]), q["pos"], int(q["scale"]), col, true)

		if fx.combo_mult > 1 and fx.combo_timer > 0.0:
			var px := 760
			var py := 24
			draw_rect(Rect2(px, py, 176, 44), Color(0.07, 0.07, 0.17, 0.95))
			draw_rect(Rect2(px + 2, py + 2, 172, 40), Color(0.21, 0.21, 0.39, 1.0))
			draw_rect(Rect2(px + 3, py + 3, 170, 3), Color(1.0, 0.82, 0.4, 1.0))
			_bm("MULT", Vector2(px + 14, py + 15), 2, Color(0.31, 0.80, 0.77, 1.0), false)
			_bm("X%d" % fx.combo_mult, Vector2(px + 96, py + 12), 3, Color(1.0, 0.82, 0.4, 1.0), true)

		if fx.flash_alpha > 0.01:
			draw_rect(Rect2(0, 0, fx.viewport_size.x, fx.viewport_size.y),
					Color(1.0, 0.96, 0.82, clampf(fx.flash_alpha, 0.0, 0.85)))

	func _bm(text: String, pos: Vector2, scale: int, color: Color, shadow: bool) -> void:
		var up := text.to_upper()
		var x0 := floori(pos.x)
		var y0 := floori(pos.y)
		if shadow:
			_draw_bm(up, Vector2(x0 + scale, y0 + scale), scale, Color(0.05, 0.05, 0.12, color.a * 0.85))
		_draw_bm(up, Vector2(x0, y0), scale, color)

	func _draw_bm(text: String, pos: Vector2, scale: int, color: Color) -> void:
		var cx := floori(pos.x)
		var cy := floori(pos.y)
		for ch in text:
			var rows: Array = FONT5X7.get(ch, FONT5X7[" "])
			for r in range(rows.size()):
				var row: String = rows[r]
				for c in range(row.length()):
					if row[c] == '1':
						draw_rect(Rect2(cx + c * scale, cy + r * scale, scale, scale), color)
			cx += 6 * scale
