class_name IsoStageView
extends Control
## 이 파일이 하는 일: 입체 화면의 공통 바탕입니다. 성 화면(IsoCityView)과 들판 전투 화면(IsoFieldView)이 이어받습니다. (2026-12-28)
##
##   - 무대(_stage)와 그 안의 땅·물건 층을 담고, 휠 확대·축소, 끌어서 이동, 끝까지 축소·Esc 로 나가기를 맡음
##   - 위쪽: 제목, 도움말, [전국 지도로] [평면 보기], 전투 한 줄. 아래쪽: 마우스 아래 정보
## 이어받는 화면은 _whole_zoom(전체가 보이는 크기), _update_hover(마우스 아래 정보), _on_atlas_ready(그림 준비됨)를 채웁니다.

## 전국 지도로 나가 달라는 요청
signal leave_requested

## 확대 한계 (1 = 그림 원래 크기). 전체가 보이는 크기보다 더 축소하면 전국 지도로 나감
const ZOOM_MIN := 0.08
const ZOOM_MAX := 2.0
## 휠 한 번에 확대되는 배율
const ZOOM_STEP := 1.15
## 바탕 색 (지도 바깥)
const BACKGROUND := Color(0.10, 0.11, 0.10)

var _world: World
var _stage: Node2D
var _atlas: IsoAtlas
var _title: Label
var _bar: HBoxContainer
var _battle_label: Label
var _hover_label: Label
## 아래쪽 줄들 (마우스 아래 정보 + 이어받는 화면이 더 넣는 것)
var _bottom: VBoxContainer
## 마지막 마우스 위치 (움직이는 부대 아래에 있는지 매 프레임 다시 봄)
var _mouse := Vector2(-1, -1)
var _dragging := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	visible = false

	var bg := ColorRect.new()
	bg.color = BACKGROUND
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_stage = Node2D.new()
	_stage.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_stage)

	_bar = HBoxContainer.new()
	_bar.position = Vector2(16, 12)
	_bar.add_theme_constant_override("separation", 10)
	add_child(_bar)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_font_override("font", UiTheme.serif())
	_outline(_title)
	_bar.add_child(_title)
	add_bar_button("전국 지도로", func() -> void: leave_requested.emit())
	# 전투 한 줄 요약 (전투가 있을 때만)
	_battle_label = Label.new()
	_battle_label.position = Vector2(16, 54)
	_battle_label.add_theme_font_size_override("font_size", UiTheme.FONT_BASE)
	_battle_label.add_theme_color_override("font_color", UiTheme.LACQUER_TEXT)
	_battle_label.add_theme_stylebox_override("normal", dark_box())
	_battle_label.visible = false
	add_child(_battle_label)

	_bottom = VBoxContainer.new()
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)
	_hover_label = Label.new()
	_hover_label.add_theme_stylebox_override("normal", dark_box())
	_hover_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hover_label.visible = false
	_bottom.add_child(_hover_label)

	_atlas = IsoAtlas.new()
	_atlas.ready_to_use.connect(func() -> void: _on_atlas_ready())
	add_child(_atlas)


## 밝은 땅 위에서도 읽히게 글자에 검은 테두리를 두름
static func _outline(label: Label) -> void:
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))


## 글자 뒤에 까는 반투명 검은 바탕
static func dark_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.LACQUER, 0.88)
	box.set_content_margin_all(8)
	return box


## 위쪽 줄에 버튼 하나 더하기
func add_bar_button(text: String, on_pressed: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	_bar.add_child(b)


# ─────────────────────────────────────────────
# 이어받는 화면이 채우는 것
# ─────────────────────────────────────────────

func _on_atlas_ready() -> void:
	pass


## 전체가 화면에 들어오는 크기 (이보다 더 축소하면 전국 지도로)
func _whole_zoom() -> float:
	return ZOOM_MIN


func _update_hover(screen_pos: Vector2) -> void:
	_mouse = screen_pos


## 왼쪽 버튼을 눌렀을 때. true 를 돌려주면 끌어서 이동하지 않음 (건설 도구)
func _on_left_press(_screen_pos: Vector2) -> bool:
	return false


## Esc 를 눌렀을 때
func _on_escape() -> void:
	leave_requested.emit()


# ─────────────────────────────────────────────
# 확대·이동
# ─────────────────────────────────────────────

## 창 안 화면 위치 → 무대(_stage) 안 위치
func _screen_to_stage(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _stage.position) / _stage.scale.x


## 가로·세로 tiles 칸인 땅이 화면에 꽉 차는 크기
func _zoom_for(tiles: Vector2) -> float:
	var span := Vector2(IsoDraw.W, IsoDraw.H) * (tiles.x + tiles.y) * 0.5
	return clampf(minf(size.x / span.x, size.y / span.y), ZOOM_MIN, ZOOM_MAX)


## 무대 위 한 점을 화면 가운데에 두고 zoom 배로 보기
func focus_stage(point: Vector2, zoom: float) -> void:
	_stage.scale = Vector2(zoom, zoom)
	_stage.position = size * 0.5 - point * zoom


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(mb.position, ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _on_left_press(mb.position):
			pass
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.pressed
		accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			_stage.position += (event as InputEventMouseMotion).relative
		if _world != null:
			_update_hover((event as InputEventMouseMotion).position)
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_on_escape()
		get_viewport().set_input_as_handled()


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var old := _stage.scale.x
	var whole := _whole_zoom()
	if factor < 1.0 and old <= whole * 1.001:  # 저장된 배율은 소수점 끝자리가 잘려 있어 조금 넉넉히
		leave_requested.emit()  # 이미 전체가 보이는데 더 축소함
		return
	var z := clampf(old * factor, whole, ZOOM_MAX)
	# 마우스 아래 지점이 그대로 있게
	_stage.position = screen_pos - (screen_pos - _stage.position) * (z / old)
	_stage.scale = Vector2(z, z)
