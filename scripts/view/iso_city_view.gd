class_name IsoCityView
extends Control
## 이 파일이 하는 일: 도시 하나를 비스듬히 내려다보는(아이소메트릭) 입체 화면으로 보여 주는 시험판 창입니다. (2026-12-16)
##
## 지금의 위에서 내려다보는 도시 지도(CityMap)를 그대로 읽어, 칸마다 땅 그림과 건물 그림을 마름모 칸에 붙입니다.
## Godot 의 TileMapLayer 두 겹을 씁니다: 땅 층(아래) + 물건 층(위, 화면 아래쪽 것이 앞에 오도록 Y 정렬).
## 마우스 휠로 확대·축소, 끌어서 이동, Esc 나 [닫기]로 닫습니다. 시간은 멈추지 않습니다.
## 지도가 바뀌면(새 건물·성벽 공사) 1초마다 알아보고 다시 깝니다.
## 화면만 다루고 데이터는 바꾸지 않습니다.

## 확대 한계 (1 = 그림 원래 크기)
const ZOOM_MIN := 0.08
const ZOOM_MAX := 2.0
## 휠 한 번에 확대되는 배율
const ZOOM_STEP := 1.15
## 지도가 바뀌었는지 알아보는 간격 (초)
const REFRESH_SECONDS := 1.0
## 바탕 색 (지도 바깥)
const BACKGROUND := Color(0.10, 0.11, 0.10)

var _world: World
var _city_id := -1
var _stage: Node2D
var _ground: TileMapLayer
var _objects: TileMapLayer
var _title: Label
var _atlas: IsoAtlas
var _map_key := 0
var _since_refresh := 0.0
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
	_ground = TileMapLayer.new()
	_stage.add_child(_ground)
	_objects = TileMapLayer.new()
	_objects.y_sort_enabled = true  # 화면 아래쪽(앞) 건물이 뒤 건물을 가리게
	_stage.add_child(_objects)

	var bar := HBoxContainer.new()
	bar.position = Vector2(12, 10)
	add_child(bar)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	bar.add_child(_title)
	var hint := Label.new()
	hint.text = "   휠: 확대·축소   끌기: 이동   Esc: 닫기"
	hint.modulate = Color(1, 1, 1, 0.7)
	bar.add_child(hint)
	var close := Button.new()
	close.text = "닫기"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_view)
	bar.add_child(close)

	_atlas = IsoAtlas.new()
	_atlas.ready_to_use.connect(_on_atlas_ready)
	add_child(_atlas)


## 이 도시를 입체로 보여 줌
func open(world: World, city_id: int) -> void:
	_world = world
	_city_id = city_id
	_title.text = "%s — 입체 보기 (시험판)" % world.cities[city_id].name
	visible = true
	_atlas.build()


func close_view() -> void:
	visible = false
	_ground.clear()
	_objects.clear()


func _on_atlas_ready() -> void:
	_ground.tile_set = IsoAtlas.tile_set
	_objects.tile_set = IsoAtlas.tile_set
	_lay_tiles()
	_fit()


## 지도 칸마다 그림을 깖
func _lay_tiles() -> void:
	if not visible or IsoAtlas.tile_set == null:
		return
	var map: CityMap = _world.cities[_city_id].map
	var started := Time.get_ticks_msec()
	_ground.clear()
	_objects.clear()
	for y in map.height:
		for x in map.width:
			var cell := Vector2i(x, y)
			_ground.set_cell(cell, 0, IsoAtlas.atlas_coords(IsoSprites.ground_kind(map, x, y)))
			var k := IsoSprites.object_kind(map, x, y)
			if k >= 0:
				_objects.set_cell(cell, 0, IsoAtlas.atlas_coords(k))
	_map_key = _key(map)
	print_verbose("입체 보기: %d×%d칸 깔기 %dms" % [map.width, map.height, Time.get_ticks_msec() - started])


## 구조물이 바뀌면 달라지는 지문
func _key(map: CityMap) -> int:
	return hash(map.structure) ^ map.width


## 도시 전체가 화면에 들어오게
func _fit() -> void:
	var map: CityMap = _world.cities[_city_id].map
	var span := Vector2((map.width + map.height) * IsoDraw.W * 0.5, (map.width + map.height) * IsoDraw.H * 0.5)
	var z := clampf(minf(size.x / span.x, size.y / span.y) * 0.95, ZOOM_MIN, ZOOM_MAX)
	_stage.scale = Vector2(z, z)
	# 지도 가운데 칸이 화면 가운데에 오게
	var mid := _ground.map_to_local(Vector2i(map.width / 2, map.height / 2))
	_stage.position = size * 0.5 - mid * z


## 지도 칸 cell 을 화면 가운데에 두고 zoom 배로 보기 (스크린숏·점검용)
func focus_tile(cell: Vector2i, zoom: float) -> void:
	var mid := _ground.map_to_local(cell)
	_stage.scale = Vector2(zoom, zoom)
	_stage.position = size * 0.5 - mid * zoom


## 성 가운데를 보기
func focus_center(zoom: float) -> void:
	focus_tile(_world.cities[_city_id].map.center, zoom)


func _process(delta: float) -> void:
	if not visible or _world == null:
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		_since_refresh = 0.0
		if _key(_world.cities[_city_id].map) != _map_key:
			_lay_tiles()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(mb.position, ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_stage.position += (event as InputEventMouseMotion).relative
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_view()
		get_viewport().set_input_as_handled()


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var old := _stage.scale.x
	var z := clampf(old * factor, ZOOM_MIN, ZOOM_MAX)
	# 마우스 아래 지점이 그대로 있게
	_stage.position = screen_pos - (screen_pos - _stage.position) * (z / old)
	_stage.scale = Vector2(z, z)
