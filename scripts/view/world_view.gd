class_name WorldView
extends Control
## 하나로 이어진 지도 (Phase 4-②). 전국 지도와 도시 지도가 한 화면에 이어져 있습니다.
##
## - 멀리서 보면: 실제 지형 바탕 그림·후한 시대 강줄기·지명(TerrainPainter), 도시 사이 길, 세력 색 동그라미(도시)
## - 휠로 확대하면: 도시 동그라미 자리에 그 도시의 격자 지도(성벽·해자·농지·건물)가 그대로 나타남
##   (도시 칸 하나가 CITY_DETAIL_MIN_TILE_PX 픽셀보다 커질 때부터)
## 좌표: 전국 지도 좌표(1칸 = 1.4km, 크기는 world_map.json 의 size). 도시 지도는 도시 위치를 가운데로 하여
##       칸 하나 = GameConfig.CITY_TILE_WORLD_UNITS 크기로 놓입니다.
## 조작: 휠 = 확대/축소(마우스 위치 기준), 오른쪽·가운데 버튼 끌기 = 이동,
##       왼쪽 클릭 = 도시 고르기 / 확대된 도시 칸 누르기(건설),
##       성 위에서 더 확대하거나 두 번 클릭 = 입체 성 화면으로, 들판 전투도 같음 (MapStage)
## 군대(Phase 4-③): 길 위의 세력 색 깃발 + 인원. 전투: 멀리서는 ⚔ 표시, 가까이서는 입체 화면, [평면 보기]면 블록(BattlePainter)
## World 를 읽기만 하고, 누른 것은 신호로만 알립니다.

## 도시(동그라미 또는 도시 안 칸)를 눌렀을 때
signal city_clicked(city_id: int)
## 성 위에서 충분히 확대했거나 성으로 날아가 닿았을 때 (입체 성 화면으로, MapStage)
signal city_entered(city_id: int)
## 들판 전투 자리에서 충분히 확대했거나 그 전투로 날아가 닿았을 때 (입체 들판 화면으로, MapStage)
signal battle_entered(wb: WarBattle)
## 확대했다가 도시 격자가 안 보일 만큼 물러났을 때
signal zoomed_out
## 확대된 도시의 칸을 눌렀을 때 (건설용)
signal tile_clicked(city_id: int, x: int, y: int)
## 마우스 아래 도시·칸이 바뀌었을 때 (도시 없음 = -1, 칸 없음 = -1,-1)
signal hover_changed(city_id: int, x: int, y: int)
## 도시 밖 들판 위의 지형 칸(1.4km)이 바뀔 때 (지도 좌표 정수 칸)
signal field_hovered(cell: Vector2i)
## 전투 표시(멀리서 본 ⚔)를 눌렀을 때 (Phase 4-③)
signal battle_clicked(wb: WarBattle)
## 자리 고르기 모드에서 지도를 눌렀을 때 (척후 보낼 자리, Phase 4-⑥)
signal point_picked(world_pos: Vector2)

## 지도 바깥(빈 곳) 색: 바다 색과 비슷하게
const SEA_COLOR := Color(0.14, 0.22, 0.34)
const PLAYER_RING_COLOR := Color(1.0, 0.82, 0.2)
## 현 이름·현 사이 길 일수를 보이기 시작하는 확대 정도 (전국을 볼 때 글자가 겹치지 않게)
const COUNTY_LABEL_ZOOM := 2.4
const _BATTLE_ICON_OFFSET := Vector2(0, -26)

var world: World
var selected_city := 0
## 확대 정도: 지도 좌표 1칸이 화면 몇 픽셀인지
var zoom := 1.0
## 지도 좌표 (0,0) 이 화면 어디에 그려지는지
var origin := Vector2.ZERO

## 지도 전체 크기 (지도 좌표). world_map.json 의 size 에서 읽음
var map_size := Vector2(1000, 700)
## 지형(바탕 그림·강·호수·지명)을 그리는 붓
var _terrain := TerrainPainter.new()
var _dragging := false
var _hover_city := -1
var _hover_tile := Vector2i(-1, -1)
var _hover_cell := Vector2i(-1, -1)
## 마우스 아래 전국 지도 좌표 (들판 정보 한 줄용)
var hover_world := Vector2.ZERO
## 사용자가 확대·이동을 한 번이라도 했는지 (하기 전에는 창 크기가 바뀔 때마다 전국에 맞춤)
var _user_moved := false
## 날아가는 중인 움직임 (새로 움직이면 멈춤)
var _fly: Tween
## true 면 다음 왼쪽 클릭이 도시 고르기 대신 point_picked 를 보냄 (척후 자리 고르기)
var pick_point_mode := false


