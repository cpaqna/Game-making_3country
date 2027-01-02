class_name Taxation
extends RefCounted
## 세금과 성 비축, 백성 살림 (사용자 결정 2026-12-13)
##
## [하루] 목축지 소출(Facilities.pasture_efficiency)은 세금 없이 백성 몫 (2026-12-22).
##   백성이 거둔 식량에서 세율(CityData.tax_rate)만큼 세금을 걷어 군주 비축(food)에 넣음 (2026-12-22: 금·장사 없앰).
##   비축에서 병사·문관(장교)이 먹고 봉록도 식량으로 받음. 말도 비축 식량을 먹음.
##   백성(아동·유민 포함)은 세금을 내고 남은 식량으로 먹고 삶. 남으면 집 곡식(civil_food, 성마다 한 값)으로 쌓고
##   모자라면 집 곡식을 꺼내 먹음. 군주 비축(food)이 바닥나도 백성은 굶지 않음 (2026-12-22).
##   비축 식량이 바닥나면 병사·문관이 굶고 봉록도 못 받음(starving_days).
##   장부에서 빠진 백성은 세금을 안 내고, 걷은 세금 일부는 관리가 빼돌림 (문관의 일, Registry, 2026-12-23).
## [한 달] month_end:
##   백성 살림(civil_food_ratio) = 세후 식량 ÷ 먹을 양의 한 달 평균.
##   모자라면 백성 굶주림(civil_hunger): 덜 먹으니 치안·일손(work_factor)이 떨어지고 떠나는 사람이 늘어남.
##   (갑자기 많이 죽지는 않음. CIVIL_DEATH_START 를 넘는 심한 굶주림에서만 약한 사람이 조금 죽음)
##   병사의 어려움(military_hardship): 비축 식량이 바닥남(봉록도 못 받음)·비축이 줄며 바닥이 보임 → 사기 하락, 탈영 증가
## [기본 세율] (사용자 결정 2026-12-13) 게임 시작 때 성마다 "백성이 딱 먹고살 만큼" 남기는 세율로 정함 (init_rates).
##   성마다 땅·농사 솜씨가 달라 기본 세율이 다름. 이 "먹고살 세율"(subsistence_tax)은 해마다 1월에 다시 어림함
##   (1월은 노역철이라 소출이 가장 적은 달 → 이 세율이면 한 해 내내 먹고살 수 있음).
##   여력 있는 성은 세금을 그보다 낮춰 백성 곡식(= 치안)을 쌓아 문화 → 인재·인구 증가 쪽으로 키울 수 있음.
## [포위] 둘러싸인 성(CityData.blockaded)은 수확이 BLOCKADE_HARVEST_SHARE 로 줄고, 백성은 집 곡식을 먼저 먹고 그게 떨어지면 창고에서 배급을 받아 비축이 빨리 줄어듦.
## [세율 효과] 먹고살 세율보다 낮으면 백성 몫이 많아 출산이 늘고(FamilySystem.food_factor), 유민이 몰려오고 덜 떠나며, 백성 곡식이 쌓임.
##   높으면 비축이 빨리 쌓이지만 백성 살림이 빠듯해짐.


