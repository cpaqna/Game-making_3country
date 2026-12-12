extends SceneTree
## 유민 발생·이동·정착을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/migration_check.gd

var failures := 0


func _init() -> void:
	_check_initial_refugees_settle()
	_check_famine_exodus()
	_check_conscription_flight()
	_check_talent_distribution()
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
	sim.add_system(MigrationSystem.new())
	return [world, sim]


func _populations(world: World) -> Array:
	var result := []
	for c in world.cities:
		result.append(c.census.population)
	return result


## 평원에 처음부터 있던 유민(약 700명)이 평화로울 때 정착하는지
func _check_initial_refugees_settle() -> void:
	var pair := _new_sim()
	var world: World = pair[0]
	var before: int = world.cities[2].census.refugees
	pair[1].step_days(GameConfig.DAYS_PER_MONTH * 6)
	var after: int = world.cities[2].census.refugees
	_expect("평시 유민 정착", after < before / 4, "평원 유민 %d → %d명 (정착 %d명)" % [before, after, world.cities[2].this_year.settled])


## 진류에 기근이 들면 사람들이 이웃 도시로 떠나는지
func _check_famine_exodus() -> void:
	var pair := _new_sim()
	var world: World = pair[0]
	var city := world.cities[0]
	city.food = 0.0
	RoleAllocator.set_target(world, 0, "soldier", 0.45)
	var pops_before := _populations(world)
	pair[1].step_days(GameConfig.DAYS_PER_MONTH * 12)
	# 12개월이 지나 새해가 되면 집계가 작년 칸으로 넘어가므로 두 칸을 합칩니다
	var arrived := _total(world.cities[1], "arrived") + _total(world.cities[2], "arrived")
	var fled := _total(city, "fled")
	print("   진류 기근 1년: 인구 %s → %s, 진류에서 떠남 %d명, 이웃 도시 유입 %d명, 진류 굶어 죽음 %d명" % [
		pops_before, _populations(world), fled, arrived, _total(city, "starved")])
	_expect("기근 시 유민 발생", fled > 1000, "%d명" % fled)
	_expect("유민이 이웃 도시로 이동", arrived > 1000, "%d명" % arrived)


func _total(city: CityData, key: String) -> int:
	return city.this_year[key] + city.last_year[key]


## 기근 없이 병사만 과하게 뽑아도 이탈이 생기는지
func _check_conscription_flight() -> void:
	var pair := _new_sim()
	var world: World = pair[0]
	RoleAllocator.set_target(world, 1, "soldier", 0.40)
	pair[1].step_days(GameConfig.DAYS_PER_MONTH * 6)
	var fled: int = world.cities[1].this_year.fled
	_expect("과도한 징병 시 이탈", fled > 0, "제남 병사 40%% 6개월 → %d명 떠남" % fled)


## 숨은 인재 잠재력이 위로 갈수록 드문지 (85가 가장 많고 95 이상은 소수)
func _check_talent_distribution() -> void:
	var world: World = World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var counts := {}
	for id in world.store.size():
		var p: int = world.store.potential[id]
		if p >= 85:
			counts[p] = counts.get(p, 0) + 1
	var keys := counts.keys()
	keys.sort()
	var line := PackedStringArray()
	var over95 := 0
	for k in keys:
		line.append("%d:%d" % [k, counts[k]])
		if k >= 95:
			over95 += counts[k]
	print("   잠재력 85 이상 분포: ", ", ".join(line))
	_expect("고잠재력은 드묾", counts.get(85, 0) > counts.get(90, 0) and over95 < 40, "85점 %d명, 95점 이상 %d명" % [counts.get(85, 0), over95])
