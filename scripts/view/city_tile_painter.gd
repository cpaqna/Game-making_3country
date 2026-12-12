class_name CityTilePainter
extends RefCounted
## 도시 격자 지도의 칸을 그리는 "붓"입니다. (전국 지도 확대 화면과 전투 화면이 같이 씀)
##
## 그림 리소스 없이 칸마다 색깔 네모 + 글자 한 자로 표시합니다.
## 나중에 그림으로 바꿀 때는 draw_tile() 한 곳만 고치면 됩니다.
## 이 파일은 그리기만 하고 지도 데이터를 바꾸지 않습니다.

## 지형 색
const TERRAIN_COLORS := [
	Color(0.55, 0.62, 0.38),  # 평지
	Color(0.25, 0.45, 0.75),  # 강
	Color(0.22, 0.42, 0.24),  # 숲
	Color(0.55, 0.48, 0.36),  # 언덕
]
## 구조물 색 (NONE 은 지형 색 그대로)
const STRUCTURE_COLORS := {
	CityMap.Structure.WALL: Color(0.45, 0.38, 0.30),
	CityMap.Structure.GATE: Color(0.70, 0.30, 0.20),
	CityMap.Structure.MOAT: Color(0.20, 0.35, 0.60),
	CityMap.Structure.GOVERNOR: Color(0.80, 0.20, 0.20),
	CityMap.Structure.BARRACKS: Color(0.55, 0.20, 0.25),
	CityMap.Structure.GRANARY: Color(0.85, 0.70, 0.30),
	CityMap.Structure.WORKSHOP: Color(0.50, 0.50, 0.55),
	CityMap.Structure.HOUSING: Color(0.75, 0.65, 0.50),
	CityMap.Structure.SCHOOL: Color(0.35, 0.55, 0.75),
	CityMap.Structure.MARKET: Color(0.90, 0.55, 0.20),
	CityMap.Structure.FARMLAND: Color(0.80, 0.78, 0.35),
	CityMap.Structure.DOCK: Color(0.55, 0.40, 0.25),
	CityMap.Structure.MANOR: Color(0.60, 0.35, 0.55),
	CityMap.Structure.ROAD: Color(0.68, 0.62, 0.50),
}
## 칸이 충분히 클 때 위에 찍는 글자
const STRUCTURE_LETTERS := {
	CityMap.Structure.GATE: "문",
	CityMap.Structure.GOVERNOR: "태",
	CityMap.Structure.BARRACKS: "병",
	CityMap.Structure.GRANARY: "창",
	CityMap.Structure.WORKSHOP: "공",
	CityMap.Structure.HOUSING: "주",
	CityMap.Structure.SCHOOL: "학",
	CityMap.Structure.MARKET: "시",
	CityMap.Structure.DOCK: "나",
	CityMap.Structure.MANOR: "오",
}


## 지도 전체 중 화면(clip)에 보이는 칸만 그립니다.
## origin = 칸 (0,0) 의 왼쪽 위가 화면 어디인지, tile = 칸 한 변의 화면 크기(픽셀)
static func draw_map(ci: CanvasItem, map: CityMap, origin: Vector2, tile: float, clip: Rect2, font: Font) -> void:
	var first := Vector2i(floori((clip.position.x - origin.x) / tile), floori((clip.position.y - origin.y) / tile))
	var last := Vector2i(ceili((clip.end.x - origin.x) / tile), ceili((clip.end.y - origin.y) / tile))
	for y in range(maxi(first.y, 0), mini(last.y, map.height)):
		for x in range(maxi(first.x, 0), mini(last.x, map.width)):
			draw_tile(ci, map, x, y, origin, tile, font)


## 칸 하나 그리기: 지형 색 → 구조물 색 → 공사 현장 → (크면) 글자
static func draw_tile(ci: CanvasItem, map: CityMap, x: int, y: int, origin: Vector2, tile: float, font: Font) -> void:
	var rect := Rect2(origin + Vector2(x, y) * tile, Vector2.ONE * tile)
	var s := map.get_structure(x, y)
	var color: Color = STRUCTURE_COLORS.get(s, TERRAIN_COLORS[map.get_terrain(x, y)])
	# 성안 빈땅은 살짝 밝게 해서 내성 범위가 보이게
	if s == CityMap.Structure.NONE and map.is_inside_wall(x, y):
		color = color.lightened(0.15)
	ci.draw_rect(rect.grow(-0.5) if tile >= 10.0 else rect, color)
	# 공사 현장: 지을 건물 색을 반투명하게 + 아래쪽에 진행 막대
	var i := map.index(x, y)
	var site := map.site_structure[i]
	if site != CityMap.Structure.NONE:
		var target: Color = STRUCTURE_COLORS.get(site, Color.WHITE)
		ci.draw_rect(rect.grow(-tile * 0.15), Color(target, 0.55))
		if tile >= 6.0:
			ci.draw_rect(rect.grow(-1.0), Color(1, 1, 1, 0.9), false, 1.0)
			var work := float(BuildingCatalog.info(site).get("work", 1.0))
			var ratio := clampf(map.site_progress[i] / work, 0.0, 1.0)
			var bar_h := maxf(2.0, tile * 0.2)
			var bar_pos := rect.position + Vector2(1, tile - bar_h - 1)
			ci.draw_rect(Rect2(bar_pos, Vector2(tile - 2, bar_h)), Color(0, 0, 0, 0.6))
			ci.draw_rect(Rect2(bar_pos, Vector2((tile - 2) * ratio, bar_h)), Color(0.2, 1.0, 0.3))
	if tile >= 16.0 and STRUCTURE_LETTERS.has(s):
		ci.draw_string(font, rect.position + Vector2(tile * 0.2, tile * 0.75),
				STRUCTURE_LETTERS[s], HORIZONTAL_ALIGNMENT_LEFT, -1, int(tile * 0.6), Color(0, 0, 0, 0.8))
