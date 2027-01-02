class_name Bandits
extends RefCounted
## 도적 (2026-12-15, 사용자: "다 해줘" — 고향에 못 간 패잔병이 도적·유민이 됨)
##
## 도적은 인구 명부의 실제 사람(직업 Role.BANDIT)입니다. 성 둘레 들판·산에 숨어 지냅니다.
## - 생김: 전투에서 흩어져 쫓기지 않고 살아남은 병사(BattlePursuit.settle_fled)가
##   STRAGGLER_BANDIT_CHANCE 로 도적, STRAGGLER_REFUGEE_CHANCE 로 유민이 되고 나머지는 고향 성의 병사로 돌아감
## - 매달(BanditSystem):
##   · 치안: 성안 치안은 건드리지 않음 (사용자 결정 2026-12-21: 둘레 소성의 일)
##   · 노략: 도적 1명당 BANDIT_LOOT_FOOD 만큼 성 비축 식량을 빼앗아 감 (먹는 것은 유민처럼 들판에서)
##   · 토벌: 성에 남은 병사가 도적보다 많을수록 일부를 잡음 (반은 죽고 반은 붙잡혀 백성이 됨)
##   · 귀순: 치안이 좋을수록 BANDIT_RETURN_RATE 만큼 도적질을 그만두고 유민이 됨 (MigrationSystem 이 정착시킴)
## - 일하지 않고, 세금을 내지 않고, 결혼하지 않고, 징병되지 않음 (RoleAllocator·FamilySystem 에서 뺌)


## 패잔병 한 명의 길: 0 = 고향 성의 병사로, 1 = 유민, 2 = 도적
static func straggler_fate(world: World) -> int:
	var r := world.rng.randf()
	if r < GameConfig.STRAGGLER_BANDIT_CHANCE:
		return 2
	if r < GameConfig.STRAGGLER_BANDIT_CHANCE + GameConfig.STRAGGLER_REFUGEE_CHANCE:
		return 1
	return 0


## 패잔병을 도적(또는 유민)으로: 군대·계급을 잃음
static func turn(world: World, id: int, role: int) -> void:
	var store := world.store
	store.set_army(id, PopulationStore.NO_ID)
	store.set_rank(id, PopulationStore.Rank.COMMONER)
	store.set_role(id, role, world.today)
	if role == PopulationStore.Role.BANDIT:
		world.cities[store.city_id[id]].count("bandits_new")


## 성마다 도적 ID 목록
static func by_city(world: World) -> Array:
	var out := []
	for c in world.cities:
		out.append([])
	var store := world.store
	var alive := store.alive
	var roles := store.role
	var city_of := store.city_id
	for id in store.special_ids():
		if alive[id] == 1 and roles[id] == PopulationStore.Role.BANDIT:
			out[city_of[id]].append(id)
	return out


## 매달 1일
static func monthly(world: World) -> void:
	var lists := by_city(world)
	for city in world.cities:
		var ids: Array = lists[city.id]
		city.bandits = ids.size()
		if ids.is_empty():
			continue
		_harm(world, city, ids.size())
		var caught := _suppress(world, city, ids)
		_return(world, city, ids, caught)
		city.bandits = ids.size() - caught.size()


## 노략 (성 치안은 건드리지 않음, 사용자 결정 2026-12-21: 도적은 성안이 아니라 둘레 소성의 일 — 소성이 생기면 그쪽에 반영)
static func _harm(world: World, city: CityData, n: int) -> void:
	var loot := minf(city.food, n * GameConfig.BANDIT_LOOT_FOOD)
	city.move_food(-loot, FoodBook.Why.ROBBED)
	city.bandit_loot += loot
	if city.realm == world.player_realm and n >= GameConfig.BANDIT_ALERT_COUNT:
		FoodRelief.alert(world, city, "bandits", "%s 둘레에 도적 %d명이 들끓습니다 (식량 노략). 병사를 성에 두면 토벌합니다" % [city.name, n])


## 토벌: 성에 남은 병사 ÷ 도적 수에 비례해 일부를 잡음. 잡힌 사람 ID 목록
static func _suppress(world: World, city: CityData, ids: Array) -> Array:
	var soldiers: int = city.census.get("soldiers", 0)
	var share := minf(GameConfig.BANDIT_SUPPRESS_MAX, GameConfig.BANDIT_SUPPRESS_PER_RATIO * soldiers / float(ids.size()))
	var caught := []
	if share <= 0.0:
		return caught
	var store := world.store
	for id in ids:
		if world.rng.randf() >= share:
			continue
		caught.append(id)
		if world.rng.randf() < GameConfig.BANDIT_SUPPRESS_KILL:
			LifecycleSystem.die(world, id)
		else:
			store.set_role(id, PopulationStore.Role.FARMER, world.today)  # 붙잡혀 그 성 백성이 됨
		city.count("bandits_caught")
	return caught


## 귀순: 치안이 좋을수록 도적질을 그만두고 유민이 됨
static func _return(world: World, city: CityData, ids: Array, caught: Array) -> void:
	var rate := GameConfig.BANDIT_RETURN_RATE * city.security / 100.0
	var store := world.store
	for id in ids:
		if caught.has(id) or store.alive[id] == 0:
			continue
		if world.rng.randf() < rate:
			store.set_role(id, PopulationStore.Role.REFUGEE, world.today)
			city.count("bandits_returned")

