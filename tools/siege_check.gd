extends SceneTree
## 공성전을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/siege_check.gd

const S := CityMap.Structure
var failures := 0


func _init() -> void:
	_check_strong_attacker()
	_check_weak_attacker()
	_check_no_goods()
	_check_path_blocked()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 진류 병사 2,000명이 평원(병사 약 360명)을 치면 함락, 해자가 메워지고 약탈
func _check_strong_attacker() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var moats_before: int = world.cities[2].map.count_structures().get(S.MOAT, 0)
	var gold_before := world.cities[0].gold
	var b := SiegeBattle.create_siege(world, 0, 2000, 2)
	var t0 := Time.get_ticks_msec()
	b.run_to_end()
	print("   ", b.summary(), "  (%d ms)" % (Time.get_ticks_msec() - t0))
	_expect("강한 공격 → 함락", b.winner == 0 and b.breached, "승자 %d, 성문 돌파 %s" % [b.winner, b.breached])
	var moats_after: int = world.cities[2].map.count_structures().get(S.MOAT, 0)
	var bridge := world.cities[2].map.get_structure(b.moat_tile.x, b.moat_tile.y)
	_expect("성문 앞 다리 칸을 메워 건넘 (전투 뒤 지도는 그대로)", moats_after == moats_before and bridge == S.ROAD, "해자 %d칸, 다리 칸 = %s" % [moats_after, CityMap.STRUCTURE_NAMES[bridge]])
	_expect("약탈", world.cities[0].gold > gold_before and b.plunder.gold > 0, "금 %d 빼앗음" % int(b.plunder.gold))
	_expect("군수물자로 매립", b.goods_used > 0, "%d 사용" % int(b.goods_used))


## 제남 병사 1,000명이 진류(병사 약 2,400명)를 치면 수비 성공, 성벽 사격으로 공격측 피해가 큼
func _check_weak_attacker() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var b := SiegeBattle.create_siege(world, 1, 1000, 0)
	b.run_to_end()
	print("   ", b.summary())
	_expect("약한 공격 → 수비 성공", b.winner != 0, "승자 %d" % b.winner)
	_expect("공격측 피해가 더 큼", b.killed[0] > b.killed[1], "공격측 전사 %d, 수비측 전사 %d" % [b.killed[0], b.killed[1]])


## 군수물자가 없으면 매립이 느려짐
func _check_no_goods() -> void:
	var ticks := []
	for empty in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		if empty:
			world.cities[0].goods = 0.0
		var b := SiegeBattle.create_siege(world, 0, 2000, 2)
		while not b.moat_filled and not b.finished:
			b.step()
		ticks.append(b.tick)
	_expect("군수물자 없으면 매립 느림", ticks[1] > ticks[0] * 2, "매립까지 %d틱 → %d틱" % ticks)


## 해자·성벽은 막힘: 성 밖에서 성안으로 가는 길이 없음 (성문·다리를 거둔 상태)
func _check_path_blocked() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sm := SiegeMap.new(world.cities[0].map)
	var c := sm.map.center
	var p := sm.path(c + Vector2i(0, 20), c)
	var reached := not p.is_empty() and p[p.size() - 1] == c
	_expect("공성 시작 시 성안으로 가는 길 없음", not reached, "경로 길이 %d" % p.size())


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
