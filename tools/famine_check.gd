extends SceneTree
## 출생·사망 수치(역사 기준), 땅이 모자랄 때의 기근·유민, 식량 자동 이송과 징조 알림을 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/famine_check.gd  (약 1분, 실패 시 종료코드 1)

var failures := 0


func _init() -> void:
	_check_vital_table()
	_check_peacetime_growth()
	_check_hunger_security()
	_check_famine()
	_check_relief()
	_check_alerts()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])


func _sim(world: World) -> Simulation:
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	return sim


## 사망표·출산율이 역사 기준 안인지 (계산만)
func _check_vital_table() -> void:
	var alive := 1.0
	for age in 15:
		alive *= 1.0 - LifecycleSystem.yearly_death_chance(age)
	var infant := LifecycleSystem.yearly_death_chance(0)
	_expect("영아 사망 20~35%", infant >= 0.2 and infant <= 0.35, "%.0f%%" % (infant * 100))
	_expect("15세까지 사는 아이 40~60%", alive >= 0.4 and alive <= 0.6, "%.0f%%" % (alive * 100))
	# 15세 어른이 평균 몇 살에 죽는지 (사용자 결정 2026-12-13: 60세 안팎, 장수가 오래 활약)
	var adult_end := 15.0
	var sa := 1.0
	for age in range(15, 100):
		var qa := LifecycleSystem.yearly_death_chance(age)
		adult_end += sa * (1.0 - qa * 0.5)
		sa *= 1.0 - qa
	_expect("15세 어른의 평균 수명 55~65세", adult_end >= 55.0 and adult_end <= 65.0, "%.1f세" % adult_end)
	# 기대수명 (출생 시)
	var e0 := 0.0
	var s := 1.0
	for age in 100:
		var q := LifecycleSystem.yearly_death_chance(age)
		e0 += s * (1.0 - q * 0.5)
		s *= 1.0 - q
	_expect("출생 시 기대수명 20~35세 (영아 사망 때문)", e0 >= 20.0 and e0 <= 35.0, "%.1f세" % e0)
	var tfr := (GameConfig.BIRTH_MAX_AGE - GameConfig.BIRTH_MIN_AGE + 1) * GameConfig.BASE_YEARLY_BIRTH_RATE
	_expect("평생 결혼해 있던 여성의 출산 5~7명", tfr >= 5.0 and tfr <= 7.0, "%.1f명 (치안 50 기준)" % tfr)


## 평시 시험장 10년: 출생·사망만으로 1년에 0.5~2% 늘어남
func _check_peacetime_growth() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var start := _total_pop(world)
	var births := 0
	var deaths := 0
	for y in 10:
		sim.step_days(GameConfig.DAYS_PER_YEAR)
		for c in world.cities:
			births += c.last_year.births
			deaths += c.last_year.deaths
	var end := _total_pop(world)
	var rate := pow(float(end) / start, 0.1) - 1.0
	_expect("평시 인구 증가 1년 1.2~2% (사용자 결정 2026-12-21: 약 1.5%)", rate >= 0.012 and rate <= 0.02,
		"%d → %d명, 1년 %.2f%% (10년 출생 %d, 사망 %d)" % [start, end, rate * 100, births, deaths])
	var cbr := births / 10.0 / ((start + end) / 2.0) * 1000.0
	var cdr := deaths / 10.0 / ((start + end) / 2.0) * 1000.0
	_expect("조출생률 35~55‰, 조사망률 25~45‰ (전근대 수준)", cbr >= 35 and cbr <= 55 and cdr >= 25 and cdr <= 45,
		"출생 %.0f‰, 사망 %.0f‰" % [cbr, cdr])


## 진류 세율을 먹고살 세율보다 15%p 높이면: 비축은 쌓이고 병사는 안 굶지만,
## 백성은 덜 먹어 치안·일손이 떨어지고 떠나는 사람이 늘어남 (갑자기 많이 죽지는 않음)
func _check_famine() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var calm := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var city := world.cities[0]
	var pop: int = city.census.population
	PopulationPolicy.set_tax(city, city.subsistence_tax + 0.15)
	var food_before := city.food
	_sim(world).step_days(GameConfig.DAYS_PER_MONTH * 6)
	_sim(calm).step_days(GameConfig.DAYS_PER_MONTH * 6)
	var c := city.this_year
	var c0 := calm.cities[0].this_year
	_expect("세금이 무거우면 백성 살림이 모자람", city.civil_hunger > 0.0,
		"세율 %d%% (먹고살 %d%%), 살림 %d%%, 굶주림 %.2f" % [roundi(city.tax_rate * 100), roundi(city.subsistence_tax * 100), roundi(city.civil_food_ratio * 100), city.civil_hunger])
	_expect("치안·일손이 떨어짐", city.security < calm.cities[0].security and city.work_factor < 1.0,
		"치안 %d vs 평시 %d, 일손 %d%%" % [roundi(city.security), roundi(calm.cities[0].security), roundi(city.work_factor * 100)])
	_expect("떠나는 백성이 늘어남", c.fled > c0.fled, "떠남 %d vs 평시 %d" % [c.fled, c0.fled])
	_expect("굶어 죽는 사람은 적음 (인구의 1% 미만)", c.starved < pop * 0.01, "6개월 %d명 / %d명" % [c.starved, pop])
	_expect("비축은 쌓이고 병사는 안 굶음", city.food >= food_before and city.last_month_hunger == 0.0,
		"군창 %d → %d" % [int(food_before), int(city.food)])
	_expect("살림이 빠듯한 성엔 유민이 정착하지 않음", c.settled <= c0.settled, "정착 %d vs 평시 %d" % [c.settled, c0.settled])


