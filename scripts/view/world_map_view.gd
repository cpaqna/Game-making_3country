class_name WorldMapView
extends Control
## 전국 지도를 그립니다. (Phase 4-①)
##
## 지금은 그림 없이 도형으로만 그립니다.
##   - 바탕: 땅(초록 갈색) + 큰 강 두 줄기(황하·장강)를 파란 선으로
##   - 길: 도시 사이 회색 선, 가운데에 행군 일수
##   - 도시: 세력 색 동그라미 (크기 = 인구), 이름과 인구, 플레이어 도시는 금색 테두리
## 지도 좌표는 가로 0~1000, 세로 0~700 이고, 화면 크기에 맞춰 늘이거나 줄여서 그립니다.
## 화면은 World 를 읽기만 합니다. 도시를 누르면 city_clicked 신호만 보냅니다.

## 도시를 왼쪽 클릭했을 때
signal city_clicked(city_id: int)
## 도시를 두 번 클릭했을 때 (도시 현황으로 들어가기)
signal city_opened(city_id: int)
## 마우스를 올린 도시가 바뀌었을 때 (-1 = 없음)
signal city_hovered(city_id: int)

## 지도 좌표계 크기
const MAP_SIZE := Vector2(1000, 700)
const LAND_COLOR := Color(0.36, 0.42, 0.28)
const SEA_COLOR := Color(0.16, 0.24, 0.36)
const RIVER_COLOR := Color(0.30, 0.50, 0.80, 0.8)
const ROAD_COLOR := Color(0.80, 0.75, 0.62, 0.7)
const PLAYER_RING_COLOR := Color(1.0, 0.82, 0.2)
const SELECT_RING_COLOR := Color(1, 1, 1)
## 도시 동그라미 반지름: 기본 + sqrt(인구) × 배율
const CITY_RADIUS_BASE := 6.0
const CITY_RADIUS_PER_SQRT_POP := 0.07

## 강줄기 (지도 좌표). 모양은 대략적인 그림입니다.
const YELLOW_RIVER := [Vector2(250, 190), Vector2(330, 250), Vector2(380, 305), Vector2(450, 318),
		Vector2(560, 312), Vector2(625, 290), Vector2(680, 215), Vector2(745, 145), Vector2(800, 130)]
const YANGTZE_RIVER := [Vector2(120, 610), Vector2(240, 595), Vector2(330, 600), Vector2(440, 600),
		Vector2(560, 598), Vector2(650, 560), Vector2(760, 525), Vector2(870, 505)]
## 동쪽 바다 (지도 좌표 다각형)
const SEA := [Vector2(800, 0), Vector2(1000, 0), Vector2(1000, 700), Vector2(900, 700), Vector2(880, 560),
		Vector2(860, 470), Vector2(840, 420), Vector2(880, 330), Vector2(840, 260), Vector2(790, 200), Vector2(790, 120)]

var world: World
var selected_city := 0
var hovered_city := -1


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func show_world(p_world: World) -> void:
	world = p_world
	queue_redraw()


## 지도 좌표 → 화면 좌표 (가로세로 비율을 지키며 가운데 맞춤)
func to_screen(p: Vector2) -> Vector2:
	return _origin() + p * _scale()


func _scale() -> float:
	return minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)


func _origin() -> Vector2:
	return (size - MAP_SIZE * _scale()) / 2.0


func city_radius(city: CityData) -> float:
	var pop := maxf(city.census.population, 0)
	return (CITY_RADIUS_BASE + sqrt(pop) * CITY_RADIUS_PER_SQRT_POP) * maxf(_scale(), 0.6)


## 화면 위치에 있는 도시 ID (-1 = 없음)
func city_at(screen_pos: Vector2) -> int:
	if world == null:
		return -1
	for city in world.cities:
		if screen_pos.distance_to(to_screen(city.world_pos)) <= city_radius(city) + 4.0:
			return city.id
	return -1


func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseMotion:
		var c := city_at(event.position)
		if c != hovered_city:
			hovered_city = c
			city_hovered.emit(c)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var c := city_at(event.position)
		if c < 0:
			return
		if event.double_click:
			city_opened.emit(c)
		else:
			city_clicked.emit(c)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SEA_COLOR)
	draw_rect(Rect2(_origin(), MAP_SIZE * _scale()), LAND_COLOR)
	var sea := PackedVector2Array()
	for p in SEA:
		sea.append(to_screen(p))
	draw_colored_polygon(sea, SEA_COLOR)
	_draw_river(YELLOW_RIVER, "황하")
	_draw_river(YANGTZE_RIVER, "장강")
	if world == null:
		return
	_draw_roads()
	for city in world.cities:
		_draw_city(city)


func _draw_river(points: Array, label: String) -> void:
	var line := PackedVector2Array()
	for p in points:
		line.append(to_screen(p))
	draw_polyline(line, RIVER_COLOR, maxf(3.0 * _scale(), 2.0), true)
	draw_string(get_theme_default_font(), line[1] + Vector2(4, -6), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RIVER_COLOR.lightened(0.3))


## 길: 선 + 가운데 행군 일수
func _draw_roads() -> void:
	var font := get_theme_default_font()
	for road in world.roads:
		var a := to_screen(world.cities[road.x].world_pos)
		var b := to_screen(world.cities[road.y].world_pos)
		draw_line(a, b, ROAD_COLOR, 2.0, true)
		var mid := (a + b) / 2.0
		draw_string(font, mid + Vector2(-8, 4), "%d일" % Realms.travel_days(world, road.x, road.y),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.92, 0.8, 0.85))


## 도시: 세력 색 동그라미 + 테두리 + 이름·인구
func _draw_city(city: CityData) -> void:
	var p := to_screen(city.world_pos)
	var r := city_radius(city)
	draw_circle(p, r, Realms.realm_color(world, city.realm))
	if city.realm == world.player_realm:
		draw_arc(p, r + 2.0, 0, TAU, 32, PLAYER_RING_COLOR, 3.0, true)
	else:
		draw_arc(p, r, 0, TAU, 32, Color(0, 0, 0, 0.6), 1.5, true)
	if city.id == selected_city:
		draw_arc(p, r + 6.0, 0, TAU, 32, SELECT_RING_COLOR, 2.0, true)
	elif city.id == hovered_city:
		draw_arc(p, r + 5.0, 0, TAU, 32, Color(1, 1, 1, 0.5), 1.5, true)
	var font := get_theme_default_font()
	var name_pos := p + Vector2(r + 4.0, -2)
	draw_string_outline(font, name_pos, city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.8))
	draw_string(font, name_pos, city.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	var pop_text := "%.1f만" % (city.census.population / 10000.0)
	var pop_pos := p + Vector2(r + 4.0, 14)
	draw_string_outline(font, pop_pos, pop_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
	draw_string(font, pop_pos, pop_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 0.9))
