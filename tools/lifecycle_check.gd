extends SceneTree
## 생애주기(나이·결혼·출산·사망)를 화면 없이 여러 해 돌려 보는 점검 도구입니다.
## 실행: godot --headless --path . --script res://tools/lifecycle_check.gd
## 숫자 조정(GameConfig)을 바꾼 뒤 인구가 폭증·급감하지 않는지 확인할 때 씁니다.

const YEARS := 20


func _init() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())

	print("연도   | 총인구 | 도시별 인구 | 작년 출생/사망/결혼/성인발현(전체) | 아동 비율 | 도시별 식량 비축")
	var started := Time.get_ticks_msec()
	for y in YEARS:
		sim.step_days(GameConfig.DAYS_PER_YEAR)
		_print_year(world)
	var ms := Time.get_ticks_msec() - started
	print("%d년 진행에 %d ms (1년 평균 %d ms)" % [YEARS, ms, ms / YEARS])
	_check_integrity(world)
	_check_population_cliff()
	quit()


func _print_year(world: World) -> void:
	var summaries := PopulationStats.summarize(world)
	var pops := []
	var totals := {"births": 0, "deaths": 0, "marriages": 0, "adults": 0}
	var children := 0
	for i in world.cities.size():
		pops.append(summaries[i].total)
		children += summaries[i].age_bands[0]
		for k in totals:
			totals[k] += world.cities[i].last_year[k]
	var food := []
	for c in world.cities:
		food.append("%d일(치안%d)" % [int(c.food_reserve_days()), int(c.security)])
	print("%s | %d | %s | %d/%d/%d/%d | %d%% | 식량 %s" % [world.date_text(), world.store.alive_count, pops,
		totals.births, totals.deaths, totals.marriages, totals.adults, children * 100 / world.store.alive_count, food])


## 데이터가 서로 맞는지 확인: 배우자는 서로를 가리키고 둘 다 살아 있어야 함, 14세 이상은 아동 직업이 아니어야 함
func _check_integrity(world: World) -> void:
	var store := world.store
	var bad_spouse := 0
	var adult_child_role := 0
	for id in store.size():
		if store.alive[id] == 0:
			continue
		var s := store.spouse_id[id]
		if s != PopulationStore.NO_ID and (store.spouse_id[s] != id or store.alive[s] == 0):
			bad_spouse += 1
		if store.get_age(id, world.today) >= GameConfig.ADULT_AGE and store.role[id] == PopulationStore.Role.CHILD:
			adult_child_role += 1
	print("무결성: 배우자 불일치 %d건, 14세 이상인데 아동 %d명 → %s" % [bad_spouse, adult_child_role,
		"OK" if bad_spouse == 0 and adult_child_role == 0 else "실패"])


## 인구 절벽 실험: 진류의 16~40세 남성 70%를 죽인 뒤 5년간 결혼·출생이 줄어드는지 비교
func _check_population_cliff() -> void:
	var results := []
	for war in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var sim := Simulation.new(world)
		sim.add_system(LifecycleSystem.new())
		sim.add_system(FamilySystem.new())
		if war:
			var store := world.store
			for id in store.size():
				var age := store.get_age(id, world.today)
				if store.city_id[id] == 0 and store.gender[id] == PopulationStore.Gender.MALE \
						and age >= 16 and age <= 40 and world.rng.randf() < 0.7:
					store.kill(id)
		var births := 0
		var marriages := 0
		for y in 5:
			sim.step_days(GameConfig.DAYS_PER_YEAR)
			births += world.cities[0].last_year.births
			marriages += world.cities[0].last_year.marriages
		results.append([births, marriages])
	print("인구 절벽 실험 (진류 5년): 평시 출생 %d·결혼 %d  vs  청장년 남성 70%% 전사 후 출생 %d·결혼 %d" % [
		results[0][0], results[0][1], results[1][0], results[1][1]])
