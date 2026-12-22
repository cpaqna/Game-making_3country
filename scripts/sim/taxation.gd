class_name Taxation
extends RefCounted
## 세금과 성 비축, 백성 살림 (사용자 결정 2026-12-13)
##
## [하루] 백성이 거둔 식량(농사)과 번 돈(장사·인두세)에서 세율(CityData.tax_rate)만큼 세금을 걷어 성 비축(food·gold)에 넣음.
##   성 비축에서 병사·문관(장교)이 먹고(식량) 봉록(금)을 받음. 말도 비축 식량을 먹음.
##   백성(아동·유민 포함)은 세금을 내고 남은 식량으로 먹고 삶. 남으면 집 곡식(civil_food, 성마다 한 값)으로 쌓고
##   모자라면 집 곡식 → 상단이 사 온 시장 곡식(market_grain) 순으로 씀. 군주 비축(food)이 바닥나도 백성은 굶지 않음 (2026-12-22).
##   비축 식량이 바닥나면 병사·문관이 굶고(starving_days), 금이 바닥나면 봉록이 밀림(unpaid_days).
## [한 달] month_end:
##   백성 살림(civil_food_ratio) = 세후 식량 ÷ 먹을 양의 한 달 평균.
##   모자라면 백성 굶주림(civil_hunger): 덜 먹으니 치안·일손(work_factor)이 떨어지고 떠나는 사람이 늘어남.
##   (갑자기 많이 죽지는 않음. CIVIL_DEATH_START 를 넘는 심한 굶주림에서만 약한 사람이 조금 죽음)
##   병사의 어려움(military_hardship): 비축 식량이 바닥남·봉록이 밀림·비축이 줄며 바닥이 보임 → 사기 하락, 탈영 증가
##   상업 발달(commerce_dev): 세금이 낮으면 조금씩 오르고 높으면 내려감 (상업력에 곱함)
## [기본 세율] (사용자 결정 2026-12-13) 게임 시작 때 성마다 "백성이 딱 먹고살 만큼" 남기는 세율로 정함 (init_rates).
##   성마다 땅·농사 솜씨가 달라 기본 세율이 다름. 이 "먹고살 세율"(subsistence_tax)은 해마다 1월에 다시 어림함
##   (1월은 노역철이라 소출이 가장 적은 달 → 이 세율이면 한 해 내내 먹고살 수 있음).
##   여력 있는 성은 세금을 그보다 낮춰 상업 발달 → 문화 → 인재·인구 증가 쪽으로 키울 수 있음.
## [포위] 둘러싸인 성(CityData.blockaded)은 수확이 BLOCKADE_HARVEST_SHARE 로 줄고, 백성은 집 곡식을 먼저 먹고 그게 떨어지면 창고에서 배급을 받아 비축이 빨리 줄어듦.
## [세율 효과] 먹고살 세율보다 낮으면 백성 몫이 많아 출산이 늘고(FamilySystem.food_factor), 유민이 몰려오고 덜 떠나며, 상업이 발달.
##   높으면 비축이 빨리 쌓이지만 백성 살림이 빠듯해짐.


## 하루 생산·세금·소비 (EconomySystem 이 매일 부름)
static func daily(city: CityData) -> void:
	var c := city.census
	var d := city.daily
	var f := city.facilities
	var t := city.tax_rate
	var work := city.work_factor
	var security_rate := clampf(city.security / 100.0, 0.0, 1.0)
	# 백성이 거둔 것 (세금 전)
	var harvest: float = c.farm_power * GameConfig.FOOD_PER_FARMING_POINT * Facilities.farm_efficiency(city) * work
	if city.blockaded:
		harvest *= GameConfig.BLOCKADE_HARVEST_SHARE  # 포위: 성 밖 들판은 적 차지, 성안 텃밭만 (Blockades)
	var gross_gold: float = (c.commerce_power * GameConfig.GOLD_PER_COMMERCE_POINT
			+ c.adults * GameConfig.TAX_PER_ADULT * security_rate * Facilities.market_efficiency(city)
			* EconomySystem.official_tax_factor(city)) * work
	# 세금 → 성 비축 (금은 보통 세율일 때 예전 수입과 같게 맞춤). 나루터 교역은 관청 수입
	d.harvest = harvest
	d.food_in = harvest * t
	d.gold_in = gross_gold * t / GameConfig.TAX_DEFAULT + f.dock_tiles * GameConfig.DOCK_GOLD_PER_DAY
	d.goods_in = c.commerce_power * GameConfig.GOODS_PER_COMMERCE_POINT + f.dock_tiles * GameConfig.DOCK_GOODS_PER_DAY
	# 비축에서 나가는 것: 병사·문관의 식량과 봉록, 말 먹이
	var served: int = c.soldiers + c.officials
	d.food_out = served * GameConfig.FOOD_PER_PERSON_PER_DAY + city.horses * GameConfig.HORSE_FOOD_PER_DAY
	d.gold_out = c.soldiers * GameConfig.SOLDIER_PAY_PER_DAY + c.officials * GameConfig.OFFICIAL_PAY_PER_DAY
	# 백성: 세후 식량. 남으면 집에 쌓고, 모자라면 집 곡식 → 시장 곡식 순으로 꺼내 먹음 (2026-12-22: 백성 식량은 군주 비축과 따로)
	var need := maxf(c.population - served, 0) * GameConfig.FOOD_PER_PERSON_PER_DAY
	var own := harvest * (1.0 - t)
	if own >= need:
		city.civil_food = minf(city.civil_food + own - need, f.home_food_capacity)
	else:
		var from_home := minf(city.civil_food, need - own)
		city.civil_food -= from_home
		own += from_home
	if own < need and city.market_grain > 0.0:
		var take := minf(city.market_grain, need - own)
		city.market_grain -= take
		own += take
	# 포위된 성: 집 곡식까지 떨어진 뒤에야 성 창고에서 배급 (모자란 몫의 BLOCKADE_CIVIL_RATION, 나머지는 굶음)
	if city.blockaded and own < need:
		var ration := minf((need - own) * GameConfig.BLOCKADE_CIVIL_RATION, maxf(city.food + d.food_in - d.food_out, 0.0))
		own += ration
		d.food_out += ration
	d.civil_food = own
	d.civil_need = need
	city.civil_ratio_sum += minf(own / need, GameConfig.CIVIL_RATIO_CAP) if need > 0.0 else 1.0
	city.civil_ratio_days += 1
	# 비축 식량
	city.food += d.food_in - d.food_out
	if city.food < 0.0:
		city.food = 0.0
		city.starving_days += 1
	d.food_spoiled = 0.0
	if city.food > f.food_capacity:  # 군창·관아 저장 한도를 넘는 군주 비축은 조금씩 썩음
		d.food_spoiled = (city.food - f.food_capacity) * GameConfig.FOOD_SPOIL_RATE_PER_DAY
		city.food -= d.food_spoiled
	city.goods += d.goods_in
	# 비축 금
	city.gold += d.gold_in - d.gold_out
	if city.gold < 0.0:
		city.gold = 0.0
		city.unpaid_days += 1


