class_name LedgerTip
extends VBoxContainer
## 이 파일이 하는 일: 커서를 올렸을 때 뜨는 "내역 표"를 그립니다. (사용자 요청 2027-01-02: 곡식의 +- 요인 설명, 화면 전용)
##
## 설명 글(tooltip_text)에 탭 문자가 있으면 표로, 없으면 보통 설명으로 보입니다. 한 줄 = 한 행, 탭 = 칸 나누기.
##   첫 줄 = 제목, "#"으로 시작하는 줄 = 칸 이름, "="으로 시작하는 줄 = 합계, 탭이 없는 줄 = 흐린 덧붙임 말
## 숫자는 + 면 하늘색, − 면 붉은색. 글은 FoodTip 이 만듭니다.

const SIZE := 16
const NOTE_WIDTH := 380.0


## 표로 보일 글이면 표, 아니면 null (Godot 의 보통 설명)
static func make(text: String) -> Control:
	if not text.contains("\t"):
		return null
	var tip := LedgerTip.new()
	tip._fill(text.split("\n"))
	return tip


func _fill(lines: PackedStringArray) -> void:
	add_theme_constant_override("separation", 7)
	_label(self, lines[0], UiTheme.GOLD, UiTheme.serif(), 19)
	var grid: GridContainer = null
	for i in range(1, lines.size()):
		var line := lines[i]
		if not line.contains("\t"):
			var note := _label(self, line, UiTheme.DIM, UiTheme.body(), SIZE - 1)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note.custom_minimum_size.x = NOTE_WIDTH
			continue
		var head := line.begins_with("#")
		var total := line.begins_with("=")
		var cells := line.trim_prefix("#").trim_prefix("=").split("\t")
		if grid == null or total:
			if total:
				add_child(HSeparator.new())
			grid = GridContainer.new()
			grid.columns = cells.size()
			grid.add_theme_constant_override("h_separation", 22)
			grid.add_theme_constant_override("v_separation", 3)
			add_child(grid)
		for c in cells.size():
			var color := UiTheme.DIM if head else UiTheme.TEXT
			if c > 0 and not head:
				color = UiTheme.GOOD if cells[c].begins_with("+") else (UiTheme.RED if cells[c].begins_with("−") else UiTheme.DIM)
			var l := _label(grid, cells[c], color, UiTheme.strong() if total else UiTheme.body(), SIZE)
			if c == 0:
				l.custom_minimum_size.x = 176
			else:  # 합계 줄도 위 칸과 줄이 맞게 같은 너비
				l.custom_minimum_size.x = 74
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _label(parent: Node, text: String, color: Color, font: Font, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l
