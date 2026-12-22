class_name CityTilePainter
extends RefCounted
## 이 파일이 하는 일: 도시 격자 지도의 칸을 그리는 "붓"입니다. (전국 지도 확대 화면과 전투 화면이 같이 씀)
##
## 그림 파일 없이 도형만으로 그립니다. 확대 정도에 따라 자세함이 달라집니다. (그래픽 개선 2026-12-15)
##   칸이 작을 때 (DETAIL_EDGE_PX 미만) : 칸마다 색 하나 (빠름)
##   조금 크면  (DETAIL_EDGE_PX 이상)  : + 칸마다 살짝 다른 색, 물가·성벽·길 가장자리 선 → 칸이 이어져 보임
##   더 크면    (DETAIL_ICON_PX 이상)  : + 건물·나무·물결·밭고랑 같은 작은 그림 (CityTileIcons 가 그린 것을 CityTileAtlas 에서 붙임)
##   아주 크면  (DETAIL_LETTER_PX 이상): + 건물 칸 구석에 글자 한 자 (태·병·창…)
## 칸이 CityMapCache.CACHE_MAX_PX 이하일 때는 위 그림을 도시마다 한 장으로 미리 그려 두고 붙여 씀 (빠름)
## 칸 사이에 격자 틈을 두지 않아 땅이 한 장으로 이어져 보입니다.
## 나중에 그림 파일로 바꿀 때는 CityTileAtlas 의 텍스처만 바꾸면 됩니다.
## 이 파일은 그리기만 하고 지도 데이터를 바꾸지 않습니다.

## 확대 단계 기준 (칸 한 변 화면 픽셀)
const DETAIL_EDGE_PX := 6.0
const DETAIL_ICON_PX := 10.0
const DETAIL_LETTER_PX := 34.0
## 칸마다 색을 이만큼까지 밝게·어둡게 흔듦 (같은 칸은 언제나 같은 색)
const COLOR_JITTER := 0.07

## 지형 색 (CityMap.Terrain 순서: 평지, 강, 숲, 언덕)
const TERRAIN_COLORS := [
	Color(0.52, 0.60, 0.36),  # 평지 (풀밭)
	Color(0.22, 0.40, 0.60),  # 강
	Color(0.24, 0.40, 0.22),  # 숲
	Color(0.56, 0.50, 0.36),  # 언덕
]
## 성안 빈땅 (다져진 흙 마당)
const TOWN_GROUND := Color(0.66, 0.60, 0.46)
## 구조물 바탕색 (NONE 은 지형 색 그대로). 작게 볼 때는 이 색 하나로만 보임
const STRUCTURE_COLORS := {
	CityMap.Structure.WALL: Color(0.60, 0.50, 0.36),
	CityMap.Structure.GATE: Color(0.60, 0.50, 0.36),
	CityMap.Structure.MOAT: Color(0.20, 0.36, 0.56),
	CityMap.Structure.GOVERNOR: Color(0.72, 0.66, 0.54),
	CityMap.Structure.BARRACKS: Color(0.58, 0.52, 0.40),
	CityMap.Structure.GRANARY: Color(0.66, 0.60, 0.46),
	CityMap.Structure.HOUSING: Color(0.66, 0.60, 0.46),
	CityMap.Structure.SCHOOL: Color(0.68, 0.64, 0.52),
	CityMap.Structure.MARKET: Color(0.70, 0.62, 0.46),
	CityMap.Structure.FARMLAND: Color(0.74, 0.70, 0.38),
	CityMap.Structure.DOCK: Color(0.22, 0.40, 0.60),
	CityMap.Structure.MANOR: Color(0.56, 0.58, 0.38),
	CityMap.Structure.ROAD: Color(0.70, 0.62, 0.48),
	CityMap.Structure.PASTURE: Color(0.52, 0.66, 0.34),
}
## 작게 볼 때(그림이 안 보일 때) 건물이 땅과 구별되도록 쓰는 색
const STRUCTURE_FAR_COLORS := {
	CityMap.Structure.GOVERNOR: Color(0.80, 0.22, 0.20),
	CityMap.Structure.BARRACKS: Color(0.55, 0.22, 0.25),
	CityMap.Structure.GRANARY: Color(0.86, 0.70, 0.30),
	CityMap.Structure.HOUSING: Color(0.50, 0.46, 0.44),
	CityMap.Structure.SCHOOL: Color(0.30, 0.55, 0.55),
	CityMap.Structure.MARKET: Color(0.90, 0.55, 0.20),
	CityMap.Structure.DOCK: Color(0.55, 0.40, 0.25),
	CityMap.Structure.MANOR: Color(0.60, 0.35, 0.55),
	CityMap.Structure.PASTURE: Color(0.46, 0.62, 0.30),
	CityMap.Structure.WALL: Color(0.48, 0.40, 0.30),
	CityMap.Structure.GATE: Color(0.70, 0.30, 0.20),
}
## 아주 크게 볼 때 건물 칸 구석에 찍는 글자
const STRUCTURE_LETTERS := {
	CityMap.Structure.GATE: "문",
	CityMap.Structure.GOVERNOR: "태",
	CityMap.Structure.BARRACKS: "병",
	CityMap.Structure.GRANARY: "창",
	CityMap.Structure.SCHOOL: "학",
	CityMap.Structure.MARKET: "시",
	CityMap.Structure.DOCK: "나",
	CityMap.Structure.MANOR: "오",
	CityMap.Structure.PASTURE: "목",
}

