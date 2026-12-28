class_name FieldMap
extends RefCounted
## 들판 전투 자리의 상세 격자 (사용자 결정 2026-12-13: 큰 지도는 1.4km 지형 칸, 전투 자리만 87m 상세 격자)
##
## 두 군대가 길에서 마주치면 그 자리에 도시 칸과 같은 크기(약 87m)의 전장 격자를 그 자리에서 만듭니다.
## 만드는 법:
##   1. 칸마다 그 아래 큰 지형 칸(WorldTerrain, 1.4km)을 읽음. 경계는 무늬로 살짝 흐트려 네모나지 않게
##   2. 작은 무늬로 평지 속 작은 숲·언덕, 숲 속 빈터, 산 속 고갯길 같은 잔 지형을 흩뿌림
##   큰 지도의 강 칸은 넓어서, 그 안에 구불구불한 물줄기만 물로 두고 나머지는 물가 늪·평지로
##   3. 군대가 오던 길을 한 줄 그어 둠 (길 칸은 지형이 험해도 빨리 움직임, 강은 나루·다리로 건넘)
## 쓰임 (Battle):
##   - 이동 속도: 칸 지형마다 다름 (speed_mult). 기병은 평지·길에서만 빨리 달리고 돌격함
##   - 피해: 구릉·산·숲에 선 부대는 덜 맞고, 늪·물속은 더 맞음. 낮은 곳에서 높은 곳을 치면 손해
## 그리기는 IsoFieldTerrain(입체)과 BattlePainter(평면 보기)가 합니다. 무작위는 world.rng 에서 씨앗 하나만 받아 씁니다.

const Kind := WorldTerrain.Kind

var width := 0
var height := 0
## 칸마다 지형 종류 (WorldTerrain.Kind), 길 칸 표시 (1 = 길)
var kinds := PackedByteArray()
var road := PackedByteArray()
## 길 방향 (길이 없으면 ZERO). 길은 전장 가운데를 이 방향으로 지남 (화면이 매끄러운 띠로 그릴 때 씀)
var road_dir := Vector2.ZERO
## 전장 (0,0) 칸의 전국 지도 좌표
var origin := Vector2.ZERO


## 전장 격자 만들기. center = 전국 지도 위 전투 자리, road_dir = 길 방향 (없으면 ZERO)
static func generate(center: Vector2, w: int, h: int, road_dir: Vector2, seed_value: int) -> FieldMap:
	var m := FieldMap.new()
	m.width = w
	m.height = h
	var t := GameConfig.CITY_TILE_WORLD_UNITS
	m.origin = center - Vector2(w, h) * t / 2.0
	m.kinds.resize(w * h)
	m.road.resize(w * h)
	m.road.fill(0)
	var warp := FastNoiseLite.new()
	warp.seed = seed_value
	warp.frequency = GameConfig.FIELD_WARP_FREQ
	var detail := FastNoiseLite.new()
	detail.seed = seed_value + 7
	detail.frequency = GameConfig.FIELD_DETAIL_FREQ
	var stream := FastNoiseLite.new()
	stream.seed = seed_value + 13
	stream.frequency = GameConfig.FIELD_STREAM_FREQ
	for y in h:
		for x in w:
			var wp := m.origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * t
			var off := Vector2(warp.get_noise_2d(x, y), warp.get_noise_2d(x + 500.0, y + 500.0)) * GameConfig.FIELD_WARP * 2.0
			var k := WorldTerrain.at(wp + off)
			if k == Kind.WATER:
				k = _riverside(stream.get_noise_2d(x, y), detail.get_noise_2d(x, y))
			m.kinds[y * w + x] = _add_detail(k, detail.get_noise_2d(x, y))
	if road_dir != Vector2.ZERO:
		m.road_dir = road_dir.normalized()
		m._draw_road(m.road_dir)
	return m


