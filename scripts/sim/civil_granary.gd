class_name CivilGranary
extends RefCounted
## 백성 곡식과 치안 (2026-12-22, 사용자: "치안도를 없애고 인당 백성 식량을 치안도로 쓰자")
##
## 백성 곡식(CityData.civil_food)은 성마다 한 값입니다. 세후 식량이 남으면 쌓이고 모자라면 먼저 꺼내 먹습니다(Taxation).
## [치안] 따로 오르내리는 치안 값은 없앴고, CityData.security 는 매달 "백성 한 사람이 며칠 먹을 곡식을 가졌나"로 정합니다.
##   security = 100 × min(백성 곡식 일수 ÷ SECURITY_FULL_DAYS, 1). 혼인·출산·떠남·유민·문화·도적 귀순·AI 세율이 이 값을 읽음.
##   게임 시작 때 백성 곡식은 cities.json 의 치안에 맞춰 둠 (init_start). 함락 때 치안이 깎이던 규칙은 없어지고,
##   대신 강습으로 떨어지면 백성 곡식도 약탈당함 (SiegeBattle.finish).
## [징발과 풀기] 군주는 백성 곡식을 거둬 비축(food)으로 옮기거나(levy), 비축을 백성에게 풀 수 있습니다(release).
##   플레이어는 내정 창 버튼, AI 는 ai_plan (매달 AiDomestic).


## 백성이 하루 먹는 양 (어제 기록, 없으면 인구로 어림)
static func civil_need(city: CityData) -> float:
	var need: float = city.daily.get("civil_need", 0.0)
	if need <= 0.0:
		var c := city.census
		need = maxf(c.get("population", 0) - c.get("soldiers", 0) - c.get("officials", 0), 0) * GameConfig.FOOD_PER_PERSON_PER_DAY
	return need


## 백성 곡식이 며칠분인지
static func days(city: CityData) -> float:
	var need := civil_need(city)
	return city.civil_food / need if need > 0.0 else 0.0


## 매달 결산: 치안 = 백성 곡식 일수로
static func update_security(city: CityData) -> void:
	city.security = security_with(city, 0.0)


## 백성 곡식이 change 만큼 달라지면 될 치안
static func security_with(city: CityData, change: float) -> float:
	var need := civil_need(city)
	return 100.0 * clampf((city.civil_food + change) / need / GameConfig.SECURITY_FULL_DAYS, 0.0, 1.0) if need > 0.0 else 0.0


## 게임 시작: 백성 곡식을 cities.json 치안에 맞춤 (치안 70 → SECURITY_FULL_DAYS 의 70%)
static func init_start(city: CityData) -> void:
	city.civil_food = civil_need(city) * GameConfig.SECURITY_FULL_DAYS * clampf(city.security / 100.0, 0.0, 1.0)


## 징발: 백성 곡식 amount 를 비축으로. 실제로 옮긴 양을 돌려줌
static func levy(city: CityData, amount: float) -> float:
	var moved := clampf(amount, 0.0, city.civil_food)
	city.civil_food -= moved
	city.move_food(moved, FoodBook.Why.LEVY)
	return moved


## 풀기: 비축 amount 를 백성 곡식으로. 실제로 옮긴 양을 돌려줌
static func release(city: CityData, amount: float) -> float:
	var moved := clampf(amount, 0.0, city.food)
	city.move_food(-moved, FoodBook.Why.RELIEF)
	city.civil_food += moved
	return moved


## 백성이 p_days 일 먹을 만큼 징발할 때 실제로 거둘 수 있는 양
static func levy_amount(city: CityData, p_days: int) -> float:
	return clampf(civil_need(city) * p_days, 0.0, maxf(city.civil_food, 0.0))


## 백성이 p_days 일 먹을 만큼 풀 때 실제로 내줄 수 있는 양
static func release_amount(city: CityData, p_days: int) -> float:
	return clampf(civil_need(city) * p_days, 0.0, maxf(city.food, 0.0))


## AI: 비축이 바닥나 가는데 백성 곡식이 넉넉하면 징발, 백성이 굶어 가는데 비축이 넉넉하면 풂
static func ai_plan(city: CityData) -> void:
	var lord_days := city.food_reserve_days()
	var civil_days := days(city)
	if lord_days < GameConfig.AI_LEVY_LORD_DAYS and civil_days > GameConfig.AI_LEVY_CIVIL_KEEP_DAYS:
		var want := FoodRelief.daily_need(city) * (GameConfig.AI_LEVY_LORD_DAYS - lord_days)
		levy(city, minf(want, (civil_days - GameConfig.AI_LEVY_CIVIL_KEEP_DAYS) * civil_need(city)))
	elif civil_days < GameConfig.AI_RELEASE_CIVIL_DAYS and lord_days > GameConfig.AI_RELEASE_LORD_KEEP_DAYS:
		var want := civil_need(city) * (GameConfig.AI_RELEASE_CIVIL_DAYS - civil_days)
		release(city, minf(want, (lord_days - GameConfig.AI_RELEASE_LORD_KEEP_DAYS) * FoodRelief.daily_need(city)))
