extends SceneTree
## 전국 지도(Phase 4-①) 점검 도구: 15개 도시·세력·길·군주 연결과 30만 명 속도를 확인합니다.
## 실행: godot --headless --path . --script res://tools/world_check.gd   (약 1분, 실패 시 종료코드 1)

var _failed := 0


func _init() -> void:
	var started := Time.get_ticks_msec()
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var gen_ms := Time.get_ticks_msec() - started
	print("생성: %d명, 도시 %d곳, 세력 %d개, 길 %d개, %d ms" % [world.store.alive_count, world.cities.size(),
			world.realms.size(), world.roads.size(), gen_ms])

	_check_data(world)
	_check_rulers(world)
	_check_roads(world)
	_check_speed(world)
	_check_year(world)
	_check_testbed()

	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 도시 18곳(2026-12-22 하북 청하·거록·중산 더함), 총 인구 약 33만, 모든 도시 주인이 올바른 세력(또는 공백지)
func _check_data(world: World) -> void:
	print("[데이터]")
	EconomySystem.take_census(world)  # 세력 합계(인구·병사)는 인구 조사 값을 씀
	_expect("도시 18곳", world.cities.size() == 18, str(world.cities.size()))
	_expect("총 인구 30만~37만", world.store.alive_count > 300000 and world.store.alive_count < 370000, str(world.store.alive_count))
	var bad := 0
	for c in world.cities:
		if c.realm < RealmData.NONE or c.realm >= world.realms.size():
			bad += 1
	_expect("도시 주인 세력 번호가 올바름", bad == 0, "잘못 %d곳" % bad)
	var biggest := 0
	var smallest := 0
	for c in world.cities:
		if c.start_population > world.cities[biggest].start_population:
			biggest = c.id
		if c.start_population < world.cities[smallest].start_population:
			smallest = c.id
	_expect("역사 인구 비율: 가장 큰 곳 완(남양), 가장 작은 곳 북평(우북평)",
			world.cities[biggest].name == "완" and world.cities[smallest].name == "북평",
			"%s %d / %s %d" % [world.cities[biggest].name, world.cities[biggest].start_population,
			world.cities[smallest].name, world.cities[smallest].start_population])
	_expect("공백지(영천) 있음", world.cities[14].realm == RealmData.NONE, Realms.realm_name(world, world.cities[14].realm))
	for r in world.realms:
		var s := Realms.totals(world, r.id)
		print("    %s: 도시 %d, 인구 %d, 병사 %d" % [r.name, s.cities, s.population, s.soldiers])
		if s.cities == 0:
			_expect("%s 도시 1곳 이상" % r.name, false)
	_expect("플레이어 세력 = 조조군", world.realms[world.player_realm].name == "조조군", world.realms[world.player_realm].name)
	Realms.set_player_realm(world, 9)
	_expect("내 세력 바꾸기 (유비군)", world.player_realm == 9 and Realms.cities_of(world, 9) == [2], str(Realms.cities_of(world, 9)))
	Realms.set_player_realm(world, 99)
	_expect("없는 세력은 무시", world.player_realm == 9)


## 군주가 모두 살아 있고, 자기 세력 도시에 있음
func _check_rulers(world: World) -> void:
	print("[군주]")
	for r in world.realms:
		var id := r.ruler_id
		var ok := id >= 0 and world.store.alive[id] == 1 and world.cities[world.store.city_id[id]].realm == r.id
		_expect("%s 군주 연결" % r.name, ok, Realms.ruler_text(world, r.id))


## 길: 양방향, 모든 도시가 하나로 이어짐, 행군 일수가 그럴듯함
func _check_roads(world: World) -> void:
	print("[길]")
	var one_way := 0
	for c in world.cities:
		for n in c.neighbors:
			if not world.cities[n].neighbors.has(c.id):
				one_way += 1
	_expect("길은 양방향", one_way == 0)
	# 진류에서 출발해 길로 갈 수 있는 도시 수 (너비 우선 탐색)
	var seen := {0: true}
	var queue := [0]
	while not queue.is_empty():
		var c: int = queue.pop_front()
		for n in world.cities[c].neighbors:
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	_expect("모든 도시가 길로 이어짐", seen.size() == world.cities.size(), "%d/%d" % [seen.size(), world.cities.size()])
	var d := Realms.travel_days(world, 0, 3)
	_expect("진류~낙양 행군 5~12일", d >= 5 and d <= 12, "%d일" % d)
	_expect("진류~제남 길 있음, 진류~성도 길 없음", Realms.has_road(world, 0, 1) and not Realms.has_road(world, 0, 12))


