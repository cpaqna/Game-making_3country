class_name InfoSheet
extends Control
## 이 파일이 하는 일: 정보창의 "종이 한 장". 내용 조각 목록(ReportStyle)을 받아 자리를 잡고 직접 그립니다. (화면 전용)
##
## 글자마다 Label 을 만들지 않고 한 번에 그리므로 0.5초마다 다시 써도 가볍고, 누르던 버튼이 사라지지 않습니다.
## 내용이 그대로면 아무것도 다시 하지 않습니다. 스크롤은 이것을 감싼 ScrollContainer(scrolled())가 맡습니다.
## 누를 수 있는 것(link)을 누르면 link_clicked 로 그 이름을 알립니다. 묶음 제목은 스스로 접고 펼칩니다.

signal link_clicked(key: String)

const T := preload("res://scripts/view/ui_theme.gd")
## 좌우 여백, 글자 크기
const PAD := 18.0
const SMALL := T.FONT_SMALL
const BASE := T.FONT_BASE
const FOLD := "fold:"

var _blocks: Array = []
## 묶음 제목 → 접혀 있는지 (사용자가 누른 것을 기억)
var _folds := {}
## 그릴 것들: ["t", 자리, 글자, 글꼴, 크기, 색] 또는 ["r", 네모, 색, 테두리색]
var _ops: Array = []
## 마우스가 닿는 자리: {rect, link, tip}
var _hits: Array = []
var _hover := -1
var _y := 0.0
var _laid_width := -1.0
## 오른쪽 여백 (스크롤 막대 자리만큼 줄여서, 스크롤 안팎의 숫자 끝이 한 줄로 맞게)
var _pad_right := PAD
## 글이 놓이는 너비와 오른쪽 끝
var _inner := 0.0
var _edge := 0.0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS  # 휠은 스크롤 상자로 넘김
	resized.connect(func() -> void:
		if size.x != _laid_width:
			_layout())
	mouse_exited.connect(func() -> void: _set_hover(-1))


## 이 종이를 담은 세로 스크롤 상자
func scrolled() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_pad_right = PAD - s.get_v_scroll_bar().get_combined_minimum_size().x
	s.add_child(self)
	return s


func set_blocks(blocks: Array) -> void:
	if blocks == _blocks:
		return
	_blocks = blocks
	_layout()


# ── 자리 잡기 ──────────────────────────────

func _layout() -> void:
	_laid_width = size.x
	_edge = size.x - _pad_right
	_inner = _edge - PAD
	_ops = []
	_hits = []
	_hover = -1
	_y = 6.0
	if size.x < 80.0:
		return
	var hidden := false
	for b: Dictionary in _blocks:
		if b.k == "section":
			hidden = _section(b)
		elif not hidden:
			call("_" + b.k, b)
	_y += 10.0
	custom_minimum_size.y = _y
	queue_redraw()


func _title(b: Dictionary) -> void:
	var x := PAD
	_y += 4.0
	_text(Vector2(x, _y), b.text, T.serif(), 32, T.INK)
	x += T.text_w(b.text, T.serif(), 32) + 10.0
	if b.small != "":
		_text(Vector2(x, _y + 13.0), b.small, T.serif(), 18, T.INK_DIM)
	_y += 44.0
	_chip(Vector2(PAD, _y + 6.0), b.chip)
	_text(Vector2(PAD + 20.0, _y), b.chip_text, T.strong(), BASE, T.INK)
	_y += 26.0
	if b.desc != "":
		_paragraph(b.desc, PAD, _inner, SMALL, T.INK_DIM)


