class_name Boats
extends RefCounted
## 배 만들기 (2026-12-22 사용자: "배는 넣어야 될듯. 배랑 말은 비싸니까")
##
## 금·수레 재고를 없애고 남은 비싼 자원은 말과 배뿐입니다. 배는 물길 수송(Supply·Convoys·ReliefConvoys)에 쓰고,
## 한 척이 수레 여러 대 몫(BOAT_CAPACITY)을 적은 사공(BOAT_CREW)으로 빠르게 나릅니다.
##   - 강가 도시(나루터가 있는 성)만 만들 수 있음. 한 척에 군주 식량 BOAT_FOOD_COST
##   - 한 달에 나루터 칸 × BOATS_PER_DOCK_PER_MONTH 척까지 (조선소 일손)
##   - 플레이어: 내정 창 말·배 표의 [배 만들기] 버튼. AI: ai_plan (묶음의 병사 수와 남는 식량에 맞춰, 비축이 넉넉할 때만)
## 이번 달에 만든 수(CityData.boats_built)는 매달 1일 HorseSystem 이 month_start 로 지웁니다.


## 이 성이 한 달에 만들 수 있는 배 (나루터가 없으면 0)
static func monthly_limit(city: CityData) -> int:
	return int(city.facilities.get("dock_tiles", 0)) * GameConfig.BOATS_PER_DOCK_PER_MONTH


## 이번 달에 더 만들 수 있는 배 (한도와 가진 식량 중 적은 쪽)
static func can_build(city: CityData) -> int:
	var left := monthly_limit(city) - city.boats_built
	return maxi(mini(left, int(city.food / GameConfig.BOAT_FOOD_COST)), 0)


## 배를 만듦. 실제로 만든 수를 돌려줌
static func build(city: CityData, n: int) -> int:
	n = mini(n, can_build(city))
	if n <= 0:
		return 0
	city.move_food(-n * GameConfig.BOAT_FOOD_COST, FoodBook.Why.BOATS)
	city.boats += n
	city.boats_built += n
	return n


## 매달 1일: 이번 달 만든 수를 지움
static func month_start(world: World) -> void:
	for city in world.cities:
		city.boats_built = 0


## AI: 집결지 base 묶음(Commandery)의 나루 성들이 함께 배를 갖춤 (2026-12-24: 성마다 따로 보니 병사가 현에 흩어진 뒤로 필요한 배가
## 늘 0 척이던 문제). 병사 × AI_BOATS_PER_SOLDIER + 실어 나를 남는 식량만큼, 비축이 AI_BOAT_FOOD_RESERVE_DAYS 일분을 넘는 성에서만 지음
static func ai_plan(world: World, base: int) -> int:
	var group := Commandery.group(world, base)
	var ports: Array[CityData] = []
	var want := Commandery.soldiers(world, base) * GameConfig.AI_BOATS_PER_SOLDIER
	var surplus := 0.0
	for c in group:
		var city := world.cities[c]
		want -= city.boats
		surplus += maxf(city.food - FoodRelief.daily_need(city) * GameConfig.AI_BOAT_FOOD_RESERVE_DAYS, 0.0)
		if monthly_limit(city) > 0:
			ports.append(city)
	if ports.is_empty():
		return 0
	want += minf(surplus * GameConfig.AI_BOAT_SURPLUS_SHARE / GameConfig.BOAT_CAPACITY,
			Commandery.soldiers(world, base) * GameConfig.AI_BOATS_PER_SOLDIER_MAX)
	for a in world.war.armies:  # 짐을 나르러 나가 있는 배
		if a.boats > 0 and a.state != Army.State.DONE and group.has(a.home_city):
			want -= a.boats
	ports.sort_custom(func(a: CityData, b: CityData) -> bool: return a.food > b.food or (a.food == b.food and a.id < b.id))
	var built := 0
	for city in ports:
		if int(want) - built <= 0:
			break
		if city.food_reserve_days() >= GameConfig.AI_BOAT_FOOD_RESERVE_DAYS:
			built += build(city, int(want) - built)
	return built
