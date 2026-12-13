class_name FamilySystem
extends SimSystem
## 결혼과 출산을 처리합니다. (설계서 2-B 결혼과 출산 - 세대 교체와 인구 절벽)
##
## - 매년 1월 1일: 도시마다 16~40세 미혼 남녀를 짝지어 줌.
##   결혼 시장에 나오는 비율은 치안에 비례 (치안이 낮으면 혼인율 하락)
## - 매달 1일: 16~42세 기혼 여성이 일정 확률로 아이를 낳음.
##   확률은 치안에 비례. 아이는 아버지 성을 물려받고, 부모 잠재력 일부를 이어받음.
##
## 전쟁으로 청장년 남성이 많이 죽으면 → 짝이 부족해 혼인이 줄고 → 출산이 줄어서
## 15년 뒤 징병할 사람이 모자라는 "인구 절벽"이 규칙만으로 저절로 생깁니다.
## 식량 여유도(비축 일수)도 혼인율·출산율에 곱해집니다 (food_factor).

const Gender := PopulationStore.Gender
const NO_ID := PopulationStore.NO_ID


func get_system_name() -> String:
	return "결혼·출산"


func on_year_start(world: World) -> void:
	_match_marriages(world)


func on_month_start(world: World) -> void:
	_births(world)


## 치안이 혼인·출산에 주는 배율. 치안 50 → 1.0배, 100 → 1.5배, 0 → 0.5배
static func security_factor(city: CityData) -> float:
	return GameConfig.SECURITY_BIRTH_BASE + city.security / 100.0


## 식량 여유도 배율. 비축 일수가 FOOD_COMFORT_DAYS 이면 1.0배, 바닥이면 FOOD_FACTOR_MIN 배
static func food_factor(city: CityData) -> float:
	var ratio := city.food_reserve_days() / GameConfig.FOOD_COMFORT_DAYS
	return clampf(lerpf(GameConfig.FOOD_FACTOR_MIN, 1.0, ratio), GameConfig.FOOD_FACTOR_MIN, GameConfig.FOOD_FACTOR_MAX)


# ─────────────────────────────────────────────
# 결혼
# ─────────────────────────────────────────────

## 도시별로 결혼 후보를 모아 나이순으로 줄 세우고, 같은 순번끼리 짝짓습니다.
func _match_marriages(world: World) -> void:
	var store := world.store
	var rng := world.rng
	var n_cities := world.cities.size()
	var men: Array = []    # men[도시] = [Vector2i(생일, ID), ...]
	var women: Array = []
	var rates := PackedFloat32Array()
	for c in world.cities:
		men.append([])
		women.append([])
		rates.append(clampf(GameConfig.BASE_YEARLY_MARRIAGE_RATE * c.security / 100.0 * food_factor(c)
				* Facilities.crowding_factor(c), 0.0, 1.0))

	for id in store.size():
		if store.alive[id] == 0 or store.spouse_id[id] != NO_ID:
			continue
		var role := store.role[id]
		if role == PopulationStore.Role.REFUGEE:
			continue  # 떠도는 유민은 정착하기 전까지 결혼하지 않음
		var age := store.get_age(id, world.today)
		if age < GameConfig.MARRIAGE_MIN_AGE or age > GameConfig.MARRIAGE_MAX_AGE:
			continue
		var c := store.city_id[id]
		if rng.randf() >= rates[c]:
			continue
		var entry := Vector2i(store.birth_day[id], id)
		if store.gender[id] == Gender.MALE:
			men[c].append(entry)
		else:
			women[c].append(entry)

	for c in n_cities:
		men[c].sort()
		women[c].sort()
		var pairs := mini(men[c].size(), women[c].size())
		for i in pairs:
			store.marry(men[c][i].y, women[c][i].y)
		world.cities[c].count("marriages", pairs)


# ─────────────────────────────────────────────
# 출산
# ─────────────────────────────────────────────

func _births(world: World) -> void:
	var store := world.store
	var rng := world.rng
	# 도시별 이번 달 출산 확률을 미리 계산
	var chances := PackedFloat32Array()
	for c in world.cities:
		chances.append(GameConfig.BASE_YEARLY_BIRTH_RATE / GameConfig.MONTHS_PER_YEAR
				* security_factor(c) * food_factor(c) * Facilities.crowding_factor(c) * PopulationPolicy.birth_factor(c))

	# 이번 달에 태어날 아이를 먼저 모은 뒤 한꺼번에 추가합니다.
	# (돌고 있는 목록에 바로 추가하면 방금 태어난 아이까지 검사하게 됨)
	var mothers := PackedInt32Array()
	for id in store.size():
		if store.alive[id] == 0 or store.gender[id] != Gender.FEMALE:
			continue
		var husband := store.spouse_id[id]
		if husband == NO_ID:
			continue
		var age := store.get_age(id, world.today)
		if age < GameConfig.BIRTH_MIN_AGE or age > GameConfig.BIRTH_MAX_AGE:
			continue
		if rng.randf() < chances[store.city_id[id]]:
			mothers.append(id)

	for mother in mothers:
		_give_birth(world, mother)


## 아이 한 명을 낳습니다. 생일은 오늘, 사는 곳은 어머니 도시.
static func _give_birth(world: World, mother: int) -> int:
	var store := world.store
	var rng := world.rng
	var father := store.spouse_id[mother]
	var city := world.cities[store.city_id[mother]]
	var g: int = Gender.MALE if rng.randf() < 0.5 else Gender.FEMALE
	var surname := NameGenerator.surname_of(store.names[father])
	var id := world.add_person(NameGenerator.make_name(rng, g, surname), g, world.today, city.id)
	store.set_parents(id, father, mother)
	store.set_potential(id, inherit_potential(world, father, mother, city))
	city.count("births")
	PopulationPolicy.pay_birth(city)  # 출산 장려 중이면 금
	return id


## 아이의 잠재력: 무작위 값과 부모 평균 잠재력을 섞음.
## 도시 교화도가 높을수록 숨은 인재(잠재력 85 이상)가 나올 확률이 올라갑니다.
static func inherit_potential(world: World, father: int, mother: int, city: CityData) -> int:
	var rng := world.rng
	var store := world.store
	var talent_chance := GameConfig.HIDDEN_TALENT_CHANCE \
			* (1.0 + city.education / 100.0 * (GameConfig.EDUCATION_TALENT_MULTIPLIER - 1.0))
	if rng.randf() < talent_chance:
		return PopulationGenerator.random_talent_potential(rng)
	var random_part := rng.randfn(GameConfig.POTENTIAL_MEAN, GameConfig.POTENTIAL_SPREAD)
	var parent_avg := (store.potential[father] + store.potential[mother]) * 0.5
	var p := lerpf(random_part, parent_avg, GameConfig.POTENTIAL_INHERIT_WEIGHT)
	return clampi(int(p), GameConfig.POTENTIAL_MIN, GameConfig.POTENTIAL_MAX_NORMAL)