## 한 달 결산 (EconomySystem._apply_month_end 가 사람별 효과 전에 부름)
## is_new_year: 1월 1일이면 먹고살 세율을 다시 어림 (한겨울 노역철 소출 기준이라 넉넉하게 잡힘)
static func month_end(city: CityData, is_new_year: bool) -> void:
	var days := float(GameConfig.DAYS_PER_MONTH)
	# 백성 살림
	# 집 곡식(civil_food)을 꺼내 먹은 몫까지 들어 있으므로 그달 평균을 그대로 씀 (2026-12-22, 예전엔 CIVIL_RATIO_FOLLOW 로 어림)
	city.civil_food_ratio = city.civil_ratio_sum / city.civil_ratio_days if city.civil_ratio_days > 0 else 1.0
	city.civil_ratio_sum = 0.0
	city.civil_ratio_days = 0
	city.civil_hunger = clampf((1.0 - city.civil_food_ratio) / GameConfig.CIVIL_SHORTFALL_FULL, 0.0, 1.0)
	city.work_factor = 1.0 - GameConfig.CIVIL_HUNGER_WORK_LOSS * city.civil_hunger
	# 병사의 어려움
	var starve := clampf(city.starving_days / days, 0.0, 1.0)
	var unpaid := clampf(city.unpaid_days / days, 0.0, 1.0)
	var low := clampf((GameConfig.MIL_LOW_DAYS - city.food_reserve_days()) / GameConfig.MIL_LOW_DAYS, 0.0, 1.0)
	if city.food >= city.last_month_food:
		low *= 0.5  # 바닥이 보여도 다시 늘고 있으면 덜 불안
	city.military_hardship = maxf(maxf(starve, unpaid), low * GameConfig.MIL_LOW_WEIGHT)
	city.last_month_food = city.food
	city.unpaid_days = 0
	# 먹고살 세율을 해마다 다시 어림 (인구·농지가 바뀌면 달라짐)
	if is_new_year:
		city.subsistence_tax = subsistence(city)
	# 상업 발달: 세금이 먹고살 세율보다 낮을수록 목표가 높음
	var target := clampf(1.0 + GameConfig.TAX_COMMERCE_SLOPE * tax_dev(city), GameConfig.COMMERCE_DEV_MIN, GameConfig.COMMERCE_DEV_MAX)
	city.commerce_dev = move_toward(city.commerce_dev, target, GameConfig.COMMERCE_DEV_DRIFT)


## 먹고살 세율보다 얼마나 낮은지 (+ 이면 백성에게 여유를 남김)
static func tax_dev(city: CityData) -> float:
	return city.subsistence_tax - city.tax_rate


## 먹고살 세율 = 1 − 백성이 먹을 양 ÷ 거둔 식량 (거둔 게 없으면 가장 낮은 세율)
static func subsistence(city: CityData) -> float:
	var harvest: float = city.daily.get("harvest", 0.0)
	var need: float = city.daily.get("civil_need", 0.0)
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


## 유민 매력도 보너스 (세금이 낮을수록 +)
static func attract_bonus(city: CityData) -> float:
	return GameConfig.TAX_ATTRACT_SLOPE * tax_dev(city)


## 떠날 압력 배율 (세금이 높을수록 잘 떠남)
static func flight_factor(city: CityData) -> float:
	return clampf(1.0 - GameConfig.TAX_FLIGHT_SLOPE * tax_dev(city), GameConfig.TAX_FLIGHT_MIN, GameConfig.TAX_FLIGHT_MAX)
