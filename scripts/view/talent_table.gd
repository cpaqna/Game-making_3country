class_name TalentTable
extends VBoxContainer
## 이 파일이 하는 일: 인재 창의 표를 그립니다 (사용자 요청 2027-01-02: 능력치마다 열을 만들어 모두 보여 주고, 열 이름을 누르면 그 능력치로 정렬).
##
## 위쪽 열 이름 줄은 늘 보이고 아래 명부만 스크롤됩니다. 열 이름을 누르면 sort_asked, 사람 줄을 누르면 picked 를 알립니다.
## 보이는 줄만 그리므로 사람이 수천 명이어도 느려지지 않습니다. 정렬과 명부 뽑기는 TalentRoll 이 합니다.

signal sort_asked(key: String)
signal picked(id: int)

const HEAD_HEIGHT := 38.0
const ROW_HEIGHT := 34.0
const FONT_SIZE := 18
const PAD := 12.0
const SCROLL_WIDTH := 14.0
const COLD := Color("8f8168")  # 낮은 값

## 열: [정렬 이름(TalentRoll.pick 의 sort), 화면 이름, 너비, 설명]. 글자 열은 왼쪽, 숫자 열은 오른쪽 맞춤
const COLUMNS := [
	["name", "이름", 124.0, "가나다순으로 정렬"],
	["grade", "자리", 138.0, "군주, 장군, 태수, 천인장, 문관, 백부장 순으로 정렬"],
	["city", "있는 성", 112.0, "성 이름순으로 정렬"],
	["age", "나이", 62.0, "나이순으로 정렬"],
	["leadership", "통솔", 66.0, "부대의 대열과 사기"],
	["might", "무력", 66.0, "직접 싸우는 힘"],
	["politics", "모사", 66.0, "세력의 계책"],
	["admin", "행정", 66.0, "호구 장부와 세금"],
	["farming", "농업", 66.0, "농사짓는 솜씨"],
	["labor", "역부", 66.0, "공사와 성벽 관리 솜씨"],
	["judgment", "용인", 66.0, "사람을 알아보는 눈"],
	["loyalty", "충성", 66.0, "지금 군주를 섬기는 마음"],
	["merits", "공적", 66.0, "이긴 싸움으로 쌓은 공"],
	["experience", "경험", 66.0, "싸움 경험. 높아야 무력이 제대로 나옴"],
]
const TEXT_COLUMNS := ["name", "grade", "city"]
## 75 이상이면 밝게, 40 미만이면 흐리게 보이는 능력치 열
const STAT_COLUMNS := ["leadership", "might", "politics", "admin", "farming", "labor", "judgment"]
const HIGH := 75
const LOW := 40

## 사람 ID 와 열 이름을 받아 칸의 글을 주는 함수
var cell: Callable
var ids: Array[int] = []
var selected := -1
var sort_key := "grade"
var sort_up := false
var head: Control
var rows: Control
var _scroll: ScrollContainer
var _hover_row := -1
var _hover_column := -1


static func table_width() -> float:
	var w := 0.0
	for c: Array in COLUMNS:
		w += c[2]
	return w


func build(height: float) -> void:
	add_theme_constant_override("separation", 0)
	custom_minimum_size.x = table_width() + SCROLL_WIDTH
	head = Control.new()
	head.custom_minimum_size = Vector2(table_width(), HEAD_HEIGHT)
	head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	head.draw.connect(_draw_head)
	head.gui_input.connect(_on_head_input)
	head.mouse_exited.connect(func() -> void:
		_hover_column = -1
		head.queue_redraw())
	add_child(head)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.y = height - HEAD_HEIGHT
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: rows.queue_redraw())
	add_child(_scroll)
	rows = Control.new()
	rows.mouse_filter = Control.MOUSE_FILTER_PASS  # 휠은 스크롤이 받음
	rows.draw.connect(_draw_rows)
	rows.gui_input.connect(_on_rows_input)
	rows.mouse_exited.connect(func() -> void:
		_hover_row = -1
		rows.queue_redraw())
	_scroll.add_child(rows)


## 새 명부를 보여 줌 (이미 정렬된 차례)
func show_people(p_ids: Array[int], p_selected: int, key: String, up: bool) -> void:
	ids = p_ids
	selected = p_selected
	sort_key = key
	sort_up = up
	_hover_row = -1
	rows.custom_minimum_size = Vector2(table_width(), ids.size() * ROW_HEIGHT)
	_scroll.scroll_vertical = 0
	head.queue_redraw()
	rows.queue_redraw()


## 이 열의 이름 칸 가운데 (점검 도구가 누를 자리)
func head_spot(key: String) -> Vector2:
	var x := 0.0
	for c: Array in COLUMNS:
		if c[0] == key:
			return Vector2(x + c[2] / 2.0, HEAD_HEIGHT / 2.0)
		x += c[2]
	return Vector2.ZERO


