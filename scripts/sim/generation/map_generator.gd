class_name MapGenerator
extends RefCounted
## 게임 시작 시 도시마다 격자 지도를 만듭니다. (설계서 4-A, Phase 2)
##
## 만드는 순서:
##   1. 지형: 평지를 깔고, 노이즈로 숲·언덕을 흩뿌리고, 설정한 방향에 강을 흐르게 함
##      (성 주변은 평지로 비워 둠)
##   2. 내성: 중심에서 wall_radius 거리(WallSize: 고증 또는 인구로 정함)에 네모난 판축성벽, 동서남북 성문, 바깥에 해자, 해자 위 다리(길)
##   3. 길: 성문에서 지도 끝까지 큰길, 성안 십자 대로
##   4. 성안 건물: 태수부(중앙) → 병영·군창·공방·학당 → 인구의 120%가 살 만큼 이방(주거), 나머지는 빈터
##   5. 성 밖: 남문 앞 관시, 해자 바깥으로 농경지(농민 수만큼), 강가 나루터, 먼 곳에 오벽
##
## 건물 수는 그 도시의 실제 인구(병사·상인·농민 수)를 보고 정합니다.
## 무작위 요소는 world.rng 로만 뽑으므로 같은 seed 면 같은 지도가 나옵니다.

const T := CityMap.Terrain
const S := CityMap.Structure


static func generate_all(world: World) -> void:
	var summaries := PopulationStats.summarize(world)
	var templates := MapTemplates.new()  # 현은 틀에서 베낌 (빠름, 2026-12-23)
	for city in world.cities:
		city.map = templates.make(world.rng, city, summaries[city.id]) if MapTemplates.fits(city) \
				else generate(world.rng, city, summaries[city.id])


static func generate(rng: RandomNumberGenerator, city: CityData, summary: Dictionary) -> CityMap:
	# 성 크기: 지정 값 → 고증(실제 성벽 크기) → 인구 어림 순 (WallSize)
	var r := WallSize.radius(city, int(summary.total))
	var m := draw_land(rng, WallSize.map_size(r), r, str(city.map_settings.get("river", "none")))
	place_inner_buildings(rng, m, city, summary, near_free_tiles(m, true))
	place_outer_land(rng, m, city, summary, near_free_tiles(m, false))
	return m


## 건물 없이 지형·성벽·해자·길만 그린 지도 (MapTemplates 의 틀도 이것으로 만듦)
static func draw_land(rng: RandomNumberGenerator, size: int, r: int, river: String, castle := CastleClass.LARGE) -> CityMap:
	var m := CityMap.new(size, size)
	m.center = Vector2i(size / 2, size / 2)
	m.wall_radius = r
	m.castle = castle
	_make_terrain(rng, m, river)
	var gates := CastleClass.gate_dirs(castle, river)
	_make_walls(m, gates)
	_make_roads(m, gates)
	return m


# ─────────────────────────────────────────────
# 1. 지형
# ─────────────────────────────────────────────

static func _make_terrain(rng: RandomNumberGenerator, m: CityMap, river: String) -> void:
	var forest_noise := FastNoiseLite.new()
	forest_noise.seed = rng.randi()
	forest_noise.frequency = 0.08
	var hill_noise := FastNoiseLite.new()
	hill_noise.seed = rng.randi()
	hill_noise.frequency = 0.05
	# 성 주변 이 거리 안쪽은 숲·언덕 없이 평지로 둠 (농지 자리)
	var clear := m.wall_radius + 10
	for y in m.height:
		for x in m.width:
			var t := T.PLAINS
			if _dist(m, x, y) > clear:
				# 노이즈 값(-1~1)이 높은 곳만 숲·언덕. AMOUNT 가 클수록 기준이 낮아져 많아짐
				if hill_noise.get_noise_2d(x, y) > 1.0 - GameConfig.HILL_AMOUNT * 4.0:
					t = T.HILL
				elif forest_noise.get_noise_2d(x, y) > 1.0 - GameConfig.FOREST_AMOUNT * 4.0:
					t = T.FOREST
			m.set_terrain(x, y, t)
	if river != "none":
		_make_river(rng, m, river)


