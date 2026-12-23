class_name NaturalGrowth
extends RefCounted
## 내정 건물이 인구에 맞춰 저절로 생깁니다. (사용자 결정 2026-12-12: 내정 건물은 짓지 않고, 방어건물만 지음)
##
## 매달 1일 인구 조사 뒤(NaturalGrowthSystem) 도시마다 필요한 칸 수를 계산해서, 모자란 만큼의
## NATURAL_GROWTH_SHARE (최소 1칸)씩 가까운 빈 칸에 생깁니다. 줄어들지는 않습니다.
##   - 농경지: 백성 수 ÷ FARMERS_PER_FARM_TILE. 단 성마다 농업 한계(farm_limit)까지만
##   - 이방(주거): 정착 인구 × NATURAL_HOUSING_HEADROOM ÷ PEOPLE_PER_HOUSING_TILE (성안이 차면 성 밖에)
##   - 목축지: 목축 적합도가 있는 북쪽 성만, 농지를 못 얻은 백성 ÷ HERDERS_PER_PASTURE_TILE (pasture_limit 까지, 2026-12-22)
##   - 나루터: 강가 도시만, 정착 인구 ÷ PEOPLE_PER_DOCK_TILE (dock_limit 까지). 배를 만드는 곳 (Boats)
##   - 병영: 병사 ÷ SOLDIERS_PER_BARRACKS_TILE / 군창: 인구가 GRANARY_STORAGE_DAYS 일 먹을 식량을 쌓을 만큼
## 성마다 땅이 다르므로 한계가 다릅니다. 농업 한계는 140년 호구에 묶음(farm_limit_for, 2026-12-21:
## 후한 전성기 인구를 땅의 한계로 봄), 실제 인구가 없는 시험장 성만 cities.json 의 agri 를 씀.
## 인구 한계(pop_cap) = 농업 한계까지 농사지을 때 먹여 살릴 수 있는 인구 (화면 표시·알림용).

const S := CityMap.Structure


## 게임 시작: 처음 지도를 바탕으로 성마다 농업 한계·나루터 한계를 정함 (MapGenerator 뒤에 부름)
static func init_limits(world: World) -> void:
	for city in world.cities:
		if city.map == null:
			continue
		var counts := city.map.count_structures()
		city.farm_limit = farm_limit_for(city, maxi(int(counts.get(S.FARMLAND, 0)), 1))
		city.dock_limit = GameConfig.DOCK_LIMIT_BASE if int(counts.get(S.DOCK, 0)) > 0 else 0
		set_pasture_limit(city)
		update_pop_cap(city)
		Walls.recount(city)


## 농업 한계(농경지 최대 칸) = 처음 농경지 × agri × FARM_LIMIT_FACTOR. 실제 인구가 있는 성은 첫 인구 조사 뒤
## anchor_to_history 가 140년 호구에 맞춰 다시 정함
static func farm_limit_for(city: CityData, farm_tiles: int) -> int:
	return int(farm_tiles * city.agri * GameConfig.FARM_LIMIT_FACTOR)


## 게임 시작, 첫 인구 조사 뒤 (2026-12-21 사용자 결정: 땅의 생산력 이상으로 인구가 늘면 안 됨):
## 실제 인구(140년 호구)가 있는 성은 땅 한계 인구 = 시작 인구 × LAND_CAP_HISTORY_FACTOR ÷ loss_190
## (= 140년 인구 × scale × 배율)이 되도록 농업 한계 칸을 정함. 처음 농경지가 그보다 많으면 넘는 칸은 놀림(Facilities)
static func anchor_to_history(world: World) -> void:
	for city in world.cities:
		if city.map == null or city.historical_population <= 0 or city.loss_190 <= 0.0:
			continue
		update_pop_cap(city)  # 땅 소출(farm_yield)을 처음 한 번 정함
		if city.farm_yield <= 0.0:
			continue
		var cap_people: float = city.census.population * GameConfig.LAND_CAP_HISTORY_FACTOR / city.loss_190
		# 난민이 몰려 140년보다 많은 성(장안)도 시작부터 굶지는 않게 시작 인구 × LAND_CAP_MIN_START 까지는 보장
		cap_people = maxf(cap_people, city.census.population * GameConfig.LAND_CAP_MIN_START)
		var per_tile := GameConfig.FARMERS_PER_FARM_TILE * city.farm_yield / GameConfig.FOOD_PER_PERSON_PER_DAY
		city.farm_limit = maxi(ceili(cap_people / per_tile), 1)
		set_pasture_limit(city)
		update_pop_cap(city)
		Facilities.refresh(city)


