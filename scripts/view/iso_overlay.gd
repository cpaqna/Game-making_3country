class_name IsoOverlay
extends Node2D
## 이 파일이 하는 일: 입체 성 화면 위에 덧그리는 표시를 그립니다. (입체 성 화면에 건설 옮기기 2026-12-18)
##
##   - 마우스 아래 칸 테두리(마름모). 건설 도구를 들었으면 색으로 알려 줌:
##     초록 = 지을 수 있음, 빨강 = 못 지음, 노랑 = 공사 취소할 수 있는 현장, 주황 = 허물 수 있는 건물
##   - 공사 현장마다 진행 막대 (현장 위에 떠 있음)
## IsoCityView 의 무대(_stage) 안, 땅·물건 층 위에 놓입니다. 좌표는 땅 층(TileMapLayer)의 칸 좌표를 그대로 씁니다.
## 그리기만 하고 데이터는 바꾸지 않습니다.

const HOVER_COLOR := Color(1, 1, 1, 0.9)
const OK_COLOR := Color(0.35, 0.95, 0.35, 0.95)
const BAD_COLOR := Color(0.95, 0.30, 0.25, 0.95)
const CANCEL_COLOR := Color(0.98, 0.85, 0.25, 0.95)
const DEMOLISH_COLOR := Color(0.98, 0.55, 0.15, 0.95)
## 진행 막대: 칸 가운데에서 위로 띄우는 높이(성벽 공사·땅 공사), 가로 길이, 두께 (그림 픽셀)
const BAR_LIFT_WALL := 56.0
const BAR_LIFT_GROUND := 22.0
const BAR_WIDTH := 56.0
const BAR_HEIGHT := 9.0
const BAR_COLOR := Color(0.95, 0.80, 0.30)

## 칸 좌표를 화면 위치로 바꿀 때 쓰는 땅 층
var layer: TileMapLayer
var map: CityMap
## 마우스 아래 칸 (없으면 (-1, -1))
var hover := Vector2i(-1, -1)
## 들고 있는 건설 도구 (BuildPalette 도구 번호)
var tool := BuildPalette.NO_TOOL


func _draw() -> void:
	if map == null or layer == null:
		return
	# 화면 배율이 바뀌어도 선 굵기가 같아 보이게
	var px := 1.0 / maxf(get_global_transform().get_scale().x, 0.01)
	for i in map.site_queue:
		_draw_site_bar(Vector2i(i % map.width, i / map.width), px)
	if map.in_bounds(hover.x, hover.y):
		_draw_diamond(hover, _hover_color(), maxf(2.5 * px, 1.0))


## 칸 테두리 마름모
func _draw_diamond(cell: Vector2i, color: Color, width: float) -> void:
	var c := layer.map_to_local(cell)
	var hw := IsoDraw.W * 0.5
	var hh := IsoDraw.H * 0.5
	var pts := PackedVector2Array([c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0), c + Vector2(0, -hh)])
	if tool != BuildPalette.NO_TOOL:
		draw_colored_polygon(pts.slice(0, 4), Color(color, 0.25))
	draw_polyline(pts, color, width, true)


## 공사 현장 위 진행 막대 (너무 작게 보이지 않도록 화면 배율에 맞춰 키움)
func _draw_site_bar(cell: Vector2i, px: float) -> void:
	var ratio := BuildActions.site_ratio(map, cell.x, cell.y)
	if ratio < 0.0:
		return
	var grow := maxf(1.0, px * 0.4)
	var w := BAR_WIDTH * grow
	var h := BAR_HEIGHT * grow
	var tall := map.site_structure[map.index(cell.x, cell.y)] == CityMap.Structure.WALL
	var top_left := layer.map_to_local(cell) + Vector2(-w * 0.5, -(BAR_LIFT_WALL if tall else BAR_LIFT_GROUND) * grow)
	draw_rect(Rect2(top_left - Vector2(1, 1) * px, Vector2(w, h) + Vector2(2, 2) * px), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(top_left, Vector2(w * ratio, h)), BAR_COLOR)


## 들고 있는 도구에 따라 마우스 아래 칸 색
func _hover_color() -> Color:
	match tool:
		BuildPalette.NO_TOOL:
			return HOVER_COLOR
		BuildPalette.CANCEL_TOOL:
			return CANCEL_COLOR if map.has_site(hover.x, hover.y) else BAD_COLOR
		BuildPalette.DEMOLISH_TOOL:
			return BAD_COLOR if map.get_structure(hover.x, hover.y) in ConstructionSystem.PROTECTED else DEMOLISH_COLOR
	var info := BuildingCatalog.info(tool)
	if info.is_empty():
		return BAD_COLOR
	return OK_COLOR if ConstructionSystem.placement_problem(map, hover.x, hover.y, str(info.place)) == "" else BAD_COLOR
