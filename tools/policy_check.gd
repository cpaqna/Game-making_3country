extends SceneTree
## 성마다 인구 정책(유민 받기·출산 장려·세금 경감)을 화면 없이 점검하는 도구입니다. 시험장(3개 성)을 씁니다.
## 실행: godot --headless --path . --script res://tools/policy_check.gd  (실패 시 종료코드 1)

var failures := 0


func _init() -> void:
	_check_refuse_refugees()
	_check_encourage_births()
	_check_tax_relief()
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


## 유민을 받지 않는 성으로는 유민이 오지 않음 (진류에 기근을 일으켜 봄)
func _check_refuse_refugees() -> void:
	var results := []
	for refuse in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var sim := _sim(world)
		world.cities[0].food = 0.0
		RoleAllocator.set_target(world, 0, "soldier", 0.45)
		if refuse:
			world.cities[1].policy["accept_refugees"] = false
			world.cities[2].policy["accept_refugees"] = false
		sim.step_days(GameConfig.DAYS_PER_MONTH * 8)
		results.append(_arrivals(world, 1) + _arrivals(world, 2))
	_expect("유민을 받지 않으면 오지 않음", results[0] > 0 and results[1] == 0,
		"이웃 성 도착: 받을 때 %d명, 안 받을 때 %d명" % [results[0], results[1]])


## 출산 장려: 아이가 더 태어나고 금이 듦
func _check_encourage_births() -> void:
	var births := []
	var gold := []
	for on in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var sim := _sim(world)
		world.cities[0].policy["encourage_births"] = on
		world.cities[0].gold = 100000.0
		sim.step_days(GameConfig.DAYS_PER_YEAR - 1)
		births.append(world.cities[0].this_year.births)
		gold.append(world.cities[0].gold)
	_expect("출산 장려를 켜면 아이가 더 태어남", births[1] > births[0] * 1.12,
		"1년 출생 %d → %d명" % [births[0], births[1]])
	_expect("출산 장려에는 금이 듦", gold[1] < gold[0], "금 %d vs %d" % [int(gold[0]), int(gold[1])])


## 세금 경감: 세금이 줄고, 유민에게 매력적이고, 덜 떠남
func _check_tax_relief() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[0]
	sim.step_days(2)
	var gold_in: float = city.daily.gold_in
	var attract := MigrationSystem.attractiveness(city)
	city.security = 10.0
	var flight := MigrationSystem.flight_pressure(city)
	city.policy["tax_relief"] = true
	var flight2 := MigrationSystem.flight_pressure(city)
	city.security = 70.0
	sim.step_days(1)
	_expect("세금 경감: 세금이 줄어듦", city.daily.gold_in < gold_in, "하루 금 %.0f → %.0f" % [gold_in, city.daily.gold_in])
	_expect("세금 경감: 유민이 더 오고 덜 떠남", MigrationSystem.attractiveness(city) > attract and flight2 < flight,
		"매력도 %.0f → %.0f, 떠날 압력 %.2f → %.2f" % [attract, MigrationSystem.attractiveness(city), flight, flight2])


## AI: 땅이 빠듯하면 유민을 막고, 치안이 무너지면 세금 경감, 땅이 남고 금이 넉넉하면 출산 장려
func _check_ai() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var city := world.cities[0]
	city.pop_cap = int(city.census.population / 0.97)
	city.security = 20.0
	PopulationPolicy.plan_ai(city)
	_expect("AI: 땅이 빠듯하면 유민을 막고 치안이 낮으면 세금 경감",
		not PopulationPolicy.accepts_refugees(city) and PopulationPolicy.is_on(city, "tax_relief"), str(city.policy))
	city.pop_cap = city.census.population * 2
	city.security = 70.0
	city.gold = 10000.0
	PopulationPolicy.plan_ai(city)
	_expect("AI: 땅이 남고 금이 넉넉하면 출산 장려", PopulationPolicy.is_on(city, "encourage_births")
		and PopulationPolicy.accepts_refugees(city), str(city.policy))
