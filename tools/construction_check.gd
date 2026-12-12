extends SceneTree
## 건설(착공·공사 진행·완공·취소)을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/construction_check.gd

const S := CityMap.Structure
var failures := 0


func _init() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	sim.add_system(ConstructionSystem.new())
	var city := world.cities[0]
	var m := city.map

	# 자리 규칙: 성안 건물은 성 밖에 못 지음, 성벽 칸에는 못 지음
	var outside := _find(m, false)
	var inside_free := _find(m, true)
	_expect("성안 건물을 성 밖에", ConstructionSystem.order(world, 0, outside.x, outside.y, S.HOUSING) != "", "거절됨")
	_expect("성벽 위에", ConstructionSystem.order(world, 0, m.center.x + m.wall_radius, m.center.y + 1, S.FARMLAND) != "", "거절됨")

	# 성 밖 농지 착공 → 공사 진행 → 완공
	var gold_before := city.gold
	var err := ConstructionSystem.order(world, 0, outside.x, outside.y, S.FARMLAND)
	_expect("농지 착공", err == "" and city.gold < gold_before, "오류 '%s', 금 %d → %d" % [err, gold_before, city.gold])
	var power: float = city.census.labor_power * GameConfig.WORK_PER_LABOR_POINT
	var days := 0
	while m.has_site(outside.x, outside.y) and days < 100:
		sim.step_day()
		days += 1
	_expect("농지 완공", m.get_structure(outside.x, outside.y) == S.FARMLAND and days > 0, "%d일 걸림 (하루 작업력 %.0f, 공사량 %.0f)" % [days, power, BuildingCatalog.info(S.FARMLAND).work])

	# 성벽 1칸: 공사량이 커서 오래 걸림, 역부를 늘리면 빨라짐
	var wall_days := []
	for laborer_ratio in [0.08, 0.30]:
		var w := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var s2 := Simulation.new(w)
		s2.add_system(EconomySystem.new(w))
		s2.add_system(ConstructionSystem.new())
		RoleAllocator.set_target(w, 0, "laborer", laborer_ratio)
		w.cities[0].census.labor_power = w.cities[0].census.labor_power  # 적응 기간 효율 그대로
		var spot := _find(w.cities[0].map, false)
		ConstructionSystem.order(w, 0, spot.x, spot.y, S.WALL)
		var d := 0
		while w.cities[0].map.has_site(spot.x, spot.y) and d < 400:
			s2.step_day()
			d += 1
		wall_days.append(d)
	_expect("역부를 늘리면 성벽이 빨리 완공", wall_days[1] < wall_days[0], "역부 8%%: %d일, 역부 30%%: %d일" % wall_days)

	# 취소: 비용 절반 반환
	var g := city.gold
	var e2 := ConstructionSystem.order(world, 0, inside_free.x, inside_free.y, S.SCHOOL)
	var paid := g - city.gold
	ConstructionSystem.cancel(world, 0, inside_free.x, inside_free.y)
	_expect("성안 빈터에 학당 착공 후 취소", e2 == "" and paid > 0 and not m.has_site(inside_free.x, inside_free.y) \
			and absf((g - city.gold) - paid * 0.5) < 1.0, "낸 금 %d, 돌려받은 금 %d" % [paid, paid - (g - city.gold)])

	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])


## 성안(inside) 또는 성 밖에서 지을 수 있는 칸 하나를 찾음 (성 밖은 강가가 아닌 곳)
func _find(m: CityMap, inside: bool) -> Vector2i:
	for y in m.height:
		for x in m.width:
			if m.is_buildable(x, y) and m.is_inside_wall(x, y) == inside:
				return Vector2i(x, y)
	return Vector2i(-1, -1)
