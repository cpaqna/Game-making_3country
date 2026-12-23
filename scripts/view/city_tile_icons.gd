class_name CityTileIcons
extends RefCounted
## 이 파일이 하는 일: 도시 칸 위에 올리는 작은 그림(집·관청·나무·물결·밭고랑 등)을 도형으로 그립니다.
##
## 그림 종류(V)마다 한 번씩 아틀라스(CityTileAtlas)에 미리 그려 두고, 칸을 그릴 때는 pick() 으로 고른 그림을 붙입니다.
## (칸마다 도형을 새로 그리면 느려서, 2026-12-15 그래픽 개선)
## 그림 파일이 생기면 이 파일만 텍스처 그리기로 바꾸면 됩니다.
## 모든 좌표는 칸 안의 비율(0~1)로 적고 _pt() 로 화면 좌표로 바꿉니다.
## 그리기만 하고 데이터는 바꾸지 않습니다.

## 자주 쓰는 색
const SHADOW := Color(0, 0, 0, 0.22)
const ROOF_TILE := Color(0.28, 0.30, 0.34)     # 기와 지붕 (짙은 회청)
const ROOF_THATCH := Color(0.62, 0.50, 0.30)   # 초가 지붕
const WALL_PLASTER := Color(0.88, 0.84, 0.72)  # 회벽
const PILLAR_RED := Color(0.66, 0.16, 0.12)    # 붉은 기둥 (관청)
const GOLD := Color(0.92, 0.74, 0.30)
const DOOR := Color(0.25, 0.16, 0.10)
const WOOD := Color(0.50, 0.34, 0.18)
const TREE_DARK := Color(0.14, 0.30, 0.14)
const TREE_LIGHT := Color(0.30, 0.50, 0.24)
const WAVE := Color(0.70, 0.82, 0.92, 0.55)


## 그림 종류 (아틀라스 칸 하나 = 종류 하나). 같은 종류는 미리 한 번만 그려 두고 칸마다 붙여 씀 → 빠름
enum V {
	FOREST_0, FOREST_1, FOREST_2, FOREST_3, HILL_0, HILL_1, WATER_0, WATER_1, GRASS_0, GRASS_1,
	HOUSE_TILE_0, HOUSE_TILE_1, HOUSE_THATCH_0, HOUSE_THATCH_1, SCHOOL, GOVERNOR, BARRACKS_0, BARRACKS_1,
	GRANARY, MARKET_0, MARKET_1, FARM_V_0, FARM_V_1, FARM_H_0, FARM_H_1, DOCK, MANOR, WALL, GATE,
	ROAD_0, ROAD_1, MOUNTAIN, MARSH, PASTURE,
	COUNT,
}


## 칸에 붙일 그림 종류 고르기. 그림이 없으면 -1
## h = 칸마다 늘 같은 0~1 무늬 값, t = 칸 화면 크기
static func pick(map: CityMap, x: int, y: int, s: int, terrain: int, h: float, t: float) -> int:
	var two := 0 if h < 0.5 else 1
	match s:
		CityMap.Structure.NONE:
			match terrain:
				CityMap.Terrain.FOREST:
					return V.FOREST_0 + mini(int(h * 4.0), 3)
				CityMap.Terrain.HILL:
					return V.HILL_0 + two
				CityMap.Terrain.RIVER:
					return V.WATER_0 + two
			if map.is_inside_wall(x, y) or h >= 0.35 or t < 14.0:
				return -1
			return V.GRASS_0 + (0 if h < 0.17 else 1)
		CityMap.Structure.HOUSING:
			return (V.HOUSE_TILE_0 if h < 0.55 else V.HOUSE_THATCH_0) + (0 if fmod(h * 7.0, 1.0) < 0.5 else 1)
		CityMap.Structure.SCHOOL:
			return V.SCHOOL
		CityMap.Structure.GOVERNOR:
			return V.GOVERNOR
		CityMap.Structure.BARRACKS:
			return V.BARRACKS_0 + two
		CityMap.Structure.GRANARY:
			return V.GRANARY
		CityMap.Structure.MARKET:
			return V.MARKET_0 + two
		CityMap.Structure.FARMLAND:
			# 밭 덩어리(3칸 단위)마다 고랑 방향을 바꿔 조각보처럼
			var vertical := (floori(x / 3.0) + floori(y / 3.0)) % 2 == 0
			return (V.FARM_V_0 if vertical else V.FARM_H_0) + (0 if h < 0.6 else 1)
		CityMap.Structure.DOCK:
			return V.DOCK
		CityMap.Structure.PASTURE:
			return V.PASTURE
		CityMap.Structure.MANOR:
			return V.MANOR
		CityMap.Structure.WALL:
			return V.WALL
		CityMap.Structure.GATE:
			return V.GATE
		CityMap.Structure.MOAT:
			return V.WATER_0 + two
		CityMap.Structure.ROAD:
			return V.ROAD_0 + two
	return -1


