class_name IsoSprites
extends RefCounted
## 이 파일이 하는 일: 입체(아이소메트릭) 성 화면에서 칸마다 어떤 그림을 붙일지 고릅니다. (입체 성 화면 시험판 2026-12-16)
##
## 칸 하나에 그림 두 장을 겹칩니다.
##   1. 땅 그림(풀·흙·물·밭·길): 바닥 층에 깔림
##   2. 물건 그림(집·관청·성벽·나무 등): 위 층에 깔리고, 화면 아래쪽(앞)에 있는 것이 나중에 그려져 뒤의 것을 가림
## 그림 종류(K)마다 한 번만 아틀라스(IsoAtlas)에 그려 두고 칸마다 붙입니다. 그림은 IsoGroundArt·IsoBuildingArt·IsoSiteArt·IsoFieldArt 가 그립니다.
## 나중에 진짜 그림 파일이 생기면 아틀라스만 그림 파일로 바꾸면 됩니다.
## 지도를 읽기만 하고 데이터는 바꾸지 않습니다.

## 그림 종류. 앞쪽은 땅, 뒤쪽은 물건
enum K {
	# 땅
	GRASS_0, GRASS_1, GRASS_2, GRASS_3, FOREST_FLOOR, HILL_FLOOR, EARTH_0, EARTH_1,
	WATER_0, WATER_1, FARM_U_0, FARM_U_1, FARM_V_0, FARM_V_1,
	LOT_0, LOT_1, GARDEN,
	ROAD_U, ROAD_V, ROAD_X, STREET_U, STREET_V, STREET_X, BRIDGE_U, BRIDGE_V,
	# 물건
	TREES_0, TREES_1, TREES_2, TREES_3, HILL_0, HILL_1,
	HOUSES_0, HOUSES_1, HOUSES_2, HOUSES_3, SCHOOL, GOVERNOR, BARRACKS, GRANARY, MARKET_0, MARKET_1,
	DOCK, MANOR, WALL_U, WALL_V, TOWER, GATE_U, GATE_V,
	# 공사 현장 (2026-12-18): 해자 공사는 땅, 성벽 공사는 물건
	SITE_MOAT, SITE_WALL_U, SITE_WALL_V,
	# 공성전 흔적 (2026-12-18): 메운 해자(땅), 부서진 성문·불탄 자리(물건). IsoBattleLayer.patch_cells 가 바꿔 끼움
	MOAT_FILLED, GATE_BROKEN_U, GATE_BROKEN_V, RUINS,
	# 들판 전투 (2026-12-28, IsoFieldArt): 색을 입힐 흰 땅·물 바탕, 무늬 없는 흰 칸, 바위·갈대, 양쪽 병사 그림 묶음
	FIELD_LAND_0, FIELD_LAND_1, FIELD_WATER, FIELD_PLAIN, ROCKS_0, ROCKS_1, REEDS, TROOPS_0, TROOPS_1,
	COUNT,
}

## 칸마다 늘 같은 0~1 무늬 값 (같은 칸은 언제나 같은 그림)
static func tile_hash(x: int, y: int) -> float:
	var n := (x * 73856093) ^ (y * 19349663)
	return float(absi(n) % 1000) / 1000.0


## 이 칸의 땅 그림
static func ground_kind(map: CityMap, x: int, y: int) -> int:
	var h := tile_hash(x, y)
	var s := map.get_structure(x, y)
	var t := map.get_terrain(x, y)
	var inside := map.is_inside_wall(x, y)
	if map.site_structure[map.index(x, y)] == CityMap.Structure.MOAT:
		return K.SITE_MOAT  # 해자 파는 중
	match s:
		CityMap.Structure.MOAT, CityMap.Structure.DOCK:
			return K.WATER_0 if h < 0.5 else K.WATER_1
		CityMap.Structure.FARMLAND:
			# 밭 덩어리(3칸 단위)마다 고랑 방향을 바꿔 조각보처럼
			var along_u := (floori(x / 3.0) + floori(y / 3.0)) % 2 == 0
			return (K.FARM_U_0 if along_u else K.FARM_V_0) + (0 if h < 0.6 else 1)
		CityMap.Structure.ROAD:
			var dir := _road_dir(map, x, y)
			if t == CityMap.Terrain.RIVER or _is_water(map, x - 1, y) and _is_water(map, x + 1, y) \
					or _is_water(map, x, y - 1) and _is_water(map, x, y + 1):
				return K.BRIDGE_U if dir != 1 else K.BRIDGE_V  # 해자·강 위 다리
			if inside:
				return [K.STREET_U, K.STREET_V, K.STREET_X][dir]
			return [K.ROAD_U, K.ROAD_V, K.ROAD_X][dir]
	match t:
		CityMap.Terrain.RIVER:
			return K.WATER_0 if h < 0.5 else K.WATER_1
		CityMap.Terrain.FOREST:
			return K.FOREST_FLOOR
		CityMap.Terrain.HILL:
			return K.HILL_FLOOR
	if inside and s == CityMap.Structure.NONE:
		# 성안 빈터: 풀이 듬성한 공터, 가끔 채마밭 (한나라 성안엔 빈 땅·밭이 많았음)
		if h < 0.10:
			return K.GARDEN
		return K.LOT_0 if h < 0.55 else K.LOT_1
	if inside or s == CityMap.Structure.WALL or s == CityMap.Structure.GATE:
		return K.EARTH_0 if h < 0.5 else K.EARTH_1
	return K.GRASS_0 + mini(int(h * 4.0), 3)