## 목축지 한계 칸 = 농업 한계 × 목축 적합도(horse_breed) × PASTURE_LIMIT_PER_BREED (적합도가 PASTURE_MIN_BREED 미만이면 0)
static func set_pasture_limit(city: CityData) -> void:
	if city.horse_breed < GameConfig.PASTURE_MIN_BREED:
		city.pasture_limit = 0
		return
	city.pasture_limit = maxi(int(city.farm_limit * city.horse_breed * GameConfig.PASTURE_LIMIT_PER_BREED), 1)


## 매달 결산일: 모자란 건물을 조금씩 생기게 함 (city_ids 를 비우면 모든 성)
static func monthly(world: World, city_ids: PackedInt32Array = PackedInt32Array()) -> void:
	for city in world.pick_cities(city_ids):
		if city.map == null:
			continue
		var c := city.census
		var settled := Facilities.settled_people(city)
		var counts := city.map.count_structures()
		var farms := mini(ceili(float(c.farmers) / GameConfig.FARMERS_PER_FARM_TILE), city.farm_limit)
		_grow(city, S.FARMLAND, farms, counts, ["outside"])
		# 목축지: 농지를 얻지 못한 백성이 가축을 침 (2026-12-22, 북쪽 성만)
		if city.pasture_limit > 0:
			var landless: int = int(c.farmers) - int(city.facilities.get("farm_capacity", 0))
			if landless > 0:
				_grow(city, S.PASTURE, mini(ceili(float(landless) / GameConfig.HERDERS_PER_PASTURE_TILE), city.pasture_limit),
						counts, ["outside"])
		_grow(city, S.HOUSING, ceili(settled * GameConfig.NATURAL_HOUSING_HEADROOM / GameConfig.PEOPLE_PER_HOUSING_TILE),
				counts, ["inside", "outside"])
		# 관시는 더 생기지 않음 (2026-12-22: 상업 없앰). 나루터는 강가 도시에 인구만큼 (배를 만드는 곳, Boats)
		if city.dock_limit > 0:
			_grow(city, S.DOCK, mini(ceili(settled / GameConfig.PEOPLE_PER_DOCK_TILE), city.dock_limit), counts, ["riverside"])
		_grow(city, S.BARRACKS, ceili(float(c.soldiers) / GameConfig.SOLDIERS_PER_BARRACKS_TILE), counts, ["inside", "outside"])
		var granaries := maxi(GameConfig.GRANARY_TILES, ceili(c.population * GameConfig.GRANARY_STORAGE_DAYS
				* GameConfig.FOOD_PER_PERSON_PER_DAY / GameConfig.FOOD_PER_GRANARY_TILE))
		_grow(city, S.GRANARY, granaries, counts, ["inside", "outside"])
		Facilities.refresh(city)
		update_pop_cap(city)


