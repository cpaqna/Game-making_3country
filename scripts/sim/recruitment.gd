class_name Recruitment
extends RefCounted
## 이 파일이 하는 일: 후한 녹봉으로 병사 모으기 (사용자 결정 2026-12-24: 모은 재력을 병력으로 바꾸는 길)
##
## 병사의 봉록(SOLDIER_PAY_FOOD_PER_DAY)에 성마다 배수 CityData.soldier_pay (1 ~ SOLDIER_PAY_MAX)를 곱함.
## 군을 현으로 나눈 곳은 함께 병사를 모으는 현들이 같은 배수를 씀 (Commandery). 배수를 올리면:
##   - 유민이 병사로 지원함 (enlist, 결산일마다 병사가 목표보다 모자란 만큼까지). 가족은 그 성 백성으로 정착
##   - 장부에 없던 백성도 돈을 보고 지원함 → 징병 한도가 장부율보다 높아짐 (draft_share)
##   - 억지로 끌려온 것이 아니라 병사가 많아도 백성이 덜 떠남 (flight_ratio)
##   - 싸움과 굶주림으로 떨어진 사기가 배수만큼 빨리 돌아오고, 덜 도망감 (morale_recovery, 탈영률 ÷ 배수)
## 대신 봉록이 날마다 비축에서 나가고, 병사가 된 만큼 농사지을 사람이 줄어듦. 비축이 마르면 밀린 봉록으로 사기가 떨어짐 (Taxation)
## [AI] 비축이 아주 넉넉한 군주(wealth)는 녹봉과 병사 비율을 함께 올림 (AiDomestic)

const Role := PopulationStore.Role


## 배수를 정함 (SOLDIER_PAY_STEP 단위). 함께 병사를 모으는 현 모두에 적용
static func set_pay(world: World, city_id: int, mult: float) -> void:
	var value := clampf(snappedf(mult, GameConfig.SOLDIER_PAY_STEP), 1.0, GameConfig.SOLDIER_PAY_MAX)
	for c in Commandery.group(world, city_id):
		world.cities[c].soldier_pay = value


## 후한 정도 (0 = 보통 녹봉, 1 = 가장 후함)
static func bounty(city: CityData) -> float:
	return (city.soldier_pay - 1.0) / (GameConfig.SOLDIER_PAY_MAX - 1.0)


## 새로 병사로 뽑을 수 있는 백성의 비율: 장부율 + 장부 밖에서 돈을 보고 오는 몫
static func draft_share(city: CityData) -> float:
	return city.registered + (1.0 - city.registered) * GameConfig.PAY_VOLUNTEER_SHARE * bounty(city)


## 병사가 성인의 이 비율을 넘으면 백성이 떠나기 시작함. 다른 군에서 군량을 날라 오는 곳(군량 모으기)의 주둔군은
## 그 고장에서 뽑고 먹이는 병사가 아니므로 부담으로 보지 않음
static func flight_ratio(city: CityData) -> float:
	if PopulationPolicy.is_on(city, "stockpile"):
		return 1.0
	return GameConfig.FLIGHT_SOLDIER_RATIO + GameConfig.PAY_FLIGHT_EASE * bounty(city)


## 배불리 먹는 병사의 사기가 한 달에 돌아오는 값
static func morale_recovery(city: CityData) -> int:
	return roundi(GameConfig.FED_MORALE_RECOVERY * city.soldier_pay)