## 지도 한쪽 가장자리 근처에 구불구불한 강(폭 2칸)을 그립니다.
static func _make_river(rng: RandomNumberGenerator, m: CityMap, side: String) -> void:
	var phase := rng.randf() * TAU
	# 성벽 바깥 해자와 겹치지 않도록 중심에서 충분히 떨어진 곳에 강을 둠
	var offset := m.wall_radius + 6
	for i in m.width:
		var wave := int(sin(i * 0.12 + phase) * 2.5)
		for w in 2:
			var pos := 0
			match side:
				"north", "west":
					pos = m.center.y - offset - 4 + wave + w
				_:
					pos = m.center.y + offset + 4 + wave + w
			var x := i if side == "north" or side == "south" else pos
			var y := pos if side == "north" or side == "south" else i
			if m.in_bounds(x, y):
				m.set_terrain(x, y, T.RIVER)


# ─────────────────────────────────────────────
# 2. 성벽·성문·해자
# ─────────────────────────────────────────────

static func _make_walls(m: CityMap, gates: Array[Vector2i]) -> void:
	var r := m.wall_radius
	var moat_r := r + GameConfig.MOAT_GAP + 1
	for y in m.height:
		for x in m.width:
			var d := _dist(m, x, y)
			if d < r:
				m.inside_wall[m.index(x, y)] = 1
			elif d == r:
				m.set_structure(x, y, S.WALL)
			elif d == moat_r and m.get_terrain(x, y) != T.RIVER:
				m.set_structure(x, y, S.MOAT)
	# 성문(대·중은 동서남북, 소는 두 곳), 그 바깥 해자 칸은 다리(길)
	for dir in gates:
		var gate: Vector2i = m.center + dir * r
		m.set_structure(gate.x, gate.y, S.GATE)
		var bridge: Vector2i = m.center + dir * moat_r
		m.set_structure(bridge.x, bridge.y, S.ROAD)


# ─────────────────────────────────────────────
# 3. 길
# ─────────────────────────────────────────────

## 성문에서 지도 끝까지 큰길 + 성안 십자 대로 (성문이 두 곳이면 한 줄). 강은 건너뛰지 않고 그 칸만 비워 둠 (다리는 나중 단계)
static func _make_roads(m: CityMap, gates: Array[Vector2i]) -> void:
	var c := m.center
	if Vector2i(1, 0) in gates:
		for x in m.width:
			_road(m, x, c.y)
	if Vector2i(0, 1) in gates:
		for y in m.height:
			_road(m, c.x, y)


static func _road(m: CityMap, x: int, y: int) -> void:
	if m.get_terrain(x, y) == T.RIVER:
		return
	var s := m.get_structure(x, y)
	if s == S.NONE:
		m.set_structure(x, y, S.ROAD)


# ─────────────────────────────────────────────
# 4. 성안 건물
# ─────────────────────────────────────────────

## near = 성안 빈 칸을 중심에서 가까운 순으로 정렬한 목록 (near_free_tiles)
static func place_inner_buildings(rng: RandomNumberGenerator, m: CityMap, city: CityData, summary: Dictionary, near: Array[Vector2i]) -> void:
	# 태수부: 중심 바로 옆 2×2
	for dy in [-2, -1]:
		for dx in [-2, -1]:
			m.set_structure(m.center.x + dx, m.center.y + dy, S.GOVERNOR)

	# 남은 성안 빈칸을 중심에서 가까운 순으로 차례로 배정
	var free := near.filter(func(p: Vector2i) -> bool: return m.is_buildable(p.x, p.y))
	var roles: Array = summary.roles
	var plan := [
		[S.BARRACKS, maxi(1, ceili(float(roles[PopulationStore.Role.SOLDIER]) / GameConfig.SOLDIERS_PER_BARRACKS_TILE))],
		[S.GRANARY, GameConfig.GRANARY_TILES],
		# 학당은 지금 교화도를 딱 감당할 만큼 (올림)
		[S.SCHOOL, maxi(1, ceili(city.education / GameConfig.EDUCATION_PER_SCHOOL_TILE))],
	]
	var cursor := 0
	for item in plan:
		for i in item[1]:
			if cursor >= free.size():
				return
			# 같은 종류가 한곳에 몰리지 않게 가까운 몇 칸 중 하나를 고름
			var pick := mini(cursor + rng.randi_range(0, 3), free.size() - 1)
			var tmp: Vector2i = free[cursor]
			free[cursor] = free[pick]
			free[pick] = tmp
			m.set_structure(free[cursor].x, free[cursor].y, item[0])
			cursor += 1
	# 나머지 성안 빈칸 중 일부를 이방(주거)으로 (정착 인구의 120%가 살 만큼). 성벽 쪽 바깥 칸은 빈터로 남겨 새 건물 자리를 둠
	var settled := int(summary.total) - int(summary.roles[PopulationStore.Role.REFUGEE])
	var housing := ceili(settled * GameConfig.START_HOUSING_HEADROOM / GameConfig.PEOPLE_PER_HOUSING_TILE)
	for i in range(cursor, mini(cursor + housing, free.size())):
		m.set_structure(free[i].x, free[i].y, S.HOUSING)


