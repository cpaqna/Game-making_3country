class_name PausingWindow
extends Control
## 열려 있는 동안 게임 시간을 멈추는 창의 공통 틀입니다. (설계서 1장 Active Pause)
##
## 내정·건설·인사 창은 모두 이 틀을 사용합니다.
## open_window() 로 열면 시간이 멈추고, close_window() 로 닫으면 다시 흐릅니다.
## (스페이스바로 따로 멈춰 둔 경우에는 창을 닫아도 계속 멈춰 있습니다.)
##
## 창이 열리면 뒤 화면을 어둡게 덮어서, 창을 닫기 전에는 뒤쪽 버튼이 눌리지 않게 합니다.
##
## 긴 설명은 add_text() 로 넣으면 평소엔 숨어 있고, 창 위쪽 [설명] 버튼을 누를 때만 내용 자리에 보입니다. (새 디자인 2026-12-29)

var time: TimeManager
## 일시정지 사유 이름. 창마다 달라야 합니다. 예) "내정창"
var pause_reason := ""
var body: VBoxContainer
var _title_label: Label
var _help_button: Button
var _help: PanelContainer
var _help_text: VBoxContainer


## 창을 만듭니다. title 은 창 제목이자 일시정지 사유 이름으로도 씁니다.
func setup(p_time: TimeManager, title: String) -> void:
	time = p_time
	pause_reason = title
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 뒤 화면을 어둡게 덮는 반투명 판 (클릭도 막아 줌)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	# 창을 화면 한가운데에 놓기 위한 상자
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 240)
	panel.theme = UiTheme.paper()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PAPER, Color.TRANSPARENT, 0, Vector2(28, 22)))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_title_label = Label.new()
	_title_label.text = title
	_title_label.add_theme_font_size_override("font_size", UiTheme.FONT_WINDOW)
	_title_label.add_theme_font_override("font", UiTheme.serif())
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)
	_help_button = Button.new()
	_help_button.text = "설명"
	_help_button.toggle_mode = true
	_help_button.focus_mode = Control.FOCUS_NONE
	_help_button.visible = false
	_help_button.toggled.connect(_show_help)
	header.add_child(_help_button)
	var close := Button.new()
	close.text = "닫기"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_window)
	header.add_child(close)

	_help = PanelContainer.new()
	_help.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PAPER_CARD, Color.TRANSPARENT, 0, Vector2(18, 14)))
	_help.visible = false
	box.add_child(_help)
	_help_text = VBoxContainer.new()
	_help_text.add_theme_constant_override("separation", 10)
	_help.add_child(_help_text)

	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	box.add_child(body)


## 설명은 창 내용과 자리를 바꿔 보여 줌 (둘 다 펼치면 창이 화면을 넘음)
func _show_help(on: bool) -> void:
	if on:
		_help.custom_minimum_size = body.size
	_help.visible = on
	body.visible = not on


func open_window() -> void:
	visible = true
	time.request_pause(pause_reason)


func close_window() -> void:
	visible = false
	time.release_pause(pause_reason)


## 열려 있으면 닫고, 닫혀 있으면 엽니다.
func toggle_window() -> void:
	if visible:
		close_window()
	else:
		open_window()


## 설명 한 문단을 더합니다. 제목이 있으면 진하게 위에 붙음. [설명] 버튼을 눌러야 보입니다.
func add_text(text: String, title := "") -> void:
	_help_button.visible = true
	if title != "":
		var head := Label.new()
		head.text = title
		head.add_theme_font_override("font", UiTheme.strong())
		_help_text.add_child(head)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 760
	label.add_theme_font_size_override("font_size", 15)
	_help_text.add_child(label)