## 묶음 제목 한 줄. 접혀 있으면 true
func _section(b: Dictionary) -> bool:
	var folded: bool = _folds.get(b.text, b.folded)
	_y += 14.0
	_hit(Rect2(PAD - 8.0, _y - 2.0, _inner + 16.0, 32.0), FOLD + b.text, "")
	_text(Vector2(PAD, _y), b.text, T.serif(), T.FONT_SECTION, T.INK)
	if b.note != "":
		_text(Vector2(PAD + T.text_w(b.text, T.serif(), T.FONT_SECTION) + 10.0, _y + 5.0), b.note, T.body(), SMALL, T.INK_DIM)
	_ops.append(["a", Vector2(_edge - 8.0, _y + 13.0), folded])
	_y += 32.0
	_rule(T.INK if not folded else T.RULE)
	_y += 3.0
	return folded


## 큰 숫자 칸들
func _stats(b: Dictionary) -> void:
	var gap := 8.0
	var n: int = b.items.size()
	var w := (_inner - gap * (n - 1)) / n
	var tall := 88.0 if b.items.any(func(s: Dictionary) -> bool: return s.sub != "") else 66.0
	_y += 8.0
	for i in n:
		var s: Dictionary = b.items[i]
		var x := PAD + i * (w + gap)
		var rect := Rect2(x, _y, w, tall)
		_ops.append(["r", rect, T.PAPER_CARD])
		_hit(rect, s.get("link", ""), s.get("tip", ""))
		var tone := _tone(s.get("tone", ""), T.INK)
		_text(Vector2(x + 10.0, _y + 8.0), s.label, T.body(), SMALL, T.INK_DIM)
		_text(Vector2(x + 10.0, _y + 25.0), s.value, T.strong(), T.fit_size(s.value, T.strong(), 26, w - 16.0), tone)
		_text(Vector2(x + 10.0, _y + 62.0), T.cut_text(s.sub, T.body(), 13, w - 14.0), T.body(), 13, T.INK_DIM)
		if s.has("ratio"):
			_bar(Rect2(x, _y + tall - 4.0, w, 4.0), s.ratio, tone if s.get("tone", "") != "" else T.INK_DIM)
	_y += tall + 4.0


## 이름 — 값. 값이 길면 아랫줄로 내려 접음
func _row(b: Dictionary) -> void:
	var top := _y
	var tone := _tone(b.get("tone", ""), T.INK)
	_y += 6.0
	_text(Vector2(PAD, _y), b.label, T.body(), BASE, T.INK_DIM)
	var vw := T.text_w(b.value, T.strong(), BASE)
	if T.text_w(b.label, T.body(), BASE) + 16.0 + vw <= _inner:
		_text(Vector2(_edge - vw, _y), b.value, T.strong(), BASE, tone)
		_y += 23.0
	else:
		_y += 23.0
		_paragraph(b.value, PAD, _inner, BASE, tone, T.strong())
	if b.sub != "":
		_paragraph(b.sub, PAD, _inner, SMALL, T.INK_DIM)
	if b.has("ratio"):
		_y += 2.0
		_bar(Rect2(PAD, _y, _inner, 5.0), b.ratio, tone if b.get("tone", "") != "" else T.INK_DIM)
		_y += 5.0
	_y += 6.0
	_hit(Rect2(PAD - 8.0, top, _inner + 16.0, _y - top), b.get("link", ""), b.get("tip", ""))
	_rule(T.RULE)


