class_name InfoSheet
extends SheetCanvas
## 이 파일이 하는 일: 정보창의 "판 한 장". 내용 조각 목록(ReportStyle)을 받아 자리를 잡습니다. (화면 전용)
##
## 배치는 코에이 삼국지 14편의 정보 창을 참고했습니다 (2026-12-29): 붉은 띠 제목, 검은 이름 칸 옆에 바로 값,
## 짧은 값은 한 줄에 둘씩. 이름과 값이 붙어 있어 눈이 멀리 오가지 않습니다.
## 글자마다 Label 을 만들지 않고 한 번에 그리므로 0.5초마다 다시 써도 가볍습니다. 내용이 그대로면 아무것도 다시 하지 않습니다.
## 스크롤은 이것을 감싼 ScrollContainer(scrolled())가 맡습니다. 묶음 제목은 누르면 스스로 접고 펼칩니다.

## 좌우 여백, 글자 크기, 줄 높이, 이름 칸 너비
const PAD := 16.0
const SMALL := T.FONT_SMALL
const BASE := T.FONT_BASE
const LINE := 31.0
const LABEL_W := 98.0
const GAP := 5.0

var _blocks: Array = []
## 묶음 제목 → 접혀 있는지 (사용자가 누른 것을 기억)
var _folds := {}
var _laid_width := -1.0
## 오른쪽 여백 (스크롤 막대 자리만큼 줄여서, 스크롤 안팎의 끝이 한 줄로 맞게)
var _pad_right := PAD
## 내용이 놓이는 너비와 오른쪽 끝
var _inner := 0.0
var _edge := 0.0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS  # 휠은 스크롤 상자로 넘김
	resized.connect(func() -> void:
		if size.x != _laid_width:
			_layout())
	mouse_exited.connect(func() -> void: _set_hover(-1))


## 이 판을 담은 세로 스크롤 상자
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
	_y = 8.0
	if size.x < 80.0:
		return
	var hidden := false
	var i := 0
	while i < _blocks.size():
		var b: Dictionary = _blocks[i]
		i += 1
		if b.k == "section":
			hidden = _section(b)
		elif hidden:
			continue
		elif b.k == "row" and i < _blocks.size() and _is_short(b) and _is_short(_blocks[i]):
			var half := (_inner - GAP) / 2.0  # 짧은 값 둘은 한 줄에 나란히
			_short_row(b, PAD, half)
			_short_row(_blocks[i], PAD + half + GAP, half)
			_y += LINE + 3.0
			i += 1
		else:
			call("_" + b.k, b)
	_y += 12.0
	custom_minimum_size.y = _y
	queue_redraw()


## 성 이름 줄: 깃발 문장 + 큰 이름 + 세력
func _title(b: Dictionary) -> void:
	_y += 4.0
	_ops.append(["s", Vector2(PAD + 20.0, _y + 27.0), 50.0, b.chip, b.mark])
	var x := PAD + 50.0
	_text(Vector2(x, _y - 2.0), b.text, T.serif(), 32, T.TEXT)
	if b.small != "":
		_text(Vector2(x + T.text_w(b.text, T.serif(), 32) + 8.0, _y + 12.0), b.small, T.hanja(), 16, T.DIM)
	_text(Vector2(x, _y + 34.0), b.chip_text, T.body(), 15, T.GOLD)
	_y += 58.0
	if b.desc != "":
		_paragraph(b.desc, PAD, _inner, SMALL, T.DIM)
		_y += 5.0


## 묶음 제목: 붉은 옻칠 띠. 접혀 있으면 true
func _section(b: Dictionary) -> bool:
	var folded: bool = _folds.get(b.text, b.folded)
	_y += 9.0
	var rect := Rect2(PAD, _y, _inner, 30.0)
	_ops.append(["b", rect, B.Kind.RIBBON])
	_hit(rect, FOLD + b.text, "")
	_text(Vector2(PAD + 28.0, _y + 3.0), b.text, T.serif(), T.FONT_SECTION, T.TEXT)
	if b.note != "":
		_text(Vector2(PAD + 40.0 + T.text_w(b.text, T.serif(), T.FONT_SECTION), _y + 7.0), b.note, T.body(), SMALL, T.DIM)
	_ops.append(["a", Vector2(_edge - 14.0, _y + 15.0), folded])
	_y += 36.0
	return folded


