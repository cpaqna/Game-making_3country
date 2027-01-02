class_name EconomySystem
extends SimSystem
## 식량의 생산과 소비를 처리합니다 (2026-12-22: 금·군수물자·상업 없앰). (설계서 3장 내정 및 자원)
##
## [성마다 한 달에 한 번, 결산일(SettleDays)] 인구 조사 + 한 달 결산
##   1. 지난달 굶주림 효과 적용 (체력·사기·치안 하락, 약한 사람 사망) 또는 배부른 달 회복
##      굶주림 = 군창이 빈 날 비율. 백성은 여기에 기근(인구가 땅의 한계를 넘은 몫)도 겪음
##   2. 직업별 경험치 누적 (백성 → 농업·노역, 병사 → 무력·통솔, 문관 → 행정·모사)
##   3. 도시별 "직업별 실력 합계"를 다시 계산해서 census 에 저장
##   (백성을 훑는 무거운 작업이라 한 달에 한 번만, 성마다 다른 날에 합니다. 2026-12-23)
##
## [매일] census 의 합계로 생산·세금·소비 계산 (가벼움, Taxation.daily)
##   - 백성이 거둔 식량에서 세율만큼 성 비축으로. 비축에서 병사·문관이 먹고 봉록(식량)을 받음
##   - 백성은 세후 몫으로 먹고 삶 (사용자 결정 2026-12-13)
## 직업은 백성·병사·문관뿐 (사용자 결정 2026-12-12). 백성 한 사람이 농사·노역을 나눠 합니다 (2026-12-22: 장사 없앰):
##   - 노역: 남자 CORVEE_MIN_AGE~MAX 세가 그달 CORVEE_SHARE_BY_MONTH 만큼 노역 → labor_power (공사), 그만큼 농사는 덜 함
##   (농지 효율은 Facilities 가 지도 위 건물 칸 수로 계산)
##   - 비축 식량이 바닥나면 그날을 "굶은 날"로 셈 (병사·문관이 굶음)

const Role := PopulationStore.Role
const Stat := PopulationStore.Stat
## 직업 적응 기간 중 효율
const ADAPTING_EFF := GameConfig.ADAPTING_EFFICIENCY


func get_system_name() -> String:
	return "경제"


## 게임 시작 직후 첫 인구 조사를 해 둡니다. (1월 1일 전에도 생산이 돌도록)
func _init(world: World = null) -> void:
	if world != null:
		take_census(world)


## 매달 1일: 이달의 노역 비율을 모든 성에 적용 (사람을 훑지 않고 지난 인구 조사 값으로)
func on_month_start(world: World) -> void:
	FoodBook.roll(world)  # 식량 장부: 이번 달 칸을 지난달로 (2027-01-02)
	var share := corvee_share(world)
	for city in world.cities:
		apply_corvee(city, share)


func on_city_month(world: World, city_ids: PackedInt32Array) -> void:
	_apply_month_end(world, city_ids)
	var due := world.pick_cities(city_ids)
	# 한 군의 현들은 병사를 성인 수에 맞게 나눠 가짐 (Commandery, 2026-12-23)
	Commandery.spread_due(world, city_ids)
	# 사망·성인 발현으로 직업 인원이 목표에서 꽤 벗어난 도시만 다시 맞춤 (매번 하면 느림)
	for city in due:
		Recruitment.enlist(world, city)  # 녹봉이 후한 성: 유민이 병사로 지원 (2026-12-24)
		if RoleAllocator.needs_rebalance(world, city):
			RoleAllocator.rebalance_city(world, city.id)
	take_census(world, city_ids)
	# 학당: 교화도가 목표치 쪽으로 한 달 치만큼 움직임
	for city in due:
		Facilities.drift_education(city)
		Registry.drift(city)  # 호구 장부: 문관의 일솜씨가 정한 목표 쪽으로 한 달 치만큼


func on_day(world: World) -> void:
	for city in world.cities:
		_daily_city(city)


# ─────────────────────────────────────────────
# 매일 생산·소비
# ─────────────────────────────────────────────

func _daily_city(city: CityData) -> void:
	Taxation.daily(city)  # 세금 → 성 비축, 병사·문관 식량·봉록, 백성은 세후 몫으로 (사용자 결정 2026-12-13)


