class_name WorldView
extends Control
## 하나로 이어진 지도 (Phase 4-②). 전국 지도와 도시 지도가 한 화면에 이어져 있습니다.
##
## - 멀리서 보면: 땅·바다·강·산, 도시 사이 길, 세력 색 동그라미(도시)
## - 휠로 확대하면: 도시 동그라미 자리에 그 도시의 격자 지도(성벽·해자·농지·건물)가 그대로 나타남
##   (도시 칸 하나가 CITY_DETAIL_MIN_TILE_PX 픽셀보다 커질 때부터)
## 좌표: 전국 지도 좌표(가로 0~1000, 세로 0~700). 도시 지도는 도시 위치를 가운데로 하여
##       칸 하나 = GameConfig.CITY_TILE_WORLD_UNITS 크기로 놓입니다.
## 조작: 휠 = 확대/축소(마우스 위치 기준), 오른쪽·가운데 버튼 끌기 = 이동,
##       왼쪽 클릭 = 도시 고르기 / 확대된 도시 칸 누르기(건설), 두 번 클릭 = 그 도시로 날아가기
## 군대(Phase 4-③): 길 위의 세력 색 깃발 + 인원. 전투: 멀리서는 ⚔ 표시, 가까이서는 백인단 블록(BattlePainter)
## 이 화면은 World 를 읽기만 하고, 누른 것은 신호로만 알립니다.

## 도시(동그라미 또는 도시 안 칸)를 눌렀을 때
signal city_clicked(city_id: int)
## 확대된 도시의 칸을 눌렀을 때 (건설용)
signal tile_clicked(city_id: int, x: int, y: int)
## 마우스 아래 도시·칸이 바뀌었을 때 (도시 없음 = -1, 칸 없음 = -1,-1)
signal hover_changed(city_id: int, x: int, y: int)
## 전투 표시(멀리서 본 ⚔)를 눌렀을 때 (Phase 4-③)
signal battle_clicked(wb: WarBattle)

const MAP_SIZE := Vector2(1000, 700)
const LAND_COLOR := Color(0.36, 0.42, 0.28)
const SEA_COLOR := Color(0.16, 0.24, 0.36)
const RIVER_COLOR := Color(0.30, 0.50, 0.80, 0.85)
const MOUNTAIN_COLOR := Color(0.45, 0.36, 0.25, 0.75)
const ROAD_COLOR := Color(0.80, 0.75, 0.62, 0.7)
const LABEL_COLOR := Color(0.95, 0.92, 0.8, 0.85)
const PLAYER_RING_COLOR := Color(1.0, 0.82, 0.2)
## 멀리서 볼 때 도시 동그라미 반지름(픽셀): 기본 + sqrt(인구) × 배율
const CITY_RADIUS_BASE := 6.0
const CITY_RADIUS_PER_SQRT_POP := 0.07

var world: World
var selected_city := 0
## 확대 정도: 지도 좌표 1칸이 화면 몇 픽셀인지
var zoom := 1.0
## 지도 좌표 (0,0) 이 화면 어디에 그려지는지
var origin := Vector2.ZERO

var _terrain: Dictionary = {}
var _dragging := false
var _hover_city := -1
var _hover_tile := Vector2i(-1, -1)
## 사용자가 확대·이동을 한 번이라도 했는지 (하기 전에는 창 크기가 바뀔 때마다 전국에 맞춤)
var _user_moved := false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_terrain = DataLoader.load_world_map()
	resized.connect(func() -> void:
		if not _user_moved and size.x > 0:
			fit_all())


func show_world(p_world: World) -> void:
	world = p_world
	queue_redraw()


# ─────────────────────────────────────────────
# 좌표 바꾸기
# ─────────────────────────────────────────────

func to_screen(p: Vector2) -> Vector2:
	return origin + p * zoom


func to_world(screen: Vector2) -> Vector2:
	return (screen - origin) / zoom


## 도시 칸 하나의 화면 크기(픽셀)
func tile_px() -> float:
	return zoom * GameConfig.CITY_TILE_WORLD_UNITS


## 도시 격자 지도의 칸 (0,0) 왼쪽 위가 지도 좌표로 어디인지
static func city_map_origin(city: CityData) -> Vector2:
	return city.world_pos - (Vector2(city.map.center) + Vector2(0.5, 0.5)) * GameConfig.CITY_TILE_WORLD_UNITS


