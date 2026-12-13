extends SceneTree
## 문화(교화) 발달을 화면 없이 점검하는 도구입니다: 학당이 상업·인구 따라 생기고, 굶주림에 문을 닫고, 교화도가 따라감.
## 실행: godot --headless --path . --script res://tools/culture_check.gd  (약 1분, 실패 시 종료코드 1)

var failures := 0


func _init() -> void:
	_check_chance()
	_check_growth()
	_check_close()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])


## 상업이 발달할수록(세금을 낮출수록) 학당이 잘 생기고, 한계에 닿거나 굶으면 안 생김
func _check_chance() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var city := world.cities[2]  # 평원: 학당 1칸
	var chances := []
	for dev in [0.7, 1.0, 1.5]:
		city.commerce_dev = dev
		EconomySystem.take_census(world)
		chances.append(Culture.school_chance(city))
	_expect("상업이 발달할수록 새 학당이 잘 생김", chances[0] < chances[1] and chances[1] < chances[2],
		"상업 발달 70%%/100%%/150%% → 한 달 %.1f%%/%.1f%%/%.1f%%" % [chances[0] * 100, chances[1] * 100, chances[2] * 100])
	var big := world.cities[0]
	_expect("인구가 많을수록 학당 한계가 큼", Culture.school_limit(big) > Culture.school_limit(city),
		"%s %d칸, %s %d칸" % [big.name, Culture.school_limit(big), city.name, Culture.school_limit(city)])
	city.civil_hunger = 0.2
	_expect("백성이 굶으면 새 학당이 안 생김", Culture.school_chance(city) == 0.0, "")
	city.civil_hunger = 0.0
	city.facilities.school_tiles = Culture.school_limit(city)
	_expect("한계에 닿으면 안 생김", Culture.school_chance(city) == 0.0, "")


## 3년 동안: 학당이 생기고 교화도가 따라 오름 (세금을 크게 낮춘 평원)
func _check_growth() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var city := world.cities[2]
	city.commerce_dev = GameConfig.COMMERCE_DEV_MAX
	PopulationPolicy.set_tax(city, GameConfig.TAX_MIN)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(NaturalGrowthSystem.new())
	sim.add_system(MigrationSystem.new())
	var schools0: Array = world.cities.map(func(c: CityData) -> int: return c.facilities.school_tiles)
	var edu0 := city.education
	sim.step_days(GameConfig.DAYS_PER_YEAR * 3)
	var schools1: Array = world.cities.map(func(c: CityData) -> int: return c.facilities.school_tiles)
	var grew := false
	for i in schools0.size():
		grew = grew or schools1[i] > schools0[i]
	_expect("3년 동안 새 학당이 생김", grew, "학당 %s → %s" % [str(schools0), str(schools1)])
	_expect("학당은 한계를 넘지 않음", schools1[2] <= Culture.school_limit(city), "%d / %d칸" % [schools1[2], Culture.school_limit(city)])
	_expect("교화도가 학당 목표를 따라감", absf(city.education - city.facilities.education_target) <= 10.0 or city.education > edu0,
		"%s 교화도 %.0f → %.0f (목표 %.0f)" % [city.name, edu0, city.education, city.facilities.education_target])


## 백성이 많이 굶으면 학당이 드물게 문을 닫음
func _check_close() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var city := world.cities[0]
	var before: int = city.facilities.school_tiles
	for m in 60:
		city.civil_hunger = 0.5
		Culture.monthly(world)
	_expect("굶주림이 오래가면 학당이 문을 닫음", city.facilities.school_tiles < before,
		"5년 굶주림: 학당 %d → %d칸" % [before, city.facilities.school_tiles])
	_expect("문 닫음 알림", city.realm != world.player_realm or _has_report(world, "문을 닫"), "")


func _has_report(world: World, word: String) -> bool:
	for r in world.war.reports:
		if str(r.text).contains(word):
			return true
	return false
