class_name Horses
extends RefCounted
## 말 (사용자 결정 2026-12-12: 말은 매우 비싸서 따로 셈. 기병에 쓰고, 수레는 지금처럼 소가 끔)
##
## 도시마다 말 수(CityData.horses)만 셉니다. 사람처럼 한 마리씩 기록하지는 않습니다.
##   - 처음 말 수 = 그 도시 병사 수 × HORSE_START_SHARE (말 산지 horse_land 는 HORSE_LAND_START_SHARE)
##   - 군주의 말은 새끼를 치지 않음 (2026-12-22 사용자 결정: 목축은 백성이 목축지에서 하고 그 소출은 백성 곡식이 됨,
##     NaturalGrowth·Taxation). 말은 시장에서 군주 식량으로 사고, 산 말은 바로 그 성으로 들어옴
##   - 값은 말 산지에서 멀수록 비쌈 (init_prices: cities.json 의 horse_breed = 목축 적합도가 높은 성일수록 말이 많이 나고,
##     거리 HORSE_PRICE_DISTANCE_KM 마다 덜 닿음). 한 달 HORSE_BUY_PER_MONTH 마리까지
##   - 말 팔기·세력끼리 말 거래·말 세금은 없음 (2026-12-22)
##   - 말도 나이가 있어 매달 HORSE_AGING_PER_MONTH 만큼 늙어 빠짐 (전장에서 죽는 말은 따로)
##   - 말은 하루 HORSE_FOOD_PER_DAY 만큼 먹음 (도시에서는 Taxation, 출정 중에는 Army.daily_food)
##   - 식량이 바닥난 채 달이 바뀌면 HORSE_STARVE_LOSS 만큼 잃음
##   - AI 는 기병 몫(병사 × AI_HORSE_PER_SOLDIER × 값이 쌀수록 더)까지 비축이 넉넉할 때 삼 (ai_buy, AiDomestic 이 부름)
## 출정 때 기병 백인단이 말을 데리고 나가고(Expedition), 돌아오면 그 도시 마구간으로 들어옵니다.


## 게임 시작: 병사 수에 맞춰 말을 나눠 주고, 성마다 말 값을 정함
static func give_start(world: World) -> void:
	init_prices(world)
	var soldiers: Array[int] = []
	soldiers.resize(world.cities.size())
	soldiers.fill(0)
	var store := world.store
	for id in store.special_ids():
		if store.alive[id] == 1 and store.role[id] == PopulationStore.Role.SOLDIER:
			soldiers[store.city_id[id]] += 1
	for city in world.cities:
		var share := GameConfig.HORSE_LAND_START_SHARE if city.horse_land else GameConfig.HORSE_START_SHARE
		city.horses = int(soldiers[city.id] * share)


## 성마다 말 값 배율 (2026-12-22 사용자 결정: 북쪽은 싸고 말 산지에서 멀어질수록 비쌈).
## 말이 닿는 정도 = 가장 잘 닿는 산지의 (목축 적합도 horse_breed ÷ (1 + 거리km ÷ HORSE_PRICE_DISTANCE_KM)).
## 배율 = HORSE_PRICE_BREED_REF ÷ 닿는 정도 (1 ~ HORSE_PRICE_MAX_MULT). 성은 움직이지 않으니 처음 한 번만 셈
static func init_prices(world: World) -> void:
	for city in world.cities:
		var best := 0.0
		for src in world.cities:
			if src.horse_breed <= 0.0:
				continue
			var km := city.world_pos.distance_to(src.world_pos) * GameConfig.WORLD_TILE_KM
			best = maxf(best, src.horse_breed / (1.0 + km / GameConfig.HORSE_PRICE_DISTANCE_KM))
		var mult := GameConfig.HORSE_PRICE_MAX_MULT
		if best > 0.0:
			mult = clampf(GameConfig.HORSE_PRICE_BREED_REF / best, 1.0, GameConfig.HORSE_PRICE_MAX_MULT)
		city.horse_price_mult = mult


## 매달 1일: 늙은 말·굶은 말을 잃고, 시장에서 산 수를 처음으로 (새끼는 치지 않음, 2026-12-22)
static func monthly(world: World) -> void:
	for city in world.cities:
		city.horses_bought = 0
		if city.horses <= 0:
			continue
		var aging := _share(world, city.horses, GameConfig.HORSE_AGING_PER_MONTH)  # 늙은 말 (굶주림·전사와 따로, 어디서나)
		if city.food <= 0.0:
			var lost := maxi(int(city.horses * GameConfig.HORSE_STARVE_LOSS), 1)
			city.horses = maxi(city.horses - lost, 0)
			if city.realm == world.player_realm:
				world.war.add_log(world, "%s: 먹일 식량이 없어 말 %d필을 잃음" % [city.name, lost])
		city.horses = maxi(city.horses - aging, 0)


## n 마리의 rate 몫. 끝수는 확률로 (말이 적은 성도 평균대로 늘고 줆, world.rng 사용)
static func _share(world: World, n: int, rate: float) -> int:
	var x := n * rate
	var whole := int(x)
	if world.rng.randf() < x - whole:
		whole += 1
	return whole


## 말 한 필 값 (군주 식량, 2026-12-22: 금 없앰). 말 산지에서 멀수록 비쌈 (init_prices)
static func price(city: CityData) -> float:
	return GameConfig.HORSE_FOOD_COST * city.horse_price_mult


## 이번 달 이 도시에서 더 살 수 있는 말 수 (시장 한도와 가진 식량 중 적은 쪽)
static func can_buy(city: CityData) -> int:
	var left := GameConfig.HORSE_BUY_PER_MONTH - city.horses_bought
	return maxi(mini(left, int(city.food / price(city))), 0)


## 말을 삼. 실제로 산 수를 돌려줌
static func buy(city: CityData, n: int) -> int:
	n = mini(n, can_buy(city))
	if n <= 0:
		return 0
	city.move_food(-n * price(city), FoodBook.Why.HORSE_BUY)
	city.horses += n
	city.horses_bought += n
	return n


## AI: 기병에 쓸 말(병사 × AI_HORSE_PER_SOLDIER, 값이 비쌀수록 줄여 잡음)이 모자라고
## 비축이 AI_HORSE_BUY_RESERVE_DAYS 일분 넘게 넉넉하면 삼. 산 수를 돌려줌
static func ai_buy(city: CityData) -> int:
	if city.food_reserve_days() < GameConfig.AI_HORSE_BUY_RESERVE_DAYS:
		return 0
	var want := int(city.census.soldiers * GameConfig.AI_HORSE_PER_SOLDIER / city.horse_price_mult)
	return buy(city, want - city.horses)