## 하루 생산·세금·소비 (EconomySystem 이 매일 부름)
static func daily(city: CityData) -> void:
	var c := city.census
	var d := city.daily
	var f := city.facilities
	var t := city.tax_rate
	var work := city.work_factor
	# 백성이 거둔 것 (세금 전, 포위되면 줄어 있음)
	var harvest := harvest_of(city)
	# 목축지 소출 (2026-12-22): 목자가 친 가축은 세금 없이 백성 곡식으로
	var pasture: float = c.farm_power * GameConfig.FOOD_PER_FARMING_POINT * Facilities.pasture_efficiency(city) * work
	if city.blockaded:
		pasture *= GameConfig.BLOCKADE_HARVEST_SHARE
	# 세금 → 성 비축
	d.harvest = harvest
	d.pasture = pasture
	# (2026-12-23) 장부에 오른 백성만 내고, 그중 일부는 아첨하는 관리가 빼돌림 (Registry)
	var due := harvest * t
	var hidden := due * (1.0 - city.registered)
	d.food_in = due * city.registered * (1.0 - float(city.registry.graft))
	d.tax_due = due
	# 비축에서 나가는 것: 병사·문관이 먹는 식량과 봉록(2026-12-22: 금을 없애고 식량으로 줌), 말 먹이
	var served: int = c.soldiers + c.officials
	d.food_out = lord_spending(city)
	# 백성: 세후 식량. 남으면 집에 쌓고, 모자라면 집 곡식을 꺼내 먹음 (2026-12-22: 백성 식량은 군주 비축과 따로)
	var need := maxf(c.population - served, 0) * GameConfig.FOOD_PER_PERSON_PER_DAY
	var own := harvest * (1.0 - t) + pasture + hidden * GameConfig.REGISTRY_HIDDEN_HOME_SHARE
	if own >= need:
		city.civil_food = minf(city.civil_food + own - need, f.home_food_capacity)
	else:
		var from_home := minf(city.civil_food, need - own)
		city.civil_food -= from_home
		own += from_home
	# 포위된 성: 집 곡식까지 떨어진 뒤에야 성 창고에서 배급 (모자란 몫의 BLOCKADE_CIVIL_RATION, 나머지는 굶음)
	var ration := 0.0
	if city.blockaded and own < need:
		ration = minf((need - own) * GameConfig.BLOCKADE_CIVIL_RATION, maxf(city.food + d.food_in - d.food_out, 0.0))
		own += ration
		d.food_out += ration
	d.civil_food = own
	d.civil_need = need
	d.civil_taxed = harvest * (1.0 - t)
	d.civil_hidden = hidden * GameConfig.REGISTRY_HIDDEN_HOME_SHARE
	city.civil_ratio_sum += minf(own / need, GameConfig.CIVIL_RATIO_CAP) if need > 0.0 else 1.0
	city.civil_ratio_days += 1
	# 비축 식량
	city.food += d.food_in - d.food_out
	var short := maxf(-city.food, 0.0)
	if city.food < 0.0:
		city.food = 0.0
		city.starving_days += 1
	d.food_spoiled = 0.0
	if city.food > f.food_capacity:  # 군창·관아 저장 한도를 넘는 군주 비축은 조금씩 썩음
		d.food_spoiled = (city.food - f.food_capacity) * GameConfig.FOOD_SPOIL_RATE_PER_DAY
		city.food -= d.food_spoiled
	_book(city, ration, short)


## 하루에 거두는 곡식 (세금 전). 포위되면 성 밖 들판은 적 차지라 성안 텃밭만 (Blockades)
static func harvest_of(city: CityData) -> float:
	var n: float = city.census.farm_power * GameConfig.FOOD_PER_FARMING_POINT * Facilities.farm_efficiency(city) * city.work_factor
	return n * GameConfig.BLOCKADE_HARVEST_SHARE if city.blockaded else n


## 지금 형편(사람·세율·녹봉·말)으로 하루에 군주 비축이 들고 나는 양, 까닭별 (FoodBook.Why).
## 내정 창에서 값을 바꾸면 날짜가 안 가도 바로 달라짐 (사용자 요청 2027-01-02: 징병·물자 구매 계획)
static func flow(city: CityData) -> PackedFloat64Array:
	var W := FoodBook.Why
	var out := FoodBook.empty()
	var c := city.census
	out[W.TAX] = harvest_of(city) * city.tax_rate * city.registered * (1.0 - float(city.registry.graft))
	out[W.SOLDIER_FOOD] = -c.soldiers * GameConfig.FOOD_PER_PERSON_PER_DAY
	out[W.SOLDIER_PAY] = -c.soldiers * GameConfig.SOLDIER_PAY_FOOD_PER_DAY * city.soldier_pay
	out[W.OFFICIALS] = -c.officials * (GameConfig.FOOD_PER_PERSON_PER_DAY + GameConfig.OFFICIAL_PAY_FOOD_PER_DAY)
	out[W.HORSES] = -city.horses * GameConfig.HORSE_FOOD_PER_DAY
	return out


## 오늘 들고 난 것을 식량 장부에 적음 (FoodBook). ration = 포위 중 백성 배급, short = 바닥나서 못 준 몫
static func _book(city: CityData, ration: float, short: float) -> void:
	var W := FoodBook.Why
	var day := flow(city)
	day[W.RATION] = -ration
	day[W.SHORT] = short
	day[W.SPOILED] = -city.daily.food_spoiled
	var month := city.food_month
	for i in FoodBook.DAILY:
		month[i] += day[i]
	city.food_day = day
	city.food_month = month


## 지난 결산 뒤 지난 날 수 (보통 30일, 게임 첫 결산만 더 길 수 있음)
static func settle_span(world: World, city: CityData) -> float:
	return float(maxi(world.today - city.settled_on, 1))


