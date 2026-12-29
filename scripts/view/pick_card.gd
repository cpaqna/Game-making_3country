class_name PickCard
extends Button
## 이 파일이 하는 일: 표 한 줄 대신 쓰는 "고르는 패" 하나를 그립니다. (사용자 의견 2026-12-29: 표가 줄줄 늘어선 것이 보기 싫음)
##
## 왼쪽에 큰 이름과 그 아래 흐린 한마디, 오른쪽 끝에 큰 숫자(아래에 작은 이름)를 둡니다. 누르면 달군 구리색이 됩니다.
## 내정 창의 성·정책, 태수 창의 성·사람, 과거 창의 후보가 같이 씁니다. 화면 전용이며 게임 값은 모릅니다.

const PAD := 14.0
const TITLE_SIZE := 20
const SUB_SIZE := 14
const NUMBER_SIZE := 21
const NUMBER_WIDTH := 46.0

var title := ""
var sub := ""
## 왼쪽 앞의 작은 동그라미 글자 (석차). 비우면 없음
var badge := ""
## 오른쪽 숫자들: [[이름, 값 글자], ...]
var numbers: Array = []


static func make(p_title: String, p_sub := "", p_numbers := [], width := 210.0) -> PickCard:
	var c := PickCard.new()
	c.title = p_title
	c.sub = p_sub
	c.numbers = p_numbers
	c.toggle_mode = true
	c.focus_mode = Control.FOCUS_NONE
	c.custom_minimum_size = Vector2(width, 56)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st: Array in [["normal", BronzeBox.Kind.OFF], ["hover", BronzeBox.Kind.CELL], ["pressed", BronzeBox.Kind.ON],
			["hover_pressed", BronzeBox.Kind.ON], ["disabled", BronzeBox.Kind.OFF]]:
		c.add_theme_stylebox_override(st[0], BronzeBox.make(st[1]))
	c.toggled.connect(func(_on: bool) -> void: c.queue_redraw())
	return c


## 오른쪽 숫자를 바꿔 씀
func set_numbers(p_numbers: Array) -> void:
	numbers = p_numbers
	queue_redraw()


func _draw() -> void:
	var on := button_pressed
	var bright := Color("fff3d0") if on or is_hovered() else UiTheme.TEXT
	var dim := Color("f3d3a0") if on else UiTheme.DIM
	var right := size.x - PAD
	for i in range(numbers.size() - 1, -1, -1):
		var w := maxf(NUMBER_WIDTH, UiTheme.text_w(numbers[i][1], UiTheme.strong(), NUMBER_SIZE))
		var x := right - w
		draw_string(UiTheme.strong(), Vector2(x, 28), numbers[i][1], HORIZONTAL_ALIGNMENT_RIGHT, w, NUMBER_SIZE, bright)
		draw_string(UiTheme.body(), Vector2(x, 47), numbers[i][0], HORIZONTAL_ALIGNMENT_RIGHT, w, SUB_SIZE - 1, dim)
		right = x - 8.0
	var left := PAD
	if badge != "":
		var c := Vector2(PAD + 14.0, size.y / 2.0)
		draw_circle(c, 15.0, Color(0, 0, 0, 0.35))
		draw_arc(c, 15.0, 0.0, TAU, 32, Color(UiTheme.GOLD, 0.8), 1.2, true)
		draw_string(UiTheme.strong(), c + Vector2(-15, 6), badge, HORIZONTAL_ALIGNMENT_CENTER, 30, 16, bright)
		left += 42.0
	var room := right - left
	var title_y := 28.0 if sub != "" else size.y / 2.0 + 7.0
	draw_string(UiTheme.serif(), Vector2(left, title_y), UiTheme.cut_text(title, UiTheme.serif(), TITLE_SIZE, room), HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, bright)
	if sub != "":
		draw_string(UiTheme.body(), Vector2(left, 47), UiTheme.cut_text(sub, UiTheme.body(), SUB_SIZE, room), HORIZONTAL_ALIGNMENT_LEFT, -1, SUB_SIZE, dim)
