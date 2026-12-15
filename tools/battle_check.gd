extends SceneTree
## 백인단 전투 엔진을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/battle_check.gd

var failures := 0


func _init() -> void:
	_check_basic()
	_check_numbers()
	_check_morale()
	_check_angles()
	_check_successor()
	_check_determinism()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 진류 병사 1,000 vs 제남 병사 1,000: 전사자가 인구에서 빠지고 집계가 맞는지
func _check_basic() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var alive_before := world.store.alive_count
	var b := Battle.create_field(world, 0, 1000, 1, 1000)
	_expect("편성", b.units.size() == 20 and b.units[0].alive_count == 100, "%d개 백인단, 첫 부대 %d명, 사기 %.0f" % [b.units.size(), b.units[0].alive_count, b.units[0].morale])
	var t0 := Time.get_ticks_msec()
	b.run_to_end()
	var ms := Time.get_ticks_msec() - t0
	print("   ", b.summary(), "  (%d ms)" % ms)
	var dead: int = b.killed[0] + b.killed[1]
	_expect("승패가 남", b.winner >= 0, "승자 %d" % b.winner)
	_expect("전사자가 인구에서 빠짐", alive_before - world.store.alive_count == dead and dead > 0, "인구 %d → %d, 전사 %d" % [alive_before, world.store.alive_count, dead])
	_expect("도시 집계", world.cities[0].this_year.killed == b.killed[0] and world.cities[1].this_year.killed == b.killed[1], "진류 %d, 제남 %d" % [world.cities[0].this_year.killed, world.cities[1].this_year.killed])
	_expect("모두 처리됨", b.killed[0] + b.captured[0] + b.escaped[0] + b.fled[0] == 1000 and b.killed[1] + b.captured[1] + b.escaped[1] + b.fled[1] == 1000, "합계 확인")
	if b.winner >= 0 and b.captured[1 - b.winner] > 0:
		var loser_city: int = b.side_city[1 - b.winner]
		print("   포로 %d명이 %s 농민이 됨" % [b.captured[1 - b.winner], world.cities[b.side_city[b.winner]].name])


## 병력이 두 배면 이김
func _check_numbers() -> void:
	var wins := 0
	var lines := PackedStringArray()
	for seed in [1, 2, 3]:
		var world := World.create_new(190 + seed, GameConfig.TESTBED_CITY_COUNT)
		var b := Battle.create_field(world, 0, 2000, 1, 1000)
		b.run_to_end()
		if b.winner == 0:
			wins += 1
		lines.append(b.summary())
	for l in lines:
		print("   ", l)
	_expect("2,000 vs 1,000 → 많은 쪽 승리", wins == 3, "3번 중 %d번" % wins)


## 사기가 낮은 쪽은 쉽게 무너짐
func _check_morale() -> void:
	var results := []
	for low in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var b := Battle.create_field(world, 0, 1000, 1, 1000)
		if low:
			for u in b.units:
				if u.side == 1:
					u.morale = 50.0
		b.run_to_end()
		results.append(b)
	var normal: Battle = results[0]
	var low_b: Battle = results[1]
	print("   보통: ", normal.summary())
	print("   제남 사기 50: ", low_b.summary())
	_expect("사기 낮으면 불리", low_b.winner == 0 and low_b.killed[1] - low_b.killed[0] > normal.killed[1] - normal.killed[0],
			"전사 차이 %d → %d" % [normal.killed[1] - normal.killed[0], low_b.killed[1] - low_b.killed[0]])


## 충돌 각도 배율: 정면 1.0, 측면 2.2, 후방 3.5
func _check_angles() -> void:
	var d := BattleUnit.new()
	d.pos = Vector2(10, 10)
	d.facing = Vector2.RIGHT
	var a := BattleUnit.new()
	var got := []
	for p in [Vector2(11, 10), Vector2(10, 11), Vector2(9, 10)]:
		a.pos = p
		got.append(BattleCombat.angle_multiplier(a, d))
	_expect("충돌 각도 배율", got == [1.0, 2.2, 3.5], str(got))


## 지휘관이 전사하면 승계
func _check_successor() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var b := Battle.create_field(world, 0, 100, 1, 100)
	var u := b.units[0]
	var old := u.commander_id()
	var morale := u.morale
	b.kill_member(u, u.commander)
	_expect("지휘관 승계", u.commander >= 0 and u.commander_id() != old and u.morale < morale,
			"%s 전사 → %s 승계, 사기 %.0f → %.0f" % [world.store.names[old], world.store.names[u.commander_id()], morale, u.morale])


func _check_determinism() -> void:
	var s := []
	for k in 2:
		var world := World.create_new(77, GameConfig.TESTBED_CITY_COUNT)
		var b := Battle.create_field(world, 0, 800, 1, 800)
		b.run_to_end()
		s.append(b.summary())
	_expect("같은 seed 재현성", s[0] == s[1], s[0])


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
