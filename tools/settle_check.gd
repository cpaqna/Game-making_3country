extends SceneTree
## 월간 결산을 여러 날에 나누는 규칙 점검 (2026-12-23). 실패 시 종료코드 1
## 실행: godot --headless --path . --script res://tools/settle_check.gd
##
##   1. 결산일: 전국 성에 고르게 나뉘고(1일·AI 가 생각하는 날은 비움), 시험장은 모두 1일
##   2. 한 달에 성마다 꼭 한 번만 결산
##   3. 몇 성만 센 인구 조사 = 모든 성을 센 인구 조사
##   4. 노역 비율은 달이 바뀌면 모든 성에 바로 적용
##   5. 성별 명단(people_of)에 산 사람이 빠짐없이 들어 있음
##   6. 유민 가구는 한 달에 한 번만 다른 성으로 옮기고, 막 떠난 군대의 자리는 한 달 동안 메우지 않음
##   7. 화면 프레임에 나눠 돌린 결과 = 하루씩 바로 돌린 결과

var _failed := 0


## 성마다 결산 횟수를 세는 가짜 시스템
class Counter extends SimSystem:
	var times := {}
	func on_city_month(_world: World, city_ids: PackedInt32Array) -> void:
		for id in city_ids:
			times[id] = int(times.get(id, 0)) + 1


func _init() -> void:
	var game := _game(192)
	var world := game.world
	_check_days(world)
	_check_once_a_month(world)
	game.simulation.step_days(75)  # 두 달 반: 결산·이주·출산이 섞인 뒤
	_check_census(world)
	_check_corvee(world)
	_check_lists(world)
	_check_moves(world, game.simulation)
	_check_just_left(world)
	game.free()
	_check_frames()
	print("── 결산일 점검: ", "모두 통과" if _failed == 0 else "%d개 실패" % _failed)
	quit(1 if _failed > 0 else 0)


func _game(seed: int) -> GameLoop:
	var game := GameLoop.new()
	game.new_world(seed)
	game.world.player_realm = -5  # 모두 AI
	return game


func _expect(what: String, ok: bool, detail := "") -> void:
	print(("  통과  " if ok else "  실패  "), what, "  ", detail)
	if not ok:
		_failed += 1


func _check_days(world: World) -> void:
	var people := {}
	for c in world.cities:
		people[c.settle_day] = int(people.get(c.settle_day, 0)) + int(c.census.population)
	_expect("1일과 AI 가 생각하는 날에는 결산하는 성이 없음", not people.has(1) and not people.has(GameConfig.AI_THINK_DAY), str(people.keys()))
	_expect("성이 날 수보다 적으면 날마다 한 곳", people.size() == mini(world.cities.size(), GameConfig.DAYS_PER_MONTH - GameConfig.SETTLE_FIRST_DAY + 1))
	var small := World.create_new(1, GameConfig.TESTBED_CITY_COUNT)
	_expect("시험장은 모두 1일에 결산", small.cities.all(func(c: CityData) -> bool: return c.settle_day == 1))


func _check_once_a_month(world: World) -> void:
	var counter := Counter.new()
	var sim := Simulation.new(world)
	sim.add_system(counter)
	var start := world.today
	sim.step_days(GameConfig.DAYS_PER_MONTH - 1)
	_expect("첫 달에는 결산하지 않음", counter.times.is_empty())
	sim.step_days(GameConfig.DAYS_PER_MONTH * 3)
	_expect("석 달 동안 성마다 꼭 세 번", counter.times.size() == world.cities.size() \
			and counter.times.values().all(func(n: int) -> bool: return n == 3), "%d곳" % counter.times.size())
	world.today = start
	world.war.tick_in_day = 0


