class_name EconomySystem
extends SimSystem
## 식량·군수물자·금의 생산과 소비를 처리합니다. (설계서 3장 내정 및 자원)
##
## [매달 1일] 인구 조사 + 한 달 결산
##   1. 지난달 굶주림 효과 적용 (체력·사기·치안 하락, 약한 사람 사망) 또는 배부른 달 회복
##   2. 직업별 경험치 누적 (농민 → 농업, 역부 → 역부, 병사 → 무력·통솔, 상인 → 행정·모사)
##   3. 도시별 "직업별 실력 합계"를 다시 계산해서 census 에 저장
##   (9만 명을 훑는 무거운 작업이라 한 달에 한 번만 합니다)
##
## [매일] census 의 합계로 생산·소비 계산 (가벼움)
##   - 식량: 농민 농업력 × 상수 × 농지 효율 만큼 생산, 전 인구가 1인당 1씩 소비
##   - 군수물자·금: 상인·장인이 생산(군수물자는 공방 효율을 곱함), 성인 세금, 병사 급여 지출
##   (농지·공방 효율은 Facilities 가 지도 위 건물 칸 수로 계산)
##   - 식량이 바닥나면 그날을 "굶은 날"로 셈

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
	var c := city.census
	var security_rate := clampf(city.security / 100.0, 0.0, 1.0)
	var d := city.daily
	d.food_in = c.farm_power * GameConfig.FOOD_PER_FARMING_POINT * Facilities.farm_efficiency(city)
	d.food_out = c.population * GameConfig.FOOD_PER_PERSON_PER_DAY + city.horses * GameConfig.HORSE_FOOD_PER_DAY  # 말도 먹음
	d.goods_in = c.artisan_power * GameConfig.GOODS_PER_ARTISAN * Facilities.workshop_efficiency(city)
	var f := city.facilities
	d.goods_in += f.dock_tiles * GameConfig.DOCK_GOODS_PER_DAY  # 나루터 교역
	d.gold_in = c.artisan_power * GameConfig.GOLD_PER_ARTISAN \
			+ c.adults * GameConfig.TAX_PER_ADULT * security_rate * Facilities.market_efficiency(city) \
			+ f.dock_tiles * GameConfig.DOCK_GOLD_PER_DAY
	d.gold_out = c.soldiers * GameConfig.SOLDIER_PAY_PER_DAY

	city.food += d.food_in - d.food_out
	if city.food < 0.0:
		city.food = 0.0
		city.starving_days += 1
	# 군창·집 저장 한도를 넘는 식량은 조금씩 썩음
	d.food_spoiled = 0.0
	if city.food > f.food_capacity:
		d.food_spoiled = (city.food - f.food_capacity) * GameConfig.FOOD_SPOIL_RATE_PER_DAY
		city.food -= d.food_spoiled
	city.goods += d.goods_in
	city.gold = maxf(city.gold + d.gold_in - d.gold_out, 0.0)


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
	var laborers := PackedInt32Array(); laborers.resize(n_cities)
	var artisans := PackedInt32Array(); artisans.resize(n_cities)
	var refugees := PackedInt32Array(); refugees.resize(n_cities)
	var farmers := PackedInt32Array(); farmers.resize(n_cities)
	var labor_power := PackedFloat64Array(); labor_power.resize(n_cities)
	# 병사 훈련도(평균 무력)·사기 합계 (화면 표시용)
	var soldier_might := PackedFloat64Array(); soldier_might.resize(n_cities)
	var soldier_morale := PackedFloat64Array(); soldier_morale.resize(n_cities)
	var geared := PackedInt32Array(); geared.resize(n_cities)
	var gear_arr := store.gear_until
	var might_arr := store.might
	var morale_arr := store.morale
	var labor := store.labor
	var birth := store.birth_day
	var farm_power := PackedFloat64Array(); farm_power.resize(n_cities)
	var artisan_power := PackedFloat64Array(); artisan_power.resize(n_cities)
	# 도시별 공방 책임자 = 상인·장인 중 행정력 최고인 사람 (화면 표시용)
	var manager := PackedInt32Array(); manager.resize(n_cities); manager.fill(PopulationStore.NO_ID)
	var manager_admin := PackedFloat32Array(); manager_admin.resize(n_cities); manager_admin.fill(-1.0)
	var admin := store.admin

	var alive := store.alive
	var city_of := store.city_id
	var roles := store.role
	var since := store.role_since
	var gender := store.gender
	var farming := store.farming
	var male_farm := GameConfig.MALE_FARMING_FACTOR
	var female_farm := GameConfig.FEMALE_FARMING_FACTOR
	var male_com := GameConfig.MALE_COMMERCE_FACTOR
	var female_com := GameConfig.FEMALE_COMMERCE_FACTOR
	var adapt_days := GameConfig.ROLE_ADAPT_DAYS

	var army := store.army_id
	for id in store.size():
		if alive[id] == 0 or army[id] >= 0:
			continue  # 죽은 사람, 출정 중인 군대(군량을 따로 먹음)는 도시 인구 조사에서 뺌
		var c := city_of[id]
		population[c] += 1
		var r := roles[id]
		if r == Role.REFUGEE:
			refugees[c] += 1
			continue
		if r == Role.CHILD:
			continue
		adults[c] += 1
		var eff := ADAPTING_EFF if today - since[id] < adapt_days else 1.0
		var is_male := gender[id] == PopulationStore.Gender.MALE
		if r == Role.FARMER:
			farmers[c] += 1
			farm_power[c] += farming[id] * (male_farm if is_male else female_farm) * eff
		elif r == Role.ARTISAN:
			artisan_power[c] += (male_com if is_male else female_com) * eff
			artisans[c] += 1
			if admin[id] > manager_admin[c]:
				manager_admin[c] = admin[id]
				manager[c] = id
		elif r == Role.SOLDIER:
			soldiers[c] += 1
			soldier_might[c] += might_arr[id]
			soldier_morale[c] += morale_arr[id]
			if gear_arr[id] >= today:
				geared[c] += 1
		elif r == Role.LABORER:
			laborers[c] += 1
			# 역부 작업력 = 역부 능력 × 나이 배율 × 성별 배율 × 적응 효율 (공사 진행에 씀)
			var age := (today - birth[id]) / GameConfig.DAYS_PER_YEAR
			labor_power[c] += labor[id] * StatModifiers.physical_age_factor(age) \
					* StatModifiers.physical_gender_factor(gender[id]) * eff

	for i in n_cities:
		world.cities[i].census = {"population": population[i], "adults": adults[i],
				"farm_power": farm_power[i], "artisan_power": artisan_power[i], "farmers": farmers[i],
				"soldiers": soldiers[i], "laborers": laborers[i], "artisans": artisans[i], "refugees": refugees[i],
				"labor_power": labor_power[i], "workshop_manager": manager[i],
				"soldier_might": soldier_might[i] / maxi(soldiers[i], 1), "soldier_morale": soldier_morale[i] / maxi(soldiers[i], 1),
				"soldiers_geared": geared[i]}
		# 인원이 바뀌었으니 농지·공방 가동률과 주거 과밀도도 다시 계산
		Facilities.refresh(world.cities[i])