## 이번 달 노역 비율 (1~12월)
static func corvee_share(world: World) -> float:
	var month := clampi(world.get_month(), 1, 12)
	return float(GameConfig.CORVEE_SHARE_BY_MONTH[month - 1])


## 노역 비율에 따라 달라지는 census 값을 채움: 노역 나간 인원·공사 작업력·농사 일손
static func apply_corvee(city: CityData, share: float) -> void:
	var c := city.census
	c.corvee = int(c.corvee_men * share)
	c.labor_power = c.labor_full * share
	c.farm_power = c.farm_full - c.farm_of_corvee * share  # 노역에 나간 만큼 농사는 덜 함


# ─────────────────────────────────────────────
# 월간 인구 조사
# ─────────────────────────────────────────────

## 도시별 직업 인원과 실력 합계를 다시 셉니다. (적응 기간 중인 사람은 효율 절반)
## city_ids 를 주면 그 성들만 셉니다 (결산일, 점령·포로 처리로 사람이 옮겨진 성). 비우면 모든 성.
## [속도] 백성을 훑는 반복문이라, 배열을 지역 변수로 꺼내 쓰고 함수 호출을 줄였습니다.
static func take_census(world: World, city_ids: PackedInt32Array = PackedInt32Array()) -> void:
	var store := world.store
	var today := world.today
	var n_cities := world.cities.size()
	var population := PackedInt32Array(); population.resize(n_cities)
	var adults := PackedInt32Array(); adults.resize(n_cities)
	var soldiers := PackedInt32Array(); soldiers.resize(n_cities)
	var officers := PackedInt32Array(); officers.resize(n_cities)
	var officials := PackedInt32Array(); officials.resize(n_cities)
	var official_ids := {}  # 성 번호 → 그 성 문관들의 ID (Registry·Governors 가 씀)
	var refugees := PackedInt32Array(); refugees.resize(n_cities)
	var farmers := PackedInt32Array(); farmers.resize(n_cities)
	var corvee := PackedInt32Array(); corvee.resize(n_cities)
	var labor_full := PackedFloat64Array(); labor_full.resize(n_cities)    # 노역 나이 남자의 작업력 (노역 비율을 곱하기 전)
	var farm_of_corvee := PackedFloat64Array(); farm_of_corvee.resize(n_cities)  # 노역 나이 남자의 농사 일손
	# 병사 훈련도(평균 무력)·사기 합계 (화면 표시용)
	var soldier_might := PackedFloat64Array(); soldier_might.resize(n_cities)
	var soldier_xp := PackedFloat64Array(); soldier_xp.resize(n_cities)
	var xp_arr := store.experience
	var soldier_morale := PackedFloat64Array(); soldier_morale.resize(n_cities)
	var might_arr := store.might
	var morale_arr := store.morale
	var ranks := store.rank
	var labor := store.labor
	var birth := store.birth_day
	var farm_power := PackedFloat64Array(); farm_power.resize(n_cities)
	var porters := PackedInt32Array(); porters.resize(n_cities)

	var alive := store.alive
	var city_of := store.city_id
	var roles := store.role
	var since := store.role_since
	var gender := store.gender
	var farming := store.farming
	var male_farm := GameConfig.MALE_FARMING_FACTOR
	var female_farm := GameConfig.FEMALE_FARMING_FACTOR
	var adapt_days := GameConfig.ROLE_ADAPT_DAYS
	# 노역 나이: 생일이 이 두 날짜 사이인 남자
	var corvee_young := today - GameConfig.CORVEE_MIN_AGE * GameConfig.DAYS_PER_YEAR
	var corvee_old := today - (GameConfig.CORVEE_MAX_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var officer_rank := PopulationStore.Rank.CENTURION

	var army := store.army_id
	for id in store.people_of(city_ids):
		if alive[id] == 0:
			continue
		if army[id] >= 0:
			# 출정 중인 군대(군량을 따로 먹음)는 도시 인구 조사에서 뺌. 백성이면 치중대·수송대 짐꾼 (Supply.porter_carts)
			if roles[id] == Role.FARMER:
				porters[city_of[id]] += 1
			continue
		var c := city_of[id]
		population[c] += 1
		var r := roles[id]
		if r == Role.REFUGEE or r == Role.BANDIT:
			refugees[c] += 1  # 도적도 일하지 않고 성 둘레 들판에서 먹음 (따로 셈은 Bandits)
			continue
		if r == Role.CHILD:
			continue
		adults[c] += 1
		var eff := ADAPTING_EFF if today - since[id] < adapt_days else 1.0
		var is_male := gender[id] == PopulationStore.Gender.MALE
		if r == Role.FARMER:
			farmers[c] += 1
			var farm := farming[id] * (male_farm if is_male else female_farm) * eff
			farm_power[c] += farm
			var b := birth[id]
			if is_male and b <= corvee_young and b > corvee_old:
				# 노역에 나갈 수 있는 사람. 그달 노역 비율은 apply_corvee 가 곱함
				farm_of_corvee[c] += farm
				corvee[c] += 1
				var age := (today - b) / GameConfig.DAYS_PER_YEAR
				labor_full[c] += labor[id] * StatModifiers.physical_age_factor(age) \
						* StatModifiers.physical_gender_factor(gender[id])
		elif r == Role.SOLDIER:
			soldiers[c] += 1
			soldier_might[c] += might_arr[id]
			soldier_xp[c] += xp_arr[id]
			soldier_morale[c] += morale_arr[id]
			if ranks[id] >= officer_rank:
				officers[c] += 1  # 무관 (백부장 이상)
		elif r == Role.OFFICIAL:
			officials[c] += 1  # 문관
			if not official_ids.has(c):
				official_ids[c] = []
			official_ids[c].append(id)

	var share := corvee_share(world)
	for city in world.pick_cities(city_ids):
		var i := city.id
		city.census = {"population": population[i], "adults": adults[i],
				"farm_full": farm_power[i], "farm_of_corvee": farm_of_corvee[i], "farmers": farmers[i],
				"soldiers": soldiers[i], "officers": officers[i], "officials": officials[i], "official_ids": PackedInt32Array(official_ids.get(i, [])),
				"refugees": refugees[i], "porters_out": porters[i], "corvee_men": corvee[i], "labor_full": labor_full[i],
				"soldier_might": soldier_might[i] / maxi(soldiers[i], 1), "soldier_xp": soldier_xp[i] / maxi(soldiers[i], 1), "soldier_morale": soldier_morale[i] / maxi(soldiers[i], 1)}
		apply_corvee(city, share)
		# 인원이 바뀌었으니 농지 가동률과 주거 과밀도, 인구 한계도 다시 계산
		Facilities.refresh(city)
		NaturalGrowth.update_pop_cap(city)
		Registry.refresh(world, city)  # 문관이 하는 일: 목표 장부율과 빼돌리는 세금 (2026-12-23)


# ─────────────────────────────────────────────
# 한 달 결산: 굶주림/회복 + 경험치
# ─────────────────────────────────────────────

func _apply_month_end(world: World, city_ids: PackedInt32Array) -> void:
	var store := world.store
	var rng := world.rng
	var today := world.today
	# 도시별 굶주림: 병사·문관 = 비축 식량이 바닥난 날 비율, 백성(아동·유민 포함) = 세후 식량이 모자란 정도 (Taxation)
	# (성 번호로 찾는 표. 오늘 결산하는 성 칸만 채움)
	var n := world.cities.size()
	var hunger := PackedFloat32Array(); hunger.resize(n)
	var civil_hunger := PackedFloat32Array(); civil_hunger.resize(n)
	var civil_death := PackedFloat32Array(); civil_death.resize(n)  # 백성 사망 위험: 심한 굶주림(CIVIL_DEATH_START 넘음)에서만
	var mil_hardship := PackedFloat32Array(); mil_hardship.resize(n)
	var recover := PackedInt32Array(); recover.resize(n)  # 배불리 먹는 병사의 사기가 한 달에 오르는 값 (녹봉이 후하면 빠름)
	var drill := PackedFloat32Array(); drill.resize(n)  # 병영 가동률에 따른 병사 훈련 배율
	for city in world.pick_cities(city_ids):
		var ci := city.id
		var h := clampf(float(city.starving_days) / Taxation.settle_span(world, city), 0.0, 1.0)
		hunger[ci] = h
		city.last_month_hunger = h
		Taxation.month_end(world, city, world.get_month() == 1)
		civil_hunger[ci] = city.civil_hunger
		civil_death[ci] = clampf((city.civil_hunger - GameConfig.CIVIL_DEATH_START) / (1.0 - GameConfig.CIVIL_DEATH_START), 0.0, 1.0)
		mil_hardship[ci] = city.military_hardship
		recover[ci] = Recruitment.morale_recovery(city)
		drill[ci] = Facilities.barracks_efficiency(city)
		update_security(city)
		city.starving_days = 0
		city.settled_on = world.today

	# [속도] 백성 반복문이므로 배열을 지역 변수로 꺼내 고친 뒤 마지막에 한 번에 돌려놓습니다.
	# (Packed 배열은 꺼낸 복사본에 쓰면 원본이 안 바뀌므로, 반드시 마지막에 store 에 다시 넣어야 함)
	# 고치는 열은 store 쪽을 잠깐 비워 둠: 둘이 함께 들고 있으면 처음 고칠 때 전국 배열이 통째로 복사됨.
	# 그래서 아래 반복문 안에서는 store 의 이 열들을 읽거나 store 함수를 부르면 안 됩니다.
	var people := store.people_of(city_ids)
	var alive := store.alive
	var city_of := store.city_id
	var roles := store.role
	var birth := store.birth_day
	var stamina := store.stamina
	var morale := store.morale
	var potential := store.potential
	var farming := store.farming
	var labor := store.labor
	var might := store.might
	var leadership := store.leadership
	var admin := store.admin
	var politics := store.politics
	store.stamina = PackedByteArray()
	store.morale = PackedByteArray()
	store.farming = PackedFloat32Array()
	store.labor = PackedFloat32Array()
	store.might = PackedFloat32Array()
	store.leadership = PackedFloat32Array()
	store.admin = PackedFloat32Array()
	store.politics = PackedFloat32Array()
	var experience := store.experience
	store.experience = PackedFloat32Array()
	var train_xp := GameConfig.MONTHLY_BATTLE_XP
	var train_cap := GameConfig.TRAIN_BATTLE_XP_CAP
	var to_kill := PackedInt32Array()
	var adult_days := GameConfig.ADULT_AGE * GameConfig.DAYS_PER_YEAR
	var old_days := (GameConfig.MIDDLE_END_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var xp_farming := GameConfig.MONTHLY_XP_FARMING
	var xp_labor := GameConfig.MONTHLY_XP_LABOR * corvee_share(world)
	var gender := store.gender
	var xp_might := GameConfig.MONTHLY_XP_MIGHT
	var xp_leadership := GameConfig.MONTHLY_XP_LEADERSHIP
	var xp_admin := GameConfig.MONTHLY_XP_ADMIN
	var xp_politics := GameConfig.MONTHLY_XP_POLITICS
	var fed_stamina := GameConfig.FED_STAMINA_RECOVERY
	var fed_morale := GameConfig.FED_MORALE_RECOVERY
	var start_morale := GameConfig.START_MORALE
	# 잠재력이 성장 속도도 정함 (사용자 결정 2026-12-12): 경험치 배율 = 최소 + 잠재력 × 기울기
	var growth_min := GameConfig.TALENT_GROWTH_MIN
	var growth_slope := GameConfig.TALENT_GROWTH_PER_POTENTIAL
	var caps := store.stat_caps  # 읽기만 함 (돌려놓을 필요 없음)
	var stat_count := PopulationStore.STAT_COUNT

	for id in people:
		if alive[id] == 0:
			continue
		var r := roles[id]
		var served := r == Role.SOLDIER or r == Role.OFFICIAL
		var ci := city_of[id]
		var h := hunger[ci] if served else civil_hunger[ci]
		var death_h := hunger[ci] if served else civil_death[ci]
		if r == Role.SOLDIER and mil_hardship[ci] > 0.0:
			# 비축이 모자라 군량·봉록이 불안하면 병사 사기가 떨어짐 (탈영은 MigrationSystem)
			morale[id] = maxi(morale[id] - int(GameConfig.MIL_MORALE_LOSS * mil_hardship[ci]), 0)
		if h > 0.0:
			stamina[id] = maxi(stamina[id] - int(GameConfig.STARVE_STAMINA_LOSS * h), 0)
			morale[id] = maxi(morale[id] - int(GameConfig.STARVE_MORALE_LOSS * h), 0)
			# 굶주림에 약한 사람(아동, 노인, 체력 낮은 사람)은 사망 위험 (백성은 아주 심할 때만)
			if death_h > 0.0:
				var age_days := today - birth[id]
				var vulnerable := age_days < adult_days or age_days >= old_days \
						or stamina[id] <= GameConfig.WEAK_STAMINA
				if vulnerable and rng.randf() < GameConfig.STARVE_DEATH_CHANCE * death_h:
					to_kill.append(id)
					continue
		elif not (r == Role.SOLDIER and mil_hardship[ci] > 0.0):
			if stamina[id] < 100:
				stamina[id] = mini(stamina[id] + fed_stamina, 100)
			if morale[id] < start_morale:
				morale[id] = mini(morale[id] + (recover[ci] if r == Role.SOLDIER else fed_morale), start_morale)

		# 한 달 일한 경험을 능력치에 더함 (설계서 2-A). 능력치마다의 한계(stat_caps, 2026-12-22)를 넘어서는 오르지 않음
		# [속도] 30만 명 반복이라 _grow 함수 호출 대신 같은 계산을 바로 씁니다 (min(값 + 경험치, 한계)). 한계 0 = 아직 안 나눔 → 잠재력
		var p := float(potential[id])
		var g := growth_min + p * growth_slope
		var base := id * stat_count
		if r == Role.FARMER:
			var c_farm := float(caps[base + Stat.FARMING]) if caps[base + Stat.FARMING] > 0 else p
			if farming[id] < c_farm:
				farming[id] = minf(farming[id] + xp_farming * g, c_farm)
			var c_labor := float(caps[base + Stat.LABOR]) if caps[base + Stat.LABOR] > 0 else p
			if labor[id] < c_labor and gender[id] == PopulationStore.Gender.MALE:
				labor[id] = minf(labor[id] + xp_labor * g, c_labor)  # 노역에 나간 만큼 (xp_labor 에 노역 비율을 곱해 둠)
		elif r == Role.SOLDIER:
			var k := drill[city_of[id]] * g
			if experience[id] < train_cap:  # 훈련만으로는 여기까지, 그 위는 실전에서
				experience[id] = minf(experience[id] + train_xp * drill[city_of[id]], train_cap)
			var c_might := float(caps[base + Stat.MIGHT]) if caps[base + Stat.MIGHT] > 0 else p
			if might[id] < c_might:
				might[id] = minf(might[id] + xp_might * k, c_might)
			var c_lead := float(caps[base + Stat.LEADERSHIP]) if caps[base + Stat.LEADERSHIP] > 0 else p
			if leadership[id] < c_lead:
				leadership[id] = minf(leadership[id] + xp_leadership * k, c_lead)
		elif r == Role.OFFICIAL:
			var c_admin := float(caps[base + Stat.ADMIN]) if caps[base + Stat.ADMIN] > 0 else p
			if admin[id] < c_admin:
				admin[id] = minf(admin[id] + xp_admin * g, c_admin)
			var c_pol := float(caps[base + Stat.POLITICS]) if caps[base + Stat.POLITICS] > 0 else p
			if politics[id] < c_pol:
				politics[id] = minf(politics[id] + xp_politics * g, c_pol)

	store.stamina = stamina
	store.morale = morale
	store.farming = farming
	store.labor = labor
	store.might = might
	store.leadership = leadership
	store.admin = admin
	store.politics = politics
	store.experience = experience

	for id in to_kill:
		world.cities[city_of[id]].count("starved")
		LifecycleSystem.die(world, id)


## 한 달 치안 (매달 결산): 백성 곡식 일수로 정함 (2026-12-22, CivilGranary)
static func update_security(city: CityData) -> void:
	CivilGranary.update_security(city)