func _check_census(world: World) -> void:
	var some := PackedInt32Array([2, 5, 0])
	EconomySystem.take_census(world, some)
	var part := []
	for id in some:
		part.append(world.cities[id].census.duplicate())
	EconomySystem.take_census(world)
	var same := true
	for k in some.size():
		var full: Dictionary = world.cities[some[k]].census
		for key in full:
			if key == "official_ids":  # 숫자가 아니라 문관 명단
				same = same and full[key] == part[k][key]
				continue
			if absf(float(full[key]) - float(part[k][key])) > 0.01:
				same = false
				print("    다름: ", world.cities[some[k]].name, " ", key, " ", part[k][key], " / ", full[key])
	_expect("몇 성만 센 인구 조사 = 모든 성을 센 것", same)


func _check_corvee(world: World) -> void:
	var c := world.cities[0]
	EconomySystem.apply_corvee(c, 0.0)
	var idle: float = c.census.farm_power
	EconomySystem.apply_corvee(c, 0.5)
	_expect("노역이 늘면 작업력은 생기고 농사 일손은 줄어듦", c.census.labor_power > 0.0 and c.census.farm_power < idle,
			"작업력 %d, 농사 %d → %d" % [int(c.census.labor_power), int(idle), int(c.census.farm_power)])
	EconomySystem.apply_corvee(c, EconomySystem.corvee_share(world))


func _check_lists(world: World) -> void:
	var store := world.store
	var expect := PackedInt32Array(); expect.resize(world.cities.size())
	for id in store.size():
		if store.alive[id] == 1:
			expect[store.city_id[id]] += 1
	var ok := true
	for c in world.cities:
		if store.people_of(PackedInt32Array([c.id])).size() != expect[c.id]:
			ok = false
	_expect("성별 명단에 산 사람이 빠짐없이 들어 있음", ok)


## 넉 달 동안 날마다 유민이 옮긴 날을 적어, 한 달 안에 두 번 옮긴 가구가 없는지
func _check_moves(world: World, sim: Simulation) -> void:
	var last := {}
	var moves := 0
	var too_soon := 0
	for d in GameConfig.DAYS_PER_MONTH * 4:
		sim.step_day()
		for head in world.moved_on:
			var day := int(world.moved_on[head])
			if day != world.today:
				continue
			moves += 1
			if last.has(head) and day - int(last[head]) < GameConfig.DAYS_PER_MONTH:
				too_soon += 1
			last[head] = day
	_expect("유민 가구는 한 달에 한 번만 옮김", moves > 0 and too_soon == 0, "옮긴 가구 %d" % moves)


func _check_just_left(world: World) -> void:
	var army := Army.new()
	army.home_city = 0
	var unit := BattleUnit.new()
	unit.alive_count = 70
	army.units = [unit]
	army.left_on = world.today - 5
	# 군대는 현들에서 모인 것이므로 함께 모이는 현의 몫을 모두 더해 봄 (2026-12-23)
	var left := func() -> int:
		var n := 0
		for c in Commandery.group(world, 0):
			n += RoleAllocator.just_left(world, c)
		return n
	var before: int = left.call()
	world.war.armies.append(army)
	var fresh: int = left.call() - before
	army.left_on = world.today - GameConfig.DAYS_PER_MONTH
	var old: int = left.call() - before
	world.war.armies.erase(army)
	_expect("막 떠난 군대 자리는 한 달 동안 메우지 않음", absi(fresh - 70) <= Commandery.group(world, 0).size() and old == 0, "%d → %d" % [fresh, old])


## 한쪽은 하루씩 바로, 한쪽은 화면 프레임(1/60초)에 나눠서. 전투가 벌어지는 날까지 같은 결과인지
func _check_frames() -> void:
	var a := _game(193)
	var b := _game(193)
	var days := 150
	a.simulation.step_days(days)
	b.time.set_speed(4)
	var battles := 0
	while b.world.today < days:
		b._process(1.0 / 60.0)
		battles = maxi(battles, b.world.war.battles.size())
	_expect("프레임에 나눠 돌려도 결과가 같음", _print_of(a.world) == _print_of(b.world), "%d일, 가장 많을 때 전투 %d곳" % [b.world.today, battles])
	a.free()
	b.free()


func _print_of(w: World) -> int:
	var s := w.store
	return hash([w.today, w.rng.state, Array(s.alive), Array(s.role), Array(s.city_id), Array(s.morale)])
