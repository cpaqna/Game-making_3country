class_name IsoCityView
extends Control
## 이 파일이 하는 일: 도시 하나를 비스듬히 내려다보는(아이소메트릭) 입체 성 화면. (2026-12-16 시험판,
## 2026-12-27 사용자 결정으로 도시의 기본 화면. 전국 지도와 오가는 일은 MapStage 가 맡음)
##
## 지금의 위에서 내려다보는 도시 지도(CityMap)를 그대로 읽어, 칸마다 땅 그림과 건물 그림을 마름모 칸에 붙입니다.
## Godot 의 TileMapLayer 두 겹을 씁니다: 땅 층(아래) + 물건 층(위, 화면 아래쪽 것이 앞에 오도록 Y 정렬).
## 마우스 휠로 확대·축소, 끌어서 이동, 끝까지 축소하거나 Esc·[전국 지도로]를 누르면 전국 지도로 나갑니다. 시간은 멈추지 않습니다.
## 지도가 바뀌면(새 건물·성벽 공사) 1초마다 알아보고 다시 깝니다.
## 건설 (2026-12-18): 아래쪽 건설 도구 모음(BuildPalette)에서 건물을 고르고 칸을 누르면 착공·취소·철거.
##   도구를 든 동안은 시간이 멈추고(건설 모드), 마우스 아래 칸이 초록(지을 수 있음)·빨강(못 지음)으로 보입니다.
##   공사 현장은 거푸집·도랑 그림과 진행 막대(IsoOverlay)로 보입니다.
## 공성전 (2026-12-18): 이 도시에서 공성전이 벌어지면 백인단이 병사 무리로 보이고(IsoBattleLayer·IsoTroop),
##   화살·전령·불길·매립/성문 막대, 메운 해자·부서진 성문·불탄 자리가 그려집니다. 위쪽에 전투 한 줄 요약.
##   부대에 마우스를 올리면 병력·사기·상태가 보입니다. 명령은 함께 보이는 옆 패널 전쟁 탭에서 내립니다.
##   남의 전투는 내 시야 안일 때만 보입니다 (Vision). 포위 중이면 위쪽에 포위 한 줄.
## 화면만 다루고 데이터는 바꾸지 않습니다. 누른 칸은 tile_clicked 신호로 알리고, 처리는 Dashboard 가 BuildActions 로 합니다.

## 건설 도구를 든 채 칸을 눌렀을 때
signal tile_clicked(city_id: int, x: int, y: int)
## 전국 지도로 나가 달라는 요청 / 위에서 내려다본 평면 지도로 보여 달라는 요청
signal leave_requested
signal flat_requested(city_id: int)

## 확대 한계 (1 = 그림 원래 크기). 도시 지도 전체가 보이는 크기보다 더 축소하면 전국 지도로 나감
const ZOOM_MIN := 0.08
const ZOOM_MAX := 2.0
## 휠 한 번에 확대되는 배율
const ZOOM_STEP := 1.15
## 지도가 바뀌었는지 알아보는 간격 (초)
const REFRESH_SECONDS := 1.0
## 처음 열 때 성벽 바깥으로 이만큼(칸)까지 보이게
const OPEN_MARGIN := 9
## 바탕 색 (지도 바깥)
const BACKGROUND := Color(0.10, 0.11, 0.10)

var _world: World
var _city_id := -1
var _stage: Node2D
var _ground: TileMapLayer
var _objects: TileMapLayer
var _overlay: IsoOverlay
var _battle_layer: IsoBattleLayer
var _battle_label: Label
## 지금 보여 주는 공성전과 그 바뀐 칸 지문 (달라지면 칸을 다시 깖)
var _siege: WarBattle
var _siege_key := -1
## 마지막 마우스 위치 (움직이는 부대 아래에 있는지 매 프레임 다시 봄)
var _mouse := Vector2(-1, -1)
var _title: Label
## 이 창의 건설 도구 모음 (위에서 본 지도의 것과 따로)
var palette: BuildPalette
## 공사 현황 한 줄, 마우스 아래 칸 정보
var _status: Label
var _hover_label: Label
var _build_message := ""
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
	_battle_layer = IsoBattleLayer.new()
	_battle_layer.layer = _ground
	_battle_layer.troop_parent = _objects
	_stage.add_child(_battle_layer)
	_overlay = IsoOverlay.new()
	_overlay.layer = _ground
	_stage.add_child(_overlay)

	var bar := HBoxContainer.new()
	bar.position = Vector2(12, 10)
	add_child(bar)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	bar.add_child(_title)
	var hint := Label.new()
	hint.text = "   휠: 확대·축소   끌기: 이동 (건설 중엔 오른쪽 버튼)   끝까지 축소: 전국 지도   "
	hint.modulate = Color(1, 1, 1, 0.7)
	bar.add_child(hint)
	bar.add_child(_bar_button("전국 지도로", func() -> void: leave_requested.emit()))
	bar.add_child(_bar_button("평면 보기", func() -> void: flat_requested.emit(_city_id)))
	# 공성전 한 줄 요약 (전투가 있을 때만)
	_battle_label = Label.new()
	_battle_label.position = Vector2(12, 46)
	_battle_label.add_theme_font_size_override("font_size", 18)
	_battle_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.75))
	_battle_label.add_theme_constant_override("outline_size", 5)
	_battle_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_battle_label.visible = false
	add_child(_battle_label)

	_build_bottom_bar()

	_atlas = IsoAtlas.new()
	_atlas.ready_to_use.connect(_on_atlas_ready)
	add_child(_atlas)


