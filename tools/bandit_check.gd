extends SceneTree
## 패잔병과 도적 점검 도구 (Bandits, 2026-12-15)
## 실행: godot --headless --path . --script res://tools/bandit_check.gd

var failures := 0
const Role := PopulationStore.Role


func _init() -> void:
	_check_stragglers()
	_check_harm()
	_check_suppress()
	_check_return()
	_check_sim()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _world() -> World:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	return world


## 도시 c 의 백성 n 명을 도적으로 (시험용)
func _make_bandits(world: World, c: int, n: int) -> Array:
	var store := world.store
	var ids := []
	for id in store.size():
		if ids.size() >= n:
			break
		if store.alive[id] == 1 and store.city_id[id] == c and store.role[id] == Role.FARMER and store.army_id[id] < 0:
			store.set_role(id, Role.BANDIT, world.today)
			ids.append(id)
	return ids


func _count(world: World, ids: Array, role: int) -> int:
	var n := 0
	for id in ids:
		if world.store.alive[id] == 1 and world.store.role[id] == role:
			n += 1
	return n


## 흩어진 병사 중 일부가 도적·유민이 됨 (무승부라 쫓기지 않음)
func _check_stragglers() -> void:
	print("[패잔병]")
	var world := _world()
	var a := ArmyBuilder.build(world, 0, 600, 0)
	var d := ArmyBuilder.build(world, 1, 600, 1)
	var b := Battle.create_from_units(world, [0, 1], a, d)
	var ids := []
	for c in b.companies:  # 백인단마다 앞 여섯 십을 흩음
		for s in range(6):
			var u: BattleUnit = c.squads[s]
			BattleSquads.scatter(b, u)
			for i in u.members.size():
				if u.fled[i] == 1:
					ids.append(u.members[i])
					world.store.set_army(u.members[i], 5)
	b.winner = -1
	b.finish()
	var bandits := _count(world, ids, Role.BANDIT)
	var refugees := _count(world, ids, Role.REFUGEE)
	var soldiers := _count(world, ids, Role.SOLDIER)
	var n := float(ids.size())
	print("   흩어진 %d명 → 도적 %d · 유민 %d · 병사로 귀향 %d" % [ids.size(), bandits, refugees, soldiers])
	_expect("일부는 도적, 일부는 유민, 나머지는 고향 병사로",
			absf(bandits / n - GameConfig.STRAGGLER_BANDIT_CHANCE) < 0.08 and absf(refugees / n - GameConfig.STRAGGLER_REFUGEE_CHANCE) < 0.08
			and bandits + refugees + soldiers == ids.size() and b.bandits[0] + b.bandits[1] == bandits,
			"도적 %.0f%% · 유민 %.0f%%" % [bandits / n * 100.0, refugees / n * 100.0])
	var army_left := 0
	for id in ids:
		if world.store.army_id[id] >= 0:
			army_left += 1
	_expect("모두 군대를 떠남", army_left == 0, "%d명 남음" % army_left)


## 도적이 치안을 떨어뜨리고 식량을 빼앗음 (성에 병사가 없을 때)
func _check_harm() -> void:
	print("[도적 피해]")
	var world := _world()
	var city := world.cities[0]
	_make_bandits(world, 0, 200)
	city.census.soldiers = 0
	city.security = 60.0
	var food := city.food
	Bandits.monthly(world)
	_expect("치안 하락", is_equal_approx(city.security, 60.0 - GameConfig.BANDIT_SECURITY_LOSS * 2.0), "60 → %.1f" % city.security)
	_expect("식량 노략", is_equal_approx(food - city.food, 200 * GameConfig.BANDIT_LOOT_FOOD), "%d 빼앗김" % int(food - city.food))
	_expect("도적 수 집계", city.bandits >= 180 and city.bandits <= 200, "%d명" % city.bandits)


## 성에 병사가 많으면 토벌: 반은 죽고 반은 백성이 됨
func _check_suppress() -> void:
	print("[토벌]")
	var world := _world()
	var city := world.cities[0]
	var ids := _make_bandits(world, 0, 200)
	city.census.soldiers = 3000
	city.security = 0.0  # 귀순 없이 토벌만 봄
	Bandits.monthly(world)
	var dead := 0
	for id in ids:
		if world.store.alive[id] == 0:
			dead += 1
	var farmers := _count(world, ids, Role.FARMER)
	var left := _count(world, ids, Role.BANDIT)
	_expect("병사가 많으면 도적을 잡음", left <= 200 * (1.0 - GameConfig.BANDIT_SUPPRESS_MAX) + 15 and dead > 0 and farmers > 0,
			"200명 → 남은 도적 %d (죽음 %d · 붙잡혀 백성 %d)" % [left, dead, farmers])
	var world2 := _world()
	var ids2 := _make_bandits(world2, 0, 200)
	world2.cities[0].census.soldiers = 100
	world2.cities[0].security = 0.0
	Bandits.monthly(world2)
	var left2 := _count(world2, ids2, Role.BANDIT)
	_expect("병사가 적으면 덜 잡음", left2 > left, "병사 3000명: 남음 %d · 병사 100명: 남음 %d" % [left, left2])


## 치안이 좋으면 일부가 귀순해 유민이 됨
func _check_return() -> void:
	print("[귀순]")
	var world := _world()
	var ids := _make_bandits(world, 0, 400)
	world.cities[0].census.soldiers = 0
	world.cities[0].security = 100.0
	Bandits.monthly(world)
	var back := _count(world, ids, Role.REFUGEE)
	_expect("치안이 좋으면 귀순", back > 0 and absf(back / 400.0 - GameConfig.BANDIT_RETURN_RATE) < 0.04, "400명 중 %d명 유민으로" % back)


## 다른 시스템과 함께: 도적은 징병·직업 배분·결혼·유민 발생에서 빠지고, 성 둘레에 남음
func _check_sim() -> void:
	print("[시뮬레이션]")
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	sim.add_system(BanditSystem.new())
	EconomySystem.take_census(world)
	var ids := _make_bandits(world, 1, 300)
	sim.step_days(GameConfig.DAYS_PER_MONTH * 3)
	var store := world.store
	var still := 0
	var married := 0
	var other := 0
	for id in ids:
		if store.alive[id] == 0:
			continue
		var r := store.role[id]
		if r == Role.BANDIT:
			still += 1
		elif r != Role.REFUGEE and r != Role.FARMER:
			other += 1  # 병사·문관 등으로 뽑혀 가면 안 됨
	print("   제남 도적 300명 → 3달 뒤 도적 %d명, 성 집계 %d명" % [still, world.cities[1].bandits])
	_expect("도적은 직업 배분으로 뽑혀 가지 않음", other == 0 and still > 150, "도적 %d · 다른 직업 %d" % [still, other])
	var shown: int = PopulationStats.summarize(world, 1)[1].roles[Role.BANDIT]
	_expect("인구 조사·통계에 도적이 보임", shown == still, "통계 %d" % shown)


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
