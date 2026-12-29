class_name CommandRail
extends Control
## 지도 왼쪽의 "명령 단추 줄"입니다. 활처럼 휜 옻칠 기둥에 상아 패를 걸어 둔 모양 (코에이 삼국지 14편 참고, 2026-12-29)
## 단추는 add_command 로 붙이고, 살펴볼 일이 있으면 set_alert 로 느낌표를 붙입니다. 화면만 다룹니다.

const PLATE_H := 50.0
const PLATE_W := 112.0
const GAP := 8.0
## 기둥이 가운데에서 오른쪽으로 불룩한 정도와 기둥 두께
const BOW := 26.0
const BAND := 30.0
const WIDTH := BOW + BAND + PLATE_W + 6.0

var _plates := {}  # 이름 → Plate


## 패 하나: 양옆이 기둥을 따라 휜 단추
class Plate extends Button:
	var rail: CommandRail
	var alert := false

	func _draw() -> void:
		var pts := PackedVector2Array()
		var colors := PackedColorArray()
		var top := BronzeBox.IVORY_TOP
		var low := BronzeBox.IVORY_BOTTOM
		var ink := UiTheme.PLATE_INK
		if is_hovered():
			top = Color("fffdf4")
			low = Color("ffe9a0")
			ink = Color("a33a12")
		if button_pressed:
			top = BronzeBox.COPPER_TOP
			low = BronzeBox.COPPER_BOTTOM
			ink = Color("fff3d0")
		var steps := 5
		for side: float in [0.0, 1.0]:
			for i in steps + 1:
				var t := float(i) / steps if side == 0.0 else 1.0 - float(i) / steps
				var y := t * size.y
				pts.append(Vector2(rail.bow(position.y + y) + side * PLATE_W - position.x, y))
				colors.append(top.lerp(low, t))
		var under := PackedVector2Array()
		for p in pts:
			under.append(p + Vector2(2, 3))
		draw_colored_polygon(under, Color(0, 0, 0, 0.4))
		draw_polygon(pts, colors)
		pts.append(pts[0])
		draw_polyline(pts, Color("8a5a2a"), 1.5, true)
		var font := UiTheme.serif()
		var name_text := str(get_meta("title"))
		var mid := rail.bow(position.y + size.y / 2.0) - position.x + PLATE_W / 2.0
		draw_string(font, Vector2(mid - UiTheme.text_w(name_text, font, 25) / 2.0, size.y / 2.0 + 9.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, ink)
		if alert:
			var c := Vector2(mid - PLATE_W / 2.0 + 4.0, size.y / 2.0)
			draw_circle(c, 13.0, BronzeBox.GOLD, true, -1.0, true)
			draw_circle(c, 11.5, Color("b8401a"), true, -1.0, true)
			draw_string(font, c + Vector2(-3.5, 8.0), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("fff3d0"))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 명령 하나 더하기 (위에서부터)
func add_command(title: String, tip: String, on_pressed: Callable) -> Button:
	var p := Plate.new()
	p.rail = self
	p.set_meta("title", title)
	p.tooltip_text = tip
	p.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		p.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	p.position = Vector2(BAND, 18.0 + _plates.size() * (PLATE_H + GAP))
	p.size = Vector2(BOW + PLATE_W, PLATE_H)
	p.pressed.connect(on_pressed)
	add_child(p)
	_plates[title] = p
	size = Vector2(WIDTH, 36.0 + _plates.size() * (PLATE_H + GAP) - GAP)
	custom_minimum_size = size
	queue_redraw()
	return p


## 살펴볼 일이 있다는 느낌표
func set_alert(title: String, on: bool) -> void:
	var p: Plate = _plates[title]
	if p.alert != on:
		p.alert = on
		p.queue_redraw()


## 높이 y 에서 기둥 오른쪽 끝의 x (가운데가 가장 불룩함)
func bow(y: float) -> float:
	var t := (y / maxf(size.y, 1.0)) * 2.0 - 1.0
	return BAND + BOW * (1.0 - t * t)


func _draw() -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps := 24
	for i in steps + 1:
		var y := size.y * i / steps
		right.append(Vector2(bow(y), y))
		left.append(Vector2(bow(y) - BAND, y))
	var back := left.duplicate()
	back.reverse()
	draw_colored_polygon(right + back, BronzeBox.MAROON_DEEP)
	draw_polyline(right, BronzeBox.GOLD, 2.0, true)
	draw_polyline(left, BronzeBox.GOLD_DARK, 2.0, true)
	var n := int(size.y / 26.0)
	for i in n:  # 기둥을 따라 내려가는 회문
		var y := (i + 0.5) * size.y / n
		BronzeBox.meander(get_canvas_item(), Vector2(bow(y) - BAND + 7.0, y - 8.0), 16.0, 1, Color(BronzeBox.GOLD, 0.42))