func _bar_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b


## 아래쪽: 마우스 아래 칸 정보 + 공사 현황 + 건설 도구 모음
func _build_bottom_bar() -> void:
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.65)
	bg.set_content_margin_all(4)
	_hover_label = Label.new()
	_hover_label.add_theme_stylebox_override("normal", bg)
	_hover_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hover_label.visible = false
	bottom.add_child(_hover_label)
	_status = Label.new()
	_status.clip_text = true
	_status.add_theme_stylebox_override("normal", bg)
	_status.mouse_filter = Control.MOUSE_FILTER_PASS
	bottom.add_child(_status)
	palette = BuildPalette.new()
	bottom.add_child(palette)


## 건설 도구 준비 (Dashboard 가 한 번 부름. 도구를 들면 시간을 멈춰야 하므로 시계가 필요)
func setup(time: TimeManager) -> void:
	palette.setup(time)
	palette.tool_changed.connect(func(t: int) -> void:
		_overlay.tool = t
		_build_message = ""
		_overlay.queue_redraw()
		_update_status())


## 이 도시를 입체로 보여 줌
func open(world: World, city_id: int) -> void:
	_world = world
	_city_id = city_id
	_overlay.map = world.cities[city_id].map
	_overlay.hover = Vector2i(-1, -1)
	_build_message = ""
	_siege = null  # 다른 성에서 바로 넘어왔으면 그 성의 공성전 흔적을 버림
	_battle_layer.clear_troops()
	_dragging = false
	visible = true
	_update_title()
	_update_status()
	_atlas.build()


func close_view() -> void:
	visible = false
	palette.select_tool(BuildPalette.NO_TOOL)  # 건설 모드도 끝냄 (시간이 다시 흐름)
	_ground.clear()
	_objects.clear()
	_battle_layer.clear_troops()
	_siege = null


## 착공·취소·철거 결과를 보여 주고 바뀐 지도를 바로 다시 깖
func show_build_message(message: String) -> void:
	_build_message = message
	_update_status()
	if _world != null and _key(_world.cities[_city_id].map) != _map_key:
		_lay_tiles()
	_overlay.queue_redraw()


func _update_title() -> void:
	var city := _world.cities[_city_id]
	_title.text = "%s (%s)   %s" % [city.name, Realms.realm_name(_world, city.realm), _world.date_text()]


func _update_status() -> void:
	if _world == null or palette.time == null:
		return
	var city := _world.cities[_city_id]
	# 남의 성이면 건설 도구와 공사 현황(남의 식량·일손)을 숨김
	var mine := city.realm == _world.player_realm
	palette.visible = mine
	var text := BuildActions.status_text(city, palette.tool, _build_message, "건물 버튼을 고른 뒤 칸을 누르면 착공 (건설 모드 동안 일시정지)") if mine \
			else "내 세력 도시가 아니라 둘러보기만 할 수 있습니다"
	_status.text = text
	_status.tooltip_text = text


## 마우스 아래 칸이 바뀌면 테두리와 정보 글자를 바꿈
func _update_hover(screen_pos: Vector2) -> void:
	_mouse = screen_pos
	var map: CityMap = _world.cities[_city_id].map
	var u := _battle_layer.unit_at(_screen_to_stage(screen_pos)) if _siege != null else null
	_battle_layer.hovered = u
	if u != null:
		_hover_label.visible = true
		_hover_label.text = IsoBattleLayer.unit_text(_world, _siege.battle as SiegeBattle, u)
		_overlay.hover = Vector2i(-1, -1)
		_overlay.queue_redraw()
		return
	var cell := _ground.local_to_map(_screen_to_stage(screen_pos))
	if not map.in_bounds(cell.x, cell.y):
		cell = Vector2i(-1, -1)
	if cell == _overlay.hover:
		return
	_overlay.hover = cell
	_overlay.queue_redraw()
	_hover_label.visible = cell.x >= 0
	if cell.x >= 0:
		_hover_label.text = BuildActions.tile_text(_world, _city_id, cell.x, cell.y)


