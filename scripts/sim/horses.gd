class_name Horses
extends RefCounted
## 말 (사용자 결정 2026-12-12: 말은 매우 비싸서 따로 셈. 기병에 쓰고, 수레는 지금처럼 소가 끔)
##
## 도시마다 말 수(CityData.horses)만 셉니다. 사람처럼 한 마리씩 기록하지는 않습니다.
##   - 처음 말 수 = 그 도시 병사 수 × HORSE_START_SHARE (말 산지 horse_land 는 HORSE_LAND_START_SHARE)
##   - 성마다 매달 cities.json 의 horse_breed 만큼 새끼를 침 (사용자 결정 2026-12-20: 지역마다 다름.
##     서북·북방 목장(장안·북평)은 잘 늘고 중원은 조금, 강남은 안 늚)
##   - 말도 나이가 있어 매달 HORSE_AGING_PER_MONTH 만큼 늙어 빠짐 (전장에서 죽는 말은 따로)
##     단 목장 한도(인구 × HORSE_PASTURE_PER_PERSON)까지, 비축 식량이 HORSE_BREED_MIN_FOOD_DAYS 일분 넘을 때만 (2026-12-20)
##   - 말은 하루 HORSE_FOOD_PER_DAY 만큼 먹음 (도시에서는 EconomySystem, 출정 중에는 Army.daily_food)
##   - 식량이 바닥난 채 달이 바뀌면 HORSE_STARVE_LOSS 만큼 잃음
##   - 시장에서 군주 식량으로 살 수 있음: 한 달 HORSE_BUY_PER_MONTH 마리까지, 말 산지가 아니면 값이 비쌈
##   - 남는 말은 팔아 식량으로 바꿀 수 있음: 사는 값 × HORSE_SELL_SHARE, 한 달 HORSE_SELL_PER_MONTH 마리까지 (2026-12-20)
##     AI 는 목장이 넘치거나 비축이 빠듯하면 기병 몫만 남기고 팜 (ai_sell, AiDomestic 이 부름)
##   - 다른 세력과 물자 교환(Trade)으로도 사고팔 수 있음
## 출정 때 기병 백인단이 말을 데리고 나가고(Expedition), 돌아오면 그 도시 마구간으로 들어옵니다.


## 게임 시작: 병사 수에 맞춰 말을 나눠 줌
static func give_start(world: World) -> void:
	var soldiers: Array[int] = []
	soldiers.resize(world.cities.size())
	soldiers.fill(0)
	var store := world.store
	for id in store.size():
		if store.alive[id] == 1 and store.role[id] == PopulationStore.Role.SOLDIER:
			soldiers[store.city_id[id]] += 1
	for city in world.cities:
		var share := GameConfig.HORSE_LAND_START_SHARE if city.horse_land else GameConfig.HORSE_START_SHARE
		city.horses = int(soldiers[city.id] * share)


## 매달 1일: 새끼를 치고, 굶은 말을 잃고, 시장에서 산 수를 처음으로
static func monthly(world: World) -> void:
	for city in world.cities:
		city.horses_bought = 0
		city.horses_sold = 0
		if city.horses <= 0:
			continue
		var aging := _share(world, city.horses, GameConfig.HORSE_AGING_PER_MONTH)  # 늙은 말 (굶주림·전사와 따로, 어디서나)
		if city.food <= 0.0:
			var lost := maxi(int(city.horses * GameConfig.HORSE_STARVE_LOSS), 1)
			city.horses = maxi(city.horses - lost, 0)
			if city.realm == world.player_realm:
				world.war.add_log(world, "%s: 먹일 식량이 없어 말 %d필을 잃음" % [city.name, lost])
		elif city.horse_breed > 0.0 and can_breed(city):
			city.horses += _share(world, city.horses, city.horse_breed)
		city.horses = maxi(city.horses - aging, 0)


## n 마리의 rate 몫. 끝수는 확률로 (말이 적은 성도 평균대로 늘고 줆, world.rng 사용)
static func _share(world: World, n: int, rate: float) -> int:
	var x := n * rate
	var whole := int(x)
	if world.rng.randf() < x - whole:
		whole += 1
	return whole


## 말 산지가 이번 달 새끼를 칠 수 있는가: 목장 한도 아래이고 성 비축이 넉넉할 때만
static func can_breed(city: CityData) -> bool:
	var pasture := int(city.census.population * GameConfig.HORSE_PASTURE_PER_PERSON)
	return city.horses < pasture and city.food_reserve_days() >= GameConfig.HORSE_BREED_MIN_FOOD_DAYS


## 말 한 필 값 (군주 식량, 2026-12-22: 금 없앰). 말 산지가 아니면 비쌈
static func price(city: CityData) -> float:
	return GameConfig.HORSE_FOOD_COST * (1.0 if city.horse_land else GameConfig.HORSE_PRICE_MULT_ELSEWHERE)


## 이번 달 이 도시에서 더 살 수 있는 말 수 (시장 한도와 가진 식량 중 적은 쪽)
static func can_buy(city: CityData) -> int:
	var left := GameConfig.HORSE_BUY_PER_MONTH - city.horses_bought
	return maxi(mini(left, int(city.food / price(city))), 0)


## 말을 삼. 실제로 산 수를 돌려줌
static func buy(city: CityData, n: int) -> int:
	n = mini(n, can_buy(city))
	if n <= 0:
		return 0
	city.food -= n * price(city)
	city.horses += n
	city.horses_bought += n
	return n


## 말 한 필을 팔 때 받는 식량
static func sell_price(city: CityData) -> float:
	return price(city) * GameConfig.HORSE_SELL_SHARE


## 이번 달 이 도시에서 더 팔 수 있는 말 수 (시장 한도와 가진 말 중 적은 쪽)
static func can_sell(city: CityData) -> int:
	return maxi(mini(GameConfig.HORSE_SELL_PER_MONTH - city.horses_sold, city.horses), 0)


## 말을 팖. 실제로 판 수를 돌려줌
static func sell(city: CityData, n: int) -> int:
	n = mini(n, can_sell(city))
	if n <= 0:
		return 0
	city.horses -= n
	city.horses_sold += n
	city.food += n * sell_price(city)
	return n


## AI: 목장 한도를 넘었거나 비축이 빠듯하면(HORSE_BREED_MIN_FOOD_DAYS 미만) 기병 몫(병사 × AI_HORSE_KEEP_PER_SOLDIER)만 남기고 팖
static func ai_sell(city: CityData) -> int:
	var pasture := int(city.census.population * GameConfig.HORSE_PASTURE_PER_PERSON)
	var keep := int(city.census.soldiers * GameConfig.AI_HORSE_KEEP_PER_SOLDIER)
	var target := city.horses
	if city.food_reserve_days() < GameConfig.HORSE_BREED_MIN_FOOD_DAYS:
		target = mini(target, keep)
	if city.horses > maxi(pasture, keep):
		target = mini(target, maxi(pasture, keep))
	return sell(city, city.horses - target)
