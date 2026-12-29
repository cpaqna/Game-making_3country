class_name TimeBar
extends HBoxContainer
## 화면 맨 위의 "시간 막대"입니다. 날짜, 일시정지 버튼, 배속 버튼을 보여 줍니다.
##
## 키보드:
##   스페이스바 = 일시정지 / 다시 흐르기
##   1, 2, 3   = 1배속, 2배속, 4배속
##
## 건설 모드라 멈췄을 때 [계속]·스페이스바를 누르면 건설 모드를 끝내 달라고 알림 (build_mode_exit_requested)
## 버튼은 키보드 초점(focus)을 받지 않게 해 두었습니다.
## 그렇지 않으면 스페이스바가 "버튼 누르기"로 먹혀 버립니다.

## 건설 모드 때문에 멈춘 상태에서 다시 흐르기를 눌렀을 때 (Dashboard 가 건설 도구를 내려놓음)
signal build_mode_exit_requested

var time: TimeManager
var date_label: Label
var pause_button: Button
var status_label: Label
var speed_buttons: Array[Button] = []
## 내 세력의 전투가 벌어져 세상 전체가 느려진 상태인지
var battle_mode := false


## 시간 관리자를 연결하고 버튼들을 만듭니다. 처음 한 번만 부릅니다.
func setup(p_time: TimeManager) -> void:
	time = p_time
	add_theme_constant_override("separation", 6)

	date_label = Label.new()
	date_label.add_theme_font_size_override("font_size", 25)
	date_label.add_theme_font_override("font", UiTheme.serif())
	date_label.custom_minimum_size.x = 196
	var lower := StyleBoxEmpty.new()  # 명조 글꼴은 위로 붙어 보여 조금 내림
	lower.content_margin_top = 6
	date_label.add_theme_stylebox_override("normal", lower)
	add_child(date_label)

	pause_button = _make_button("", _on_pause_pressed)
	pause_button.custom_minimum_size.x = 104

	for s in GameConfig.SPEED_LEVELS:
		var b := _make_button("%d배" % s, _on_speed_pressed.bind(s))
		b.toggle_mode = true
		speed_buttons.append(b)

	status_label = Label.new()
	status_label.add_theme_color_override("font_color", UiTheme.LACQUER_DIM)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(status_label)

	time.state_changed.connect(refresh_controls)
	refresh_controls()


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	add_child(b)
	return b


## 날짜 글자만 바꿉니다. (하루 지날 때마다 호출)
func set_date_text(text: String) -> void:
	date_label.text = text


## 버튼 모양과 상태 글자를 현재 시간 상태에 맞춥니다.
func refresh_controls() -> void:
	pause_button.text = "계속" if time.is_paused() else "멈춤"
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
	match event.keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_1:
			time.set_speed(GameConfig.SPEED_LEVELS[0])
		KEY_2:
			time.set_speed(GameConfig.SPEED_LEVELS[1])
		KEY_3:
			time.set_speed(GameConfig.SPEED_LEVELS[2])
		_:
			return
	get_viewport().set_input_as_handled()
