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
	var bridges_ok := true
	for f in b.fronts:
		if world.cities[2].map.get_structure(f.moat.x, f.moat.y) != S.ROAD:
			bridges_ok = false
	_expect("성문 앞 다리 칸을 메워 건넘 (전투 뒤 지도는 그대로)", moats_after == moats_before and bridges_ok, "해자 %d칸, 다리 칸 모두 길 %s" % [moats_after, bridges_ok])
	_expect("병력이 넉넉하면 4개 성문을 모두 침", b.fronts.size() == 4, "%d면: %s" % [b.fronts.size(), b.fronts_text()])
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


## 수비병이 성벽 위에 올라가 쏘고, 성 밖 적과는 칼을 맞대지 않으며, 성문이 뚫리면 그 면은 내려옴.
## 공격측 십은 사다리로 성벽에 오르고, 사다리가 밀려 넘어지기도 함 (2026-12-18, 10명 단위 공성)
## 한 칸 통로에서 부대가 끼여 끝나지 않는 일이 없고, 머릿수가 맞음
func _check_wall_posts() -> void:
	var on_wall_max := 0
	var bad_tile := 0
	var cross_melee := 0
	var left_on_wall := 0
	var longest := 0
	var climbed_max := 0
	var falls := 0
	var head_bad := 0
	for seed in range(190, 200):
		var world := World.create_new(seed, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var b := SiegeBattle.create_siege(world, 0, 800, 2)
		while not b.finished:
			b.step()
			var n := 0
			var up := 0
			for u in b.units:
				if not u.on_wall:
					continue
				var t := SiegeBattle.tile_of(u.pos)
				var st := b.siege.map.get_structure(t.x, t.y)
				if st != S.WALL and st != S.GATE:
					bad_tile += 1
				if u.side == 0:
					up += 1
					continue
				n += 1
				if b.fronts[u.front].breached:
					left_on_wall += 1
			for u in b.units:
				if u.state == BattleUnit.State.ENGAGED and u.opponent != null and u.opponent.on_wall != u.on_wall:
					cross_melee += 1
			on_wall_max = maxi(on_wall_max, n)
			climbed_max = maxi(climbed_max, up)
		longest = maxi(longest, b.tick)
		falls += b.ladder_falls
		for side in 2:
			var start := 0
			for c in b.companies:
				if c.side == side:
					start += c.start_count
			if b.killed[side] + b.captured[side] + b.escaped[side] + b.fled[side] != start:
				head_bad += 1
	_expect("수비 십이 성벽 칸 위에 올라감", on_wall_max > 0 and bad_tile == 0, "한때 최대 %d십, 성벽 아닌 칸 %d" % [on_wall_max, bad_tile])
	_expect("성벽 위와 성 밖은 칼을 맞대지 않음", cross_melee == 0, "%d번" % cross_melee)
	_expect("성문이 뚫린 면은 성벽에서 내려옴", left_on_wall == 0, "%d번" % left_on_wall)
	_expect("공격 십이 사다리로 성벽에 오름", climbed_max > 0, "한때 최대 %d십" % climbed_max)
	_expect("사다리가 밀려 넘어지기도 함", falls > 0, "10번 전투에 %d번" % falls)
	_expect("한 칸 통로에 끼여 끝나지 않는 전투 없음 (10번)", longest < 600, "가장 긴 전투 %d틱" % longest)
	_expect("머릿수가 맞음 (전사+포로+귀환+흩어짐 = 출전)", head_bad == 0, "안 맞음 %d" % head_bad)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