## 큰 숫자 칸들: 위에 검은 이름 칸, 아래 큰 값
func _stats(b: Dictionary) -> void:
	var n: int = b.items.size()
	var w := (_inner - GAP * (n - 1)) / n
	var tall := 86.0 if b.items.any(func(s: Dictionary) -> bool: return s.sub != "") else 64.0
	for i in n:
		var s: Dictionary = b.items[i]
		var x := PAD + i * (w + GAP)
		var rect := Rect2(x, _y, w, tall)
		_ops.append(["b", Rect2(x, _y, w, 24.0), B.Kind.CELL])
		_ops.append(["b", Rect2(x, _y + 24.0, w, tall - 24.0), B.Kind.FIELD])
		_hit(rect, s.get("link", ""), s.get("tip", ""))
		var tone := _tone(s.get("tone", ""), T.TEXT)
		_centered(s.label, x, w, _y + 2.0, SMALL, T.DIM)
		_centered(s.value, x, w, _y + 27.0, T.fit_size(s.value, T.body(), 23, w - 8.0), tone)
		_centered(T.cut_text(s.sub, T.body(), 13, w - 6.0), x, w, _y + 60.0, 13, T.DIM)
		if s.has("ratio"):
			_bar(Rect2(x, _y + tall - 4.0, w, 4.0), s.ratio, tone if s.get("tone", "") != "" else T.GOLD)
	_y += tall + 5.0


func _centered(text: String, x: float, w: float, y: float, font_size: int, color: Color) -> void:
	_text(Vector2(x + (w - T.text_w(text, T.body(), font_size)) / 2.0, y), text, T.body(), font_size, color)


## 한 줄에 둘씩 놓을 만큼 짧은 값인지
func _is_short(b: Dictionary) -> bool:
	return b.k == "row" and b.sub == "" and not b.has("ratio") and T.text_w(b.label, T.body(), 15) <= LABEL_W - 8.0 \
			and T.text_w(b.value, T.body(), BASE) <= (_inner - GAP) / 2.0 - LABEL_W - 14.0


func _short_row(b: Dictionary, x: float, w: float) -> void:
	_name_cell(b.label, x, LABEL_W, LINE)
	_ops.append(["b", Rect2(x + LABEL_W, _y, w - LABEL_W, LINE), B.Kind.FIELD])
	_text(Vector2(x + LABEL_W + 10.0, _y + 4.0), b.value, T.body(), BASE, _tone(b.get("tone", ""), T.TEXT))
	_hit(Rect2(x, _y, w, LINE), b.get("link", ""), b.get("tip", ""))


## 검은 이름 칸 (가운데 맞춤)
func _name_cell(text: String, x: float, w: float, h: float) -> void:
	_ops.append(["b", Rect2(x, _y, w, h), B.Kind.CELL])
	_text(Vector2(x + (w - T.text_w(text, T.body(), 15)) / 2.0, _y + 5.0), text, T.body(), 15, T.DIM)