## 지금 확대 정도로 도시 안(격자)을 그리는지
func is_detailed() -> bool:
	return tile_px() >= GameConfig.CITY_DETAIL_MIN_TILE_PX


func _min_zoom() -> float:
	return minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y) * 0.9


## 전국이 한눈에 보이게
func fit_all() -> void:
	zoom = minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)
	origin = (size - MAP_SIZE * zoom) / 2.0
	queue_redraw()


## 마우스 위치를 기준으로 확대/축소 (마우스 아래 땅이 제자리에 있도록)
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	_user_moved = true
	var anchor := to_world(screen_pos)
	zoom = clampf(zoom * factor, _min_zoom(), GameConfig.WORLD_ZOOM_MAX)
	origin = screen_pos - anchor * zoom
	queue_redraw()


## 도시로 부드럽게 날아가기 (그 도시가 화면 가운데, 도시 칸이 FLY_TO_TILE_PX 크기)
func fly_to(city_id: int) -> void:
	fly_to_point(world.cities[city_id].world_pos)


## 지도 위 한 점으로 날아가기 (전투 자리 등)
func fly_to_point(center: Vector2) -> void:
	_user_moved = true
	var target_zoom := GameConfig.FLY_TO_TILE_PX / GameConfig.CITY_TILE_WORLD_UNITS
	var start_zoom := zoom
	var start_center := to_world(size / 2.0)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		# 확대는 곱셈으로 바뀌므로 로그 공간에서 섞어야 속도가 고르게 보임
		zoom = exp(lerpf(log(start_zoom), log(target_zoom), t))
		var c := start_center.lerp(center, t)
		origin = size / 2.0 - c * zoom
		queue_redraw(), 0.0, 1.0, GameConfig.FLY_TO_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ─────────────────────────────────────────────
# 마우스 아래 찾기
# ─────────────────────────────────────────────

func city_radius(city: CityData) -> float:
	return CITY_RADIUS_BASE + sqrt(maxf(city.census.population, 0)) * CITY_RADIUS_PER_SQRT_POP


## 화면 위치의 도시와 칸. 반환: Vector3i(도시, x, y), 없으면 도시 = -1, 칸 = -1
func pick(screen_pos: Vector2) -> Vector3i:
	if world == null:
		return Vector3i(-1, -1, -1)
	if is_detailed():
		var p := to_world(screen_pos)
		for city in world.cities:
			var t := ((p - city_map_origin(city)) / GameConfig.CITY_TILE_WORLD_UNITS).floor()
			if city.map.in_bounds(int(t.x), int(t.y)):
				return Vector3i(city.id, int(t.x), int(t.y))
		return Vector3i(-1, -1, -1)
	for city in world.cities:
		if screen_pos.distance_to(to_screen(city.world_pos)) <= city_radius(city) + 4.0:
			return Vector3i(city.id, -1, -1)
	return Vector3i(-1, -1, -1)


func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, GameConfig.WORLD_ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, 1.0 / GameConfig.WORLD_ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var wb := battle_at(mb.position)
			if wb != null:
				battle_clicked.emit(wb)
				if mb.double_click:
					fly_to_point(wb.world_pos)
				accept_event()
				return
			var hit := pick(mb.position)
			if hit.x >= 0:
				if mb.double_click and hit.y < 0:
					fly_to(hit.x)
				city_clicked.emit(hit.x)
				if hit.y >= 0:
					tile_clicked.emit(hit.x, hit.y, hit.z)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_user_moved = true
			origin += mm.relative
			queue_redraw()
		var hit := pick(mm.position)
		var tile := Vector2i(hit.y, hit.z)
		if hit.x != _hover_city or tile != _hover_tile:
			_hover_city = hit.x
			_hover_tile = tile
			hover_changed.emit(hit.x, hit.y, hit.z)
			queue_redraw()


