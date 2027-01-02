class_name TimeBar
extends Control
## 지도 왼쪽 위의 "군주 명패"입니다. 군주의 성씨, 날짜, 내 세력 합계와 시간 단추(멈춤·배속)를 한데 모았습니다.
## 배치는 코에이 삼국지 14편의 왼쪽 위 명패를 참고했습니다 (2026-12-29). 초상화 대신 세력 색 원판에 성씨 한자를 씁니다.
##
## 키보드:
##   스페이스바 = 일시정지 / 다시 흐르기
##   1 ~ 5     = 1배속, 2배속, 4배속, 8배속, 16배속 (1배속은 1초에 6시간)
##
## 건설 모드라 멈췄을 때 [계속]·스페이스바를 누르면 건설 모드를 끝내 달라고 알림 (build_mode_exit_requested)
## 버튼은 키보드 초점(focus)을 받지 않게 해 두었습니다.
## 그렇지 않으면 스페이스바가 "버튼 누르기"로 먹혀 버립니다.

## 건설 모드 때문에 멈춘 상태에서 다시 흐르기를 눌렀을 때 (Dashboard 가 건설 도구를 내려놓음)
signal build_mode_exit_requested

## 명패가 차지하는 크기와 글자가 시작하는 자리 (입체 화면의 제목은 WIDTH 오른쪽에 놓임)
const WIDTH := 500.0
const HEIGHT := 192.0
const TEXT_X := 160.0

var time: TimeManager
var date_label: Label
var pause_button: Button
var status_label: Label
## 내 세력 합계 (인구·병사)와 군량. 군량에 커서를 올리면 까닭별 내역 (FoodTip)
var totals_label: Label
var food_label: TipLabel
var _face := Color.GRAY
var _mark := ""
var speed_buttons: Array[Button] = []
## 내 세력의 전투가 벌어져 세상 전체가 느려진 상태인지
var battle_mode := false


## 시간 관리자를 연결하고 단추들을 만듭니다. 처음 한 번만 부릅니다.
func setup(p_time: TimeManager) -> void:
	time = p_time
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	size = custom_minimum_size

	date_label = _text(Vector2(TEXT_X, 13), 25, UiTheme.serif(), UiTheme.TEXT)
	totals_label = _text(Vector2(TEXT_X + 126, 52), 15, UiTheme.body(), UiTheme.TEXT)
	totals_label.mouse_filter = Control.MOUSE_FILTER_STOP
	totals_label.tooltip_text = "내 세력 모두를 더한 숫자"
	food_label = TipLabel.new()
	_style(food_label, Vector2(TEXT_X, 79), 16, UiTheme.body(), UiTheme.TEXT)
	food_label.mouse_filter = Control.MOUSE_FILTER_STOP
	status_label = _text(Vector2(104, 156), 15, UiTheme.body(), UiTheme.GOLD)
	status_label.add_theme_constant_override("outline_size", 5)
	status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))

	pause_button = _make_button("", _on_pause_pressed)
	pause_button.position = Vector2(4, 104)
	pause_button.size = Vector2(84, 84)
	for st in ["normal", "hover", "pressed"]:
		pause_button.add_theme_stylebox_override(st, BronzeBox.make(BronzeBox.Kind.ROUND, Vector2.ZERO))
	pause_button.add_theme_color_override("font_pressed_color", UiTheme.PLATE_INK)
	pause_button.add_theme_color_override("font_hover_color", Color("a33a12"))
	pause_button.add_theme_font_size_override("font_size", 21)

	for i in GameConfig.SPEED_LEVELS.size():
		var s: int = GameConfig.SPEED_LEVELS[i]
		var b := _make_button("%d배" % s, _on_speed_pressed.bind(s))
		b.toggle_mode = true
		b.position = Vector2(98 + i * 52, 118)
		b.size = Vector2(49, 30)
		b.tooltip_text = "1초에 %s" % ("%d일" % (s / GameConfig.QUARTERS_PER_DAY) if s >= GameConfig.QUARTERS_PER_DAY else "%d시간" % (s * 24 / GameConfig.QUARTERS_PER_DAY))
		b.add_theme_font_size_override("font_size", 17)
		speed_buttons.append(b)

	time.state_changed.connect(refresh_controls)
	refresh_controls()


func _text(pos: Vector2, font_size: int, font: Font, color: Color) -> Label:
	var l := Label.new()
	_style(l, pos, font_size, font, color)
	return l


func _style(l: Label, pos: Vector2, font_size: int, font: Font, color: Color) -> void:
	l.position = pos
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	add_child(b)
	return b


## 내 세력 고르기 목록을 군주 이름 자리에 끼워 넣음 (누르면 다른 세력으로 바꿀 수 있음)
func place_realm_pick(pick: OptionButton) -> void:
	pick.position = Vector2(TEXT_X - 10, 45)
	for st in ["normal", "hover", "pressed"]:
		pick.add_theme_stylebox_override(st, UiTheme.box(Color(1, 0.8, 0.4, 0.12) if st == "hover" else Color.TRANSPARENT, Color.TRANSPARENT, 0, Vector2(10, 2)))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		pick.add_theme_color_override(c, UiTheme.GOLD)
	pick.add_theme_font_size_override("font_size", 21)
	add_child(pick)