## 인구 한계 = (농업 한계까지 땅이 있을 때 거둘 식량 + 목축지 소출) ÷ 1인당 식량
## 백성 평균 농업력은 사람이 들고 나면 크게 흔들리므로, 땅 소출(farm_yield)은 천천히 따라감 (FARM_YIELD_FOLLOW)
static func update_pop_cap(city: CityData) -> void:
	var c := city.census
	if c.farmers <= 0:
		return
	var per_farmer: float = c.farm_power / float(c.farmers) * GameConfig.FOOD_PER_FARMING_POINT
	if city.farm_yield <= 0.0:
		city.farm_yield = per_farmer  # 처음 한 번
	else:
		city.farm_yield = lerpf(city.farm_yield, per_farmer, GameConfig.FARM_YIELD_FOLLOW)
	var fed_by_land := city.farm_limit * GameConfig.FARMERS_PER_FARM_TILE * city.farm_yield
	# 목축지가 먹여 살리는 몫 (목자 소출 = 농민 × PASTURE_FOOD_EFFICIENCY, 2026-12-22)
	fed_by_land += city.pasture_limit * GameConfig.HERDERS_PER_PASTURE_TILE * city.farm_yield * GameConfig.PASTURE_FOOD_EFFICIENCY
	city.land_cap = int(fed_by_land / GameConfig.FOOD_PER_PERSON_PER_DAY)
	city.pop_cap = city.land_cap  # 상단이 사 오는 곡식이 없으니 땅이 먹여 살리는 만큼 (2026-12-22)


## 땅 압박 = 인구 ÷ 인구 한계 (1.0 이면 꽉 참). 알림(징조)에 씀
static func land_pressure(city: CityData) -> float:
	if city.pop_cap <= 0:
		return 0.0
	return float(city.census.population) / city.pop_cap


## structure 를 target 칸이 될 때까지 (이번 달 몫만큼) 가까운 빈 칸에 놓음. places 를 차례로 시도
static func _grow(city: CityData, structure: int, target: int, counts: Dictionary, places: Array) -> void:
	var have := int(counts.get(structure, 0))
	var lack := target - have
	if lack <= 0:
		return
	var n := maxi(ceili(lack * GameConfig.NATURAL_GROWTH_SHARE), 1)
	var built := 0
	for place in places:
		for tile in find_tiles(city.map, place, n - built):
			city.map.set_structure(tile.x, tile.y, structure)
			built += 1
		if built >= n:
			counts[structure] = have + n
			return
	# 빈 땅이 모자람 (counts 는 고치지 않음: 이번 달에는 이 구조물을 다시 보지 않음)


## 놓을 수 있는 가장 가까운 빈 칸 (없으면 (-1, -1))
static func find_tile(m: CityMap, place: String) -> Vector2i:
	var found := find_tiles(m, place, 1)
	return found[0] if not found.is_empty() else Vector2i(-1, -1)


## 놓을 수 있는 가까운 빈 칸 n 개까지. 성 중심에서 네모 고리 모양으로 넓혀 가며 찾음
## (한 칸 찾을 때마다 처음부터 다시 돌지 않도록 한 번에 모음, 2026-12-23)
static func find_tiles(m: CityMap, place: String, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if n <= 0:
		return out
	var first := 0
	if place == "outside" or place == "riverside":
		first = m.wall_radius + GameConfig.MOAT_GAP + 2  # 해자 바깥부터
	var last := maxi(m.width, m.height) / 2
	for r in range(first, last + 1):
		for dy in range(-r, r + 1):
			var y := m.center.y + dy
			if y < 0 or y >= m.height:
				continue
			# 고리 테두리만: 맨 위·아래 줄은 모든 칸, 나머지 줄은 왼쪽·오른쪽 끝 두 칸
			for dx in range(-r, r + 1, 1 if absi(dy) == r else maxi(2 * r, 1)):
				var x := m.center.x + dx
				if x < 0 or x >= m.width or m.structure[y * m.width + x] != S.NONE:
					continue  # 대부분은 이미 찬 칸이라 먼저 거름
				if ConstructionSystem.placement_problem(m, x, y, place) == "":
					out.append(Vector2i(x, y))
					if out.size() >= n:
						return out
	return out
