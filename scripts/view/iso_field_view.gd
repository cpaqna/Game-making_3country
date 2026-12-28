class_name IsoFieldView
extends IsoStageView
## 이 파일이 하는 일: 들판 전투 하나를 비스듬히 내려다보는(아이소메트릭) 입체 화면으로 보여 줍니다. (사용자 결정 2026-12-28)
##
## 그 자리의 87m 상세 지형(FieldMap)을 높낮이가 있는 땅(IsoFieldTerrain)으로 만들고, 그 위에 병사 무리(IsoFieldLayer)를 세웁니다.
## 확대·이동·나가기는 공통 바탕 IsoStageView 가, 전국 지도에서 들어오고 나가는 일은 MapStage 가 맡습니다.
## 부대에 마우스를 올리면 병력·사기·상태, 땅에 올리면 지형 효과가 보입니다. 명령은 함께 보이는 옆 패널 전쟁 탭에서 내립니다.
## 전투가 끝나면 결과를 위에 쓰고 그대로 둡니다. 남의 전투가 내 시야에서 벗어나면 전국 지도로 나갑니다 (Vision).
## 화면만 다루고 데이터는 바꾸지 않습니다.

## 위에서 내려다본 평면 지도로 보여 달라는 요청
signal flat_requested(wb: WarBattle)

## 처음 열 때 두 군대 둘레로 이만큼(칸) 여유를 둠, 처음 확대의 한계
const OPEN_MARGIN := 3.0
const OPEN_ZOOM_MAX := 0.9
## 전장 전체를 볼 때 산이 솟을 자리까지 생각한 여유 칸
const WHOLE_MARGIN := 6.0

## 지금 보여 주는 들판 전투 (닫혀 있으면 null)
var shown: WarBattle
var _terrain: IsoFieldTerrain
var _objects: Node2D
var _layer: IsoFieldLayer


func _init() -> void:
	super()
	_terrain = IsoFieldTerrain.new()
	_stage.add_child(_terrain)
	_objects = Node2D.new()
	_objects.y_sort_enabled = true  # 화면 아래쪽(앞) 것이 뒤의 것을 가리게
	_stage.add_child(_objects)
	_terrain.prop_parent = _objects
	_layer = IsoFieldLayer.new()
	_layer.terrain = _terrain
	_layer.troop_parent = _objects
	_stage.add_child(_layer)
	_hint.text = "   휠: 확대·축소   끌기: 이동   끝까지 축소: 전국 지도   "
	add_bar_button("평면 보기", func() -> void: flat_requested.emit(shown))


## 이 전투를 볼 수 있는지: 상세 지형이 있는 들판 전투이고 내 시야 안
static func can_show(world: World, wb: WarBattle) -> bool:
	return wb != null and wb.kind == WarBattle.Kind.FIELD and wb.battle.field_map != null \
			and Vision.sees_battle(world, world.player_realm, wb)


func open(world: World, wb: WarBattle) -> void:
	_world = world
	shown = wb
	_layer.clear_troops()
	_terrain.clear()
	_dragging = false
	_mouse = Vector2(-1, -1)
	_hover_label.visible = false
	visible = true
	_atlas.build()


func close_view() -> void:
	visible = false
	shown = null
	_layer.clear_troops()
	_terrain.clear()


func _on_atlas_ready() -> void:
	if shown == null:
		return
	_terrain.build(shown.battle.field_map)
	_update_texts()
	_fit()


func _whole_zoom() -> float:
	var fm := shown.battle.field_map
	return _zoom_for(Vector2(fm.width + WHOLE_MARGIN, fm.height + WHOLE_MARGIN))


## 처음 열 때: 싸우는 부대가 모두 화면에 들어오게 (달아나는 부대까지 담으면 너무 멀어짐)
func _fit() -> void:
	var box := Rect2()
	var first := true
	for u in shown.battle.units:
		if u.is_fighting():
			var p := _terrain.ground_pos(u.pos)
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
	if first:
		var fm := shown.battle.field_map
		focus_stage(IsoFieldTerrain.flat_pos(Vector2(fm.width, fm.height) * 0.5), _whole_zoom())
		return
	box = box.grow_individual(OPEN_MARGIN * IsoDraw.W, OPEN_MARGIN * IsoDraw.H, OPEN_MARGIN * IsoDraw.W, OPEN_MARGIN * IsoDraw.H)
	var zoom := minf(size.x / box.size.x, size.y / box.size.y)
	focus_stage(box.get_center(), clampf(zoom, _whole_zoom(), OPEN_ZOOM_MAX))


## 전장 좌표 p 를 화면 가운데에 두고 zoom 배로 보기 (스크린숏·점검용)
func focus_field(p: Vector2, zoom: float) -> void:
	focus_stage(_terrain.ground_pos(p), zoom)


func _update_texts() -> void:
	_title.text = "%s   %s" % [shown.title(_world), _world.date_text()]
	_battle_label.text = IsoFieldLayer.battle_text(_world, shown)
	_battle_label.visible = true


## 마우스 아래: 부대가 있으면 부대, 없으면 지형
func _update_hover(screen_pos: Vector2) -> void:
	super(screen_pos)
	if shown == null or _terrain.fm == null:
		return
	var at := _screen_to_stage(screen_pos)
	var u := _layer.unit_at(at)
	_layer.hovered = u
	if u != null:
		_hover_label.text = IsoFieldLayer.unit_text(_world, shown, u)
		_hover_label.visible = true
		return
	var p := _terrain.field_at(at)
	_hover_label.visible = Rect2(0, 0, _terrain.fm.width, _terrain.fm.height).has_point(p)
	if _hover_label.visible:
		_hover_label.text = IsoFieldLayer.tile_text(_world, shown, Vector2i(p))


func _process(delta: float) -> void:
	if not visible or shown == null or _terrain.fm == null:
		return
	if not shown.battle.finished and not can_show(_world, shown):
		leave_requested.emit()
		return
	_layer.sync(shown.battle, delta)
	_update_texts()
	if _mouse.x >= 0:
		_update_hover(_mouse)  # 부대가 움직이므로 매 프레임 다시 봄
