extends SceneTree
## 식량·물자·직업 배분을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/economy_check.gd

var failures := 0


func _init() -> void:
	_check_role_targets()
	_check_famine()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])


func _new_sim() -> Array:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	return [world, sim]


## 내정 창에서 병사 비율을 20%로 올리면 실제 병사 수가 그만큼 되는지
func _check_role_targets() -> void:
	var world: World = _new_sim()[0]
	var city := world.cities[0]
	var before: int = city.census.soldiers
	city.registered = 1.0  # 호구 장부가 완전할 때 (장부율이 낮으면 덜 뽑힘은 governor_check)
	RoleAllocator.set_target(world, 0, "soldier", 0.20)
	var after: int = city.census.soldiers
	var target := int(round(0.20 * city.census.adults))
	_expect("병사 비율 20%", absi(after - target) <= 2, "병사 %d → %d명 (목표 약 %d명)" % [before, after, target])
	RoleAllocator.set_target(world, 0, "soldier", 0.9)
	_expect("비율 상한", city.role_targets.soldier <= RoleAllocator.MAX_TOTAL_RATIO, "병사 90%% 요청 → %.0f%%로 제한" % (city.role_targets.soldier * 100))


## 진류 식량을 0으로 만들고 절반을 병사로 돌리면 굶주림이 생기는지
func _check_famine() -> void:
	var pair := _new_sim()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var city := world.cities[0]
	city.food = 0.0
	RoleAllocator.set_target(world, 0, "soldier", 0.45)
	var pop_before: int = city.census.population
	var security_before := city.security
	sim.step_days(GameConfig.DAYS_PER_MONTH * 6)
	var starved: int = city.this_year.starved
	print("   진류 6개월: 인구 %d → %d, 굶어 죽음 %d명, 치안 %.0f → %.0f, 하루 식량 +%d / −%d" % [
		pop_before, city.census.population, starved, security_before, city.security, int(city.daily.food_in), int(city.daily.food_out)])
	_expect("기근 시 굶어 죽는 사람 발생", starved > 0, "%d명" % starved)
	# 2026-12-22 사용자: 군주 비축이 바닥나도 백성은 제 곡식으로 먹으므로 치안(백성 곡식)은 떨어지지 않음
	_expect("군주 비축이 바닥나도 백성 치안은 안 떨어짐", city.security >= security_before - 1.0, "%.0f → %.0f" % [security_before, city.security])
	_expect("다른 도시는 멀쩡", world.cities[1].this_year.starved == 0, "제남 굶어 죽음 %d명" % world.cities[1].this_year.starved)
