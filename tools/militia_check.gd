extends SceneTree
## 민병(2026-12-23, Militia) 점검 도구: 민병 수·거의 빈 성·병사 있는 성은 민병 없음·압도적이면 항복·굶으면 항복·
## 모자라면 포위·공성전에서 민병이 싸우고 죽은 만큼 인구가 줆·민병은 붙잡히거나 도적이 되지 않음·AI 가 민병을 수비로 셈
## 실행: godot --headless --path . --script res://tools/militia_check.gd   (실패 시 종료코드 1)

const YE := 5
const QINGHE := 15

var _failed := 0


func _init() -> void:
	_check_counts()
	_check_arrival()
	_check_siege()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _new_world() -> World:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	EconomySystem.take_census(world)
	return world


## 그 성 병사를 모두 백성으로 돌림 (병사 없는 성 만들기)
func _clear_soldiers(world: World, city_id: int) -> void:
	var store := world.store
	for id in store.size():
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.role[id] == PopulationStore.Role.SOLDIER and store.army_id[id] < 0:
			store.set_role(id, PopulationStore.Role.FARMER, world.today)
			store.set_rank(id, PopulationStore.Rank.COMMONER)
	EconomySystem.take_census(world)


func _check_counts() -> void:
	print("[민병 수]")
	var world := _new_world()
	var qh := world.cities[QINGHE]
	var ye := world.cities[YE]
	var m := Militia.count(qh)
	_expect("주인 없는 성은 병사가 있어도 민병이 나섬", qh.realm == RealmData.NONE and m > 0 and Militia.defenders(qh) == int(qh.census.soldiers) + m,
			"청하 인구 %d · 병사 %d · 민병 %d" % [qh.census.population, qh.census.soldiers, m])
	_expect("민병 = 백성 × MILITIA_SHARE", m == int(qh.census.farmers * GameConfig.MILITIA_SHARE))
	_expect("병사가 있는 주인 있는 성은 민병 없음", ye.census.soldiers > 0 and Militia.count(ye) == 0)
	_clear_soldiers(world, YE)
	_expect("병사가 없는 주인 있는 성은 민병이 나섬", Militia.count(ye) > 0, "업 민병 %d" % Militia.count(ye))
	_expect("수비 힘: 민병은 MILITIA_STRENGTH 로 셈", is_equal_approx(Militia.defense_power(ye), Militia.count(ye) * GameConfig.MILITIA_STRENGTH))
	var saved: Dictionary = qh.census.duplicate()
	qh.census["population"] = GameConfig.MILITIA_MIN_POPULATION - 1
	_expect("거의 빈 성은 민병 없음", Militia.count(qh) == 0)
	qh.census = saved
	# AI 어림: 병사가 있다고 믿는 주인 있는 성은 0, 병사 없거나 주인 없는 성은 민병 × 세기
	_expect("AI 어림에 민병을 더함", Militia.believed_extra(qh, 50.0) > 0.0 and Militia.believed_extra(ye, 0.0) > 0.0
			and Militia.believed_extra(world.cities[0], 100.0) == 0.0)


## 업에서 청하로 n 명을 보내 곧바로 성 앞에 닿게 함
func _arrive(world: World, n: int) -> Army:
	var army := Expedition.dispatch(world, YE, n, QINGHE, true, -1, 0, 0, false)
	WarSystem._arrive_hostile(world, army, QINGHE)
	return army