## 이 칸의 물건 그림. 없으면 -1
static func object_kind(map: CityMap, x: int, y: int) -> int:
	var h := tile_hash(x, y)
	var two := 0 if h < 0.5 else 1
	if map.site_structure[map.index(x, y)] == CityMap.Structure.WALL:
		# 성벽 쌓는 중: 이웃 성벽·성벽 현장 방향을 따라 거푸집을 놓음
		return K.SITE_WALL_V if _is_wall(map, x, y - 1) or _is_wall(map, x, y + 1) else K.SITE_WALL_U
	match map.get_structure(x, y):
		CityMap.Structure.NONE:
			match map.get_terrain(x, y):
				CityMap.Terrain.FOREST:
					return K.TREES_0 + mini(int(h * 4.0), 3)
				CityMap.Terrain.HILL:
					return K.HILL_0 + two
			# 들판·성안 빈터에 드문드문 나무 한 그루
			if h > 0.93:
				return K.TREES_3
			return -1
		CityMap.Structure.HOUSING:
			return K.HOUSES_0 + mini(int(h * 4.0), 3)
		CityMap.Structure.SCHOOL:
			return K.SCHOOL
		CityMap.Structure.GOVERNOR:
			return K.GOVERNOR
		CityMap.Structure.BARRACKS:
			return K.BARRACKS
		CityMap.Structure.GRANARY:
			return K.GRANARY
		CityMap.Structure.MARKET:
			return K.MARKET_0 + two
		CityMap.Structure.DOCK:
			return K.DOCK
		CityMap.Structure.MANOR:
			return K.MANOR
		CityMap.Structure.WALL:
			var along_u := _is_wall(map, x - 1, y) or _is_wall(map, x + 1, y)
			var along_v := _is_wall(map, x, y - 1) or _is_wall(map, x, y + 1)
			if along_u and along_v:
				return K.TOWER  # 모퉁이는 각루(망루)
			return K.WALL_V if along_v else K.WALL_U
		CityMap.Structure.GATE:
			return K.GATE_V if _is_wall(map, x, y - 1) or _is_wall(map, x, y + 1) else K.GATE_U
	return -1


## 그림 종류 하나를 그림 칸(o = 마름모 가운데)에 그림
static func draw_kind(ci: CanvasItem, k: int, o: Vector2) -> void:
	if k < K.TREES_0:
		IsoGroundArt.draw(ci, k, o)
	elif k >= K.FIELD_LAND_0:
		IsoFieldArt.draw(ci, k, o)
	elif k >= K.SITE_MOAT:
		IsoSiteArt.draw(ci, k, o)
	else:
		IsoBuildingArt.draw(ci, k, o)


## 길 방향: 0 = u(지도 가로), 1 = v(지도 세로), 2 = 네거리
static func _road_dir(map: CityMap, x: int, y: int) -> int:
	var h := _is_road(map, x - 1, y) or _is_road(map, x + 1, y)
	var v := _is_road(map, x, y - 1) or _is_road(map, x, y + 1)
	if h and v:
		return 2
	return 1 if v else 0


static func _is_road(map: CityMap, x: int, y: int) -> bool:
	if not map.in_bounds(x, y):
		return false
	var s := map.get_structure(x, y)
	return s == CityMap.Structure.ROAD or s == CityMap.Structure.GATE


static func _is_wall(map: CityMap, x: int, y: int) -> bool:
	if not map.in_bounds(x, y):
		return false
	var s := map.get_structure(x, y)
	return s == CityMap.Structure.WALL or s == CityMap.Structure.GATE \
			or map.site_structure[map.index(x, y)] == CityMap.Structure.WALL


static func _is_water(map: CityMap, x: int, y: int) -> bool:
	if not map.in_bounds(x, y):
		return false
	return map.get_structure(x, y) == CityMap.Structure.MOAT or map.get_terrain(x, y) == CityMap.Terrain.RIVER