# ─────────────────────────────────────────────
# 한 달 결산: 굶주림/회복 + 경험치
# ─────────────────────────────────────────────

func _apply_month_end(world: World) -> void:
	var store := world.store
	var rng := world.rng
	var today := world.today
	# 도시별 "지난달 굶은 날 비율" (0 = 배부름, 1 = 한 달 내내 굶음)
	var hunger := PackedFloat32Array()
	for city in world.cities:
		var h := clampf(float(city.starving_days) / GameConfig.DAYS_PER_MONTH, 0.0, 1.0)
		hunger.append(h)
		city.last_month_hunger = h
		if h > 0.0:
			city.security = maxf(city.security - GameConfig.STARVE_SECURITY_LOSS * h, 0.0)
		elif city.security < city.base_security:
			# 배불리 먹으면 치안이 평소 수준까지 천천히 회복
			city.security = minf(city.security + GameConfig.FED_SECURITY_RECOVERY, city.base_security)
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
	var xp_labor := GameConfig.MONTHLY_XP_LABOR
	var xp_might := GameConfig.MONTHLY_XP_MIGHT
	var xp_leadership := GameConfig.MONTHLY_XP_LEADERSHIP
	var xp_admin := GameConfig.MONTHLY_XP_ADMIN
	var xp_politics := GameConfig.MONTHLY_XP_POLITICS
	var fed_stamina := GameConfig.FED_STAMINA_RECOVERY
	var fed_morale := GameConfig.FED_MORALE_RECOVERY
	var start_morale := GameConfig.START_MORALE

	for id in store.size():
		if alive[id] == 0:
			continue
		var h := hunger[city_of[id]]
		if h > 0.0:
			stamina[id] = maxi(stamina[id] - int(GameConfig.STARVE_STAMINA_LOSS * h), 0)
			morale[id] = maxi(morale[id] - int(GameConfig.STARVE_MORALE_LOSS * h), 0)
			# 굶주림에 약한 사람(아동, 노인, 체력 낮은 사람)은 사망 위험
			var age_days := today - birth[id]
			var vulnerable := age_days < adult_days or age_days >= old_days \
					or stamina[id] <= GameConfig.WEAK_STAMINA
			if vulnerable and rng.randf() < GameConfig.STARVE_DEATH_CHANCE * h:
				to_kill.append(id)
				continue
		else:
			if stamina[id] < 100:
				stamina[id] = mini(stamina[id] + fed_stamina, 100)
			if morale[id] < start_morale:
				morale[id] = mini(morale[id] + fed_morale, start_morale)

		# 한 달 일한 경험을 능력치에 더함 (설계서 2-A). 잠재력을 넘어서는 오르지 않음
		# [속도] 30만 명 반복이라 _grow 함수 호출 대신 같은 계산을 바로 씁니다 (min(값 + 경험치, 잠재력))
		var cap := float(potential[id])
		var r := roles[id]
		if r == Role.FARMER:
			if farming[id] < cap:
				farming[id] = minf(farming[id] + xp_farming, cap)
		elif r == Role.LABORER:
			if labor[id] < cap:
				labor[id] = minf(labor[id] + xp_labor, cap)
		elif r == Role.SOLDIER:
			var k := drill[city_of[id]]
			if might[id] < cap:
				might[id] = minf(might[id] + xp_might * k, cap)
			if leadership[id] < cap:
				leadership[id] = minf(leadership[id] + xp_leadership * k, cap)
		elif r == Role.ARTISAN:
			if admin[id] < cap:
				admin[id] = minf(admin[id] + xp_admin, cap)
			if politics[id] < cap:
				politics[id] = minf(politics[id] + xp_politics, cap)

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
