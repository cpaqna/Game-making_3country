class_name SheetCanvas
extends Control
## 이 파일이 하는 일: InfoSheet(정보창의 판)가 쓰는 "그리기 바탕"입니다. (화면 전용)
##   - 그릴 것을 _ops 에, 마우스가 닿는 자리를 _hits 에 모아 두었다가 한 번에 그림 (글자·칸·금테·깃발 문장)
##   - 마우스를 올리면 설명이 뜨고, 누를 수 있는 자리(link)를 누르면 link_clicked 를 보냄
## 무엇을 어디에 놓을지는 InfoSheet 가 정합니다.

signal link_clicked(key: String)

const T := preload("res://scripts/view/ui_theme.gd")
const B := preload("res://scripts/view/bronze_box.gd")
const FOLD := "fold:"

## 그릴 것들: ["t", 자리, 글자, 글꼴, 크기, 색] · ["r", 네모, 색] · ["b", 네모, BronzeBox 종류] · ["s", 가운데, 높이, 색, 한자] · ["a", 자리, 접힘]
var _ops: Array = []
## 마우스가 닿는 자리: {rect, link, tip}
var _hits: Array = []
var _hover := -1
## 지금까지 채운 높이
var _y := 0.0


# ── 놓기 도우미 ────────────────────────────

## pos = 글자 왼쪽 위
func _text(pos: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	_ops.append(["t", pos + Vector2(0.0, font.get_ascent(font_size)), text, font, font_size, color])


## 낱말 단위로 줄을 바꾼 글 (한국어가 낱말 가운데서 끊기지 않게)
func _paragraph(text: String, x: float, width: float, font_size: int, color: Color) -> void:
	var font := T.body()
	var step := font_size + 6.0
	for part in text.split("\n"):
		var now := ""
		for word in part.split(" ", false):
			var next := word if now == "" else now + " " + word
			if now != "" and T.text_w(next, font, font_size) > width:
				_text(Vector2(x, _y), now, font, font_size, color)
				_y += step
				next = word
			now = next
		_text(Vector2(x, _y), now, font, font_size, color)
		_y += step


func _bar(rect: Rect2, ratio: float, color: Color) -> void:
	_ops.append(["r", rect, Color("0d0906")])
	_ops.append(["r", Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), color])


func _hit(rect: Rect2, link: String, tip: String) -> void:
	if link != "" or tip != "":
		_hits.append({"rect": rect, "link": link, "tip": tip})


func _tone(tone: String, normal: Color) -> Color:
	match tone:
		"bad": return T.RED
		"warn": return T.WARN
		"good": return T.GOOD
		"dim": return T.DIM
	return normal


static func _cell(cell: Variant) -> String:
	return str(cell[0]) if cell is Array else str(cell)


# ─────────────────────────────────────────────
# 그리기와 마우스
# ─────────────────────────────────────────────

func _draw() -> void:
	var ci := get_canvas_item()
	for op: Array in _ops:
		match op[0]:
			"r":
				draw_rect(op[1], op[2])
			"b":
				B.paint(ci, op[1], op[2])
			"s":
				draw_shield(self, op[1], op[2], op[3], op[4])
			"t":
				draw_string(op[3], op[1], op[2], HORIZONTAL_ALIGNMENT_LEFT, -1, op[4], op[5])
			"a":  # 접힘 화살표: 접혔으면 옆, 펼쳤으면 아래
				var p: Vector2 = op[1]
				var tri := PackedVector2Array([p + Vector2(-3, -5), p + Vector2(3, 0), p + Vector2(-3, 5)]) if op[2] \
						else PackedVector2Array([p + Vector2(-5, -3), p + Vector2(0, 3), p + Vector2(5, -3)])
				draw_polyline(tri, T.GOLD, 2.0, true)
	if _hover >= 0 and _hits[_hover].link != "":
		draw_rect(_hits[_hover].rect, Color(1.0, 0.86, 0.5, 0.13))


func _hit_at(pos: Vector2, need_link: bool) -> int:
	for i in range(_hits.size() - 1, -1, -1):  # 나중에 놓인 것(카드 속 버튼)이 위
		if _hits[i].rect.has_point(pos) and (not need_link or _hits[i].link != ""):
			return i
	return -1


func _set_hover(i: int) -> void:
	if i == _hover:
		return
	_hover = i
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if i >= 0 else Control.CURSOR_ARROW
	queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	var i := _hit_at(at_position, false)
	return _hits[i].tip if i >= 0 else ""


## 곡식 내역처럼 칸이 나뉜 설명은 표로 (LedgerTip)
func _make_custom_tooltip(for_text: String) -> Object:
	return LedgerTip.make(for_text)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(_hit_at(event.position, true))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _hit_at(event.position, true)
		if i < 0:
			return
		accept_event()
		_on_link(_hits[i].link)


func _on_link(link: String) -> void:
	link_clicked.emit(link)


## 세력 깃발 문장: 방패 + 성씨 한자 (주인 없는 성은 빈 방패)
static func draw_shield(on: CanvasItem, c: Vector2, h: float, face: Color, mark: String) -> void:
	B.shield(on.get_canvas_item(), c, h, face, B.GOLD)
	if mark == "" or h < 16.0:
		return
	var fs := int(h * 0.56)
	var f := T.hanja()
	on.draw_string(f, c + Vector2(-T.text_w(mark, f, fs) / 2.0, h * 0.14), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, B.on_color(face))
