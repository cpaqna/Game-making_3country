class_name TargetOverlay
extends Control
## 이 파일이 하는 일: 출정할 목표를 전국 지도에서 고르는 동안 지도 위에 얹는 안내입니다. (사용자 요청 2027-01-02)
##
## 아래쪽에 안내 띠와 [취소], 마우스를 올린 성에는 떠나는 성부터의 길과 "누구의 성 · 병사 약 몇 명 · 며칠"을 보여 줍니다.
## 누르는 것은 지도(WorldView)가 그대로 받고, MapStage 가 city_clicked 를 가로채 목표로 넘깁니다.
## 여기서는 그리기만 합니다. 값을 바꾸지 않습니다.

const S := preload("res://scripts/view/report_style.gd")
const ROUTE_COLOR := Color(1.0, 0.82, 0.35, 0.95)
const ROUTE_SHADE := Color(0.05, 0.04, 0.03, 0.7)
## 성들을 지도 가장자리의 명패·명령 단추에서 떼어 두는 여백 (픽셀)
const MARGIN := Vector2(190, 170)
const BANNER_BOTTOM := 56.0  # 지도 왼쪽 아래의 칸 정보 줄을 비킴

## [취소] 또는 Esc
signal cancelled

var view: WorldView
var from := -1
## 무엇을 고르는 중인지: 출정 목표 / 물자 수송 창의 내 성 / 출정할 때 떠나는 내 성. 목표 말고는 내 성만 고를 수 있음
enum Purpose { TARGET, SEND, DEPART }
var purpose := Purpose.TARGET
## 내 성을 고를 때의 안내 글
var hint := ""
var _hover := -1
var _path: Array[int] = []
var _banner: PanelContainer
var _text: Label


func setup(p_view: WorldView) -> void:
	view = p_view
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # 누르기·끌기·휠은 아래 지도가 받음
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UiTheme.float_box(Vector2(18, 10)))
	add_child(_banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_banner.add_child(row)
	_text = Label.new()
	row.add_child(_text)
	var cancel := Button.new()
	cancel.text = "취소"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(func() -> void: cancelled.emit())
	row.add_child(cancel)
	view.hover_changed.connect(func(c: int, _x: int, _y: int) -> void: _on_hover(c))


## 떠나는 성과 가까운 적 성들이 한눈에 들어오게. 현 이름이 안 보일 만큼 물러나야 하면 거기까지만 담음
func look_around(from_city: int, near: PackedInt32Array) -> void:
	var box := Rect2(view.world.cities[from_city].world_pos, Vector2.ZERO)
	var zoom := GameConfig.TARGET_PICK_ZOOM
	for c in near:
		var wider := box.expand(view.world.cities[c].world_pos)
		var room := (view.size - MARGIN * 2.0) / wider.size.max(Vector2.ONE)
		if minf(room.x, room.y) < WorldView.COUNTY_LABEL_ZOOM:
			break
		box = wider
		zoom = minf(zoom, minf(room.x, room.y))
	view.look_at_point(box.get_center(), zoom * GameConfig.CITY_TILE_WORLD_UNITS)


func start(from_city: int) -> void:
	from = from_city
	visible = true
	_on_hover(-1)


func stop() -> void:
	visible = false


## 지도가 움직이면 길도 따라 움직이게
func _process(_delta: float) -> void:
	if visible:
		# 위쪽은 군주 명패가 있어 아래 가운데에
		_banner.reset_size()
		_banner.position = Vector2((size.x - _banner.size.x) / 2.0, size.y - _banner.size.y - BANNER_BOTTOM)
		queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		cancelled.emit()
		get_viewport().set_input_as_handled()


func _on_hover(city_id: int) -> void:
	if not visible:
		return
	_hover = city_id
	_path = []
	if city_id >= 0 and from >= 0 and city_id != from:
		_path = Realms.find_path(view.world, from, city_id)
	_text.text = _describe()


## 안내 띠의 글: 성 위가 아니면 고르는 방법, 성 위면 그 성까지
func _describe() -> String:
	var world := view.world
	if purpose != Purpose.TARGET:
		if _hover < 0 or world.cities[_hover].realm != world.player_realm:
			return hint
		var c := world.cities[_hover]
		if purpose == Purpose.DEPART:
			var road := " · %s까지 걸어서 %s일" % [world.cities[from].name, S.days(Realms.path_days(world, _path))] if not _path.is_empty() else ""
			return "%s에서 떠남 · 병사 %s · 말 %d · 식량 %s%s" % [c.name, S.comma(c.census.soldiers), c.horses, S.short(c.food), road]
		return "%s · 식량 %s · 말 %d · 배 %d" % [c.name, S.short(c.food), c.horses, c.boats]
	if _hover < 0:
		return "%s에서 떠나 칠 성을 지도에서 누르세요. 내 성을 누르면 병력을 옮깁니다" % world.cities[from].name
	if _hover == from:
		return "%s · 떠나는 성입니다" % world.cities[from].name
	if _path.is_empty():
		return "%s · 길로 이어져 있지 않습니다" % TargetPick.title(world, _hover)
	var days := "걸어서 %s일" % S.days(Realms.path_days(world, _path))
	if world.cities[_hover].realm == world.player_realm:
		return "%s · %s" % [TargetPick.title(world, _hover), days]
	return "%s · %s · %s" % [TargetPick.title(world, _hover), TargetReport.line(world, _hover), days]


func _draw() -> void:
	if view.world == null:
		return
	var cities := view.world.cities
	for pass_i in 2:  # 어두운 테를 먼저, 그 위에 밝은 길
		for i in _path.size() - 1:
			draw_line(view.to_screen(cities[_path[i]].world_pos), view.to_screen(cities[_path[i + 1]].world_pos),
					ROUTE_SHADE if pass_i == 0 else ROUTE_COLOR, 8.0 if pass_i == 0 else 4.0, true)
	for c: int in [from, _hover]:
		if c >= 0:
			var r := CityIconPainter.radius(view.zoom, cities[c]) + 8.0
			draw_arc(view.to_screen(cities[c].world_pos), r, 0.0, TAU, 40, ROUTE_COLOR, 3.0, true)