## 결산일: 녹봉이 후하면 이 성의 유민이 병사로 지원함. 병사가 된 사람 수를 돌려줌
static func enlist(world: World, city: CityData) -> int:
	var refugees := int(city.census.refugees)
	if city.soldier_pay <= 1.0 or refugees <= 0 or city.realm == RealmData.NONE:
		return 0
	# 함께 병사를 모으는 현들 전체로 봐서 모자란 만큼 (병사는 어차피 현마다 고르게 나뉨, Commandery.spread)
	var lack := int(float(city.role_targets.get("soldier", 0.0)) * Commandery.adults(world, city.id)) - Commandery.soldiers(world, city.id)
	for c in Commandery.group(world, city.id):
		lack -= RoleAllocator.just_left(world, c)
	if lack <= 0:
		return 0
	var store := world.store
	var rule: Dictionary = RoleAllocator.RULES["soldier"]
	var youngest: int = world.today - int(rule.min_age) * GameConfig.DAYS_PER_YEAR
	var oldest: int = world.today - (int(rule.max_age) + 1) * GameConfig.DAYS_PER_YEAR
	var chance := GameConfig.PAY_REFUGEE_ENLIST_RATE * bounty(city)
	var n := 0
	for id in store.people_of(PackedInt32Array([city.id])):
		if n >= lack:
			break
		if store.role[id] != Role.REFUGEE or store.alive[id] == 0 or store.army_id[id] >= 0 or store.gender[id] != PopulationStore.Gender.MALE \
				or store.birth_day[id] > youngest or store.birth_day[id] <= oldest or world.rng.randf() >= chance:
			continue
		store.set_role(id, Role.SOLDIER, world.today)
		n += 1
		# 병사의 아내도 이 성 백성이 됨 (아이는 나이가 차면 직업을 얻음)
		var wife := store.spouse_id[id]
		if wife != PopulationStore.NO_ID and store.alive[wife] == 1 and store.city_id[wife] == city.id and store.role[wife] == Role.REFUGEE:
			store.set_role(wife, Role.FARMER, world.today)
	city.census.soldiers += n  # 이어지는 직업 맞추기가 바로 알도록 (인구 조사는 그 뒤에 다시 함)
	city.census.adults += n
	city.count("enlisted", n)
	return n


## 출신 성마다 지금 병사인 사람 수를 셈 (고향을 떠나 다른 성을 지키거나 출정 중인 사람도 고향에 셈)
static func count_origins(world: World) -> void:
	var n := PackedInt32Array()
	n.resize(world.cities.size())
	var store := world.store
	var alive := store.alive
	var role := store.role
	var home := store.home_city
	for id in store.special_ids():
		if alive[id] == 1 and role[id] == Role.SOLDIER:
			n[home[id]] += 1
	world.soldier_origins = n


## 묶음의 고장이 더 뽑아도 되는 병사 수: 그 고장 사람 중 병사가 (남은 성인 + 병사로 나가 있는 사람)의 AI_SOLDIER_MAX 를 넘지 않을 만큼.
## (2026-12-24: 부유한 성도가 병사를 뽑는 족족 국경으로 보내고 또 뽑아, 몇 년 만에 젊은 남자가 바닥나던 문제)
static func draftable(world: World, base_id: int) -> int:
	if world.soldier_origins.size() != world.cities.size():
		count_origins(world)
	var out := 0
	for c in Commandery.group(world, base_id):
		out += world.soldier_origins[c]
	var away := maxi(out - Commandery.soldiers(world, base_id), 0)
	return maxi(int(GameConfig.AI_SOLDIER_MAX * (Commandery.adults(world, base_id) + away)) - out, 0)


## 세력이 평소보다 병사를 얼마나 더 모아 두었는지 (0~1). AI 가 모은 병사를 놀리지 않고 출정하도록 (재력은 병사를 모으는 동안 줄어드므로 따로 봄)
static func readiness(world: World, realm: RealmData) -> float:
	var soldiers := 0
	var usual := 0.0
	for id in Realms.cities_of(world, realm.id):
		var c := world.cities[id]
		soldiers += int(c.census.soldiers)
		usual += int(c.census.adults) * float(c.start_role_ratio.get("soldier", 0.07))
	return clampf((soldiers / maxf(usual, 1.0) - 1.0) / GameConfig.AI_READY_EXTRA, 0.0, 1.0)


## 묶음(함께 병사를 모으는 현들)의 비축이 평소 녹봉으로 며칠분인지 → 0~1. AI 가 재력을 쓸지 정할 때
static func wealth(world: World, city_ids: PackedInt32Array) -> float:
	var food := 0.0
	var spending := 0.0
	for id in city_ids:
		var c := world.cities[id]
		food += maxf(c.food, 0.0)
		spending += Taxation.lord_spending(c, 1.0)
	return clampf((food / maxf(spending, 1.0) - GameConfig.AI_RICH_DAYS) / GameConfig.AI_RICH_SPAN_DAYS, 0.0, 1.0)