## 아틀라스에 그림 종류 하나를 그림 (r = 아틀라스 안 칸 자리, t = 칸 크기)
static func draw_variant(ci: CanvasItem, v: int, r: Rect2, t: float) -> void:
	match v:
		V.FOREST_0, V.FOREST_1, V.FOREST_2, V.FOREST_3:
			_trees(ci, r, t, v - V.FOREST_0)
		V.HILL_0, V.HILL_1:
			_hill(ci, r, t, 0.2 + (v - V.HILL_0) * 0.6)
		V.WATER_0, V.WATER_1:
			_waves(ci, r, t, 0.2 + (v - V.WATER_0) * 0.6)
		V.GRASS_0, V.GRASS_1:
			_grass(ci, r, t, 0.08 + (v - V.GRASS_0) * 0.2)
		V.HOUSE_TILE_0, V.HOUSE_TILE_1:
			_house(ci, r, t, ROOF_TILE, 0.2 + (v - V.HOUSE_TILE_0) * 0.6)
		V.HOUSE_THATCH_0, V.HOUSE_THATCH_1:
			_house(ci, r, t, ROOF_THATCH, 0.2 + (v - V.HOUSE_THATCH_0) * 0.6)
		V.SCHOOL:
			_house(ci, r, t, Color(0.20, 0.45, 0.42), 0.5)
			_dot(ci, r, t, Vector2(0.5, 0.26), 0.05, GOLD)  # 지붕 위 장식
		V.GOVERNOR:
			_hall(ci, r, t)
		V.BARRACKS_0, V.BARRACKS_1:
			_tent(ci, r, t, 0.2 + (v - V.BARRACKS_0) * 0.6)
		V.GRANARY:
			_granary(ci, r, t)
		V.MARKET_0, V.MARKET_1:
			_stall(ci, r, t, 0.2 + (v - V.MARKET_0) * 0.6)
		V.FARM_V_0, V.FARM_V_1:
			_furrows(ci, r, t, true, v == V.FARM_V_1)
		V.FARM_H_0, V.FARM_H_1:
			_furrows(ci, r, t, false, v == V.FARM_H_1)
		V.DOCK:
			_waves(ci, r, t, 0.3)
			_dock(ci, r, t)
		V.MANOR:
			_manor(ci, r, t, 0.3)
		V.PASTURE:
			# 목축지: 풀밭 + 울타리 한 줄 + 가축 두 마리 (점)
			_grass(ci, r, t, 0.3)
			ci.draw_line(_pt(r, Vector2(0.08, 0.82)), _pt(r, Vector2(0.92, 0.82)), Color(0.45, 0.32, 0.18), maxf(t * 0.04, 1.0))
			_dot(ci, r, t, Vector2(0.35, 0.5), 0.07, Color(0.42, 0.28, 0.18))
			_dot(ci, r, t, Vector2(0.62, 0.6), 0.06, Color(0.85, 0.82, 0.74))
		V.WALL:
			_wall_layers(ci, r, t)
		V.GATE:
			_wall_layers(ci, r, t)
			_gate(ci, r, t)
		V.ROAD_0, V.ROAD_1:
			_road(ci, r, t, 0.3 + (v - V.ROAD_0) * 0.5)
		V.MOUNTAIN:
			_hill(ci, r, t, 0.5)
			_poly(ci, r, [Vector2(0.2, 0.8), Vector2(0.5, 0.25), Vector2(0.8, 0.8)], Color(0.4, 0.34, 0.28, 0.6))
		V.MARSH:
			var c := _pt(r, Vector2(0.5, 0.6))
			for dx in [-0.08, 0.0, 0.08]:
				ci.draw_line(c, c + Vector2(dx * t, -t * 0.2), Color(0.2, 0.35, 0.25, 0.8), maxf(t * 0.04, 1.0))