## 전국 지도: 플레이어 성 식량이 바닥나면 같은 세력 성이 보내 줌 (길에서 10% 줄어듦), 포위된 성은 못 받음
func _check_relief() -> void:
	var world := World.create_new(190)
	EconomySystem.take_census(world)
	var ids := Realms.cities_of(world, world.player_realm)
	if ids.size() < 2:
		_expect("플레이어 세력에 성 2개 이상", false, "%d개" % ids.size())
		return
	var needy := world.cities[ids[0]]
	var donor := world.cities[ids[1]]
	needy.food = 0.0
	donor.food = FoodRelief.daily_need(donor) * GameConfig.RELIEF_DONOR_DAYS + FoodRelief.daily_need(needy) * 200.0
	var before := donor.food
	FoodRelief.monthly(world)
	var days := needy.food_reserve_days()
	var lost := before - donor.food - needy.food
	_expect("식량이 바닥난 성에 같은 세력 성이 보냄", days >= GameConfig.RELIEF_TARGET_DAYS * 0.99,
		"%s 0 → %d일분 (%s 에서 %d 보냄, 길에서 %d 줄어듦)" % [needy.name, int(days), donor.name, int(before - donor.food), int(lost)])
	_expect("이송 알림이 뜸", _has_report(world, "식량") , str(world.war.reports.slice(0, 2).map(func(r: Dictionary) -> String: return r.text)))
	_expect("보낸 성은 RELIEF_DONOR_DAYS 일분 이상 남김", donor.food_reserve_days() >= GameConfig.RELIEF_DONOR_DAYS * 0.99,
		"%d일분" % int(donor.food_reserve_days()))
	# 다른 세력 성은 받지 못함
	var other := -1
	for c in world.cities:
		if c.realm != world.player_realm and c.realm != RealmData.NONE and Realms.cities_of(world, c.realm).size() == 1:
			other = c.id
	if other >= 0:
		world.cities[other].food = 0.0
		FoodRelief.monthly(world)
		_expect("성이 하나뿐인 세력은 받을 곳이 없음", world.cities[other].food == 0.0, world.cities[other].name)


## 징조 알림: 땅이 빠듯함, 식량이 줄고 있음, 같은 알림은 90일에 한 번
func _check_alerts() -> void:
	var world := World.create_new(190)
	EconomySystem.take_census(world)
	var city := world.cities[Realms.cities_of(world, world.player_realm)[0]]
	city.pop_cap = int(city.census.population / 0.97)
	city.daily.food_in = 10.0
	city.daily.food_out = 100.0
	city.food = 100.0 * 50
	var serial := world.war.report_serial
	FoodRelief._alerts(world, [])
	_expect("땅이 빠듯함 알림", _has_report(world, "땅이 빠듯"), "새 알림 %d건" % (world.war.report_serial - serial))
	_expect("식량이 줄고 있음 알림", _has_report(world, "줄고 있"), "")
	serial = world.war.report_serial
	world.today += 30
	FoodRelief._alerts(world, [])
	_expect("같은 알림은 바로 다시 안 뜸", world.war.report_serial == serial, "새 알림 %d건" % (world.war.report_serial - serial))
	city.civil_food_ratio = 0.85
	city.civil_hunger = 0.3
	FoodRelief._alerts(world, [])
	_expect("기근 알림", _has_report(world, "기근"), "")


func _has_report(world: World, word: String) -> bool:
	for r in world.war.reports:
		if str(r.text).contains(word):
			return true
	return false


func _total_pop(world: World) -> int:
	var n := 0
	for c in world.cities:
		n += c.census.population
	return n


## 굶주림 치안 저하는 일시적: 굶주림이 풀리면 1년 안에 거의 돌아옴 (사용자 결정 2026-12-21)
func _check_hunger_security() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var city := world.cities[0]
	city.base_security = 70.0
	city.security = 70.0
	city.civil_hunger = 1.0
	for m in 4:
		EconomySystem.update_security(city)
	var low := city.security
	city.civil_hunger = 0.0
	for m in 12:
		EconomySystem.update_security(city)
	_expect("굶주림으로 떨어진 치안이 1년 안에 돌아옴", low <= 70.0 - 3.0 * GameConfig.STARVE_SECURITY_LOSS and city.security >= 69.0,
		"4달 굶주림 %.0f → 1년 뒤 %.1f" % [low, city.security])
	city.security = 30.0  # 함락 등 다른 까닭의 저하는 천천히
	city.hunger_security_loss = 0.0
	for m in 12:
		EconomySystem.update_security(city)
	_expect("다른 까닭(함락 등)으로 떨어진 치안은 더 천천히", city.security < 69.0 and city.security > 40.0, "30 → 1년 뒤 %.1f" % city.security)