## 한 달 결산 (EconomySystem._apply_month_end 가 사람별 효과 전에 부름)
## is_new_year: 1월 결산이면 먹고살 세율을 다시 어림 (한겨울 노역철 소출 기준이라 넉넉하게 잡힘)
static func month_end(world: World, city: CityData, is_new_year: bool) -> void:
	var days := settle_span(world, city)
	# 백성 살림
	# 집 곡식(civil_food)을 꺼내 먹은 몫까지 들어 있으므로 그달 평균을 그대로 씀 (2026-12-22, 예전엔 CIVIL_RATIO_FOLLOW 로 어림)
	city.civil_food_ratio = city.civil_ratio_sum / city.civil_ratio_days if city.civil_ratio_days > 0 else 1.0
	city.civil_ratio_sum = 0.0
	city.civil_ratio_days = 0
	city.civil_hunger = clampf((1.0 - city.civil_food_ratio) / GameConfig.CIVIL_SHORTFALL_FULL, 0.0, 1.0)
	city.work_factor = 1.0 - GameConfig.CIVIL_HUNGER_WORK_LOSS * city.civil_hunger
	# 병사의 어려움
	var starve := clampf(city.starving_days / days, 0.0, 1.0)
	var low := clampf((GameConfig.MIL_LOW_DAYS - city.food_reserve_days()) / GameConfig.MIL_LOW_DAYS, 0.0, 1.0)
	if city.food >= city.last_month_food:
		low *= 0.5  # 바닥이 보여도 다시 늘고 있으면 덜 불안
	city.military_hardship = maxf(starve, low * GameConfig.MIL_LOW_WEIGHT)
	city.last_month_food = city.food
	# 먹고살 세율을 해마다 다시 어림 (인구·농지가 바뀌면 달라짐)
	if is_new_year:
		city.subsistence_tax = subsistence(city)


## 먹고살 세율보다 얼마나 낮은지 (+ 이면 백성에게 여유를 남김)
static func tax_dev(city: CityData) -> float:
	return city.subsistence_tax - city.tax_rate


## 먹고살 세율 = 1 − (백성이 먹을 양 − 목축 소출) ÷ 거둔 식량 (거둔 게 없으면 가장 낮은 세율)
static func subsistence(city: CityData) -> float:
	var harvest: float = city.daily.get("harvest", 0.0)
	var need: float = city.daily.get("civil_need", 0.0) - float(city.daily.get("pasture", 0.0))
	if harvest <= 0.0:
		var c := city.census
		harvest = c.get("farm_power", 0.0) * GameConfig.FOOD_PER_FARMING_POINT * Facilities.farm_efficiency(city)
		need = maxf(c.get("population", 0) - c.get("soldiers", 0) - c.get("officials", 0), 0) * GameConfig.FOOD_PER_PERSON_PER_DAY
	if harvest <= 0.0:
		return GameConfig.TAX_MIN
	return clampf(1.0 - need / harvest, GameConfig.TAX_MIN, GameConfig.TAX_MAX)


## 게임 시작: 성마다 세율 = 먹고살 세율 (인구 조사 뒤에 부름)
static func init_rates(world: World) -> void:
	for city in world.cities:
		city.subsistence_tax = subsistence(city)
		city.tax_rate = snappedf(city.subsistence_tax, 0.01)
		CivilGranary.init_start(city)  # 집 곡식: cities.json 치안에 맞춰 시작 (2026-12-22)


## 하루에 군주 비축에서 나가는 식량: 병사·문관이 먹는 양과 봉록, 말 먹이
## pay 를 주면 병사 녹봉 배수를 그 값으로 봄 (-1 = 지금 배수, Recruitment)
static func lord_spending(city: CityData, pay: float = -1.0) -> float:
	var c := city.census
	return (c.soldiers + c.officials) * GameConfig.FOOD_PER_PERSON_PER_DAY + city.horses * GameConfig.HORSE_FOOD_PER_DAY \
			+ c.soldiers * GameConfig.SOLDIER_PAY_FOOD_PER_DAY * (city.soldier_pay if pay < 0.0 else pay) + c.officials * GameConfig.OFFICIAL_PAY_FOOD_PER_DAY


## 새 게임(전국 지도): 군주 비축을 START_LORD_FOOD_DAYS 일분으로 (사용자 결정 2026-12-23)
static func init_lord_food(world: World) -> void:
	for city in world.cities:
		city.food = lord_spending(city) * GameConfig.START_LORD_FOOD_DAYS


## 유민 매력도 보너스 (세금이 낮을수록 +)
static func attract_bonus(city: CityData) -> float:
	return GameConfig.TAX_ATTRACT_SLOPE * tax_dev(city)


## 떠날 압력 배율 (세금이 높을수록 잘 떠남)
static func flight_factor(city: CityData) -> float:
	return clampf(1.0 - GameConfig.TAX_FLIGHT_SLOPE * tax_dev(city), GameConfig.TAX_FLIGHT_MIN, GameConfig.TAX_FLIGHT_MAX)