## 이 도시에서 벌어지는 공성전 (내 시야 안의 것만, 없으면 null)
func _find_siege() -> WarBattle:
	for wb in _world.war.battles:
		if wb.kind == WarBattle.Kind.SIEGE and wb.city == _city_id and not wb.battle.finished \
				and Vision.sees_battle(_world, _world.player_realm, wb):
			return wb
	return null


## 내 세력이 싸우는 공성전 (없으면 null)
func my_siege() -> WarBattle:
	var wb := _find_siege()
	return wb if wb != null and wb.involves_realm(_world, _world.player_realm) else null


## 매 프레임: 이 도시의 공성전을 찾아 병사 무리를 맞추고 요약 줄을 씀. 전투가 생기거나 끝나면 칸을 다시 깖
func _update_battle() -> void:
	var found := _find_siege()
	if found != _siege:
		_siege = found
		_siege_key = -1
		_lay_tiles()  # 공성전 흔적을 붙이거나 떼어냄
	_battle_layer.sync(_siege.battle as SiegeBattle if _siege != null else null)
	_battle_label.text = IsoBattleLayer.battle_text(_world, _siege) if _siege != null else BlockadeReport.line(_world, _city_id)
	_battle_label.visible = _battle_label.text != ""
	# 부대가 움직이므로 마우스 아래 부대를 매 프레임 다시 봄
	if _mouse.x >= 0 and _siege != null:
		var u := _battle_layer.unit_at(_screen_to_stage(_mouse))
		if u != null or _battle_layer.hovered != null:
			_overlay.hover = Vector2i(-1, -1)  # 부대에서 벗어나면 칸 정보를 다시 씀
			_update_hover(_mouse)


## 창 안 화면 위치 → 무대(_stage) 안 위치
func _screen_to_stage(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _stage.position) / _stage.scale.x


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
	if _siege != null:
		IsoBattleLayer.patch_cells(_siege.battle as SiegeBattle, _ground, _objects)
		_siege_key = IsoBattleLayer.patch_key(_siege.battle as SiegeBattle)
	_overlay.queue_redraw()
	print_verbose("입체 보기: %d×%d칸 깔기 %dms" % [map.width, map.height, Time.get_ticks_msec() - started])


## 구조물이 바뀌면 달라지는 지문
func _key(map: CityMap) -> int:
	return hash(map.structure) ^ hash(map.site_structure) ^ map.width


## 도시 지도 전체가 화면에 들어오는 크기 (이보다 더 축소하면 전국 지도로)
func _whole_zoom() -> float:
	return _zoom_for(_world.cities[_city_id].map.width)


## 한 변이 tiles 칸인 네모 땅이 화면에 꽉 차는 크기
func _zoom_for(tiles: int) -> float:
	var span := Vector2(tiles * IsoDraw.W, tiles * IsoDraw.H)
	return clampf(minf(size.x / span.x, size.y / span.y), ZOOM_MIN, ZOOM_MAX)


## 처음 열 때: 성과 그 둘레가 화면에 들어오게
func _fit() -> void:
	focus_center(_zoom_for(2 * (_world.cities[_city_id].map.wall_radius + OPEN_MARGIN)))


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
	_update_battle()
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		_since_refresh = 0.0
		if _key(_world.cities[_city_id].map) != _map_key \
				or (_siege != null and IsoBattleLayer.patch_key(_siege.battle as SiegeBattle) != _siege_key):
			_lay_tiles()
		_overlay.queue_redraw()  # 공사 진행 막대
		_update_title()
		_update_status()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(mb.position, ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and palette.tool != BuildPalette.NO_TOOL:
			# 건설 도구를 든 동안 왼쪽 클릭 = 칸 누르기 (끌어 옮기기는 오른쪽·가운데 버튼)
			_update_hover(mb.position)
			if _overlay.hover.x >= 0:
				tile_clicked.emit(_city_id, _overlay.hover.x, _overlay.hover.y)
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
		# Esc: 건설 도구를 들었으면 먼저 내려놓고, 아니면 창을 닫음
		if palette.tool != BuildPalette.NO_TOOL:
			palette.select_tool(BuildPalette.NO_TOOL)
		else:
			leave_requested.emit()
		get_viewport().set_input_as_handled()


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var old := _stage.scale.x
	var whole := _whole_zoom()
	if factor < 1.0 and old <= whole * 1.001:  # 저장된 배율은 소수점 끝자리가 잘려 있어 조금 넉넉히
		leave_requested.emit()  # 이미 도시 전체가 보이는데 더 축소함
		return
	var z := clampf(old * factor, whole, ZOOM_MAX)
	# 마우스 아래 지점이 그대로 있게
	_stage.position = screen_pos - (screen_pos - _stage.position) * (z / old)
	_stage.scale = Vector2(z, z)
