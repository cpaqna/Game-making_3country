class_name BuildPalette
extends HFlowContainer
## 지도 화면 위쪽의 "건설 도구 모음"입니다.
##
## 건물 버튼을 누르면 건설 모드가 되고, 지도에서 칸을 누르면 그 자리에 착공합니다.
## [공사 취소] 를 고르고 공사 중인 칸을 누르면 취소(비용 절반 돌려받음).
## [철거] 를 고르고 지어진 건물 칸을 누르면 허묾(비용·환급 없음).
## 건설 모드인 동안은 시간이 멈춥니다. (설계서: 건설 창을 열면 일시정지)
## [선택 해제] 또는 Esc 키로 건설 모드를 끝내면 다시 흐릅니다.

## 고른 도구가 바뀌면 알림 (구조물 번호, 취소 도구는 CANCEL_TOOL, 없으면 NO_TOOL)
signal tool_changed(tool: int)

const NO_TOOL := -1
const CANCEL_TOOL := -2
const DEMOLISH_TOOL := -3
const PAUSE_REASON := "건설"

var time: TimeManager
var tool := NO_TOOL
var _buttons := {}  # 도구 번호 → 버튼


func setup(p_time: TimeManager) -> void:
	time = p_time
	add_theme_constant_override("h_separation", 4)
	for s in BuildingCatalog.buildable_list():
		var info := BuildingCatalog.info(s)
		_add_tool_button(s, "%s (금%d·군%d)" % [info.name, int(info.gold), int(info.goods)])
	_add_tool_button(CANCEL_TOOL, "공사 취소")
	_add_tool_button(DEMOLISH_TOOL, "철거")
	var clear := Button.new()
	clear.text = "선택 해제 (Esc)"
	clear.focus_mode = Control.FOCUS_NONE
	clear.pressed.connect(select_tool.bind(NO_TOOL))
	add_child(clear)


func _add_tool_button(t: int, text: String) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: select_tool(t if tool != t else NO_TOOL))
	add_child(b)
	_buttons[t] = b


## 도구를 고릅니다. 건설 도구를 고르면 시간이 멈추고, 해제하면 다시 흐름
func select_tool(t: int) -> void:
	tool = t
	for key in _buttons:
		_buttons[key].button_pressed = key == t
	if t == NO_TOOL:
		time.release_pause(PAUSE_REASON)
	else:
		time.request_pause(PAUSE_REASON)
	tool_changed.emit(t)


func _unhandled_input(event: InputEvent) -> void:
	if tool != NO_TOOL and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		select_tool(NO_TOOL)
		get_viewport().set_input_as_handled()
