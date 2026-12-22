class_name EconomySystem
extends SimSystem
## 식량·군수물자·금의 생산과 소비를 처리합니다. (설계서 3장 내정 및 자원)
##
## [매달 1일] 인구 조사 + 한 달 결산
##   1. 지난달 굶주림 효과 적용 (체력·사기·치안 하락, 약한 사람 사망) 또는 배부른 달 회복
##      굶주림 = 군창이 빈 날 비율. 백성은 여기에 기근(인구가 땅의 한계를 넘은 몫)도 겪음
##   2. 직업별 경험치 누적 (백성 → 농업·노역, 병사 → 무력·통솔, 문관 → 행정·모사)
##   3. 도시별 "직업별 실력 합계"를 다시 계산해서 census 에 저장
##   (9만 명을 훑는 무거운 작업이라 한 달에 한 번만 합니다)
##
## [매일] census 의 합계로 생산·세금·소비 계산 (가벼움, Taxation.daily)
##   - 백성이 거둔 식량·금에서 세율만큼 성 비축으로. 비축에서 병사·문관이 먹고 봉록을 받음
##   - 백성은 세후 몫으로 먹고 삶 (사용자 결정 2026-12-13)
## 직업은 백성·병사·문관뿐 (사용자 결정 2026-12-12). 백성 한 사람이 농사·장사·노역을 나눠 합니다:
##   - 노역: 남자 CORVEE_MIN_AGE~MAX 세가 그달 CORVEE_SHARE_BY_MONTH 만큼 노역 → labor_power (공사), 그만큼 농사는 덜 함
##   - 장사: 성인 백성 모두 COMMONER_COMMERCE_SHARE 만큼 → commerce_power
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


func on_month_start(world: World) -> void:
	_apply_month_end(world)
	# 사망·성인 발현으로 직업 인원이 목표에서 꽤 벗어난 도시만 다시 맞춤 (매번 하면 느림)
	for city in world.cities:
		if RoleAllocator.needs_rebalance(city):
			RoleAllocator.rebalance_city(world, city.id)
	take_census(world)
	# 학당: 교화도가 목표치 쪽으로 한 달 치만큼 움직임
	for city in world.cities:
		Facilities.drift_education(city)


func on_day(world: World) -> void:
	for city in world.cities:
		_daily_city(city)


# ─────────────────────────────────────────────
# 매일 생산·소비
# ─────────────────────────────────────────────

func _daily_city(city: CityData) -> void:
	Taxation.daily(city)  # 세금 → 성 비축, 병사·문관 식량·봉록, 백성은 세후 몫으로 (사용자 결정 2026-12-13)


## 문관(장교)이 세금을 더 잘 걷음: 문관 행정력 합 ÷ 성인 수 가 OFFICIAL_ADMIN_FULL 이면 +OFFICIAL_TAX_BONUS_MAX
static func official_tax_factor(city: CityData) -> float:
	var per_adult: float = city.census.get("official_admin", 0.0) / maxf(city.census.adults, 1.0)
	return 1.0 + GameConfig.OFFICIAL_TAX_BONUS_MAX * minf(per_adult / GameConfig.OFFICIAL_ADMIN_FULL, 1.0)


## 이번 달 노역 비율 (1~12월)
static func corvee_share(world: World) -> float:
	var month := clampi(world.get_month(), 1, 12)
	return float(GameConfig.CORVEE_SHARE_BY_MONTH[month - 1])


# ─────────────────────────────────────────────
# 월간 인구 조사
# ─────────────────────────────────────────────