## 화면 좌표: 칸 안 비율 (fx, fy) → 화면 점
static func _pt(r: Rect2, f: Vector2) -> Vector2:
	return r.position + f * r.size


static func _poly(ci: CanvasItem, r: Rect2, pts: Array, color: Color) -> void:
	var arr := PackedVector2Array()
	for f in pts:
		arr.append(_pt(r, f))
	ci.draw_colored_polygon(arr, color)


static func _box(ci: CanvasItem, r: Rect2, from: Vector2, to: Vector2, color: Color) -> void:
	ci.draw_rect(Rect2(_pt(r, from), (to - from) * r.size), color)


static func _dot(ci: CanvasItem, r: Rect2, t: float, f: Vector2, radius: float, color: Color) -> void:
	ci.draw_circle(_pt(r, f), radius * t, color)


# ─────────────────────────────────────────────
# 지형
# ─────────────────────────────────────────────

## 나무 세 그루: 그림자 → 짙은 잎 → 밝은 잎 (종류마다 자리를 조금 옮김)
static func _trees(ci: CanvasItem, r: Rect2, t: float, seed_k: int) -> void:
	var spots := [Vector2(0.3, 0.32), Vector2(0.7, 0.42), Vector2(0.42, 0.74)]
	for k in spots.size():
		var j := CityTilePainter.hash01(seed_k * 3 + k, seed_k * 5 - k) - 0.5
		var c: Vector2 = spots[k] + Vector2(j * 0.16, -j * 0.12)
		var rad := 0.2 + j * 0.06
		_dot(ci, r, t, c + Vector2(0.05, 0.06), rad, SHADOW)
		_dot(ci, r, t, c, rad, TREE_DARK)
		_dot(ci, r, t, c + Vector2(-0.05, -0.05), rad * 0.55, TREE_LIGHT)