## 명패의 세력 색·성씨와 세력 합계
func show_realm(world: World) -> void:
	_face = Realms.realm_color(world, world.player_realm)
	_mark = Realms.realm_mark(world, world.player_realm)
	var mine := Realms.totals(world, world.player_realm)
	totals_label.text = "인구 %s   병사 %s" % [ReportStyle.short(mine.population), ReportStyle.comma(mine.soldiers)]
	var a_day := FoodBook.total(FoodBook.sum(world, Realms.cities_of(world, world.player_realm)).day)
	food_label.text = "군량 %s   하루 %s" % [ReportStyle.short(mine.food), ReportStyle.signed(a_day)]
	food_label.add_theme_color_override("font_color", UiTheme.TEXT if a_day >= 0.0 else UiTheme.RED)
	food_label.tooltip_text = FoodTip.realm(world, world.player_realm)
	food_label.reset_size()
	queue_redraw()


## 옻칠 띠 + 군주 성씨를 새긴 둥근 명패
func _draw() -> void:
	var ci := get_canvas_item()
	var band := Rect2(66, 10, WIDTH - 96, 98)
	var end := Vector2(band.end.x, band.get_center().y)
	var half := band.size.y / 2.0
	RenderingServer.canvas_item_add_circle(ci, end + Vector2(1, 3), half, Color(0, 0, 0, 0.35), true)
	draw_circle(end, half, BronzeBox.GOLD, true, -1.0, true)
	draw_circle(end, half - 1.5, BronzeBox.MAROON_DEEP, true, -1.0, true)
	BronzeBox.fade_h(ci, band, BronzeBox.MAROON, BronzeBox.MAROON_DEEP)
	for y: float in [band.position.y, band.end.y - 1.5]:
		draw_rect(Rect2(band.position.x, y, band.size.x, 1.5), BronzeBox.GOLD)
	for y: float in [band.position.y + 4.0, band.end.y - 5.0]:
		draw_rect(Rect2(band.position.x, y, band.size.x, 1.0), Color(BronzeBox.GOLD, 0.3))
	BronzeBox.meander(ci, Vector2(band.end.x + 6, band.position.y + 24), 20.0, 1, Color(BronzeBox.GOLD, 0.55))
	BronzeBox.meander(ci, Vector2(band.end.x + 6, band.position.y + 53), 20.0, 1, Color(BronzeBox.GOLD, 0.55))
	var c := Vector2(78, 76)
	BronzeBox.medal(ci, c, 70.0, _face)
	var font := UiTheme.hanja()
	var w := UiTheme.text_w(_mark, font, 62)
	draw_string(font, c + Vector2(-w / 2.0, 20), _mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 62, BronzeBox.on_color(_face))


## 날짜 글자만 바꿉니다. (6시간마다 호출)
func set_date_text(text: String) -> void:
	date_label.text = text


## 버튼 모양과 상태 글자를 현재 시간 상태에 맞춥니다.
func refresh_controls() -> void:
	pause_button.text = "진행" if time.is_paused() else "멈춤"
	pause_button.tooltip_text = "스페이스바"
	for i in speed_buttons.size():
		speed_buttons[i].button_pressed = GameConfig.SPEED_LEVELS[i] == time.speed
	if not time.is_paused():
		status_label.text = "내 전투 중이라 천천히 흐름" if battle_mode else ""
	elif time.is_manually_paused():
		status_label.text = "멈춰 있음"
	elif time.has_pause_reason(BuildPalette.PAUSE_REASON):
		status_label.text = "건설 중이라 멈춤 (Esc)"
	else:
		status_label.text = "창이 열려 있어 멈춤"
	status_label.tooltip_text = status_label.text


## 전투 속도 표시를 켜고 끔 (바뀔 때만 글자를 다시 씀)
func set_battle_mode(on: bool) -> void:
	if on == battle_mode:
		return
	battle_mode = on
	refresh_controls()


func _on_pause_pressed() -> void:
	toggle_pause()


## 일시정지 / 다시 흐르기. 멈춰 있을 때는 수동 정지를 풀고, 건설 모드 때문에 멈췄으면 건설 모드도 끝냄
## (창 때문에 멈춘 것은 창을 닫아야 풀림)
func toggle_pause() -> void:
	if not time.is_paused():
		time.toggle_manual_pause()
		return
	if time.is_manually_paused():
		time.toggle_manual_pause()
	if time.has_pause_reason(BuildPalette.PAUSE_REASON):
		build_mode_exit_requested.emit()


func _on_speed_pressed(s: int) -> void:
	time.set_speed(s)
	refresh_controls()  # 같은 배속을 다시 눌러 버튼이 꺼지는 것 방지


## 다른 곳에서 처리하지 않은 키 입력을 받습니다.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var nth: int = event.keycode - KEY_1
	if event.keycode == KEY_SPACE:
		toggle_pause()
	elif nth >= 0 and nth < GameConfig.SPEED_LEVELS.size():
		time.set_speed(GameConfig.SPEED_LEVELS[nth])
	else:
		return
	get_viewport().set_input_as_handled()
