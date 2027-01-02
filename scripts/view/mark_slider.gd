class_name MarkSlider
extends HSlider
## 이 파일이 하는 일: 흰 눈금 하나(먹고살 세율)를 세운 끄는 막대. 눈금은 손잡이가 그 값에 왔을 때의 자리에 섬 (화면 전용)

var _mark := -1.0


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size.y = 28


func set_mark(at: float) -> void:
	_mark = clampf(at, min_value, max_value)
	queue_redraw()


func _draw() -> void:
	if _mark < 0.0:
		return
	# HSlider 는 손잡이 너비만큼 양 끝을 비우고 움직임
	var grab := float(get_theme_icon("grabber").get_width())
	var x := grab / 2.0 + (size.x - grab) * (_mark - min_value) / (max_value - min_value)
	draw_line(Vector2(x, 2), Vector2(x, size.y - 2), Color("fff3d0"), 2.0)
