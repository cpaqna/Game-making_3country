class_name ReportToast
extends PanelContainer
## 백성의 보고 팝업 (Phase 4-⑥). 지도 위쪽에 잠깐 떴다가 사라집니다. 시간을 멈추지 않습니다.
## 새 보고가 왔는지는 WarState.report_serial 이 늘었는지로 알아봅니다. (데이터는 읽기만 함)
## [그 자리로]를 누르면 보고받은 자리로 지도가 날아갑니다.

## 지도를 이 자리로 옮겨 달라는 요청
signal fly_requested(world_pos: Vector2)
## 군량이 바닥나 가는 군대에 수레대를 보내는 창을 열어 달라는 요청 (2027-01-02)
signal supply_requested(army_id: int)

## 팝업이 떠 있는 실제 시간(초)
const SHOW_SECONDS := 6.0

var _label: Label
var _seen_serial := 0
var _left := 0.0
var _pos := Vector2.ZERO
var _army := -1
var _supply: Button
var _go: Button


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2(TimeBar.WIDTH - 20, 112)
	add_theme_stylebox_override("panel", BronzeBox.make(BronzeBox.Kind.PANEL, Vector2(18, 12)))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", UiTheme.FONT_BASE)
	box.add_child(_label)
	_supply = Button.new()
	_supply.text = "수레대 보내기"
	_supply.focus_mode = Control.FOCUS_NONE
	_supply.pressed.connect(func() -> void:
		visible = false
		supply_requested.emit(_army))
	box.add_child(_supply)
	_go = Button.new()
	var go := _go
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
	_army = r.get("army", -1)
	_supply.visible = _army >= 0
	_go.visible = true
	_pop(str(r.text) + (" (외 %d건)" % (fresh - 1) if fresh > 1 else ""))


## 자리가 없는 알림 한 줄 (자동 저장 실패 등)
func note(text: String) -> void:
	_supply.visible = false
	_go.visible = false
	_pop(text)


func _pop(text: String) -> void:
	_label.text = text
	_left = SHOW_SECONDS
	visible = true
	reset_size()
	# 명패 오른쪽에 다 안 들어가면 명패 아래로 내려 왼쪽으로 당김
	var room: float = get_parent_control().size.x
	var fits := TimeBar.WIDTH - 20 + size.x <= room
	position = Vector2(TimeBar.WIDTH - 20, 112) if fits else Vector2(maxf(room - size.x - 40, 0), 160)


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
