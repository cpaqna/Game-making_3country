class_name MoverTip
extends PanelContainer
## 이 파일이 하는 일: 전국 지도에서 군대·수송대·집결하는 병사·적 목격 표시에 커서를 대면 그 곁에 설명을 띄웁니다.
## (사용자 요청 2027-01-02) 내용은 MoverReport 가 만들고, 여기서는 커서 아래 표시를 찾아 보여 주기만 합니다.
##
## 군대는 시간이 흐르면 움직이므로 커서가 가만히 있어도 REFRESH 초마다 다시 봅니다. 마우스는 아래 지도가 그대로 받습니다.

const REFRESH := 0.25
const MAX_SHOWN := 3  # 한자리에 겹친 표시는 이만큼만 (포위군 여럿)
const GAP := Vector2(18, 20)
const NOTE_WIDTH := 300.0
const VALUE_WIDTH := 230.0
## 표시마다 커서를 받는 네모 (그린 자리 기준, ArmyPainter 의 그림과 옆 글자를 덮음)
const FLAG_BOX := Rect2(-12, -28, 78, 36)
const CART_BOX := Rect2(-13, -18, 90, 26)
const MUSTER_BOX := Rect2(-5, -16, 34, 22)
const REPORT_BOX := Rect2(-11, -11, 96, 22)

var view: WorldView
## 지금 보이는 내용 (점검용으로도 읽음)
var shown: Array[Dictionary] = []
var _mouse := Vector2.INF
var _left := 0.0
var _picking: Control  # 출정 목표 고르기 안내. 보이는 동안은 그쪽 설명과 겹치지 않게 쉼
var _box: VBoxContainer


func setup(p_view: WorldView, p_picking: Control) -> void:
	view = p_view
	_picking = p_picking
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5
	var frame := UiTheme.float_box(Vector2(14, 10))
	frame.bg_color.a = 0.95
	add_theme_stylebox_override("panel", frame)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 5)
	add_child(_box)
	view.gui_input.connect(_on_view_input)
	view.mouse_exited.connect(func() -> void:
		_mouse = Vector2.INF
		_look())


func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
		_look()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 and _mouse != Vector2.INF and view.is_visible_in_tree():
		_look()


## 커서 아래를 다시 봄. 내용이 그대로면 자리만 옮김
func _look() -> void:
	_left = REFRESH
	var found := find(view, _mouse) if _mouse != Vector2.INF and view.world != null and not _picking.visible else ([] as Array[Dictionary])
	if found != shown:
		shown = found
		_fill()
	visible = not shown.is_empty()
	if not visible:
		return
	# 커서 오른쪽 아래. 지도 밖으로 나가면 반대쪽으로
	var at := _mouse + GAP
	if at.x + size.x > view.size.x:
		at.x = _mouse.x - GAP.x - size.x
	if at.y + size.y > view.size.y:
		at.y = _mouse.y - GAP.y - size.y
	position = at.max(Vector2.ZERO)


## 이 화면 자리에 있는 표시들의 내용 (가까운 것부터)
static func find(v: WorldView, at: Vector2) -> Array[Dictionary]:
	var world := v.world
	var hits := []  # [거리, 내용을 만드는 함수]
	var check := func(pos: Vector2, box: Rect2, make: Callable) -> void:
		var p := v.to_screen(pos)
		if Rect2(p + box.position, box.size).has_point(at):
			hits.append([p.distance_to(at), make])
	for a in ArmyPainter.shown_armies(world):
		check.call(a.world_pos(world), CART_BOX if a.is_convoy() else FLAG_BOX, func() -> Dictionary: return MoverReport.army(world, a))
		if a.state != Army.State.MUSTER:
			continue
		for part in a.contingents:
			if int(part.arrive) > world.today:
				check.call(ArmyPainter.muster_pos(world, a, part), MUSTER_BOX, func() -> Dictionary: return MoverReport.muster(world, a, part))
	for r in ArmyPainter.shown_reports(world):
		check.call(r.pos, REPORT_BOX, func() -> Dictionary: return MoverReport.sighting(world, r))
	hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var out: Array[Dictionary] = []
	for h: Array in hits.slice(0, MAX_SHOWN):
		out.append(h[1].call())
	return out


func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	for i in shown.size():
		if i > 0:
			_box.add_child(HSeparator.new())
		_entry(shown[i])
	reset_size()


func _entry(tip: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_box.add_child(head)
	var chip := ColorRect.new()
	chip.color = tip.color
	chip.custom_minimum_size = Vector2(5, 20)
	head.add_child(chip)
	_label(head, tip.title, UiTheme.GOLD, UiTheme.serif(), 19)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	_box.add_child(grid)
	for row: Array in tip.rows:
		_label(grid, row[0], UiTheme.DIM, UiTheme.body(), 16).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var tone: String = row[2] if row.size() > 2 else ""
		var value := _label(grid, row[1], {"bad": UiTheme.RED, "warn": UiTheme.WARN}.get(tone, UiTheme.TEXT), UiTheme.body(), 16)
		if value.get_combined_minimum_size().x > VALUE_WIDTH:  # 긴 보고 글은 줄을 바꿈
			value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			value.custom_minimum_size.x = VALUE_WIDTH
	if tip.note != "":
		var note := _label(_box, tip.note, UiTheme.DIM, UiTheme.body(), 15)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = NOTE_WIDTH


func _label(parent: Node, text: String, color: Color, font: Font, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l