## 속도: 매달 1일 계산과 한 도시 통계
func _check_speed(world: World) -> void:
	print("[속도]")
	var game := GameLoop.new()
	game.world = world
	game.simulation = Simulation.new(world)
	game._register_systems()
	var worst := 0
	for i in 40:
		var t := Time.get_ticks_usec()
		game.simulation.step_day()
		worst = maxi(worst, Time.get_ticks_usec() - t)
	print("    가장 느린 하루(매달 1일): %d ms" % (worst / 1000))
	_expect("매달 1일 계산 1.5초 미만 (이 컴퓨터 기준 참고값)", worst < 1500000, "%d ms" % (worst / 1000))
	var t2 := Time.get_ticks_msec()
	PopulationStats.summarize(world, 0)
	var one := Time.get_ticks_msec() - t2
	_expect("한 도시 통계 200ms 미만", one < 200, "%d ms" % one)
	game.free()


## 1년 돌려 보기: 인구가 크게 무너지지 않고 모든 도시가 굶지 않음
func _check_year(world: World) -> void:
	print("[1년 진행]")
	var game := GameLoop.new()
	game.world = world
	game.simulation = Simulation.new(world)
	game._register_systems()
	var before := world.store.alive_count
	var owners := []
	for c in world.cities:
		owners.append(c.realm)
	var t := Time.get_ticks_msec()
	var was_besieged := {}  # 이 해에 한 번이라도 둘러싸였던 성 (포위가 풀려도 창고가 빈 채로 몇 달을 굶음, 2026-12-25)
	for d in GameConfig.DAYS_PER_YEAR:
		game.simulation.step_day()
		for c in world.cities:
			if c.blockaded:
				was_besieged[c.id] = true
	print("    1년 진행 %d ms, 인구 %d → %d" % [Time.get_ticks_msec() - t, before, world.store.alive_count])
	_expect("인구 ±5% 안", absf(world.store.alive_count - before) < before * 0.05)
	# 함락된 성은 점령군·수송인이 몰려들어 땅이 모자라 기근이 들 수 있으므로 뺌 (사용자 결정 2026-12-12: 기근·유민)
	var starving := PackedStringArray()
	# 지금 포위당한 성도 뺌: 비축이 1~2년치로 줄어 오래 포위되면 창고가 비는 것이 규칙대로의 결과 (2026-12-23)
	var captured := PackedStringArray()
	var besieged := PackedStringArray()
	for c in world.cities:
		if c.realm != owners[c.id]:
			captured.append("%s(굶어 죽음 %d)" % [c.name, c.last_year.starved])
		elif was_besieged.has(c.id):
			besieged.append("%s(비축 %d)" % [c.name, c.food])
		elif c.last_year.starved > 0 or c.food <= 0.0:
			starving.append(c.name)
	_expect("굶는 도시 없음 (함락·포위된 성 빼고)", starving.is_empty(),
			", ".join(starving) + "  함락: " + ", ".join(captured) + "  포위: " + ", ".join(besieged))
	game.free()


## 3개 성 시험장: 진류·제남·평원만, 서로 길로 이어짐, 다른 도시 인물은 빠짐
func _check_testbed() -> void:
	print("[시험장]")
	var w := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	_expect("시험장 도시 3곳·약 9만 명", w.cities.size() == 3 and w.store.alive_count > 85000 and w.store.alive_count < 95000,
			"%d곳 %d명" % [w.cities.size(), w.store.alive_count])
	_expect("시험장 길 3개", w.roads.size() == 3 and w.cities[0].neighbors.size() == 2)
	var bad := 0
	for id in w.store.size():
		if w.store.city_id[id] >= 3:
			bad += 1
	_expect("없는 도시에 사는 사람 없음", bad == 0, str(bad))