func _column_at(x: float) -> int:
	for i in COLUMNS.size():
		x -= COLUMNS[i][2]
		if x < 0.0:
			return i
	return -1


func _on_head_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := _column_at(event.position.x)
		if i != _hover_column:
			_hover_column = i
			head.tooltip_text = COLUMNS[i][3] if i >= 0 else ""
			head.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _column_at(event.position.x)
		if i >= 0:
			sort_asked.emit(COLUMNS[i][0])


func _on_rows_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var r := int(event.position.y / ROW_HEIGHT)
		if r != _hover_row:
			_hover_row = r
			rows.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var r := int(event.position.y / ROW_HEIGHT)
		if r >= 0 and r < ids.size():
			selected = ids[r]
			rows.queue_redraw()
			picked.emit(selected)


func _draw_head() -> void:
	var ci := head.get_canvas_item()
	var x := 0.0
	for i in COLUMNS.size():
		var c: Array = COLUMNS[i]
		var on: bool = c[0] == sort_key
		var kind := BronzeBox.Kind.ON if on else (BronzeBox.Kind.OFF if i == _hover_column else BronzeBox.Kind.CELL)
		BronzeBox.paint(ci, Rect2(x + 1, 0, c[2] - 2, HEAD_HEIGHT - 2), kind)
		var color := Color("fff3d0") if on or i == _hover_column else UiTheme.DIM
		var text: String = c[1]
		var w := UiTheme.text_w(text, UiTheme.serif(), FONT_SIZE - 1)
		var mark := 12.0 if on else 0.0
		var at: float = x + PAD if TEXT_COLUMNS.has(c[0]) else x + (c[2] - w - mark) / 2.0
		head.draw_string(UiTheme.serif(), Vector2(at, 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE - 1, color)
		if on:  # 정렬 방향 세모: 아래 = 큰 값부터, 위 = 작은 값부터
			var tip := Vector2(at + w + 9.0, 19.0)
			var d := -4.0 if sort_up else 4.0
			head.draw_colored_polygon(PackedVector2Array([tip + Vector2(-5, -d), tip + Vector2(5, -d), tip + Vector2(0, d)]), color)
		x += c[2]


func _draw_rows() -> void:
	if not cell.is_valid():
		return
	var ci := rows.get_canvas_item()
	var first := maxi(0, int(_scroll.scroll_vertical / ROW_HEIGHT))
	var last := mini(ids.size(), first + ceili(_scroll.size.y / ROW_HEIGHT) + 1)
	for r in range(first, last):
		var id := ids[r]
		var on := id == selected
		var y := r * ROW_HEIGHT
		var box := Rect2(1, y, table_width() - 2, ROW_HEIGHT - 1)
		if on:
			BronzeBox.paint(ci, box, BronzeBox.Kind.ON)
		else:
			rows.draw_rect(box, Color(UiTheme.GOLD, 0.16) if r == _hover_row else Color(0, 0, 0, 0.30 if r % 2 == 0 else 0.12))
		var x := 0.0
		for c: Array in COLUMNS:
			_draw_cell(c, id, x, y, on)
			x += c[2]


func _draw_cell(c: Array, id: int, x: float, y: float, on: bool) -> void:
	var key: String = c[0]
	var text: String = cell.call(id, key)
	if key == sort_key and not on:
		rows.draw_rect(Rect2(x, y, c[2], ROW_HEIGHT - 1), Color(UiTheme.GOLD, 0.10))
	if TEXT_COLUMNS.has(key):
		var font := UiTheme.serif() if key == "name" else UiTheme.body()
		var px := FONT_SIZE if key == "name" else FONT_SIZE - 2
		var tint := Color("fff3d0") if on else (UiTheme.TEXT if key == "name" else UiTheme.DIM)
		rows.draw_string(font, Vector2(x + PAD, y + 23), UiTheme.cut_text(text, font, px, c[2] - PAD - 4.0), HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
		return
	var color := UiTheme.TEXT
	if on:
		color = Color("fff3d0")
	elif STAT_COLUMNS.has(key):
		color = UiTheme.GOOD if int(text) >= HIGH else (COLD if int(text) < LOW else UiTheme.TEXT)
	elif key == "loyalty" and text.is_valid_int() and int(text) < GameConfig.LOYALTY_COUNCIL_MIN:
		color = UiTheme.RED
	rows.draw_string(UiTheme.strong(), Vector2(x, y + 24), text, HORIZONTAL_ALIGNMENT_RIGHT, c[2] - 18.0, FONT_SIZE, color)
