extends SceneTree
## 성마다 세율·유민 받기와 성 비축(세금으로 걷은 식량·금)을 화면 없이 점검하는 도구입니다. 시험장(3개 성)을 씁니다.
## 실행: godot --headless --path . --script res://tools/policy_check.gd  (약 1분, 실패 시 종료코드 1)

var failures := 0


func _init() -> void:
	_check_start_rates()
	_check_refuse_refugees()
	_check_refugee_security()
	_check_low_tax()
	_check_stockpile_empty()
	_check_ai()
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


func _arrivals(world: World, city_id: int) -> int:
	var c := world.cities[city_id]
	return c.this_year.arrived + c.last_year.arrived


## 시작 세율 = 성마다 "백성이 딱 먹고살 만큼" → 성마다 다르고, 첫 달 백성 살림은 100% 안팎
func _check_start_rates() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var rates := {}
	for c in world.cities:
		rates[roundi(c.tax_rate * 100)] = true
	_expect("성마다 시작 세율이 다름", rates.size() >= 2,
		", ".join(world.cities.map(func(c: CityData) -> String: return "%s %d%%" % [c.name, roundi(c.tax_rate * 100)])))
	_sim(world).step_days(GameConfig.DAYS_PER_MONTH)
	var ok := true
	var text := ""
	for c in world.cities:
		ok = ok and c.civil_food_ratio >= 0.95 and c.civil_hunger <= 0.1
		text += "%s 살림 %d%% " % [c.name, roundi(c.civil_food_ratio * 100)]
	_expect("시작 세율이면 백성이 먹고살 만함", ok, text)


## 유민을 받지 않는 성으로는 유민이 오지 않음 (진류 세금을 아주 무겁게 하고 비축을 비워 봄)
func _check_refuse_refugees() -> void:
	var results := []
	for refuse in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var sim := _sim(world)
		PopulationPolicy.set_tax(world.cities[0], GameConfig.TAX_MAX)
		world.cities[0].food = 0.0
		world.cities[0].gold = 0.0
		if refuse:
			world.cities[1].policy["accept_refugees"] = false
			world.cities[2].policy["accept_refugees"] = false
		sim.step_days(GameConfig.DAYS_PER_MONTH * 8)
		results.append(_arrivals(world, 1) + _arrivals(world, 2))
	_expect("유민을 받지 않으면 오지 않음", results[0] > 0 and results[1] == 0,
		"이웃 성 도착: 받을 때 %d명, 안 받을 때 %d명" % [results[0], results[1]])


## 유민을 받으면 치안이 조금 더 천천히 회복됨
func _check_refugee_security() -> void:
	var sec := []
	for accept in [true, false]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var city := world.cities[0]
		city.policy["accept_refugees"] = accept
		city.security = 30.0
		_sim(world).step_days(GameConfig.DAYS_PER_MONTH * 3)
		sec.append(city.security)
	_expect("유민을 받으면 치안 회복이 조금 느림", sec[0] < sec[1] and sec[0] > 30.0,
		"30 → 받을 때 %.1f, 안 받을 때 %.1f" % [sec[0], sec[1]])


