class_name Provisions
extends RefCounted
## 이 파일이 하는 일: 출정할 때 군량을 며칠분 가져갈지 정하면, 수레(배)와 식량이 얼마나 드는지 셈합니다. (사용자 결정 2027-01-02)
##
## "처음 출정할 때 군량도 정하도록 하고"
##   - 일수는 떠나는 날부터 먹을 수 있는 날 (모이는 날·걷는 날·싸우는 날 모두 포함)
##   - 병사가 지고 가는 만큼(SOLDIER_CARRY_DAYS 일분)으로 모자라면 나머지를 치중대 수레나 군량 배에 실음.
##     수송인·사공·말이 먹을 몫까지 더하므로, 오래 먹을수록 수레가 더 빨리 늘어남
##   - 한도: 짐꾼으로 꾸릴 수 있는 수레, 쓸 수 있는 배, 묶음 비축의 MARCH_FOOD_MAX_SHARE (max_days)
## 일수를 정하지 않으면(0, AI) 예전 규칙대로 도착할 때까지 먹을 만큼 (Supply.train_days_for)


## 하루 먹는 양: 병사(행군 배율)·말·수송인·사공 (Army.daily_food 와 같은 셈)
static func daily(count: int, cavalry: int, carts: int = 0, boats: int = 0) -> float:
	return GameConfig.FOOD_PER_PERSON_PER_DAY * (count * GameConfig.MARCH_FOOD_MULTIPLIER
			+ (carts * GameConfig.CART_CREW + boats * GameConfig.BOAT_CREW) * GameConfig.CREW_FOOD_MULTIPLIER) + cavalry * GameConfig.HORSE_FOOD_PER_DAY


## 병사들이 몸에 지고 가는 군량
static func carried(count: int) -> float:
	return count * GameConfig.SOLDIER_CARRY_DAYS * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY


## 이만큼 먹으려면 짐을 따로 실어야 하는지 (아니면 병사가 지고 가는 것으로 넉넉해 수레 없이 빠르게 감)
static func needs_train(count: int, cavalry: int, days: int) -> bool:
	return days * daily(count, cavalry) > carried(count)


## days 일을 먹는 데 드는 수레 수 (boats = 함께 가는 배, 사공도 먹음)
static func carts_for(count: int, cavalry: int, days: int, boats: int = 0) -> int:
	var crew := days * GameConfig.CART_CREW * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY
	return maxi(ceili((days * daily(count, cavalry, 0, boats) - carried(count)) / maxf(GameConfig.CART_CAPACITY - crew, 1.0)), 0)


## 사람과 말을 태울 배 men 척에 더해 군량을 실을 배 수
static func food_boats_for(count: int, cavalry: int, days: int, men: int) -> int:
	var crew := days * GameConfig.BOAT_CREW * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY
	return maxi(ceili((days * daily(count, cavalry, 0, men) - carried(count)) / maxf(GameConfig.BOAT_CAPACITY - crew, 1.0)), 0)


## 이렇게 보내면 무엇을 얼마나 싣는지. river = RiverMarch.plan (걸어가면 빈 사전), porters = 꾸릴 수 있는 수레, stock = 출정 비용을 낸 뒤 비축
## {"need": RiverMarch.needs, "want": 필요한 수레, "carts": 실제 수레, "boats": 배, "food": 군량, "days": 실제로 먹을 수 있는 날, "fits": 한도 안인지}
static func plan(count: int, cavalry: int, days: int, river: Dictionary, porters: int, stock: float) -> Dictionary:
	var need := {} if river.is_empty() else RiverMarch.needs(river, count, cavalry, needs_train(count, cavalry, days), days)
	var want: int = carts_for(count, cavalry, days) if river.is_empty() else need.carts
	var boats: int = need.get("boats", 0)
	var carts := mini(want, porters)
	var room := carried(count) + carts * GameConfig.CART_CAPACITY + int(need.get("food_boats", 0)) * GameConfig.BOAT_CAPACITY
	var eat := daily(count, cavalry, carts, boats)
	var all := days * daily(count, cavalry, want, boats)
	var limit := maxf(stock, 0.0) * GameConfig.MARCH_FOOD_MAX_SHARE
	var food := minf(minf(room, days * eat), limit)
	return {"need": need, "want": want, "carts": carts, "boats": boats, "food": food, "days": food / maxf(eat, 0.001),
			"fits": want <= porters and all <= limit and boats <= int(river.get("boats", boats))}


## 가져갈 수 있는 가장 많은 일수 (최소 1)
static func max_days(count: int, cavalry: int, river: Dictionary, porters: int, stock: float) -> int:
	for d in range(GameConfig.PROVISION_MAX_DAYS, 1, -1):
		if plan(count, cavalry, d, river, porters, stock).fits:
			return d
	return 1


## 알맞은 일수: 목적지에 닿는 날(모이는 날 포함) + 닿은 뒤 여유. 그 뒤는 수송대가 먹임
static func suggest(arrive: float) -> int:
	return maxi(GameConfig.TRAIN_DAYS, ceili(arrive + GameConfig.SUPPLY_ARRIVE_SPARE_DAYS))


## 떠나는 군대에 실을 군량: 성마다 제 병사 몫을 내고(제 비축의 MARCH_FOOD_MAX_SHARE 까지), 못 낸 몫은 묶음의 다른 성이 메움.
## loads = 수레 몇 대 몫의 자리, days = 정한 일수 (0 이면 실을 수 있는 만큼, 메우지 않음)
static func load_food(world: World, army: Army, members: PackedInt32Array, came: Dictionary, loads: int, days: int) -> void:
	var n := army.alive_count()
	var room := carried(n) + loads * GameConfig.CART_CAPACITY
	var goal := minf(days * army.daily_food(), room) if days > 0 else INF
	var limit := {}
	for c in members:
		var city := world.cities[c]
		limit[c] = city.food * GameConfig.MARCH_FOOD_MAX_SHARE
		var food := Supply.starting_food(came[c], roundi(float(loads) * came[c] / n), city.food)
		if days > 0:
			food = minf(goal * came[c] / n, limit[c])
		city.move_food(-food, FoodBook.Why.ARMY)
		army.food += food
		limit[c] -= food
	if days <= 0:
		return
	for c in members:
		var more := clampf(goal - army.food, 0.0, maxf(limit[c], 0.0))
		world.cities[c].move_food(-more, FoodBook.Why.ARMY)
		army.food += more
