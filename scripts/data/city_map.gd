class_name CityMap
extends RefCounted
## 도시 하나와 주변 땅의 격자(Grid) 지도입니다. (설계서 4-A 심시티와 공성 전장의 일체화)
##
## 지도는 가로 width × 세로 height 칸이고, 칸마다 두 겹의 정보가 있습니다.
##   1. terrain(지형): 평지, 강, 숲, 언덕 — 땅 자체의 성질
##   2. structure(구조물): 성벽, 해자, 농지, 건물 등 — 사람이 지은 것 (없으면 NONE)
## 칸 번호는 index = y * width + x 입니다. (왼쪽 위가 0,0)
##
## 이 지도는 Phase 3 공성전에서 그대로 전장 지형이 됩니다.
## (성벽은 막힌 칸, 해자는 메워야 지나갈 수 있는 칸, 성 밖 건물은 엄폐물)

enum Terrain { PLAINS, RIVER, FOREST, HILL }
enum Structure {
	NONE,
	WALL,       # 판축성벽
	GATE,       # 성문
	MOAT,       # 해자
	GOVERNOR,   # 태수부 (내성)
	BARRACKS,   # 병영 (내성)
	GRANARY,    # 군창 (내성)
	HOUSING,    # 이방 = 주거 (내성)
	SCHOOL,     # 학당 (내성)
	MARKET,     # 관시 = 성문 앞 시장 (곽외)
	FARMLAND,   # 농경지 (곽외)
	DOCK,       # 나루터 (곽외, 강가)
	MANOR,      # 오벽 = 호족 장원 (곽외)
	ROAD,       # 길
	PASTURE,    # 목축지 (곽외, 2026-12-22: 북쪽 성에서 땅 없는 백성이 가축을 침)
}

const TERRAIN_NAMES := ["평지", "강", "숲", "언덕"]
const STRUCTURE_NAMES := ["없음", "판축성벽", "성문", "해자", "태수부", "병영", "군창",
		"이방(주거)", "학당", "관시", "농경지", "나루터", "오벽", "길", "목축지"]

var width := 0
var height := 0
var terrain := PackedByteArray()
var structure := PackedByteArray()
## 성벽 안쪽(내성)이면 1. 공성전에서 "성안"과 "성 밖"을 가르는 기준
var inside_wall := PackedByteArray()
## 공사 현장: 짓고 있는 구조물 번호(없으면 NONE)와 지금까지 채운 공사량
var site_structure := PackedByteArray()
var site_progress := PackedFloat32Array()
## 공사 대기열 (칸 번호 순서). 앞쪽 현장부터 역부가 투입됨
var site_queue: Array[int] = []

## 성의 중심 칸과 내성 반지름 (성벽은 중심에서 이 거리의 네모 테두리)
var center := Vector2i.ZERO
var wall_radius := 0
## 현성 등급 (CastleClass). 공성전의 해자·성문·성벽 높이가 이 등급을 따름
var castle := CastleClass.LARGE


func _init(p_width: int = 0, p_height: int = 0) -> void:
	width = p_width
	height = p_height
	var n := width * height
	terrain.resize(n)
	structure.resize(n)
	inside_wall.resize(n)
	site_structure.resize(n)
	site_progress.resize(n)


func index(x: int, y: int) -> int:
	return y * width + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


func get_terrain(x: int, y: int) -> int:
	return terrain[index(x, y)]


func get_structure(x: int, y: int) -> int:
	return structure[index(x, y)]


func set_terrain(x: int, y: int, t: int) -> void:
	terrain[index(x, y)] = t


func set_structure(x: int, y: int, s: int) -> void:
	structure[index(x, y)] = s


func is_inside_wall(x: int, y: int) -> bool:
	return inside_wall[index(x, y)] == 1


## 이 칸에 새 구조물을 지을 수 있는지 (공사 중이 아닌 빈 평지만 가능. 숲·언덕 개간은 나중 단계)
func is_buildable(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var i := index(x, y)
	return structure[i] == Structure.NONE and terrain[i] == Terrain.PLAINS \
			and site_structure[i] == Structure.NONE


func has_site(x: int, y: int) -> bool:
	return site_structure[index(x, y)] != Structure.NONE


## 상하좌우에 강이 있는지 (나루터 자리)
func is_riverside(x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = Vector2i(x, y) + d
		if in_bounds(q.x, q.y) and get_terrain(q.x, q.y) == Terrain.RIVER:
			return true
	return false


## 구조물 종류별 칸 수를 셉니다. 결과: {구조물 번호: 칸 수}
func count_structures() -> Dictionary:
	# [속도] 칸을 하나씩 세지 않고, 종류마다 배열의 빠른 세기(count)를 씀 (2026-12-23)
	var result := {}
	for s in STRUCTURE_NAMES.size():
		var n := structure.count(s)
		if n > 0:
			result[s] = n
	return result
