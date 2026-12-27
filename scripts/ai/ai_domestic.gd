class_name AiDomestic
extends RefCounted
## AI 군주의 내정: 직업 비율. (Phase 4-④)
## (내정 건물은 2026-12-12부터 플레이어든 AI든 짓지 않고 저절로 생김 = NaturalGrowth)
##
## [직업 비율] 도시마다 다음 달 인구 조사 때 맞춰질 목표만 정합니다 (city.role_targets).
##   병사 = 처음 비율 + 호전성 보너스 (+ 이웃 적이 더 강하면 위협 보너스) (- 식량이 모자라면 감축)
##   국경 성은 지금 병사 비율 아래로 내리지 않음 (재배치로 옮겨 온 병사를 지킴, AI_FRONTIER_HOLD_MARGIN)
##   문관 = START_OFFICIAL_SHARE. 나머지 성인은 백성 (공사는 백성의 노역으로)
## [성벽] 비축이 AI_WALL_FOOD_RESERVE_DAYS 일분을 넘으면 성벽을 식량 품삯으로도 관리. [배] 나루가 있는 군은 배를 만듦 (Boats)
## [모병] 비축이 넉넉할수록 녹봉 배수와 병사 비율을 올림 (Recruitment.wealth)
## [인구 정책] PopulationPolicy.plan_ai
## [백성 곡식] CivilGranary.ai_plan: 징발·풀기
## [말] Horses.ai_buy: 기병에 쓸 말이 모자라고 비축이 넉넉하면 삼 (말 값이 비싼 곳은 덜)


static func plan_roles(world: World, realm: RealmData, city: CityData) -> void:
	if Commandery.base(world, city.id) == city.id:
		_plan_soldiers(world, realm, city)  # 병사 비율은 함께 병사를 모으는 현들이 같이 씀 (집결지에서 한 번)
		Boats.ai_plan(world, city.id)  # 나루가 있는 군은 군주 식량으로 배를 만듦 (2026-12-22, 묶음으로 봄 2026-12-24)
	city.role_targets["official"] = GameConfig.START_OFFICIAL_SHARE
	# 성벽: 비축 식량이 넉넉하면 모자란 관리를 식량 품삯으로 메움 (Walls)
	city.wall_upkeep_food = city.food_reserve_days() > GameConfig.AI_WALL_FOOD_RESERVE_DAYS
	PopulationPolicy.plan_ai(world, city)  # 인구 정책 (유민 받기·세율)
	Horses.ai_buy(city)  # 기병에 쓸 말이 모자라고 비축이 넉넉하면 삼 (2026-12-22: 말 팔기 없앰)
	CivilGranary.ai_plan(city)  # 비축이 바닥나면 백성 곡식 징발, 백성이 굶어 가면 비축을 풂 (2026-12-22)


## 병사 비율을 정해 묶음의 모든 현에 적음 (city = 집결지)
static func _plan_soldiers(world: World, realm: RealmData, city: CityData) -> void:
	var start := city.start_role_ratio
	var have := Commandery.soldiers(world, city.id)
	var adults := Commandery.adults(world, city.id)
	var soldier := float(start.get("soldier", 0.07)) + realm.aggression * GameConfig.AI_SOLDIER_AGGRESSION_BONUS
	if AiWar.threat_to(world, city.id) > have:
		soldier += GameConfig.AI_SOLDIER_THREAT_BONUS
	if KeyPorts.group_garrison(world, city.id) > 0:
		soldier += GameConfig.AI_SOLDIER_KEY_PORT_BONUS  # 빼앗기면 뱃길 보급로가 끊기는 나루가 있음 (2026-12-26)
	# 쌓인 재력이 넉넉하면 녹봉을 후하게 주고 병사를 더 모음 (사용자 결정 2026-12-24, Recruitment)
	var wealth := Recruitment.wealth(world, Commandery.group(world, city.id))
	soldier += wealth * GameConfig.AI_SOLDIER_WEALTH_BONUS
	Recruitment.set_pay(world, city.id, 1.0 + wealth * (GameConfig.SOLDIER_PAY_MAX - 1.0))
	if adults > 0:  # 고장 사람을 너무 많이 뽑아 농사지을 사람이 없어지지 않게
		soldier = minf(soldier, float(have + Recruitment.draftable(world, city.id)) / adults)
	if city.food_reserve_days() < GameConfig.AI_FOOD_LOW_DAYS:
		soldier -= GameConfig.AI_SOLDIER_FAMINE_CUT
	# 국경 성은 AiDeploy 가 안쪽 성에서 옮겨 온 병사를 백성으로 돌려보내지 않음 (2026-12-21: 옮겨 온 병사가 목표 비율을 넘어
	# 다음 인구 조사 때 백성이 되고 안쪽 성은 또 뽑아 보내, 큰 세력의 병력이 국경에 모이지 않던 문제)
	# 안쪽 성도 비축이 넉넉하면 와 있는 병사를 풀지 않음 (2026-12-24: 국경이 넓어져 안쪽이 된 성에서 병사가 그대로 백성이 되던 문제.
	# 다음 달에 AiDeploy 가 새 국경으로 옮김)
	if adults > 0 and (AiDeploy.is_frontier(world, city.id) or city.food_reserve_days() > GameConfig.AI_HOLD_RESERVE_DAYS):
		soldier = maxf(soldier, float(have) / adults * GameConfig.AI_FRONTIER_HOLD_MARGIN)
	soldier = clampf(soldier, GameConfig.AI_SOLDIER_MIN, AiDeploy.max_share(world, realm, city.id))
	Commandery.set_soldier_target(world, city.id, snappedf(soldier, 0.001))