## 이름 칸 | 값 + 흐린 설명. 설명이 길면 값 아랫줄로
func _row(b: Dictionary) -> void:
	var top := _y
	var tone := _tone(b.get("tone", ""), T.TEXT)
	var lw := maxf(LABEL_W, T.text_w(b.label, T.body(), 15) + 18.0)
	var left := PAD + lw + 10.0
	var width := _edge - left - 8.0
	var at := _ops.size()  # 칸 높이는 글을 다 놓아야 알 수 있어 나중에 아래로 끼워 넣음
	_y += 4.0
	var vw := T.text_w(b.value, T.body(), BASE)
	if b.value == "":
		_y += 2.0
	elif vw <= width:
		_text(Vector2(left, _y), b.value, T.body(), BASE, tone)
	else:
		_paragraph(b.value, left, width, BASE, tone)
	if b.sub != "" and b.value != "" and vw + 12.0 + T.text_w(b.sub, T.body(), SMALL) <= width:
		_text(Vector2(left + vw + 12.0, _y + 3.0), b.sub, T.body(), SMALL, T.DIM)
		_y += LINE - 4.0
	else:
		if b.value != "" and vw <= width:
			_y += LINE - 4.0 if b.sub == "" else 24.0
		if b.sub != "":
			_paragraph(b.sub, left, width, SMALL, T.DIM)
			_y += 4.0
	var tall := _y - top + (4.0 if b.has("ratio") else 0.0)
	_y = top
	var mark := _ops.size()
	_name_cell(b.label, PAD, lw, tall)
	_ops.append(["b", Rect2(PAD + lw, top, _inner - lw, tall), B.Kind.FIELD])
	var cells := _ops.slice(mark)
	_ops.resize(mark)
	for i in cells.size():
		_ops.insert(at + i, cells[i])
	if b.has("ratio"):
		_bar(Rect2(PAD + lw, top + tall - 4.0, _inner - lw, 4.0), b.ratio, tone if b.get("tone", "") != "" else T.GOLD)
	_hit(Rect2(PAD, top, _inner, tall), b.get("link", ""), b.get("tip", ""))
	_y = top + tall + 3.0


func _table(b: Dictionary) -> void:
	var n: int = b.headers.size()
	# 칸 너비 = 가장 긴 글자. 남는 너비는 칸마다 고르게
	var widths := []
	var used := 0.0
	for i in n:
		var w := T.text_w(str(b.headers[i]), T.body(), SMALL)
		for r: Dictionary in b.rows:
			w = maxf(w, T.text_w(_cell(r.cells[i]), T.body(), BASE) + (26.0 if i == 0 and r.has("chip") else 0.0))
		widths.append(w)
		used += w
	var spare := (_inner - 20.0 - used) / maxi(n - 1, 1)
	if spare < 8.0:  # 넘치면 첫 칸(이름)을 줄임
		widths[0] = maxf(widths[0] - (8.0 - spare) * (n - 1), 40.0)
		spare = 8.0
	var rights := []  # 칸마다 오른쪽 끝
	var x := PAD + 10.0
	for i in n:
		x += widths[i] + (spare if i > 0 else 0.0)
		rights.append(x)
	_ops.append(["b", Rect2(PAD, _y, _inner, 25.0), B.Kind.CELL])
	for i in n:
		var h := str(b.headers[i])
		_text(Vector2(PAD + 10.0 if i == 0 else rights[i] - T.text_w(h, T.body(), SMALL), _y + 3.0), h, T.body(), SMALL, T.DIM)
	_y += 26.0
	var odd := false
	for r: Dictionary in b.rows:
		var rect := Rect2(PAD, _y, _inner, 28.0)
		if r.get("on", false):
			_ops.append(["b", rect, B.Kind.ON])
		elif odd:
			_ops.append(["r", rect, Color(1.0, 0.9, 0.7, 0.045)])
		odd = not odd
		_hit(rect, r.get("link", ""), r.get("tip", ""))
		for i in n:
			var cell: Variant = r.cells[i]
			var text := _cell(cell)
			var color := _tone(cell[1] if cell is Array and not r.get("on", false) else "", T.TEXT)
			if i == 0:
				var left := PAD + 10.0
				if r.has("chip"):
					_ops.append(["s", Vector2(PAD + 18.0, _y + 14.0), 22.0, r.chip, r.get("mark", "")])
					left += 26.0
				_text(Vector2(left, _y + 3.0), T.cut_text(text, T.body(), BASE, rights[0] - left + 2.0), T.body(), BASE, color)
			else:
				_text(Vector2(rights[i] - T.text_w(text, T.body(), BASE), _y + 3.0), text, T.body(), BASE, color)
		_y += 28.0
	_ops.append(["r", Rect2(PAD, _y, _inner, 1.0), T.RULE])
	_y += 6.0