func _init() -> void:
	clip_contents = true
	# 바탕 그림을 크게 줄여 볼 때도 자글거리지 않게 밉맵 사용
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	# 도시 칸 그림 묶음을 한 번 그려 둠 (다 그려지면 스스로 사라지고 지도를 다시 그림)
	var atlas := CityTileAtlas.new()
	atlas.tree_exited.connect(queue_redraw)
	add_child(atlas)
	# 도시 지도 한 장 그림 보관함 (멀리서 볼 때 빠르게)
	var cache := CityMapCache.new()
	cache.updated.connect(queue_redraw)
	add_child(cache)
	_terrain.setup(DataLoader.load_world_map())
	map_size = _terrain.map_size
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
	return minf(size.x / map_size.x, size.y / map_size.y) * 0.9

## 전국이 한눈에 보이게
func fit_all() -> void:
	zoom = minf(size.x / map_size.x, size.y / map_size.y)
	origin = (size - map_size * zoom) / 2.0
	queue_redraw()


## 마우스 위치를 기준으로 확대/축소 (마우스 아래 땅이 제자리에 있도록)
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	_user_moved = true
	_stop_flying()
	var anchor := to_world(screen_pos)
	zoom = clampf(zoom * factor, _min_zoom(), GameConfig.WORLD_ZOOM_MAX)
	origin = screen_pos - anchor * zoom
	queue_redraw()
	if factor < 1.0 and not is_detailed():
		zoomed_out.emit()
	elif factor > 1.0 and tile_px() >= GameConfig.ISO_ENTER_TILE_PX:
		var wb := field_battle_at(anchor)
		var c := nearest_city(anchor)
		if wb != null:  # 성 바로 앞에서 벌어지는 들판 전투면 전투가 먼저
			battle_entered.emit(wb)
		elif c >= 0:
			city_entered.emit(c)


## 도시로 부드럽게 날아가기 (그 도시가 화면 가운데, 도시 칸이 FLY_TO_TILE_PX 크기)
func fly_to(city_id: int) -> void:
	fly_to_point(world.cities[city_id].world_pos).finished.connect(func() -> void: city_entered.emit(city_id))


func fly_to_battle(wb: WarBattle) -> void:
	fly_to_point(wb.world_pos).finished.connect(func() -> void: battle_entered.emit(wb))


## 이 성을 가운데에 두고 봄 (날아가지 않고 바로). 기본은 입체로 넘어가기 직전 크기
func look_at_city(city_id: int, px := GameConfig.ISO_LEAVE_TILE_PX) -> void:
	look_at_point(world.cities[city_id].world_pos, px)


func look_at_point(p: Vector2, px := GameConfig.ISO_LEAVE_TILE_PX) -> void:
	_user_moved = true
	_stop_flying()
	zoom = px / GameConfig.CITY_TILE_WORLD_UNITS
	origin = size / 2.0 - p * zoom
	queue_redraw()


func _stop_flying() -> void:
	if _fly != null and _fly.is_valid():
		_fly.kill()


