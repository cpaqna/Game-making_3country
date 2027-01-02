class_name CityIconPainter
extends RefCounted
## 이 파일이 하는 일: 전국 지도를 멀리서 볼 때 도시 하나를 세력 색 방패 문장(성씨 한자) + 뾰족한 이름표로 그립니다.
## (코에이 삼국지 14편의 지도 표시 참고, 2026-12-29. 전에는 작은 성곽 모양)
##
## 크기(radius)는 WorldView 의 클릭 판정에도 그대로 씁니다.
## 내 세력 도시는 금빛 빛무리. 그리기만 하고 데이터는 바꾸지 않습니다.

## 주인 없는 성의 빈 문장
const FREE_FACE := Color("9d9583")
const PLAYER_OUTLINE := Color(1.0, 0.82, 0.2)


## 딸린 현이 이 반지름(픽셀)보다 작게 보이면 성곽 대신 세력 색 점
const COUNTY_ICON_MIN := 4.5
## 도시 반지름(픽셀): 기본 + sqrt(인구) × 배율. 딸린 현은 확대 정도에 따라
const CITY_RADIUS_BASE := 6.0
const CITY_RADIUS_PER_SQRT_POP := 0.07
const COUNTY_RADIUS_PER_ZOOM := 1.6
const COUNTY_RADIUS_MIN := 2.5
const COUNTY_RADIUS_MAX := 9.0
## 이름이 겹치는지 볼 때 쓰는 칸 한 변 (픽셀)
const LABEL_CELL := 6.0


## 이 도시의 화면 반지름. 딸린 현은 작게 (2026-12-23): 멀리서는 점, 조금 확대하면 작은 성곽
static func radius(zoom: float, city: CityData) -> float:
	if Governors.is_county(city):
		return clampf(zoom * COUNTY_RADIUS_PER_ZOOM, COUNTY_RADIUS_MIN, COUNTY_RADIUS_MAX)
	return CITY_RADIUS_BASE + sqrt(maxf(city.census.population, 0)) * CITY_RADIUS_PER_SQRT_POP


## 멀리서 본 도시 하나: 문장 + 고른 도시 표시. 이름은 draw_labels.
## 군에 딸린 현(2026-12-23)은 작게 그리고, 이름은 조금 확대했을 때(WorldView.COUNTY_LABEL_ZOOM)나 고른 현만 보임
static func draw_far(v: WorldView, world: World, city: CityData, selected: bool, hovered: bool) -> void:
	var p := v.to_screen(city.world_pos)
	if not Rect2(Vector2.ZERO, v.size).grow(120.0).has_point(p):
		return
	var r := radius(v.zoom, city)
	var mine := city.realm == world.player_realm
	var county := Governors.is_county(city)
	if county and r < COUNTY_ICON_MIN:
		v.draw_circle(p, r + 1.0, PLAYER_OUTLINE if mine else Color(0, 0, 0, 0.6))
		v.draw_circle(p, r, Realms.realm_color(world, city.realm))
	else:
		draw(v, p, r, Realms.realm_color(world, city.realm) if city.realm >= 0 else FREE_FACE, Realms.realm_mark(world, city.realm), mine)
	if selected:
		v.draw_arc(p, r * 1.3 + 4.0, 0, TAU, 32, Color.WHITE, 2.0, true)
	elif hovered:
		v.draw_arc(p, r * 1.3 + 3.0, 0, TAU, 32, Color(1, 1, 1, 0.5), 1.5, true)