# ─────────────────────────────────────────────
# 그리기
# ─────────────────────────────────────────────

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SEA_COLOR)
	draw_rect(Rect2(origin, MAP_SIZE * zoom), LAND_COLOR)
	_draw_polygon(_terrain.get("sea", []), SEA_COLOR)
	for m in _terrain.get("mountains", []):
		_draw_polygon(m.points, MOUNTAIN_COLOR)
		_draw_area_name(m.points, m.name, Color(0.9, 0.8, 0.6, 0.8))
	for l in _terrain.get("lakes", []):
		_draw_polygon(l.points, SEA_COLOR.lightened(0.2))
	for r in _terrain.get("rivers", []):
		_draw_river(r.points, r.name)
	if world == null:
		return
	_draw_roads()
	var detailed := is_detailed()
	for city in world.cities:
		if detailed:
			_draw_city_detail(city)
		else:
			_draw_city_dot(city)
	for wb in world.war.battles:
		_draw_battle(wb, detailed)
	for army in world.war.armies:
		if army.state == Army.State.MARCH or army.state == Army.State.WAIT:
			_draw_army(army)


func _draw_polygon(points: Array, color: Color) -> void:
	if points.size() < 3:
		return
	var poly := PackedVector2Array()
	for p in points:
		poly.append(to_screen(Vector2(p[0], p[1])))
	draw_colored_polygon(poly, color)