## 큰 지형 위에 잔 지형을 얹음 (n = -1~1 무늬 값)
static func _add_detail(k: int, n: float) -> int:
	var hi := GameConfig.FIELD_DETAIL_HIGH
	var lo := GameConfig.FIELD_DETAIL_LOW
	match k:
		Kind.PLAIN:
			if n > hi:
				return Kind.FOREST   # 마을 숲·작은 숲
			if n < lo:
				return Kind.HILLS    # 낮은 언덕
		Kind.HILLS:
			if n > hi:
				return Kind.FOREST
			if n < lo:
				return Kind.PLAIN    # 골짜기 밭
		Kind.MOUNTAIN:
			if n < lo + 0.15:
				return Kind.HILLS    # 고갯길·산기슭
		Kind.FOREST:
			if n < lo + 0.1:
				return Kind.PLAIN    # 숲속 빈터
		Kind.MARSH:
			if n > hi:
				return Kind.PLAIN    # 늪 사이 마른 땅
	return k


## 큰 지도의 강·호수 칸(1.4km)은 실제 물길보다 훨씬 넓으므로, 그 안에 구불구불한 물줄기만 물로 두고
## 나머지는 물가 늪·평지로 바꿈 (s = 물줄기 무늬, n = 잔 지형 무늬)
static func _riverside(s: float, n: float) -> int:
	if absf(s) < GameConfig.FIELD_STREAM_WIDTH:
		return Kind.WATER
	return Kind.MARSH if n > 0.0 else Kind.PLAIN


## 전장 가운데를 지나는 길 한 줄
func _draw_road(dir: Vector2) -> void:
	var c := Vector2(width, height) / 2.0
	var normal := dir.orthogonal()
	for y in height:
		for x in width:
			var p := Vector2(x, y) + Vector2(0.5, 0.5) - c
			if absf(p.dot(normal)) <= GameConfig.FIELD_ROAD_HALF_WIDTH:
				road[y * width + x] = 1


func index_of(pos: Vector2) -> int:
	var x := clampi(int(pos.x), 0, width - 1)
	var y := clampi(int(pos.y), 0, height - 1)
	return y * width + x


## 전장 위치(칸 단위 좌표)의 지형 종류
func kind_at(pos: Vector2) -> int:
	return kinds[index_of(pos)]


func is_road(pos: Vector2) -> bool:
	return road[index_of(pos)] == 1


## 이 자리에서의 이동 속도 배율 (기병은 평지·길에서만 CAVALRY_SPEED_MULT)
func speed_mult(pos: Vector2, cavalry: bool) -> float:
	var k := kind_at(pos)
	var on_road := is_road(pos)
	var s: float = GameConfig.TERRAIN_ROAD_SPEED[k] if on_road else GameConfig.FIELD_TILE_SPEED[k]
	if cavalry and cavalry_ground(pos):
		s *= GameConfig.CAVALRY_SPEED_MULT
	return s


## 기병이 달리고 돌격할 수 있는 땅인지 (평지 또는 길)
func cavalry_ground(pos: Vector2) -> bool:
	return is_road(pos) or GameConfig.FIELD_CAVALRY_KINDS.has(kind_at(pos))


## 높이 순위 (평지·늪·물 0, 숲 0, 구릉 1, 산 2)
static func height_rank(k: int) -> int:
	if k == Kind.MOUNTAIN:
		return 2
	if k == Kind.HILLS:
		return 1
	return 0


## 공격자 자리 → 맞는 쪽 자리에서의 피해 배율 (맞는 쪽 지형 방어 × 공격자 발밑 × 오르막)
func damage_mult(atk_pos: Vector2, def_pos: Vector2) -> float:
	var ak := kind_at(atk_pos)
	var dk := kind_at(def_pos)
	var m: float = GameConfig.FIELD_TILE_DEFENSE[dk] * GameConfig.FIELD_TILE_ATTACK[ak]
	# 오르막: 치는 쪽이 선 칸이나 그 한 칸 뒤(올라온 자리)가 더 낮으면
	# (2026-12-18 십 단위: 맞붙는 거리가 짧아 둘이 같은 언덕 가장자리 칸에 서는 일이 많음)
	var back := kind_at(atk_pos - (def_pos - atk_pos).normalized())
	if height_rank(dk) > mini(height_rank(ak), height_rank(back)):
		m *= GameConfig.FIELD_UPHILL_MULT
	return m


## 지형별 칸 수 (검사·설명용)
func counts() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(WorldTerrain.NAMES.size())
	for k in kinds:
		out[k] += 1
	return out