## 도시 이름 (사용자 요청 2026-12-29 가독성): 문장 오른쪽, 겹치면 왼쪽에 이름표를 달 만한 빈 자리를 찾고, 없으면 쓰지 않음.
## 고른 도시 → 내 도시 → 큰 도시 순으로 먼저 자리를 잡음. 안 보이는 이름은 확대하거나 마우스를 올리면 나옴
static func draw_labels(v: WorldView, world: World, selected: int, hovered: int) -> void:
	var view := Rect2(Vector2.ZERO, v.size)
	var order: Array[Vector2i] = []
	var taken := {}  # 이미 쓴 자리 (LABEL_CELL 픽셀 칸)
	for city in world.cities:
		var p := v.to_screen(city.world_pos)
		if not view.has_point(p):
			continue
		var first := city.id == selected or city.id == hovered
		var county := Governors.is_county(city)
		if not county:
			var r := radius(v.zoom, city) * 0.7
			_cells(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), taken, true)
		if county and v.zoom < WorldView.COUNTY_LABEL_ZOOM and not first:
			continue
		var rank := int(city.census.population) + (100000000 if first else 0) + (10000000 if city.realm == world.player_realm else 0) \
				+ (0 if county else 1000000)
		order.append(Vector2i(rank, city.id))
	order.sort()
	order.reverse()
	var font := UiTheme.serif()
	for entry in order:
		var city := world.cities[entry.y]
		var p := v.to_screen(city.world_pos)
		var r := radius(v.zoom, city) * 0.9
		var big := not Governors.is_county(city)
		var fs := 17 if big else 14
		var known := city.realm == world.player_realm or Intel.knows_city(world, world.player_realm, city.id)
		var tall := fs + 6.0
		var w := UiTheme.text_w(city.name, font, fs) + 20.0
		# 이름표 아래 병사 수: 조금 확대했을 때, 아는 성만
		var two: bool = known and city.census.soldiers > 0 and v.zoom >= WorldView.COUNTY_LABEL_ZOOM * 0.5
		var box := Vector2(w, tall + (15.0 if two else 0.0))
		for way: float in [1.0, -1.0]:
			var rect := Rect2(p + Vector2(r if way > 0.0 else -r - w, -tall / 2.0), box)
			if entry.x < 100000000 and not _cells(rect, taken, false):
				continue
			_cells(rect, taken, true)
			_name_plate(v, Rect2(rect.position, Vector2(w, tall)), way)
			var x := rect.position.x + (7.0 if way > 0.0 else 13.0)
			v.draw_string(font, Vector2(x, rect.position.y + fs + 0.5), city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
			if two:
				v.draw_label(Vector2(x + 2.0, rect.position.y + tall + 12.0), ReportStyle.comma(int(city.census.soldiers)), 13, Color("ffe9a8"))
			break


## 끝이 뾰족하게 빠지는 검은 이름표 (way = 뾰족한 쪽: 1 오른쪽, -1 왼쪽)
static func _name_plate(v: CanvasItem, r: Rect2, way: float) -> void:
	var near := r.position.x if way > 0.0 else r.end.x
	var far := r.end.x if way > 0.0 else r.position.x
	var solid := Color(0.09, 0.065, 0.045, 0.9)
	var faint := Color(0.09, 0.065, 0.045, 0.62)
	v.draw_polygon(PackedVector2Array([Vector2(near, r.position.y), Vector2(far - way * 8.0, r.position.y), Vector2(far, r.get_center().y),
		Vector2(far - way * 8.0, r.end.y), Vector2(near, r.end.y)]), PackedColorArray([solid, faint, faint, faint, solid]))


## 네모가 덮는 칸들이 비어 있는지 (mark = 비었는지 묻지 않고 차지함)
static func _cells(rect: Rect2, taken: Dictionary, mark: bool) -> bool:
	for y in range(floori(rect.position.y / LABEL_CELL), floori(rect.end.y / LABEL_CELL) + 1):
		for x in range(floori(rect.position.x / LABEL_CELL), floori(rect.end.x / LABEL_CELL) + 1):
			if mark:
				taken[Vector2i(x, y)] = true
			elif taken.has(Vector2i(x, y)):
				return false
	return true


## p = 도시 화면 위치, r = 반지름(픽셀), color = 세력 색, mark = 성씨 한자, mine = 내 세력 도시인지 (금빛 빛무리)
static func draw(ci: CanvasItem, p: Vector2, r: float, color: Color, mark: String, mine: bool) -> void:
	if mine:
		ci.draw_circle(p, r * 1.35, Color(PLAYER_OUTLINE, 0.35), true, -1.0, true)
	if mark == "":  # 주인 없는 성은 작고 흐리게 (군웅의 깃발이 먼저 보이게)
		BronzeBox.shield(ci.get_canvas_item(), p, r * 1.6, color, Color("3a3122"))
	else:
		SheetCanvas.draw_shield(ci, p, r * 2.3, color, mark)


## 가까이서: 도시 격자 지도 + 세력 색 테두리 + 위쪽에 이름
static func draw_detail(v: WorldView, world: World, city: CityData) -> void:
	var tile := v.tile_px()
	var top_left := v.to_screen(WorldView.city_map_origin(city))
	var rect := Rect2(top_left, Vector2(city.map.width, city.map.height) * tile)
	var view_rect := Rect2(Vector2.ZERO, v.size)
	if not rect.intersects(view_rect):
		return
	CityTilePainter.draw_map(v, city.map, top_left, tile, view_rect, v.get_theme_default_font())
	var frame := Realms.realm_color(world, city.realm)
	if city.realm == world.player_realm:
		frame = WorldView.PLAYER_RING_COLOR
	v.draw_rect(rect, frame, false, 3.0 if city.id == v.selected_city else 1.5)
	if city.id == v._hover_city and city.map.in_bounds(v._hover_tile.x, v._hover_tile.y):
		v.draw_rect(Rect2(top_left + Vector2(v._hover_tile) * tile, Vector2.ONE * tile), Color.WHITE, false, 2.0)
	v.draw_label(rect.position + Vector2(4, -8), "%s (%s) 인구 %s명" % [city.name, Realms.realm_name(world, city.realm),
			ReportStyle.comma(city.census.population)], 18, Color.WHITE)