func _check_arrival() -> void:
	print("[성 앞에 닿았을 때]")
	# ① 병사 없이 민병만: 모자란 군대 → 포위
	var world := _new_world()
	_clear_soldiers(world, QINGHE)
	var qh := world.cities[QINGHE]
	var m := Militia.count(qh)
	var small := maxi(100, int(m * GameConfig.MILITIA_SURRENDER_RATIO * 0.5) / 100 * 100)
	var army := _arrive(world, small)
	_expect("민병의 몇 배가 안 되면 포위", army != null and qh.realm == RealmData.NONE and world.war.blockade_at(QINGHE) != null,
			"민병 %d · 군대 %d" % [m, small])
	# ② 압도적이면 항복
	world = _new_world()
	_clear_soldiers(world, QINGHE)
	qh = world.cities[QINGHE]
	var have: int = world.cities[YE].census.soldiers
	var big := 400
	army = Expedition.dispatch(world, YE, big, QINGHE, true, -1, 0, 0, false)
	qh.census["farmers"] = 1000  # 출정 뒤 인구 조사를 다시 하니 그다음에 민병을 100명으로 줄여 항복 배수를 넘김
	m = Militia.count(qh)
	var rule_ok := Militia.surrenders(qh, big) and not Militia.surrenders(qh, big / 2)
	WarSystem._arrive_hostile(world, army, QINGHE)
	_expect("민병의 %d배 이상이면 싸우지 않고 항복" % int(GameConfig.MILITIA_SURRENDER_RATIO),
			rule_ok and have >= big
			and qh.realm == world.cities[YE].realm and world.war.battles.is_empty(),
			"민병 %d · 군대 %d (업 병사 %d)" % [m, army.alive_count() if army != null else 0, have])
	# ③ 굶는 성은 작은 군대에도 항복
	world = _new_world()
	_clear_soldiers(world, QINGHE)
	qh = world.cities[QINGHE]
	qh.civil_hunger = GameConfig.MILITIA_SURRENDER_HUNGER + 0.1
	army = _arrive(world, 100)
	_expect("백성이 굶으면 항복", army != null and qh.realm == world.cities[YE].realm)
	# ④ 거의 빈 성은 바로 들어감
	world = _new_world()
	_clear_soldiers(world, QINGHE)
	qh = world.cities[QINGHE]
	qh.census["population"] = GameConfig.MILITIA_MIN_POPULATION - 1
	army = _arrive(world, 100)
	_expect("거의 빈 성은 바로 점령", army != null and qh.realm == world.cities[YE].realm)


func _check_siege() -> void:
	print("[민병과 공성전]")
	var world := _new_world()
	_clear_soldiers(world, QINGHE)
	var qh := world.cities[QINGHE]
	var m := Militia.count(qh)
	var pop_before := 0
	for id in world.store.size():
		if world.store.alive[id] == 1 and world.store.city_id[id] == QINGHE:
			pop_before += 1
	var n := mini(int(world.cities[YE].census.soldiers), 1500)
	var army := Expedition.dispatch(world, YE, n, QINGHE, true, -1, 0, 0, true)
	var wb := WarSystem.start_siege(world, army, QINGHE)
	var militia_ids: Array[int] = []
	for u in wb.battle.companies:
		if u.side == 1 and u.militia:
			for id in u.members:
				militia_ids.append(id)
	_expect("공성전 수비에 민병 백인단", militia_ids.size() == m, "민병 %d명 (예상 %d)" % [militia_ids.size(), m])
	var t := 0
	while not wb.battle.finished and t < 4000:
		wb.battle.step()
		t += 1
	var dead := 0
	var bad := 0
	for id in militia_ids:
		if world.store.alive[id] == 0:
			dead += 1
		elif world.store.role[id] != PopulationStore.Role.FARMER or world.store.city_id[id] != QINGHE or world.store.army_id[id] >= 0:
			bad += 1
	var pop_after := 0
	for id in world.store.size():
		if world.store.alive[id] == 1 and world.store.city_id[id] == QINGHE:
			pop_after += 1
	_expect("전투가 끝남", wb.battle.finished, "%d틱 · %s" % [t, wb.battle.summary()])
	_expect("민병이 죽은 만큼 성 인구가 줆", dead > 0 and pop_before - pop_after >= dead, "죽은 민병 %d · 인구 %d → %d" % [dead, pop_before, pop_after])
	_expect("살아남은 민병은 그대로 그 성 백성 (포로·도적 없음)", bad == 0, "다른 처지 %d명" % bad)
