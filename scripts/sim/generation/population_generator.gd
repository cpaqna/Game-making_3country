class_name PopulationGenerator
extends RefCounted
## 게임 시작 시 3개 성의 인구(약 9만 명)를 한 명씩 만들어 냅니다. (설계서 Phase 1)
##
## 만드는 순서:
##   1. 도시별로 사람 생성 (성별, 나이, 잠재력, 기본 능력치)
##   2. 성인에게 직업 배정 + 직업 경력만큼 능력치 상승 (RoleAssigner)
##   3. 부부 맺기 + 아이들에게 부모 연결 (FamilyBuilder)
##   4. 병사 중 실력자에게 십인장·백부장·천인장 계급 부여 (RoleAssigner)
##   5. 역사 인물(관우·장비 등)을 인구 풀에 추가 (FamousPeopleLoader)


static func generate(world: World) -> void:
	for city in world.cities:
		var ids := _create_city_people(world, city)
		RoleAssigner.assign_roles(world, city, ids)
		FamilyBuilder.build_families(world, ids)
		RoleAssigner.assign_soldier_ranks(world, ids)
	FamousPeopleLoader.add_all(world)


## 도시 하나의 사람들을 만들고, 만든 사람들의 ID 목록을 돌려줍니다.
static func _create_city_people(world: World, city: CityData) -> PackedInt32Array:
	var store := world.store
	var rng := world.rng
	var ids := PackedInt32Array()
	for i in city.start_population:
		var g: int = PopulationStore.Gender.MALE if rng.randf() < 0.5 else PopulationStore.Gender.FEMALE
		var age := random_start_age(rng)
		var birth := make_birth_day(rng, age, world.today)
		var id := store.add_person(NameGenerator.make_name(rng, g), g, birth, city.id)
		store.set_potential(id, random_potential(rng))
		if age >= GameConfig.ADULT_AGE:
			give_base_stats(world, id)
		if age > GameConfig.MIDDLE_END_AGE:
			store.set_stamina(id, GameConfig.OLD_START_STAMINA)
		ids.append(id)
	return ids


## 나이를 하나 뽑습니다. 어린 사람이 많고 노인은 적은 전근대 인구 피라미드 모양.
## (지수 분포를 0 ~ MAX_START_AGE 사이로 잘라서 사용)
static func random_start_age(rng: RandomNumberGenerator) -> int:
	var scale := GameConfig.AGE_DISTRIBUTION_SCALE
	var max_age := float(GameConfig.MAX_START_AGE + 1)
	# 잘린 지수분포의 역함수: 0~1 사이 무작위 수를 나이로 바꾸는 공식
	var cap := 1.0 - exp(-max_age / scale)
	var u := rng.randf() * cap
	return mini(int(-scale * log(1.0 - u)), GameConfig.MAX_START_AGE)


## 나이(age)인 사람의 생일을 오늘(today) 기준으로 만듭니다. 생일 날짜는 1년 중 아무 날.
static func make_birth_day(rng: RandomNumberGenerator, age: int, today: int) -> int:
	return today - age * GameConfig.DAYS_PER_YEAR - rng.randi_range(0, GameConfig.DAYS_PER_YEAR - 1)


## 잠재력을 하나 뽑습니다. 대부분은 평범(평균 40)하고, 아주 드물게 숨은 인재가 나옵니다.
static func random_potential(rng: RandomNumberGenerator) -> int:
	if rng.randf() < GameConfig.HIDDEN_TALENT_CHANCE:
		return random_talent_potential(rng)
	var p := rng.randfn(GameConfig.POTENTIAL_MEAN, GameConfig.POTENTIAL_SPREAD)
	return clampi(int(p), GameConfig.POTENTIAL_MIN, GameConfig.POTENTIAL_MAX_NORMAL)


## 숨은 인재의 잠재력. 85가 가장 흔하고 높을수록 드뭅니다. (지수 분포)
## 대략 85~89가 80%, 90~94가 17%, 95 이상은 3% 정도. 역사 인물(98~99)보다는 낮게 상한을 둠.
static func random_talent_potential(rng: RandomNumberGenerator) -> int:
	var extra := int(-log(1.0 - rng.randf()) * GameConfig.TALENT_POTENTIAL_SCALE)
	return mini(GameConfig.TALENT_POTENTIAL_BASE + extra, GameConfig.TALENT_POTENTIAL_CAP)


## 잠재력 총량을 능력치마다 무작위로 나눠 한계를 정합니다 (사용자 결정 2026-12-22).
## 총량 = 잠재력 × 능력치 수. 몫은 감마 분포(모양 STAT_SHARE_SHAPE)라 대개 고르지만 한두 능력에 몰리기도 함.
## 아첨도 한 몫을 가져가므로 아첨이 높은 사람은 다른 능력의 한계가 낮아짐. 한계는 100을 넘지 않음.
static func roll_caps(world: World, id: int) -> void:
	var store := world.store
	var rng := world.rng
	var n := PopulationStore.STAT_COUNT
	var weights := PackedFloat32Array()
	weights.resize(n)
	var total := 0.0
	for s in n:
		var w := 0.0
		for k in GameConfig.STAT_SHARE_SHAPE:
			w -= log(1.0 - rng.randf())
		weights[s] = w
		total += w
	var budget := float(store.potential[id]) * n
	for s in n:
		store.set_stat_cap(id, s, budget * weights[s] / total)


## 성인에게 능력치의 기본값을 줍니다. (능력치마다 한계의 30~60% 수준)
## 직업 경력에 따른 추가 상승은 RoleAssigner 가 직업을 정한 뒤에 더합니다.
static func give_base_stats(world: World, id: int) -> void:
	var store := world.store
	var rng := world.rng
	roll_caps(world, id)
	# 처음 만들 때 수십만 번 부르므로 set_stat 대신 바로 넣음. 한계가 1~100 이라 0~100 을 벗어나지 않음 (2026-12-24)
	var low := GameConfig.START_STAT_RATIO_MIN
	var high := GameConfig.START_STAT_RATIO_MAX
	var caps := store.stat_caps
	var at := id * PopulationStore.STAT_COUNT
	store.leadership[id] = caps[at] * rng.randf_range(low, high)
	store.might[id] = caps[at + 1] * rng.randf_range(low, high)
	store.politics[id] = caps[at + 2] * rng.randf_range(low, high)
	store.admin[id] = caps[at + 3] * rng.randf_range(low, high)
	store.farming[id] = caps[at + 4] * rng.randf_range(low, high)
	store.labor[id] = caps[at + 5] * rng.randf_range(low, high)
	store.judgment[id] = caps[at + 6] * rng.randf_range(low, high)
	store.flattery[id] = caps[at + 7] * rng.randf_range(low, high)
