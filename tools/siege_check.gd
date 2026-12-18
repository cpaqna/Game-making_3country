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
	_check_wall_posts()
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


## 수비병이 성벽 위에 올라가 쏘고, 성 밖 적과는 칼을 맞대지 않으며, 성문이 뚫리면 내려옴.
## 뚫린 성문·메운 해자 한 칸 통로에서 부대가 끼여 끝나지 않는 일이 없음 (2026-12-18)
func _check_wall_posts() -> void:
	var on_wall_max := 0
	var bad_tile := 0
	var cross_melee := 0
	var left_on_wall := 0
	var longest := 0
	for seed in range(190, 200):
		var world := World.create_new(seed, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var b := SiegeBattle.create_siege(world, 0, 800, 2)
		while not b.finished:
			b.step()
			var n := 0
			for u in b.units:
				if not u.on_wall:
					continue
				n += 1
				var t := SiegeBattle.tile_of(u.pos)
				if b.siege.map.get_structure(t.x, t.y) != S.WALL:
					bad_tile += 1
				if b.breached:
					left_on_wall += 1
			for u in b.units:
				if u.state == BattleUnit.State.ENGAGED and u.opponent != null and u.opponent.on_wall != u.on_wall:
					cross_melee += 1
			on_wall_max = maxi(on_wall_max, n)
		longest = maxi(longest, b.tick)
	_expect("수비 백인단이 성벽 칸 위에 올라감", on_wall_max > 0 and bad_tile == 0, "한때 최대 %d부대, 성벽 아닌 칸 %d" % [on_wall_max, bad_tile])
	_expect("성벽 위와 성 밖은 칼을 맞대지 않음", cross_melee == 0, "%d번" % cross_melee)
	_expect("성문이 뚫리면 성벽에서 내려옴", left_on_wall == 0, "%d번" % left_on_wall)
	_expect("한 칸 통로에 끼여 끝나지 않는 전투 없음 (10번)", longest < 600, "가장 긴 전투 %d틱" % longest)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