## 가장자리 선을 그릴 때 "같은 무리"로 보는 칸 종류
enum Group { GROUND, WATER, WALL, ROAD, FIELD, FOREST, OTHER }


## 지도 전체 중 화면(clip)에 보이는 칸만 그립니다.
## origin = 칸 (0,0) 의 왼쪽 위가 화면 어디인지, tile = 칸 한 변의 화면 크기(픽셀)
## 칸이 CACHE_MAX_PX 이하로 작으면 미리 그려 둔 지도 그림(CityMapCache) 한 장을 붙이고 공사 현장만 따로 그림 → 빠름
static func draw_map(ci: CanvasItem, map: CityMap, origin: Vector2, tile: float, clip: Rect2, font: Font) -> void:
	if tile <= CityMapCache.CACHE_MAX_PX and CityMapCache.instance != null:
		var tex := CityMapCache.instance.texture_for(map)
		if tex != null:
			ci.draw_texture_rect(tex, Rect2(origin, Vector2(map.width, map.height) * tile), false)
			for i in map.site_queue:
				var x := i % map.width
				var y := floori(float(i) / map.width)
				_draw_site(ci, map, x, y, Rect2(origin + Vector2(x, y) * tile, Vector2.ONE * tile), tile)
			return
	var first := Vector2i(floori((clip.position.x - origin.x) / tile), floori((clip.position.y - origin.y) / tile))
	var last := Vector2i(ceili((clip.end.x - origin.x) / tile), ceili((clip.end.y - origin.y) / tile))
	for y in range(maxi(first.y, 0), mini(last.y, map.height)):
		for x in range(maxi(first.x, 0), mini(last.x, map.width)):
			draw_tile(ci, map, x, y, origin, tile, font)


## 칸 하나 그리기: 바뀌지 않는 부분 + 공사 현장 + (아주 크면) 글자
static func draw_tile(ci: CanvasItem, map: CityMap, x: int, y: int, origin: Vector2, tile: float, font: Font) -> void:
	var rect := Rect2(origin + Vector2(x, y) * tile, Vector2.ONE * tile)
	draw_tile_static(ci, map, x, y, rect, tile)
	_draw_site(ci, map, x, y, rect, tile)
	var s := map.get_structure(x, y)
	if tile >= DETAIL_LETTER_PX and STRUCTURE_LETTERS.has(s):
		var fs := int(tile * 0.26)
		var p := rect.position + Vector2(tile * 0.06, tile * 0.06 + fs)
		ci.draw_string_outline(font, p, STRUCTURE_LETTERS[s], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.6))
		ci.draw_string(font, p, STRUCTURE_LETTERS[s], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.8))


## 칸의 바뀌지 않는 부분 (지도 그림 캐시에도 이것만 들어감): 바탕색 → (크면) 가장자리 선 → 그림
static func draw_tile_static(ci: CanvasItem, map: CityMap, x: int, y: int, rect: Rect2, tile: float) -> void:
	var s := map.get_structure(x, y)
	var terrain := map.get_terrain(x, y)
	if tile < DETAIL_EDGE_PX:
		# 멀리서: 칸마다 색 하나 (건물은 눈에 띄는 색)
		ci.draw_rect(rect.grow(0.25), _far_color(map, x, y, s, terrain))
		return
	var h := hash01(x, y)
	var base := base_color(map, x, y, s, terrain)
	ci.draw_rect(rect.grow(0.25), base.lightened(COLOR_JITTER * (h - 0.5) * 2.0) if h >= 0.5 \
			else base.darkened(COLOR_JITTER * (0.5 - h) * 2.0))
	_draw_edges(ci, map, x, y, rect, tile)
	if tile >= DETAIL_ICON_PX:
		CityTileAtlas.blit(ci, CityTileIcons.pick(map, x, y, s, terrain, h, tile), rect)
		if s == CityMap.Structure.WALL or s == CityMap.Structure.GATE:
			CityTileIcons.draw_merlons(ci, map, x, y, rect)