## 지도 위 한 점으로 날아가기 (전투 자리 등)
func fly_to_point(center: Vector2) -> Tween:
	_user_moved = true
	_stop_flying()
	var target_zoom := GameConfig.FLY_TO_TILE_PX / GameConfig.CITY_TILE_WORLD_UNITS
	var start_zoom := zoom
	var start_center := to_world(size / 2.0)
	_fly = create_tween()
	_fly.tween_method(func(t: float) -> void:
		# 확대는 곱셈으로 바뀌므로 로그 공간에서 섞어야 속도가 고르게 보임
		zoom = exp(lerpf(log(start_zoom), log(target_zoom), t))
		var c := start_center.lerp(center, t)
		origin = size / 2.0 - c * zoom
		queue_redraw(), 0.0, 1.0, GameConfig.FLY_TO_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _fly


# ─────────────────────────────────────────────
# 마우스 아래 찾기
# ─────────────────────────────────────────────

## 지도 좌표 p 를 도시 지도 안에 품은 성 (이웃 성끼리 땅이 겹치면 더 가까운 성, 없으면 -1)
func nearest_city(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for city in world.cities:
		var d := p.distance_squared_to(city.world_pos)
		if d < best_d and Rect2(city_map_origin(city), Vector2(city.map.width, city.map.height) * GameConfig.CITY_TILE_WORLD_UNITS).has_point(p):
			best = city.id
			best_d = d
	return best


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
		if screen_pos.distance_to(to_screen(city.world_pos)) <= CityIconPainter.radius(zoom, city) + 4.0:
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
			_stop_flying()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and pick_point_mode:
			pick_point_mode = false
			point_picked.emit(to_world(mb.position))
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var wb := battle_at(mb.position)
			if wb != null:
				battle_clicked.emit(wb)
				if mb.double_click:
					if wb.kind == WarBattle.Kind.SIEGE:
						fly_to(wb.city)
					else:
						fly_to_battle(wb)
				accept_event()
				return
			var hit := pick(mb.position)
			if hit.x >= 0:
				if mb.double_click:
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
		if hit.x < 0:
			var w := to_world(mm.position)
			hover_world = w
			var cell := Vector2i(floori(w.x), floori(w.y))
			var bt := field_battle_tile(w)
			if bt.x >= 0:
				cell = Vector2i(-1000 - bt.x, bt.y)  # 전장 칸이 바뀔 때마다 알림
			if cell != _hover_cell:
				_hover_cell = cell
				field_hovered.emit(cell)


# ── 그리기 ──────────────────────────────────

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BG)
	draw_rect(Rect2(origin.x, 0, size.x - origin.x, size.y), SEA_COLOR)  # 지도 동쪽 밖은 바다
	_terrain.draw(self, origin, zoom, size, get_theme_default_font())
	if world == null:
		return
	RoadPainter.draw(self, world)
	if zoom >= COUNTY_LABEL_ZOOM:
		ArmyPainter.draw_waterways(self, world)
	var detailed := is_detailed()
	if detailed:
		for city in world.cities:
			_draw_city_detail(city)
	else:
		for city in world.cities:
			CityIconPainter.draw_far(self, world, city, city.id == selected_city, city.id == _hover_city)
		if zoom >= COUNTY_LABEL_ZOOM:
			ArmyPainter.draw_key_ports(self, world)
		CityIconPainter.draw_labels(self, world, selected_city, _hover_city)
	# 군대·영채·전투: 내 편이거나 내 시야 안에 있는 것만 (Vision, 전장의 안개)
	var me := world.player_realm
	for depot in world.war.depots:
		if Vision.sees_depot(world, me, depot):
			ArmyPainter.draw_depot(self, world, depot)
	for wb in world.war.battles:
		if Vision.sees_battle(world, me, wb):
			_draw_battle(wb, detailed)
	for army in world.war.armies:
		if (army.state == Army.State.MARCH or army.state == Army.State.WAIT or army.state == Army.State.CAMP
				or army.state == Army.State.BLOCKADE or army.state == Army.State.MUSTER) \
				and Vision.sees_army(world, me, army):
			ArmyPainter.draw_army(self, world, army)
	# 척후(내 것만)와 백성이 알려 온 적의 자리 (Phase 4-⑥)
	for scout in world.war.scouts:
		if scout.realm == me:
			ArmyPainter.draw_scout(self, scout)
	for r in world.war.reports:
		if r.get("kind", "") != "domestic":  # 식량·기근 알림은 적 표시가 아니므로 지도에 안 그림
			ArmyPainter.draw_report(self, world, r)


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
	draw_label(rect.position + Vector2(4, -8), "%s (%s) 인구 %s명" % [city.name, Realms.realm_name(world, city.realm),
			ReportStyle.comma(city.census.population)], 18, Color.WHITE)


func draw_label(pos: Vector2, text: String, font_size: int, color: Color) -> void:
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


## 지도 좌표 아래 야전 상세 격자 칸. (칸 x, 칸 y) 없으면 (-1, -1). 확대했을 때만
func field_battle_tile(w: Vector2) -> Vector2i:
	var wb := field_battle_at(w)
	if wb == null:
		return Vector2i(-1, -1)
	var local := (w - battle_origin(wb)) / GameConfig.CITY_TILE_WORLD_UNITS
	return Vector2i(int(local.x), int(local.y))


## 지도 좌표 아래 야전 (내 시야 안의 것만, 없으면 null)
func field_battle_at(w: Vector2) -> WarBattle:
	if world == null or not is_detailed():
		return null
	for wb in world.war.battles:
		if not IsoFieldView.can_show(world, wb):
			continue
		var local := (w - battle_origin(wb)) / GameConfig.CITY_TILE_WORLD_UNITS
		if local.x >= 0 and local.y >= 0 and local.x < wb.battle.width and local.y < wb.battle.height:
			return wb
	return null


func _draw_battle(wb: WarBattle, detailed: bool) -> void:
	if detailed:
		var top_left := to_screen(battle_origin(wb))  # 화면 밖 전투는 그리지 않음 (좌표가 너무 커서 작은 도형이 깨짐)
		if Rect2(top_left, Vector2(wb.battle.width, wb.battle.height) * tile_px()).intersects(Rect2(Vector2.ZERO, size)):
			BattlePainter.draw_battle(self, wb.battle, top_left, tile_px())
		return
	ArmyPainter.draw_battle_icon(self, world, wb, to_screen(wb.world_pos) + _BATTLE_ICON_OFFSET)