# ─────────────────────────────────────────────
# 5. 성 밖 (곽외)
# ─────────────────────────────────────────────

## near = 성 밖 빈 평지를 중심에서 가까운 순으로 정렬한 목록 (near_free_tiles)
static func place_outer_land(rng: RandomNumberGenerator, m: CityMap, city: CityData, summary: Dictionary, near: Array[Vector2i]) -> void:
	var moat_r := m.wall_radius + GameConfig.MOAT_GAP + 1
	# 관시: 남문 다리 바로 앞 길 양옆
	var markets := maxi(2, ceili(float(summary.total) / GameConfig.PEOPLE_PER_MARKET_TILE))
	var y := m.center.y + moat_r + 1
	var placed := 0
	while placed < markets and y < m.height:
		for dx in [-1, 1]:
			if placed < markets and m.is_buildable(m.center.x + dx, y):
				m.set_structure(m.center.x + dx, y, S.MARKET)
				placed += 1
		y += 1

	# 농경지: 해자 바깥 빈 평지를 성에서 가까운 순으로 (해자 바로 옆 1칸은 비워 둠)
	var farms := ceili(summary.roles[PopulationStore.Role.FARMER] * GameConfig.START_FARM_HEADROOM / GameConfig.FARMERS_PER_FARM_TILE)
	var left := farms
	for p in near:
		if left <= 0:
			break
		if _dist(m, p.x, p.y) > moat_r + 1 and m.is_buildable(p.x, p.y):
			m.set_structure(p.x, p.y, S.FARMLAND)
			left -= 1

	# 나루터: 성에서 가장 가까운 강가 평지 2칸
	var docks := 2 if str(city.map_settings.get("river", "none")) != "none" else 0
	for p in near:
		if docks <= 0:
			break
		if m.is_buildable(p.x, p.y) and m.is_riverside(p.x, p.y):
			m.set_structure(p.x, p.y, S.DOCK)
			docks -= 1

	# 오벽(호족 장원): 성에서 멀리 떨어진 빈 평지에 무작위로
	var manors := int(city.map_settings.get("manors", 0))
	if manors <= 0:
		return
	var far := near.filter(func(p: Vector2i) -> bool: return m.is_buildable(p.x, p.y) and _dist(m, p.x, p.y) > moat_r + 8)
	for i in manors:
		if far.is_empty():
			break
		var p: Vector2i = far.pop_at(rng.randi() % far.size())
		m.set_structure(p.x, p.y, S.MANOR)


# ─────────────────────────────────────────────
# 도우미
# ─────────────────────────────────────────────

## 중심에서의 "네모 거리" (체비쇼프 거리). 성벽이 네모나게 둘러지도록 이 거리를 씀
static func _dist(m: CityMap, x: int, y: int) -> int:
	return maxi(absi(x - m.center.x), absi(y - m.center.y))


## 중심에서의 직선 거리 제곱 (가까운 순 정렬용. 둥글게 퍼지도록)
static func _dist2(m: CityMap, p: Vector2i) -> int:
	return (p - m.center).length_squared()


## 빈 평지 칸을 중심에서 가까운 순으로 정렬한 목록
static func near_free_tiles(m: CityMap, inside: bool) -> Array[Vector2i]:
	var free := _free_tiles(m, inside)
	free.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _dist2(m, a) < _dist2(m, b))
	return free


## 성안(inside=true) 또는 성 밖(false)의 빈 평지 칸 목록
static func _free_tiles(m: CityMap, inside: bool) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in m.height:
		for x in m.width:
			if m.is_inside_wall(x, y) == inside and m.is_buildable(x, y):
				result.append(Vector2i(x, y))
	return result
