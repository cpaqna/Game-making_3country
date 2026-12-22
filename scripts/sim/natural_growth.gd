class_name NaturalGrowth
extends RefCounted
## 내정 건물이 인구에 맞춰 저절로 생깁니다. (사용자 결정 2026-12-12: 내정 건물은 짓지 않고, 방어건물만 지음)
##
## 매달 1일 인구 조사 뒤(NaturalGrowthSystem) 도시마다 필요한 칸 수를 계산해서, 모자란 만큼의
## NATURAL_GROWTH_SHARE (최소 1칸)씩 가까운 빈 칸에 생깁니다. 줄어들지는 않습니다.
##   - 농경지: 백성 수 ÷ FARMERS_PER_FARM_TILE. 단 성마다 농업 한계(farm_limit)까지만
##   - 이방(주거): 정착 인구 × NATURAL_HOUSING_HEADROOM ÷ PEOPLE_PER_HOUSING_TILE (성안이 차면 성 밖에)
##   - 관시(시장): 정착 인구 ÷ PEOPLE_PER_MARKET_TILE. 성마다 상업 한계(market_limit)까지만
##   - 나루터: 강가 도시만, 관시 수에 맞춰 (dock_limit 까지)
##   - 병영: 병사 ÷ SOLDIERS_PER_BARRACKS_TILE / 군창: 인구가 GRANARY_STORAGE_DAYS 일 먹을 식량을 쌓을 만큼
## 성마다 땅과 장삿길(commerce)이 다르므로 한계가 다릅니다. 농업 한계는 140년 호구에 묶음(farm_limit_for, 2026-12-21:
## 후한 전성기 인구를 땅의 한계로 봄), 실제 인구가 없는 시험장 성만 cities.json 의 agri 를 씀.
## 인구 한계(pop_cap) = 농업 한계까지 농사지을 때 먹여 살릴 수 있는 인구 (상단이 사 오는 곡식 포함, 화면 표시·알림용).

const S := CityMap.Structure


## 게임 시작: 처음 지도를 바탕으로 성마다 농업·상업 한계를 정함 (MapGenerator 뒤에 부름)
static func init_limits(world: World) -> void:
	for city in world.cities:
		if city.map == null:
			continue
		var counts := city.map.count_structures()
		city.farm_limit = farm_limit_for(city, maxi(int(counts.get(S.FARMLAND, 0)), 1))
		city.market_limit = maxi(int(maxi(int(counts.get(S.MARKET, 0)), 1) * city.commerce * GameConfig.MARKET_LIMIT_FACTOR), 1)
		city.dock_limit = int(GameConfig.DOCK_LIMIT_BASE * city.commerce) if int(counts.get(S.DOCK, 0)) > 0 else 0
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
		update_pop_cap(city)
		Facilities.refresh(city)


## 매달: 모자란 건물을 조금씩 생기게 함
static func monthly(world: World) -> void:
	for city in world.cities:
		if city.map == null:
			continue
		var c := city.census
		var settled := Facilities.settled_people(city)
		var counts := city.map.count_structures()
		var farms := mini(ceili(float(c.farmers) / GameConfig.FARMERS_PER_FARM_TILE), city.farm_limit)
		_grow(city, S.FARMLAND, farms, counts, ["outside"])
		_grow(city, S.HOUSING, ceili(settled * GameConfig.NATURAL_HOUSING_HEADROOM / GameConfig.PEOPLE_PER_HOUSING_TILE),
				counts, ["inside", "outside"])
		var markets := mini(ceili(settled / GameConfig.PEOPLE_PER_MARKET_TILE), city.market_limit)
		_grow(city, S.MARKET, markets, counts, ["outside"])
		if city.dock_limit > 0:
			_grow(city, S.DOCK, mini(ceili(markets / 2.0), city.dock_limit), counts, ["riverside"])
		_grow(city, S.BARRACKS, ceili(float(c.soldiers) / GameConfig.SOLDIERS_PER_BARRACKS_TILE), counts, ["inside", "outside"])
		var granaries := maxi(GameConfig.GRANARY_TILES, ceili(c.population * GameConfig.GRANARY_STORAGE_DAYS
				* GameConfig.FOOD_PER_PERSON_PER_DAY / GameConfig.FOOD_PER_GRANARY_TILE))
		_grow(city, S.GRANARY, granaries, counts, ["inside", "outside"])
		Facilities.refresh(city)
		update_pop_cap(city)


## 인구 한계 = (농업 한계까지 땅이 있을 때 거둘 식량 + 상단이 사 오는 하루 곡식) ÷ 1인당 식량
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
	city.land_cap = int(fed_by_land / GameConfig.FOOD_PER_PERSON_PER_DAY)
	# 상단이 꾸준히 사 오는 곡식만큼 더 먹여 살림 (상업 도시는 땅의 한계보다 많은 사람을 품음)
	city.pop_cap = int((fed_by_land + city.import_rate) / GameConfig.FOOD_PER_PERSON_PER_DAY)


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
	for i in n:
		var tile := Vector2i(-1, -1)
		for place in places:
			tile = find_tile(city.map, place)
			if tile.x >= 0:
				break
		if tile.x < 0:
			return  # 빈 땅이 없음
		city.map.set_structure(tile.x, tile.y, structure)
	counts[structure] = have + n


## 놓을 수 있는 가장 가까운 빈 칸 (없으면 (-1, -1)). 성 중심에서 네모 고리 모양으로 넓혀 가며 찾음
static func find_tile(m: CityMap, place: String) -> Vector2i:
	var first := 0
	if place == "outside" or place == "riverside":
		first = m.wall_radius + GameConfig.MOAT_GAP + 2  # 해자 바깥부터
	var last := maxi(m.width, m.height) / 2
	for r in range(first, last + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue  # 고리 테두리만
				var x := m.center.x + dx
				var y := m.center.y + dy
				if ConstructionSystem.placement_problem(m, x, y, place) == "":
					return Vector2i(x, y)
	return Vector2i(-1, -1)