func _chips(b: Dictionary) -> void:
	_name_cell(b.label, PAD, LABEL_W, 30.0)
	_buttons(b.items, PAD + LABEL_W + GAP)


## 군대·전투 하나: 금테 칸
func _card(b: Dictionary) -> void:
	_y += 2.0
	var top := _y
	var at := _ops.size()  # 바탕은 높이를 안 뒤에 글자 아래로 끼워 넣음
	var picked: bool = b.get("on", false) and not b.has("actions")
	var left := PAD + 40.0
	var right := _edge - 12.0
	_y += 8.0
	_ops.append(["s", Vector2(PAD + 20.0, _y + 14.0), 30.0, b.chip, b.get("mark", "")])
	var vw := T.text_w(b.value, T.body(), BASE)
	_text(Vector2(left, _y), T.cut_text(b.text, T.body(), BASE, right - left - 12.0 - vw), T.body(), BASE, T.TEXT)
	_text(Vector2(right - vw, _y), b.value, T.body(), BASE, T.TEXT if picked else T.GOLD)
	_y += 25.0
	for l: Variant in b.lines:
		_paragraph(_cell(l), left, right - left, SMALL, T.TEXT if picked else _tone(l[1] if l is Array else "", T.DIM))
	_hit(Rect2(PAD, top, _inner, _y - top + 6.0), b.get("link", ""), b.get("tip", ""))
	if b.has("actions"):
		_y += 6.0
		_buttons(b.actions, left)
	_y += 6.0
	_ops.insert(at, ["b", Rect2(PAD, top, _inner, _y - top), B.Kind.ON if picked else B.Kind.CELL])
	_ops.insert(at + 1, ["r", Rect2(PAD, top, 3.0, _y - top), T.GOLD if b.get("on", false) else T.RULE])
	_y += 4.0


func _note(b: Dictionary) -> void:
	_y += 3.0
	_paragraph(b.text, PAD + 4.0, _inner - 8.0, SMALL, T.DIM)
	_y += 4.0


func _alert(b: Dictionary) -> void:
	var at := _ops.size()
	var top := _y
	var color := _tone(b.tone, T.TEXT)
	_y += 5.0
	_text(Vector2(PAD + 10.0, _y - 1.0), "!", T.serif(), 19, color)
	_paragraph(b.text, PAD + 24.0, _inner - 32.0, 15, color)
	_y += 4.0
	_ops.insert(at, ["r", Rect2(PAD, top, _inner, _y - top), Color(color, 0.13)])
	_ops.insert(at + 1, ["r", Rect2(PAD, top, 3.0, _y - top), color])
	_y += 4.0


## 작은 상아 패들을 왼쪽부터 늘어놓고 넘치면 다음 줄로
func _buttons(items: Array, left: float) -> void:
	var x := left
	for it: Dictionary in items:
		var sub: String = it.get("sub", "")
		var tw := T.text_w(it.t, T.serif(), 16)
		var w := tw + 20.0 + (T.text_w(sub, T.body(), 13) + 6.0 if sub != "" else 0.0)
		if x > left and x + w > _edge:
			x = left
			_y += 34.0
		var rect := Rect2(x, _y, w, 28.0)
		_ops.append(["b", rect, B.Kind.PLATE])
		_hit(rect, it.link, it.get("tip", ""))
		_text(Vector2(x + 10.0, _y + 3.0), it.t, T.serif(), 16, T.PLATE_INK)
		if sub != "":
			_text(Vector2(x + 16.0 + tw, _y + 5.0), sub, T.body(), 13, Color("6b5030"))
		x += w + 5.0
	_y += 34.0


## 묶음 제목이면 접고 펼치고, 나머지는 밖에 알림
func _on_link(link: String) -> void:
	if link.begins_with(FOLD):
		_toggle(link.substr(FOLD.length()))
	else:
		super(link)


func _toggle(section: String) -> void:
	for b: Dictionary in _blocks:
		if b.k == "section" and b.text == section:
			_folds[section] = not _folds.get(section, b.folded)
	_layout()