## 도시별 직업 인원과 실력 합계를 다시 셉니다. (적응 기간 중인 사람은 효율 절반)
## [속도] 9만 명을 훑는 반복문이라, 배열을 지역 변수로 꺼내 쓰고 함수 호출을 줄였습니다.
static func take_census(world: World) -> void:
	var store := world.store
	var today := world.today
	var n_cities := world.cities.size()
	var population := PackedInt32Array(); population.resize(n_cities)
	var adults := PackedInt32Array(); adults.resize(n_cities)
	var soldiers := PackedInt32Array(); soldiers.resize(n_cities)
	var officers := PackedInt32Array(); officers.resize(n_cities)
	var officials := PackedInt32Array(); officials.resize(n_cities)
	var official_admin := PackedFloat64Array(); official_admin.resize(n_cities)
	var refugees := PackedInt32Array(); refugees.resize(n_cities)
	var farmers := PackedInt32Array(); farmers.resize(n_cities)
	var corvee := PackedFloat64Array(); corvee.resize(n_cities)
	var labor_power := PackedFloat64Array(); labor_power.resize(n_cities)
	# 병사 훈련도(평균 무력)·사기 합계 (화면 표시용)
	var soldier_might := PackedFloat64Array(); soldier_might.resize(n_cities)
	var soldier_morale := PackedFloat64Array(); soldier_morale.resize(n_cities)
	var might_arr := store.might
	var morale_arr := store.morale
	var ranks := store.rank
	var labor := store.labor
	var birth := store.birth_day
	var farm_power := PackedFloat64Array(); farm_power.resize(n_cities)
	var commerce_power := PackedFloat64Array(); commerce_power.resize(n_cities)
	var admin := store.admin

	var alive := store.alive
	var city_of := store.city_id
	var roles := store.role
	var since := store.role_since
	var gender := store.gender
	var farming := store.farming
	var male_farm := GameConfig.MALE_FARMING_FACTOR
	var female_farm := GameConfig.FEMALE_FARMING_FACTOR
	var com_share := GameConfig.COMMONER_COMMERCE_SHARE
	var male_com := GameConfig.MALE_COMMERCE_FACTOR * com_share
	var female_com := GameConfig.FEMALE_COMMERCE_FACTOR * com_share
	var adapt_days := GameConfig.ROLE_ADAPT_DAYS
	var share := corvee_share(world)
	# 노역 나이: 생일이 이 두 날짜 사이인 남자
	var corvee_young := today - GameConfig.CORVEE_MIN_AGE * GameConfig.DAYS_PER_YEAR
	var corvee_old := today - (GameConfig.CORVEE_MAX_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var officer_rank := PopulationStore.Rank.CENTURION

	var army := store.army_id
	for id in store.size():
		if alive[id] == 0 or army[id] >= 0:
			continue  # 죽은 사람, 출정 중인 군대(군량을 따로 먹음)는 도시 인구 조사에서 뺌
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
			commerce_power[c] += (male_com if is_male else female_com) * eff
			var farm_part := 1.0
			var b := birth[id]
			if is_male and b <= corvee_young and b > corvee_old:
				# 그달 노역 비율만큼 공사판에 나가고, 그만큼 농사는 덜 함
				farm_part = 1.0 - share
				corvee[c] += share
				var age := (today - b) / GameConfig.DAYS_PER_YEAR
				labor_power[c] += labor[id] * StatModifiers.physical_age_factor(age) \
						* StatModifiers.physical_gender_factor(gender[id]) * share
			farm_power[c] += farming[id] * (male_farm if is_male else female_farm) * eff * farm_part
		elif r == Role.SOLDIER:
			soldiers[c] += 1
			soldier_might[c] += might_arr[id]
			soldier_morale[c] += morale_arr[id]
			if ranks[id] >= officer_rank:
				officers[c] += 1  # 무관 (백부장 이상)
		elif r == Role.OFFICIAL:
			officials[c] += 1  # 문관
			official_admin[c] += admin[id] * eff

	for i in n_cities:
		world.cities[i].census = {"population": population[i], "adults": adults[i],
				"farm_power": farm_power[i], "commerce_power": commerce_power[i] * world.cities[i].commerce_dev, "farmers": farmers[i],
				"soldiers": soldiers[i], "officers": officers[i], "officials": officials[i], "official_admin": official_admin[i],
				"refugees": refugees[i], "corvee": int(corvee[i]), "labor_power": labor_power[i],
				"soldier_might": soldier_might[i] / maxi(soldiers[i], 1), "soldier_morale": soldier_morale[i] / maxi(soldiers[i], 1)}
		# 인원이 바뀌었으니 농지 가동률과 주거 과밀도, 인구 한계도 다시 계산
		Facilities.refresh(world.cities[i])
		NaturalGrowth.update_pop_cap(world.cities[i])


# ─────────────────────────────────────────────
# 한 달 결산: 굶주림/회복 + 경험치
# ─────────────────────────────────────────────

func _apply_month_end(world: World) -> void:
	var store := world.store
	var rng := world.rng
	var today := world.today
	# 도시별 굶주림: 병사·문관 = 비축 식량이 바닥난 날 비율, 백성(아동·유민 포함) = 세후 식량이 모자란 정도 (Taxation)
	var hunger := PackedFloat32Array()
	var civil_hunger := PackedFloat32Array()
	var civil_death := PackedFloat32Array()  # 백성 사망 위험: 심한 굶주림(CIVIL_DEATH_START 넘음)에서만
	var mil_hardship := PackedFloat32Array()
	for city in world.cities:
		var h := clampf(float(city.starving_days) / GameConfig.DAYS_PER_MONTH, 0.0, 1.0)
		hunger.append(h)
		city.last_month_hunger = h
		Taxation.month_end(city, world.get_month() == 1)
		civil_hunger.append(city.civil_hunger)
		civil_death.append(clampf((city.civil_hunger - GameConfig.CIVIL_DEATH_START) / (1.0 - GameConfig.CIVIL_DEATH_START), 0.0, 1.0))
		mil_hardship.append(city.military_hardship)
		update_security(city)
		city.starving_days = 0

	# [속도] 9만 명 반복문이므로 배열을 지역 변수로 꺼내 고친 뒤 마지막에 한 번에 돌려놓습니다.
	# (Packed 배열은 꺼낸 복사본에 쓰면 원본이 안 바뀌므로, 반드시 마지막에 store 에 다시 넣어야 함)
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
	var to_kill := PackedInt32Array()
	# 병영 가동률에 따른 도시별 병사 훈련 배율
	var drill := PackedFloat32Array()
	for city in world.cities:
		drill.append(Facilities.barracks_efficiency(city))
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

	for id in store.size():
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
				morale[id] = mini(morale[id] + fed_morale, start_morale)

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

	for id in to_kill:
		world.cities[city_of[id]].count("starved")
		LifecycleSystem.die(world, id)


## 한 달 치안 변화 (매달 결산): 굶으면 떨어지고(그 몫은 따로 기억), 배부르면 굶주림 몫은 빨리, 나머지는 천천히 회복
static func update_security(city: CityData) -> void:
	if city.civil_hunger > 0.0:
		# 백성이 덜 먹으면 치안이 떨어짐. 굶주림 탓으로 떨어진 몫은 따로 기억 (일시적, 사용자 결정 2026-12-21)
		var before := city.security
		city.security = maxf(city.security - GameConfig.STARVE_SECURITY_LOSS * city.civil_hunger, 0.0)
		city.hunger_security_loss += before - city.security
	elif city.security < city.base_security:
		# 굶주림이 풀리면 굶주림 탓으로 떨어진 몫을 빨리 되돌림 (1년 안에 거의 다)
		if city.hunger_security_loss > 0.0:
			var back := maxf(city.hunger_security_loss * GameConfig.HUNGER_SECURITY_RETURN_SHARE, minf(1.0, city.hunger_security_loss))
			city.hunger_security_loss -= back
			city.security = minf(city.security + back, city.base_security)
		# 나머지(함락 등)는 평소 수준까지 회복 (유민을 받으면 조금 느림). 많이 떨어졌을수록 빨리 (전란 뒤 질서 회복)
		var gain := GameConfig.FED_SECURITY_RECOVERY + (city.base_security - city.security) * GameConfig.SECURITY_RECOVERY_GAP_SHARE
		city.security = minf(city.security + gain * PopulationPolicy.security_recovery_factor(city), city.base_security)
	if city.security >= city.base_security:
		city.hunger_security_loss = 0.0