## 산 이름: 다각형 점들의 평균 위치에
func _draw_area_name(points: Array, text: String, color: Color) -> void:
	var c := Vector2.ZERO
	for p in points:
		c += Vector2(p[0], p[1])
	c /= maxf(points.size(), 1)
	draw_string(get_theme_default_font(), to_screen(c) - Vector2(16, -5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


## 강: 확대할수록 굵어짐 (실제 강폭 약 300m)
func _draw_river(points: Array, label: String) -> void:
	var line := PackedVector2Array()
	for p in points:
		line.append(to_screen(Vector2(p[0], p[1])))
	draw_polyline(line, RIVER_COLOR, clampf(zoom * 0.2, 2.0, 40.0), true)
	if line.size() > 1:
		draw_string(get_theme_default_font(), line[1] + Vector2(4, -8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				RIVER_COLOR.lightened(0.3))


## 길: 선 + 가운데 행군 일수 (도시 안이 보일 만큼 확대하면 숫자는 숨김)
func _draw_roads() -> void:
	var font := get_theme_default_font()
	var show_days := not is_detailed()
	var width := clampf(zoom * 0.05, 2.0, 12.0)
	for road in world.roads:
		var a := to_screen(world.cities[road.x].world_pos)
		var b := to_screen(world.cities[road.y].world_pos)
		draw_line(a, b, ROAD_COLOR, width, true)
		if show_days:
			draw_string(font, (a + b) / 2.0 + Vector2(-8, 4), "%d일" % Realms.travel_days(world, road.x, road.y),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 11, LABEL_COLOR)


## 멀리서: 세력 색 동그라미 + 테두리 + 이름·인구
func _draw_city_dot(city: CityData) -> void:
	var p := to_screen(city.world_pos)
	var r := city_radius(city)
	draw_circle(p, r, Realms.realm_color(world, city.realm))
	if city.realm == world.player_realm:
		draw_arc(p, r + 2.0, 0, TAU, 32, PLAYER_RING_COLOR, 3.0, true)
	else:
		draw_arc(p, r, 0, TAU, 32, Color(0, 0, 0, 0.6), 1.5, true)
	if city.id == selected_city:
		draw_arc(p, r + 6.0, 0, TAU, 32, Color.WHITE, 2.0, true)
	elif city.id == _hover_city:
		draw_arc(p, r + 5.0, 0, TAU, 32, Color(1, 1, 1, 0.5), 1.5, true)
	_label(p + Vector2(r + 4.0, -2), city.name, 16, Color.WHITE)
	_label(p + Vector2(r + 4.0, 14), "%.1f만" % (city.census.population / 10000.0), 12, Color(0.9, 0.9, 0.9))


## 가까이서: 도시 격자 지도 + 세력 색 테두리 + 위쪽에 이름
func _draw_city_detail(city: CityData) -> void:
	var tile := tile_px()
	var top_left := to_screen(city_map_origin(city))
	var rect := Rect2(top_left, Vector2(city.map.width, city.map.height) * tile)
	var view_rect := Rect2(Vector2.ZERO, size)
	if not rect.intersects(view_rect):
		return
	CityTilePainter.draw_map(self, city.map, top_left, tile, view_rect, get_theme_default_font())
	var frame := Realms.realm_color(world, city.realm)
	if city.realm == world.player_realm:
		frame = PLAYER_RING_COLOR
	draw_rect(rect, frame, false, 3.0 if city.id == selected_city else 1.5)
	if city.id == _hover_city and city.map.in_bounds(_hover_tile.x, _hover_tile.y):
		draw_rect(Rect2(top_left + Vector2(_hover_tile) * tile, Vector2.ONE * tile), Color.WHITE, false, 2.0)
	var title := "%s (%s) 인구 %s명" % [city.name, Realms.realm_name(world, city.realm), CityReport.comma(city.census.population)]
	_label(rect.position + Vector2(4, -8), title, 18, Color.WHITE)


func _label(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)



# ─────────────────────────────────────────────
# 군대와 전투 (Phase 4-③)
# ─────────────────────────────────────────────

## 전장 (0,0) 칸의 지도 좌표. 공성전 = 도시 격자 그대로, 야전 = 마주친 자리를 가운데로
func battle_origin(wb: WarBattle) -> Vector2:
	if wb.kind == WarBattle.Kind.SIEGE:
		return city_map_origin(world.cities[wb.city])
	return wb.world_pos - Vector2(wb.battle.width, wb.battle.height) * GameConfig.CITY_TILE_WORLD_UNITS / 2.0


## 화면 위치 가까이의 전투 표시 (멀리서 볼 때만. 가까이서는 도시·칸을 누름)
func battle_at(screen_pos: Vector2) -> WarBattle:
	if world == null or is_detailed():
		return null
	for wb in world.war.battles:
		if screen_pos.distance_to(to_screen(wb.world_pos) + _BATTLE_ICON_OFFSET) <= 14.0:
			return wb
	return null


const _BATTLE_ICON_OFFSET := Vector2(0, -26)


func _draw_battle(wb: WarBattle, detailed: bool) -> void:
	if detailed:
		BattlePainter.draw_battle(self, wb.battle, to_screen(battle_origin(wb)), tile_px())
		return
	# 멀리서: 빨간 동그라미 + ⚔ (끝난 전투는 회색)
	var p := to_screen(wb.world_pos) + _BATTLE_ICON_OFFSET
	var color := Color(0.85, 0.2, 0.15) if not wb.battle.finished else Color(0.5, 0.5, 0.5)
	draw_circle(p, 12.0, color)
	draw_arc(p, 12.0, 0, TAU, 24, Color.WHITE, 2.0, true)
	draw_string(get_theme_default_font(), p + Vector2(-8, 6), "⚔", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	_label(p + Vector2(15, 5), wb.title(world), 13, Color(1, 0.85, 0.8))


## 행군 중인 군대: 세력 색 깃발 + 가는 쪽 화살표 + 인원 (수레가 있으면 "+수레"). 수송대는 작은 수레 모양
func _draw_army(army: Army) -> void:
	var p := to_screen(army.world_pos(world))
	var color := Realms.realm_color(world, army.realm)
	if army.is_convoy():
		var box := Rect2(p + Vector2(-7, -9), Vector2(14, 8))
		draw_rect(box, Color(0.55, 0.38, 0.2))
		draw_rect(box, color, false, 2.0)
		draw_circle(p + Vector2(-4, 1), 2.5, Color(0.2, 0.15, 0.1))
		draw_circle(p + Vector2(4, 1), 2.5, Color(0.2, 0.15, 0.1))
		_label(p + Vector2(9, -2), "보급 %d" % army.carts, 11, Color(1, 0.9, 0.7))
		return
	var dir := (world.cities[army.to_city()].world_pos - world.cities[army.from_city()].world_pos).normalized()
	if dir != Vector2.ZERO:
		draw_line(p, p + dir * 22.0, Color.WHITE, 2.0, true)
		draw_circle(p + dir * 22.0, 3.0, Color.WHITE)
	draw_line(p, p + Vector2(0, -24), Color(0.2, 0.15, 0.1), 2.0)
	var flag := Rect2(p + Vector2(0, -24), Vector2(18, 12))
	draw_rect(flag, color)
	draw_rect(flag, Color.WHITE if army.realm == world.player_realm else Color(0, 0, 0, 0.7), false, 1.5)
	var text := "%d" % army.alive_count()
	if army.carts > 0:
		text += "+수레"
	if army.hauled_carts > 0:
		text += " (약탈 수레 %d)" % army.hauled_carts
	if army.mission == Army.Mission.RETURN:
		text += " (귀환)"
	elif army.state == Army.State.WAIT:
		text += " (대기)"
	_label(p + Vector2(21, -14), text, 13, Color.WHITE)