## 언덕: 둥근 등성이 선 두 개
static func _hill(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	var a := _pt(r, Vector2(0.3, 0.55 + (h - 0.5) * 0.2))
	ci.draw_arc(a, t * 0.22, PI * 1.1, PI * 1.9, 8, Color(0.36, 0.30, 0.20, 0.7), maxf(t * 0.06, 1.0))
	ci.draw_arc(a + Vector2(t * 0.38, t * 0.18), t * 0.18, PI * 1.1, PI * 1.9, 8, Color(0.36, 0.30, 0.20, 0.6), maxf(t * 0.05, 1.0))


## 풀밭: 작은 풀 포기 하나
static func _grass(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	var c := _pt(r, Vector2(0.25 + h * 2.0, 0.4 + h * 1.5))
	var col := Color(0.34, 0.46, 0.22, 0.8)
	var w := maxf(t * 0.03, 1.0)
	ci.draw_line(c, c + Vector2(-t * 0.06, -t * 0.12), col, w)
	ci.draw_line(c, c + Vector2(0, -t * 0.15), col, w)
	ci.draw_line(c, c + Vector2(t * 0.06, -t * 0.12), col, w)


## 물결: 짧은 밝은 곡선 두 개
static func _waves(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	var w := maxf(t * 0.04, 1.0)
	for k in 2:
		var c := _pt(r, Vector2(0.3 + k * 0.38 - h * 0.15, 0.32 + k * 0.36))
		ci.draw_arc(c, t * 0.1, PI * 1.15, PI * 1.85, 6, WAVE, w)
		ci.draw_arc(c + Vector2(t * 0.17, 0), t * 0.1, PI * 1.15, PI * 1.85, 6, WAVE, w)


# ─────────────────────────────────────────────
# 건물
# ─────────────────────────────────────────────

## 집 한 채: 그림자 → 회벽 → 문 → 지붕(사다리꼴) → 용마루
static func _house(ci: CanvasItem, r: Rect2, t: float, roof: Color, h: float) -> void:
	var dx := (h - 0.5) * 0.08
	_box(ci, r, Vector2(0.2 + dx, 0.5), Vector2(0.86 + dx, 0.9), SHADOW)
	_box(ci, r, Vector2(0.16 + dx, 0.46), Vector2(0.82 + dx, 0.84), WALL_PLASTER)
	_box(ci, r, Vector2(0.43 + dx, 0.6), Vector2(0.55 + dx, 0.84), DOOR)
	_poly(ci, r, [Vector2(0.06 + dx, 0.5), Vector2(0.92 + dx, 0.5), Vector2(0.76 + dx, 0.2), Vector2(0.22 + dx, 0.2)], roof)
	ci.draw_line(_pt(r, Vector2(0.22 + dx, 0.2)), _pt(r, Vector2(0.76 + dx, 0.2)), roof.darkened(0.4), maxf(t * 0.05, 1.0))
	if t >= 18.0:
		# 기와 줄
		for k in 3:
			var fy := 0.28 + k * 0.08
			ci.draw_line(_pt(r, Vector2(0.18 + dx + k * 0.02, fy)), _pt(r, Vector2(0.8 + dx - k * 0.02, fy)), roof.lightened(0.15), 1.0)


## 태수부: 붉은 기둥 큰 전각 + 끝이 들린 검은 기와 지붕 + 금빛 용마루
static func _hall(ci: CanvasItem, r: Rect2, t: float) -> void:
	_box(ci, r, Vector2(0.08, 0.78), Vector2(0.92, 0.92), Color(0.82, 0.80, 0.74))  # 돌 기단
	_box(ci, r, Vector2(0.18, 0.5), Vector2(0.82, 0.8), PILLAR_RED)
	for k in 4:
		var fx := 0.22 + k * 0.18
		_box(ci, r, Vector2(fx, 0.52), Vector2(fx + 0.05, 0.8), PILLAR_RED.darkened(0.35))
	_poly(ci, r, [Vector2(0.0, 0.46), Vector2(0.06, 0.54), Vector2(0.94, 0.54), Vector2(1.0, 0.46),
		Vector2(0.82, 0.2), Vector2(0.18, 0.2)], Color(0.16, 0.17, 0.20))
	ci.draw_line(_pt(r, Vector2(0.18, 0.2)), _pt(r, Vector2(0.82, 0.2)), GOLD, maxf(t * 0.06, 1.0))
	_dot(ci, r, t, Vector2(0.18, 0.2), 0.04, GOLD)
	_dot(ci, r, t, Vector2(0.82, 0.2), 0.04, GOLD)


## 병영: 막사 천막 + 깃대에 붉은 깃발
static func _tent(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	_poly(ci, r, [Vector2(0.14, 0.86), Vector2(0.9, 0.86), Vector2(0.56, 0.36)], SHADOW)
	_poly(ci, r, [Vector2(0.1, 0.82), Vector2(0.84, 0.82), Vector2(0.47, 0.32)], Color(0.62, 0.52, 0.38))
	_poly(ci, r, [Vector2(0.47, 0.32), Vector2(0.84, 0.82), Vector2(0.56, 0.82)], Color(0.48, 0.40, 0.28))
	_poly(ci, r, [Vector2(0.4, 0.82), Vector2(0.54, 0.82), Vector2(0.47, 0.62)], DOOR)
	var pole := _pt(r, Vector2(0.82, 0.12))
	ci.draw_line(pole, _pt(r, Vector2(0.82, 0.5)), WOOD.darkened(0.3), maxf(t * 0.04, 1.0))
	var wave := (h - 0.5) * 0.06
	_poly(ci, r, [Vector2(0.82, 0.12), Vector2(0.98, 0.16 + wave), Vector2(0.82, 0.24)], Color(0.8, 0.15, 0.12))


## 군창: 둥근 곳간 (원통 + 원뿔 초가 지붕)
static func _granary(ci: CanvasItem, r: Rect2, t: float) -> void:
	_dot(ci, r, t, Vector2(0.55, 0.78), 0.3, SHADOW)
	_box(ci, r, Vector2(0.24, 0.45), Vector2(0.76, 0.82), Color(0.80, 0.72, 0.56))
	ci.draw_circle(_pt(r, Vector2(0.5, 0.82)), t * 0.26, Color(0.80, 0.72, 0.56))
	_box(ci, r, Vector2(0.44, 0.62), Vector2(0.56, 0.86), DOOR)
	_poly(ci, r, [Vector2(0.12, 0.5), Vector2(0.88, 0.5), Vector2(0.5, 0.1)], ROOF_THATCH)
	ci.draw_line(_pt(r, Vector2(0.5, 0.1)), _pt(r, Vector2(0.3, 0.5)), ROOF_THATCH.darkened(0.25), maxf(t * 0.03, 1.0))
	ci.draw_line(_pt(r, Vector2(0.5, 0.1)), _pt(r, Vector2(0.7, 0.5)), ROOF_THATCH.darkened(0.25), maxf(t * 0.03, 1.0))


## 관시(시장): 줄무늬 차양을 친 가게 두 칸 + 물건 점
static func _stall(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	var cloth_a := Color(0.86, 0.42, 0.16) if h < 0.5 else Color(0.20, 0.42, 0.62)
	var cloth_b := Color(0.95, 0.90, 0.78)
	for k in 2:
		var fx := 0.06 + k * 0.48
		_box(ci, r, Vector2(fx + 0.03, 0.42), Vector2(fx + 0.43, 0.88), SHADOW)
		_box(ci, r, Vector2(fx, 0.55), Vector2(fx + 0.4, 0.84), WOOD)
		for sidx in 4:
			var sx := fx + sidx * 0.1
			_box(ci, r, Vector2(sx, 0.34), Vector2(sx + 0.1, 0.52), cloth_a if sidx % 2 == 0 else cloth_b)
		_dot(ci, r, t, Vector2(fx + 0.12, 0.62), 0.05, Color(0.9, 0.78, 0.3))
		_dot(ci, r, t, Vector2(fx + 0.27, 0.62), 0.05, Color(0.75, 0.3, 0.2))


## 농경지: 밭고랑 줄 (vertical = 세로 고랑, dry = 누렇게 익은 밭)
static func _furrows(ci: CanvasItem, r: Rect2, t: float, vertical: bool, dry: bool) -> void:
	var col := Color(0.60, 0.50, 0.26, 0.75) if dry else Color(0.52, 0.56, 0.24, 0.75)
	var w := maxf(t * 0.05, 1.0)
	var lines := 4
	for k in lines:
		var f := (k + 0.5) / lines
		if vertical:
			ci.draw_line(_pt(r, Vector2(f, 0.04)), _pt(r, Vector2(f, 0.96)), col, w)
		else:
			ci.draw_line(_pt(r, Vector2(0.04, f)), _pt(r, Vector2(0.96, f)), col, w)


## 나루터: 물 위 나무 널판 (틈을 두고 세 장) + 말뚝
static func _dock(ci: CanvasItem, r: Rect2, t: float) -> void:
	for k in 3:
		var fy := 0.22 + k * 0.2
		_box(ci, r, Vector2(0.12, fy), Vector2(0.88, fy + 0.15), WOOD)
	_dot(ci, r, t, Vector2(0.14, 0.86), 0.05, WOOD.darkened(0.4))
	_dot(ci, r, t, Vector2(0.86, 0.86), 0.05, WOOD.darkened(0.4))


## 오벽(호족 장원): 흙담 네모 + 안에 집 한 채
static func _manor(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	var inner := r.grow(-t * 0.08)
	ci.draw_rect(inner, Color(0.70, 0.62, 0.46))
	ci.draw_rect(inner, Color(0.48, 0.38, 0.26), false, maxf(t * 0.08, 1.0))
	_house(ci, Rect2(r.position + r.size * 0.15, r.size * 0.7), t * 0.7, ROOF_TILE, h)


## 판축성벽: 다진 흙 층 줄 (아틀라스에 미리 그림)
static func _wall_layers(ci: CanvasItem, r: Rect2, t: float) -> void:
	var layer := Color(0.46, 0.38, 0.27, 0.55)
	for k in 3:
		var fy := 0.25 + k * 0.25
		ci.draw_line(_pt(r, Vector2(0.0, fy)), _pt(r, Vector2(1.0, fy)), layer, maxf(t * 0.03, 1.0))


## 성벽 칸의 성 밖을 바라보는 쪽에 여장(톱니 모양 낮은 담). 이웃에 따라 달라서 칸마다 직접 그림
static func draw_merlons(ci: CanvasItem, map: CityMap, x: int, y: int, r: Rect2) -> void:
	var merlon := Color(0.40, 0.33, 0.24)
	var sz := 0.16
	if _outside(map, x, y - 1):
		for k in 3:
			_box(ci, r, Vector2(0.06 + k * 0.33, 0.0), Vector2(0.06 + k * 0.33 + sz, sz), merlon)
	if _outside(map, x, y + 1):
		for k in 3:
			_box(ci, r, Vector2(0.06 + k * 0.33, 1.0 - sz), Vector2(0.06 + k * 0.33 + sz, 1.0), merlon)
	if _outside(map, x - 1, y):
		for k in 3:
			_box(ci, r, Vector2(0.0, 0.06 + k * 0.33), Vector2(sz, 0.06 + k * 0.33 + sz), merlon)
	if _outside(map, x + 1, y):
		for k in 3:
			_box(ci, r, Vector2(1.0 - sz, 0.06 + k * 0.33), Vector2(1.0, 0.06 + k * 0.33 + sz), merlon)


## 이웃 칸이 성 바깥 땅인지 (지도 밖도 바깥으로 봄, 성벽 칸은 바깥이 아님)
static func _outside(map: CityMap, x: int, y: int) -> bool:
	if not map.in_bounds(x, y):
		return true
	return not map.is_inside_wall(x, y) and CityTilePainter.group_of(map, x, y) != CityTilePainter.Group.WALL


## 성문: 어두운 문길(아치) + 위에 문루 지붕
static func _gate(ci: CanvasItem, r: Rect2, t: float) -> void:
	_box(ci, r, Vector2(0.3, 0.45), Vector2(0.7, 0.95), Color(0.15, 0.10, 0.07))
	ci.draw_circle(_pt(r, Vector2(0.5, 0.45)), t * 0.2, Color(0.15, 0.10, 0.07))
	_box(ci, r, Vector2(0.2, 0.18), Vector2(0.8, 0.3), PILLAR_RED)
	_poly(ci, r, [Vector2(0.06, 0.22), Vector2(0.94, 0.22), Vector2(0.76, 0.04), Vector2(0.24, 0.04)], Color(0.16, 0.17, 0.20))


## 길: 수레바퀴 자국 두 줄 (가끔 돌멩이)
static func _road(ci: CanvasItem, r: Rect2, t: float, h: float) -> void:
	var rut := Color(0.55, 0.47, 0.34, 0.45)
	_dot(ci, r, t, Vector2(0.3 + h * 0.4, 0.3 + h * 0.3), 0.03, rut)
	if h > 0.7:
		_dot(ci, r, t, Vector2(0.7, 0.7), 0.04, Color(0.5, 0.48, 0.44, 0.7))
