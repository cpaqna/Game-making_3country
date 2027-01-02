class_name Meter
extends Control
## 이 파일이 하는 일: 이름·큰 값·막대 하나로 된 눈금을 그립니다. 글로 풀어 쓰던 비율을 눈으로 보게 합니다. (화면 전용)
##
## 막대는 여러 색 조각으로 나눌 수 있고(병사·문관·백성), 눈금 표시(mark)를 하나 세울 수 있습니다(먹고살 세율, 지금 태수의 능력).

const BAR_H := 12.0

var label := ""
var value := ""
var color := UiTheme.TEXT
## 막대 조각: [[몫 0~1, 색], ...]
var parts: Array = []
## 세로 눈금 자리 0~1 (음수면 없음)과 그 이름
var mark := -1.0
var mark_text := ""


func _init(p_label := "", width := 200.0) -> void:
	label = p_label
	custom_minimum_size = Vector2(width, 50)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS


## 막대 하나짜리 눈금 (share = 채운 몫 0~1)
func show_value(p_value: String, share: float, bar := UiTheme.GOLD, text_color := UiTheme.TEXT) -> void:
	value = p_value
	color = text_color
	parts = [[clampf(share, 0.0, 1.0), bar]]
	queue_redraw()


func set_mark(at: float, text: String) -> void:
	mark = clampf(at, -1.0, 1.0)
	mark_text = text
	queue_redraw()


func _make_custom_tooltip(for_text: String) -> Object:
	return LedgerTip.make(for_text)


func _draw() -> void:
	draw_string(UiTheme.body(), Vector2(0, 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.DIM)
	draw_string(UiTheme.strong(), Vector2(0, 21), value, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 21, color)
	var bar := Rect2(0, size.y - BAR_H - 6.0, size.x, BAR_H)
	draw_rect(bar, Color("0b0806"))
	var x := 0.0
	for p: Array in parts:
		var w: float = size.x * p[0]
		BronzeBox.fade_v(get_canvas_item(), Rect2(x, bar.position.y, w, BAR_H), (p[1] as Color).lightened(0.12), (p[1] as Color).darkened(0.25))
		x += w
	draw_rect(bar, Color(BronzeBox.GOLD_DARK, 0.8), false, 1.0)
	if mark >= 0.0:
		var mx := clampf(size.x * mark, 1.0, size.x - 1.0)
		draw_line(Vector2(mx, bar.position.y - 4), Vector2(mx, bar.end.y + 4), Color("fff3d0"), 2.0)
		if mark_text != "":
			var lw := UiTheme.text_w(label, UiTheme.body(), 16) + 12.0
			draw_string(UiTheme.body(), Vector2(lw, 20), mark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.DIM)
