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
## 긴 설명은 add_text() 로 넣으면 평소엔 숨어 있고, 창 아래 [설명] 버튼을 누를 때만 내용 자리에 보입니다. (새 디자인 2026-12-29)

const GROUP := "pausing_windows"
## 창을 연 순서 (나중에 연 창이 위. 오른쪽 클릭으로 닫을 때 씀)
static var _opened := 0

var time: TimeManager
var _order := 0
## 일시정지 사유 이름. 창마다 달라야 합니다. 예) "내정창"
var pause_reason := ""
var body: VBoxContainer
var _title_label: Label
var _help_button: Button
var _help: PanelContainer
var _help_text: VBoxContainer


## 창을 만듭니다. title 은 창 제목이자 일시정지 사유 이름으로도 씁니다.
func setup(p_time: TimeManager, title: String) -> void:
	add_to_group(GROUP)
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
	panel.add_theme_stylebox_override("panel", BronzeBox.make(BronzeBox.Kind.PANEL, Vector2(24, 20)))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	_title_label = UiTheme.ribbon_label(title, UiTheme.FONT_WINDOW)
	box.add_child(_title_label)

	_help = PanelContainer.new()
	_help.add_theme_stylebox_override("panel", BronzeBox.make(BronzeBox.Kind.FIELD, Vector2(18, 14)))
	_help.visible = false
	box.add_child(_help)
	_help_text = VBoxContainer.new()
	_help_text.add_theme_constant_override("separation", 10)
	_help.add_child(_help_text)

	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	box.add_child(body)

	# 아래 가운데: [설명] [돌아가기] (코에이처럼 창을 닫는 단추는 늘 같은 자리에)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 10)
	box.add_child(footer)
	_help_button = Button.new()
	_help_button.text = "설명"
	_help_button.toggle_mode = true
	_help_button.visible = false
	_help_button.toggled.connect(_show_help)
	var close := Button.new()
	close.text = "돌아가기"
	close.pressed.connect(close_window)
	for b: Button in [_help_button, close]:
		b.custom_minimum_size = Vector2(130, 38)
		b.focus_mode = Control.FOCUS_NONE
		footer.add_child(b)


## 설명은 창 내용과 자리를 바꿔 보여 줌 (둘 다 펼치면 창이 화면을 넘음)
func _show_help(on: bool) -> void:
	if on:
		_help.custom_minimum_size = body.size
	_help.visible = on
	body.visible = not on


func open_window() -> void:
	visible = true
	_opened += 1
	_order = _opened
	time.request_pause(pause_reason)


func close_window() -> void:
	visible = false
	time.release_pause(pause_reason)


## 오른쪽 클릭 = 한 단계 뒤로 (사용자 결정 2027-01-02): [설명]을 보는 중이면 설명만 접고, 아니면 창을 닫음
func step_back() -> void:
	if _help.visible:
		_help_button.button_pressed = false
	else:
		close_window()


## 지금 열려 있는 창 가운데 가장 위의 것 (없으면 null)
static func top(tree: SceneTree) -> PausingWindow:
	var best: PausingWindow = null
	for w: PausingWindow in tree.get_nodes_in_group(GROUP):
		if w.visible and (best == null or w._order > best._order):
			best = w
	return best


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
