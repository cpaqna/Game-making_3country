class_name MapView
extends Control
## 도시 격자 지도를 위에서 내려다본 모습으로 그립니다. (탑뷰, 설계서 1장 시점)
##
## 지금은 그림 리소스 없이 칸마다 색깔 네모 + 글자 한 자로 표시합니다.
## 나중에 그림으로 바꿀 때는 _draw_tile() 한 곳만 고치면 됩니다.
##
## 조작: 마우스 휠 = 확대/축소, 오른쪽(또는 가운데) 버튼 끌기 = 지도 이동
## 마우스를 올린 칸이 바뀌면 tile_hovered 신호로 알려 줍니다. (정보 표시용)

signal tile_hovered(x: int, y: int)
## 왼쪽 버튼으로 칸을 눌렀을 때 (건설·취소용)
signal tile_clicked(x: int, y: int)

const MIN_TILE := 6.0
const MAX_TILE := 48.0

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

var map: CityMap
## 한 칸의 화면 크기(픽셀) = 확대 정도
var tile_size := 12.0
## 지도 왼쪽 위 칸이 화면 어디에 그려지는지 (이동)
var offset := Vector2.ZERO
var _dragging := false
var _hover := Vector2i(-1, -1)


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


## 보여줄 지도를 바꾸고, 화면 가운데에 성이 오도록 맞춥니다.
func show_map(p_map: CityMap) -> void:
	map = p_map
	center_view()
	queue_redraw()


func center_view() -> void:
	if map == null:
		return
	var fit := minf(size.x, size.y) / float(map.width)
	tile_size = clampf(fit if fit > 0.0 else tile_size, MIN_TILE, MAX_TILE)
	offset = size * 0.5 - Vector2(map.center) * tile_size - Vector2.ONE * tile_size * 0.5


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.1, 0.12))
	if map == null:
		return
	# 화면에 보이는 칸만 그림
	var first := Vector2i(floori(-offset.x / tile_size), floori(-offset.y / tile_size))
	var last := Vector2i(ceili((size.x - offset.x) / tile_size), ceili((size.y - offset.y) / tile_size))
	var font := get_theme_default_font()
	for y in range(maxi(first.y, 0), mini(last.y, map.height)):
		for x in range(maxi(first.x, 0), mini(last.x, map.width)):
			_draw_tile(x, y, font)
	if map.in_bounds(_hover.x, _hover.y):
		draw_rect(_tile_rect(_hover.x, _hover.y), Color.WHITE, false, 2.0)


## 칸 하나 그리기: 지형 색 → 구조물 색 → (크면) 글자
func _draw_tile(x: int, y: int, font: Font) -> void:
	var rect := _tile_rect(x, y)
	var s := map.get_structure(x, y)
	var color: Color = STRUCTURE_COLORS.get(s, TERRAIN_COLORS[map.get_terrain(x, y)])
	# 성안 빈땅은 살짝 밝게 해서 내성 범위가 보이게
	if s == CityMap.Structure.NONE and map.is_inside_wall(x, y):
		color = color.lightened(0.15)
	draw_rect(rect.grow(-0.5) if tile_size >= 10.0 else rect, color)
	# 공사 현장: 지을 건물 색을 반투명하게 + 아래쪽에 진행 막대
	var i := map.index(x, y)
	var site := map.site_structure[i]
	if site != CityMap.Structure.NONE:
		var target: Color = STRUCTURE_COLORS.get(site, Color.WHITE)
		draw_rect(rect.grow(-tile_size * 0.15), Color(target, 0.55))
		draw_rect(rect.grow(-1.0), Color(1, 1, 1, 0.9), false, 1.0)
		var work := float(BuildingCatalog.info(site).get("work", 1.0))
		var ratio := clampf(map.site_progress[i] / work, 0.0, 1.0)
		var bar_h := maxf(2.0, tile_size * 0.2)
		draw_rect(Rect2(rect.position + Vector2(1, tile_size - bar_h - 1), Vector2(tile_size - 2, bar_h)), Color(0, 0, 0, 0.6))
		var bar := Rect2(rect.position + Vector2(1, tile_size - bar_h - 1), Vector2((tile_size - 2) * ratio, bar_h))
		draw_rect(bar, Color(0.2, 1.0, 0.3))
	if tile_size >= 16.0 and STRUCTURE_LETTERS.has(s):
		var font_size := int(tile_size * 0.6)
		draw_string(font, rect.position + Vector2(tile_size * 0.2, tile_size * 0.75),
				STRUCTURE_LETTERS[s], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.8))


func _tile_rect(x: int, y: int) -> Rect2:
	return Rect2(offset + Vector2(x, y) * tile_size, Vector2.ONE * tile_size)


## 화면 좌표 → 칸 좌표
func screen_to_tile(pos: Vector2) -> Vector2i:
	return Vector2i(floori((pos.x - offset.x) / tile_size), floori((pos.y - offset.y) / tile_size))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.15)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var t := screen_to_tile(mb.position)
			tile_clicked.emit(t.x, t.y)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			offset += mm.relative
			queue_redraw()
		var t := screen_to_tile(mm.position)
		if t != _hover:
			_hover = t
			queue_redraw()
			tile_hovered.emit(t.x, t.y)


## 마우스 위치를 기준으로 확대/축소 (마우스 아래 칸이 제자리에 있도록)
func _zoom_at(pos: Vector2, factor: float) -> void:
	var new_size := clampf(tile_size * factor, MIN_TILE, MAX_TILE)
	var world_pos := (pos - offset) / tile_size
	tile_size = new_size
	offset = pos - world_pos * tile_size
	queue_redraw()