## 가까이서 볼 때의 바탕색 (그 위에 그림을 그림)
static func base_color(map: CityMap, x: int, y: int, s: int, terrain: int) -> Color:
	if s == CityMap.Structure.NONE:
		if map.is_inside_wall(x, y) and terrain == CityMap.Terrain.PLAINS:
			return TOWN_GROUND
		return TERRAIN_COLORS[terrain]
	return STRUCTURE_COLORS.get(s, TERRAIN_COLORS[terrain])


## 멀리서 볼 때의 색
static func _far_color(map: CityMap, x: int, y: int, s: int, terrain: int) -> Color:
	if STRUCTURE_FAR_COLORS.has(s):
		return STRUCTURE_FAR_COLORS[s]
	return base_color(map, x, y, s, terrain)


## 칸의 무리 (물·성벽·길·밭·숲은 이웃과 이어져 보이게 가장자리 선을 그림)
static func group_of(map: CityMap, x: int, y: int) -> int:
	if not map.in_bounds(x, y):
		return Group.OTHER
	var s := map.get_structure(x, y)
	match s:
		CityMap.Structure.MOAT, CityMap.Structure.DOCK:
			return Group.WATER
		CityMap.Structure.WALL, CityMap.Structure.GATE:
			return Group.WALL
		CityMap.Structure.ROAD:
			return Group.ROAD
		CityMap.Structure.FARMLAND:
			return Group.FIELD
		CityMap.Structure.NONE:
			match map.get_terrain(x, y):
				CityMap.Terrain.RIVER:
					return Group.WATER
				CityMap.Terrain.FOREST:
					return Group.FOREST
			return Group.GROUND
	return Group.OTHER


## 무리의 경계에 선 긋기: 물가 = 밝은 모래색, 성벽 = 짙은 그림자, 길 = 옅은 갈색, 밭 = 둑
static func _draw_edges(ci: CanvasItem, map: CityMap, x: int, y: int, rect: Rect2, tile: float) -> void:
	var g := group_of(map, x, y)
	var color: Color
	var w := maxf(tile * 0.08, 1.0)
	match g:
		Group.WATER:
			color = Color(0.78, 0.72, 0.52, 0.85)
		Group.WALL:
			color = Color(0.25, 0.20, 0.14, 0.9)
			w = maxf(tile * 0.1, 1.0)
		Group.ROAD:
			color = Color(0.50, 0.42, 0.30, 0.6)
			w = maxf(tile * 0.05, 1.0)
		Group.FIELD:
			color = Color(0.48, 0.44, 0.26, 0.7)
			w = maxf(tile * 0.06, 1.0)
		_:
			return
	var p := rect.position
	var e := rect.end
	if group_of(map, x, y - 1) != g:
		ci.draw_line(p, Vector2(e.x, p.y), color, w)
	if group_of(map, x, y + 1) != g:
		ci.draw_line(Vector2(p.x, e.y), e, color, w)
	if group_of(map, x - 1, y) != g:
		ci.draw_line(p, Vector2(p.x, e.y), color, w)
	if group_of(map, x + 1, y) != g:
		ci.draw_line(Vector2(e.x, p.y), e, color, w)


## 공사 현장: 비계(나무 틀) + 지을 건물 색을 반투명하게 + 아래쪽에 진행 막대
static func _draw_site(ci: CanvasItem, map: CityMap, x: int, y: int, rect: Rect2, tile: float) -> void:
	var i := map.index(x, y)
	var site := map.site_structure[i]
	if site == CityMap.Structure.NONE:
		return
	var target: Color = STRUCTURE_FAR_COLORS.get(site, STRUCTURE_COLORS.get(site, Color.WHITE))
	ci.draw_rect(rect.grow(-tile * 0.15), Color(target, 0.5))
	if tile < 6.0:
		return
	# 비계: 나무 막대 X 자
	var wood := Color(0.45, 0.30, 0.15, 0.9)
	var inner := rect.grow(-tile * 0.12)
	ci.draw_rect(inner, wood, false, maxf(tile * 0.05, 1.0))
	ci.draw_line(inner.position, inner.end, wood, maxf(tile * 0.04, 1.0))
	ci.draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.position.x, inner.end.y), wood, maxf(tile * 0.04, 1.0))
	var work := float(BuildingCatalog.info(site).get("work", 1.0))
	var ratio := clampf(map.site_progress[i] / work, 0.0, 1.0)
	var bar_h := maxf(2.0, tile * 0.16)
	var bar_pos := rect.position + Vector2(1, tile - bar_h - 1)
	ci.draw_rect(Rect2(bar_pos, Vector2(tile - 2, bar_h)), Color(0, 0, 0, 0.6))
	ci.draw_rect(Rect2(bar_pos, Vector2((tile - 2) * ratio, bar_h)), Color(0.3, 0.95, 0.4))


## 칸 좌표로 0~1 사이 "늘 같은" 수를 만듦 (게임 무작위 world.rng 와 상관없는 그림용 무늬)
static func hash01(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0