func _table(b: Dictionary) -> void:
	var n: int = b.headers.size()
	# 칸 너비 = 가장 긴 글자. 남는 너비는 칸 사이에 고르게
	var widths := []
	for i in n:
		var w := T.text_w(str(b.headers[i]), T.body(), SMALL)
		for r: Dictionary in b.rows:
			w = maxf(w, T.text_w(_cell(r.cells[i]), T.strong(), BASE) + (20.0 if i == 0 and r.has("chip") else 0.0))
		widths.append(w)
	var used := 0.0
	for w: float in widths:
		used += w
	var gap := (_inner - used) / maxi(n - 1, 1)
	if gap < 8.0:  # 넘치면 첫 칸(이름)을 줄임
		widths[0] = maxf(widths[0] - (8.0 - gap) * (n - 1), 40.0)
		gap = 8.0
	var rights := []  # 칸마다 오른쪽 끝
	var x := PAD
	for i in n:
		x += widths[i] + (gap if i > 0 else 0.0)
		rights.append(x)
	_y += 6.0
	for i in n:
		var h := str(b.headers[i])
		_text(Vector2(PAD if i == 0 else rights[i] - T.text_w(h, T.body(), SMALL), _y), h, T.body(), SMALL, T.INK_DIM)
	_y += 22.0
	_rule(T.BORDER)
	for r: Dictionary in b.rows:
		var rect := Rect2(PAD - 8.0, _y, _inner + 16.0, 30.0)
		if r.get("on", false):
			_ops.append(["r", rect, T.PAPER_CARD])
			_ops.append(["r", Rect2(rect.position, Vector2(3.0, rect.size.y)), T.RED])
		_hit(rect, r.get("link", ""), r.get("tip", ""))
		for i in n:
			var cell: Variant = r.cells[i]
			var text := _cell(cell)
			var color := _tone(cell[1] if cell is Array else "", T.INK)
			var font := T.strong() if i > 0 or r.get("strong", false) or r.has("link") else T.body()
			if i == 0:
				var left := PAD
				if r.has("chip"):
					_chip(Vector2(PAD, _y + 10.0), r.chip)
					left += 20.0
				_text(Vector2(left, _y + 4.0), T.cut_text(text, font, BASE, rights[0] - left + 2.0), font, BASE, color)
			else:
				_text(Vector2(rights[i] - T.text_w(text, font, BASE), _y + 4.0), text, font, BASE, color)
		_y += 30.0
		_rule(T.RULE)


func _chips(b: Dictionary) -> void:
	_y += 8.0
	_text(Vector2(PAD, _y), b.label, T.body(), SMALL, T.INK_DIM)
	_y += 22.0
	_buttons(b.items, PAD)


func _card(b: Dictionary) -> void:
	_y += 8.0
	var top := _y
	var at := _ops.size()  # 바탕은 높이를 안 뒤에 글자 아래로 끼워 넣음
	var left := PAD + 12.0
	var right := _edge - 12.0
	_y += 10.0
	_chip(Vector2(left, _y + 6.0), b.chip)
	var vw := T.text_w(b.value, T.strong(), BASE)
	_text(Vector2(left + 20.0, _y), T.cut_text(b.text, T.strong(), BASE, right - left - 32.0 - vw), T.strong(), BASE, T.INK)
	_text(Vector2(right - vw, _y), b.value, T.strong(), BASE, T.INK)
	_y += 25.0
	for l: Variant in b.lines:
		_paragraph(_cell(l), left, right - left, SMALL, _tone(l[1] if l is Array else "", T.INK_DIM))
	_hit(Rect2(PAD, top, _inner, _y - top + 6.0), b.get("link", ""), b.get("tip", ""))
	if b.has("actions"):
		_y += 6.0
		_buttons(b.actions, left)
	_y += 8.0
	var rect := Rect2(PAD, top, _inner, _y - top)
	_ops.insert(at, ["r", rect, T.PAPER_CARD])
	if b.get("on", false):
		_ops.insert(at + 1, ["r", Rect2(rect.position, Vector2(3.0, rect.size.y)), T.RED])


func _note(b: Dictionary) -> void:
	_y += 8.0
	_paragraph(b.text, PAD, _inner, SMALL, T.INK_DIM)


func _alert(b: Dictionary) -> void:
	_y += 6.0
	var at := _ops.size()
	var top := _y
	var color := _tone(b.tone, T.INK)
	_y += 7.0
	_paragraph(b.text, PAD + 14.0, _inner - 24.0, 15, color, T.strong())
	_y += 5.0
	_ops.insert(at, ["r", Rect2(PAD, top, _inner, _y - top), Color(color, 0.11)])
	_ops.insert(at + 1, ["r", Rect2(PAD, top, 4.0, _y - top), color])


# ── 자리 잡기 도우미 ────────────────────────

