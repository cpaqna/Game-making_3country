class_name WorldTerrain
extends RefCounted
## 전국 지도의 지형 칸 (사용자 결정 2026-12-13: 큰 지도 전체에 1.4km 지형 칸)
##
## data/world_terrain.bin = 지도 1칸(1.4km)마다 지형 종류 한 바이트(가로 1497 × 세로 1312, zlib 압축).
## 실제 고도(AWS Terrain Tiles)와 후한 시대 강·호수로 저장소 밖 파이썬 스크립트(build_terrain_grid.py)가 만들었음.
## 숲·늪은 실제 식생 자료가 없어 고도·기복·위도·물가로 어림한 것입니다.
## 쓰임:
##   - 길의 행군 일수: 길이 지나는 칸의 지형만큼 느려짐 (road_factor → Realms.travel_days)
##   - 시야·매복: 숲·산·구릉에 있는 것은 더 가까이 가야 보임 (hide_factor → Vision·FarmerWatch·Scouts)
##   - 척후의 들판 이동 속도 (speed_at)
##   - 화면: 확대하면 지형 칸이 보임 (TerrainPainter)
## 도시 격자(87m 칸)는 따로 CityMap 에 있습니다.

enum Kind { SEA, PLAIN, HILLS, MOUNTAIN, FOREST, MARSH, WATER }
const NAMES := ["바다", "평지", "구릉", "산", "숲", "늪", "강·호수"]
const PATH := "res://data/world_terrain.bin"
const WIDTH := 1497  # 2027-01-02 요동까지 넓힘 (전에는 1315)
const HEIGHT := 1312

static var _grid := PackedByteArray()
static var _loaded := false
## 길 행군 배율 캐시 (두 끝점 → 배율)
static var _road_cache := {}


## 처음 쓸 때 한 번 읽음. 파일이 없으면 모두 평지로 봄
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(PATH):
		push_warning("지형 칸 파일이 없습니다: " + PATH)
		return
	var raw := FileAccess.get_file_as_bytes(PATH)
	_grid = raw.decompress(WIDTH * HEIGHT, FileAccess.COMPRESSION_DEFLATE)
	if _grid.size() != WIDTH * HEIGHT:
		push_warning("지형 칸 파일 크기가 맞지 않습니다")
		_grid = PackedByteArray()


## 지형 칸 바이트 전체 (화면이 그림을 만들 때)
static func grid() -> PackedByteArray:
	_load()
	return _grid


## 지도 좌표의 지형 종류
static func at(pos: Vector2) -> int:
	_load()
	if _grid.is_empty():
		return Kind.PLAIN
	var x := clampi(int(pos.x), 0, WIDTH - 1)
	var y := clampi(int(pos.y), 0, HEIGHT - 1)
	return _grid[y * WIDTH + x]


static func name_at(pos: Vector2) -> String:
	return NAMES[at(pos)]


## 길 위 행군 속도 배율 (길이 있어 들판보다 덜 느림)
static func road_speed(kind: int) -> float:
	return GameConfig.TERRAIN_ROAD_SPEED[kind]


## 들판(길 밖) 이동 속도 배율 (척후)
static func speed_at(pos: Vector2) -> float:
	return GameConfig.TERRAIN_FIELD_SPEED[at(pos)]


## 숨기 좋은 정도: 이 배율만큼 더 가까이 와야 보임 (평지 1.0, 숲 0.5 …)
static func hide_factor(pos: Vector2) -> float:
	return GameConfig.TERRAIN_HIDE[at(pos)]


## 두 점을 잇는 길의 행군 배율 = 지나는 칸들의 (1 ÷ 속도) 평균. 1.0 = 평지와 같음, 1.3 = 30% 더 걸림
static func road_factor(a: Vector2, b: Vector2) -> float:
	var key := Vector4(a.x, a.y, b.x, b.y)
	if _road_cache.has(key):
		return _road_cache[key]
	var dist := a.distance_to(b)
	var steps := maxi(int(dist / GameConfig.TERRAIN_ROAD_SAMPLE), 1)
	var total := 0.0
	for i in steps:
		var p := a.lerp(b, (i + 0.5) / steps)
		total += 1.0 / road_speed(at(p))
	var f := total / steps
	_road_cache[key] = f
	return f
