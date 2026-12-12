class_name ReportToast
extends PanelContainer
## 백성의 보고 팝업 (Phase 4-⑥). 지도 왼쪽 위에 잠깐 떴다가 사라집니다. 시간을 멈추지 않습니다.
## 새 보고가 왔는지는 WarState.report_serial 이 늘었는지로 알아봅니다. (데이터는 읽기만 함)
## [그 자리로]를 누르면 보고받은 자리로 지도가 날아갑니다.

## 지도를 이 자리로 옮겨 달라는 요청
signal fly_requested(world_pos: Vector2)

## 팝업이 떠 있는 실제 시간(초)
const SHOW_SECONDS := 6.0

var _label: Label
var _seen_serial := 0
var _left := 0.0
var _pos := Vector2.ZERO


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2(12, 12)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.35, 0.08, 0.08, 0.92)
	style.border_color = Color(1, 0.8, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 16)
	box.add_child(_label)
	var go := Button.new()
	go.text = "그 자리로"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(func() -> void: fly_requested.emit(_pos))
	box.add_child(go)
	var close := Button.new()
	close.text = "닫기"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: visible = false)
	box.add_child(close)


## 새 세계를 만들었을 때: 지난 번호를 맞춰 둠
func reset(world: World) -> void:
	_seen_serial = world.war.report_serial
	visible = false


## 날이 지날 때마다 (Dashboard 가 부름): 새 보고가 있으면 가장 새것을 띄움
func check(world: World) -> void:
	var war := world.war
	if war.report_serial == _seen_serial or war.reports.is_empty():
		_seen_serial = war.report_serial
		return
	var fresh := war.report_serial - _seen_serial
	_seen_serial = war.report_serial
	var r: Dictionary = war.reports[0]
	_pos = r.pos
	_label.text = str(r.text) + (" (외 %d건)" % (fresh - 1) if fresh > 1 else "")
	_left = SHOW_SECONDS
	visible = true
	reset_size()


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