## 세율을 먹고살 세율보다 10%p 낮추면: 비축 수입은 줄지만 출생·상업 발달·유민 매력이 늘고 덜 떠남
func _check_low_tax() -> void:
	var out := []
	for low in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var city := world.cities[0]
		if low:
			PopulationPolicy.set_tax(city, city.subsistence_tax - 0.1)
		var sim := _sim(world)
		sim.step_days(2)
		var gold_in: float = city.daily.gold_in
		var food_in: float = city.daily.food_in
		sim.step_days(GameConfig.DAYS_PER_YEAR - 3)
		out.append({"gold_in": gold_in, "food_in": food_in, "births": city.this_year.births, "dev": city.commerce_dev,
			"attract": MigrationSystem.attractiveness(city), "flight": Taxation.flight_factor(city), "tax": city.tax_rate})
	var a: Dictionary = out[0]
	var b: Dictionary = out[1]
	_expect("세금을 낮추면 비축에 들어오는 식량·금이 줄어듦", b.food_in < a.food_in and b.gold_in < a.gold_in,
		"세율 %d%% → %d%%, 하루 식량 %.0f → %.0f, 금 %.0f → %.0f" % [roundi(a.tax * 100), roundi(b.tax * 100), a.food_in, b.food_in, a.gold_in, b.gold_in])
	_expect("세금을 낮추면 아이가 더 태어남", b.births > a.births, "1년 출생 %d → %d명" % [a.births, b.births])
	_expect("세금을 낮추면 상업이 발달", b.dev > a.dev and b.dev > 1.05, "상업 발달 %d%% → %d%%" % [roundi(a.dev * 100), roundi(b.dev * 100)])
	_expect("세금을 낮추면 유민이 더 오고 덜 떠남", b.attract > a.attract and b.flight < a.flight,
		"매력도 %.0f → %.0f, 떠날 배율 %.2f → %.2f" % [a.attract, b.attract, a.flight, b.flight])


## 비축(식량·금)이 바닥나면 병사 사기가 떨어지고 탈영(유민이 되어 떠남)이 늘어남
func _check_stockpile_empty() -> void:
	var out := []
	for empty in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var city := world.cities[0]
		RoleAllocator.set_target(world, 0, "soldier", 0.2)
		var sim := _sim(world)
		sim.step_days(GameConfig.DAYS_PER_MONTH)
		if empty:
			PopulationPolicy.set_tax(city, GameConfig.TAX_MIN)
			city.food = 0.0
			city.gold = 0.0
		sim.step_days(GameConfig.DAYS_PER_MONTH * 3)
		var morale := 0.0
		var n := 0
		var p: PopulationStore = world.store
		for i in p.size():
			if p.alive[i] == 1 and p.city_id[i] == 0 and p.role[i] == PopulationStore.Role.SOLDIER:
				morale += p.morale[i]
				n += 1
		out.append({"hard": city.military_hardship, "morale": morale / maxf(n, 1), "fled": city.this_year.fled})
	var a: Dictionary = out[0]
	var b: Dictionary = out[1]
	_expect("비축이 바닥나면 병사의 어려움이 생김", b.hard > 0.3 and a.hard == 0.0, "%.2f vs 평시 %.2f" % [b.hard, a.hard])
	_expect("병사 사기가 떨어짐", b.morale < a.morale - 5.0, "평균 사기 %.0f vs 평시 %.0f" % [b.morale, a.morale])
	_expect("탈영으로 떠나는 사람이 늘어남", b.fled > a.fled, "떠남 %d vs 평시 %d" % [b.fled, a.fled])


## AI: 땅이 빠듯하면 유민을 막고, 백성이 굶으면 세금을 내리고, 비축이 모자라면 올림
func _check_ai() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var city := world.cities[0]
	var t0 := city.tax_rate
	city.pop_cap = int(city.census.population / 0.97)
	city.civil_hunger = 0.3
	PopulationPolicy.plan_ai(world, city)
	_expect("AI: 땅이 빠듯하면 유민을 막음", not PopulationPolicy.accepts_refugees(city), str(city.policy))
	_expect("AI: 백성이 굶으면 세금을 내림", city.tax_rate < t0, "%d%% → %d%%" % [roundi(t0 * 100), roundi(city.tax_rate * 100)])
	city.pop_cap = city.census.population * 2
	city.civil_hunger = 0.0
	city.gold = 0.0
	var t1 := city.tax_rate
	PopulationPolicy.plan_ai(world, city)
	_expect("AI: 금이 모자라면 세금을 올림, 땅이 남으면 유민을 받음", city.tax_rate > t1 and PopulationPolicy.accepts_refugees(city),
		"%d%% → %d%%, %s" % [roundi(t1 * 100), roundi(city.tax_rate * 100), str(city.policy)])