## 작은 버튼들을 왼쪽부터 늘어놓고 넘치면 다음 줄로
func _buttons(items: Array, left: float) -> void:
	var x := left
	for it: Dictionary in items:
		var sub: String = it.get("sub", "")
		var tw := T.text_w(it.t, T.strong(), 15)
		var w := tw + 20.0 + (T.text_w(sub, T.body(), SMALL) + 6.0 if sub != "" else 0.0)
		if x > left and x + w > _edge:
			x = left
			_y += 36.0
		var rect := Rect2(x, _y, w, 30.0)
		_ops.append(["r", rect, T.PAPER_CARD, T.BORDER])
		_hit(rect, it.link, it.get("tip", ""))
		_text(Vector2(x + 10.0, _y + 4.0), it.t, T.strong(), 15, T.INK)
		if sub != "":
			_text(Vector2(x + 16.0 + tw, _y + 5.0), sub, T.body(), SMALL, T.INK_DIM)
		x += w + 6.0
	_y += 36.0


## 낱말 단위로 줄을 바꾼 글 (한국어가 낱말 가운데서 끊기지 않게)
func _paragraph(text: String, x: float, width: float, font_size: int, color: Color, font: Font = null) -> void:
	if font == null:
		font = T.body()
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


## pos = 글자 왼쪽 위
func _text(pos: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	_ops.append(["t", pos + Vector2(0.0, font.get_ascent(font_size)), text, font, font_size, color])


func _chip(pos: Vector2, color: Color) -> void:
	_ops.append(["r", Rect2(pos, Vector2(12.0, 12.0)), color, T.INK_DIM])


func _bar(rect: Rect2, ratio: float, color: Color) -> void:
	_ops.append(["r", rect, T.RULE])
	_ops.append(["r", Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), color])


func _rule(color: Color) -> void:
	_ops.append(["r", Rect2(PAD, _y, _inner, 1.0), color])
	_y += 1.0


func _hit(rect: Rect2, link: String, tip: String) -> void:
	if link != "" or tip != "":
		_hits.append({"rect": rect, "link": link, "tip": tip})


func _tone(tone: String, normal: Color) -> Color:
	match tone:
		"bad": return T.RED
		"warn": return T.WARN
		"good": return T.GOOD
		"dim": return T.INK_DIM
	return normal


static func _cell(cell: Variant) -> String:
	return str(cell[0]) if cell is Array else str(cell)


# ─────────────────────────────────────────────
# 그리기와 마우스
# ─────────────────────────────────────────────

func _draw() -> void:
	for op: Array in _ops:
		match op[0]:
			"r":
				draw_rect(op[1], op[2])
				if op.size() > 3:
					draw_rect(op[1], op[3], false, 1.0)
			"t":
				draw_string(op[3], op[1], op[2], HORIZONTAL_ALIGNMENT_LEFT, -1, op[4], op[5])
			"a":  # 접힘 화살표: 접혔으면 옆, 펼쳤으면 아래
				var p: Vector2 = op[1]
				var tri := PackedVector2Array([p + Vector2(-3, -5), p + Vector2(3, 0), p + Vector2(-3, 5)]) if op[2] \
						else PackedVector2Array([p + Vector2(-5, -3), p + Vector2(0, 3), p + Vector2(5, -3)])
				draw_polyline(tri, T.INK_DIM, 2.0, true)
	if _hover >= 0 and _hits[_hover].link != "":
		draw_rect(_hits[_hover].rect, Color(T.INK, 0.08))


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


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(_hit_at(event.position, true))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _hit_at(event.position, true)
		if i < 0:
			return
		accept_event()
		var link: String = _hits[i].link
		if link.begins_with(FOLD):
			_toggle(link.substr(FOLD.length()))
		else:
			link_clicked.emit(link)


func _toggle(section: String) -> void:
	for b: Dictionary in _blocks:
		if b.k == "section" and b.text == section:
			_folds[section] = not _folds.get(section, b.folded)
	_layout()
