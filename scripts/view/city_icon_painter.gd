class_name CityIconPainter
extends RefCounted
## 이 파일이 하는 일: 전국 지도를 멀리서 볼 때 도시 하나를 "작은 성곽" 모양으로 그립니다. (그래픽 개선 2026-12-15)
##
## 세력 색 네모 성벽 + 네 귀퉁이 망루 + 가운데 지붕 하나 + 그림자.
## 크기(radius)는 WorldView 의 클릭 판정에도 그대로 씁니다.
## 내 세력 도시는 금빛 테두리. 그리기만 하고 데이터는 바꾸지 않습니다.

const SHADOW := Color(0, 0, 0, 0.35)
const OUTLINE := Color(0.08, 0.07, 0.06, 0.85)
const PLAYER_OUTLINE := Color(1.0, 0.82, 0.2)
const ROOF := Color(0.16, 0.16, 0.18)


## 딸린 현이 이 반지름(픽셀)보다 작게 보이면 성곽 대신 세력 색 점
const COUNTY_ICON_MIN := 4.5
## 도시 반지름(픽셀): 기본 + sqrt(인구) × 배율. 딸린 현은 확대 정도에 따라
const CITY_RADIUS_BASE := 6.0
const CITY_RADIUS_PER_SQRT_POP := 0.07
const COUNTY_RADIUS_PER_ZOOM := 1.6
const COUNTY_RADIUS_MIN := 2.5
const COUNTY_RADIUS_MAX := 9.0


## 이 도시의 화면 반지름. 딸린 현은 작게 (2026-12-23): 멀리서는 점, 조금 확대하면 작은 성곽
static func radius(zoom: float, city: CityData) -> float:
	if Governors.is_county(city):
		return clampf(zoom * COUNTY_RADIUS_PER_ZOOM, COUNTY_RADIUS_MIN, COUNTY_RADIUS_MAX)
	return CITY_RADIUS_BASE + sqrt(maxf(city.census.population, 0)) * CITY_RADIUS_PER_SQRT_POP


## 멀리서 본 도시 하나: 성곽 모양 + 고른 도시 표시 + 이름·인구.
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
		draw(v, p, r, Realms.realm_color(world, city.realm), mine)
	if selected:
		v.draw_arc(p, r * 1.3 + 4.0, 0, TAU, 32, Color.WHITE, 2.0, true)
	elif hovered:
		v.draw_arc(p, r * 1.3 + 3.0, 0, TAU, 32, Color(1, 1, 1, 0.5), 1.5, true)
	if county:
		if v.zoom < WorldView.COUNTY_LABEL_ZOOM and not selected and not hovered:
			return
		v.draw_label(p + Vector2(r + 3.0, -1), city.name, 13, Color.WHITE)
		v.draw_label(p + Vector2(r + 3.0, 12), "%d명" % int(city.census.population), 11, Color(0.9, 0.9, 0.9))
	else:
		v.draw_label(p + Vector2(r + 4.0, -2), city.name, 16, Color.WHITE)
		if v.zoom >= WorldView.COUNTY_LABEL_ZOOM * 0.5 or city.seat < 0:  # 전국을 볼 때 군치소끼리 글자가 겹치지 않게
			v.draw_label(p + Vector2(r + 4.0, 14), "%.1f만" % (city.census.population / 10000.0), 12, Color(0.9, 0.9, 0.9))
	if not mine and not Intel.knows_city(world, world.player_realm, city.id):
		v.draw_label(p + Vector2(-4, 5), "?", 14, Color(1, 1, 1, 0.8))  # 정보망 밖 (Phase 4-⑥)


## p = 도시 화면 위치, r = 반지름(픽셀), color = 세력 색, mine = 내 세력 도시인지
static func draw(ci: CanvasItem, p: Vector2, r: float, color: Color, mine: bool) -> void:
	var half := r * 0.85
	var body := Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0)
	ci.draw_rect(Rect2(body.position + Vector2(2, 3), body.size), SHADOW)
	# 성벽 (안쪽은 조금 밝은 마당)
	ci.draw_rect(body, color.darkened(0.15))
	var yard := body.grow(-maxf(r * 0.22, 2.0))
	ci.draw_rect(yard, color.lightened(0.25))
	# 망루 네 개
	var tw := maxf(r * 0.42, 3.0)
	for corner in [body.position, Vector2(body.end.x, body.position.y), Vector2(body.position.x, body.end.y), body.end]:
		var tower := Rect2(corner - Vector2(tw, tw) / 2.0, Vector2(tw, tw))
		ci.draw_rect(tower, color.darkened(0.3))
		ci.draw_rect(tower, OUTLINE, false, 1.0)
	# 가운데 관청 지붕
	var rw := yard.size.x * 0.42
	ci.draw_colored_polygon(PackedVector2Array([
		p + Vector2(-rw, rw * 0.35), p + Vector2(rw, rw * 0.35),
		p + Vector2(rw * 0.6, -rw * 0.45), p + Vector2(-rw * 0.6, -rw * 0.45)]), ROOF)
	# 테두리 (내 도시는 금빛 두 줄)
	if mine:
		ci.draw_rect(body.grow(2.0), PLAYER_OUTLINE, false, 3.0)
	else:
		ci.draw_rect(body, OUTLINE, false, 1.5)
