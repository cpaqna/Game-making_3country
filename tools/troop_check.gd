extends SceneTree
## 병종(창병·궁병·기병) 점검 도구 (사용자 결정 2026-12-13: 병종을 나눔)
## 실행: godot --headless --path . --script res://tools/troop_check.gd
## 확인: 궁병 사격·화살 소모·뒷줄 배치·상성(창병 > 기병 > 궁병, 궁병은 멀리서 깎음)·섞은 군대·출정 비용과 편성·AI 궁병

var failures := 0


func _init() -> void:
	_check_shooting()
	_check_matchups()
	_check_mixed()
	_check_dispatch()
	_check_small()
	_check_siege()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 진류 count 명(0쪽, kinds_a) vs 제남 count 명(1쪽, kinds_b). kinds = "spear"·"archer"·"cav"·"mix"(셋째 부대마다 궁병)
func _battle(seed_value: int, kind_a: String, kind_b: String, count: int = 600) -> Battle:
	var world := World.create_new(seed_value, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var a := ArmyBuilder.build(world, 0, count, 0)
	var b := ArmyBuilder.build(world, 1, count, 1)
	_arm(a, kind_a)
	_arm(b, kind_b)
	return Battle.create_from_units(world, [0, 1], a, b)


func _arm(units: Array[BattleUnit], kind: String) -> void:
	for i in units.size():
		var k := kind
		if kind == "mix":
			k = "archer" if i % 3 == 2 else "spear"
		if k == "archer":
			units[i].archer = true
		elif k == "cav":
			units[i].cavalry = true
			units[i].horses = units[i].alive_count


func _check_shooting() -> void:
	print("[궁병 사격]")
	var b := _battle(190, "spear", "archer")
	var archer_x := 0.0
	var front_x := 0.0
	var b2 := _battle(190, "spear", "mix")
	for u in b2.units:
		if u.side == 1 and u.archer:
			archer_x = u.pos.x
		elif u.side == 1:
			front_x = u.pos.x
	_expect("궁병은 뒷줄에 섬", archer_x > front_x, "앞줄 x %.0f, 궁병 x %.0f" % [front_x, archer_x])
	var first_shot_tick := -1
	var dead_before_melee := 0
	while not b.finished and b.tick < 400:
		b.step()
		var shooting := false
		var engaged := false
		for u in b.units:
			shooting = shooting or u.shot_target != null
			engaged = engaged or u.state == BattleUnit.State.ENGAGED
		if shooting and first_shot_tick < 0:
			first_shot_tick = b.tick
		if not engaged:
			dead_before_melee = b.killed[0]
	var used := GameConfig.ARCHER_VOLLEYS
	for u in b.units:
		if u.archer:
			used = mini(used, GameConfig.ARCHER_VOLLEYS - u.volleys)
	print("   첫 사격 %d틱, 맞붙기 전 화살 전사 %d명, 부대마다 쏜 횟수 %d이상 / %s" % [first_shot_tick, dead_before_melee, used, b.summary()])
	_expect("사거리 안에서 화살을 쏨", first_shot_tick > 0 and used > 0, "")
	_expect("맞붙기 전에 화살로 적이 죽음", dead_before_melee > 0, "%d명" % dead_before_melee)


## 같은 수(600 대 600) 세 번 합계로 상성 확인. 교환비 = 상대 전사 ÷ 내 전사
func _ratio(kind_a: String, kind_b: String) -> float:
	var dead := [0, 0]
	for s in [1, 2, 3]:
		var b := _battle(190 + s, kind_a, kind_b)
		b.run_to_end()
		dead[0] += b.killed[0]
		dead[1] += b.killed[1]
	var r := float(dead[1]) / maxi(dead[0], 1)
	print("   %s 대 %s: 전사 %d 대 %d (교환비 %.2f)" % [_name(kind_a), _name(kind_b), dead[0], dead[1], r])
	return r


func _name(kind: String) -> String:
	return {"spear": "창병", "archer": "궁병", "cav": "기병", "mix": "창병+궁병"}[kind]


func _check_matchups() -> void:
	print("[상성]")
	var spear_cav := _ratio("spear", "cav")
	var cav_archer := _ratio("cav", "archer")
	var spear_archer := _ratio("spear", "archer")
	_expect("창병은 기병에게 강함 (창벽)", spear_cav > 1.2, "%.2f" % spear_cav)
	_expect("기병은 궁병에게 강함", cav_archer > 1.5, "%.2f" % cav_archer)
	_expect("기병이 창병보다 궁병을 더 잘 잡음", cav_archer > spear_archer, "%.2f > %.2f" % [cav_archer, spear_archer])
	_expect("궁병도 창병에게 일방적으로 지지는 않음 (화살로 깎음)", spear_archer < 8.0, "%.2f" % spear_archer)


## 창병 400 + 궁병 200 은 창병 600 보다 강함 (앞에서 막고 뒤에서 쏨)
func _check_mixed() -> void:
	print("[섞은 군대]")
	var mixed := _ratio("mix", "spear")
	_expect("창병+궁병 섞은 쪽이 유리", mixed > 1.1, "%.2f" % mixed)


func _check_dispatch() -> void:
	print("[출정 편성·비용]")
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var city := world.cities[0]
	city.food = 1000000.0
	city.realm = 0  # 시험장 도시는 주인이 없으므로 출정할 수 있게 임시 주인
	world.cities[1].realm = 1
	var plain := Expedition.cost(city, 1000, 0, 0)
	var with_arc := Expedition.cost(city, 1000, 0, 300)
	_expect("궁병은 화살값이 더 듦", is_equal_approx(with_arc - plain, 300 * GameConfig.ARCHER_FOOD_EXTRA), "식량 %d → %d" % [int(plain), int(with_arc)])
	var why := Expedition.problem(world, 0, 1000, 1, 0, 300)
	var army := Expedition.dispatch(world, 0, 1000, 1, false, -1, 0, 300)
	_expect("출정함", army != null, why)
	if army == null:
		return
	var archers := 0
	var archer_units := 0
	var last_is_archer := false
	for u in army.units:
		if u.archer:
			archers += u.alive_count
			archer_units += 1
	last_is_archer = army.units[army.units.size() - 1].archer
	_expect("백인단 단위로 궁병 편성 (뒤쪽 부대부터)", archer_units == 3 and archers == 300 and last_is_archer, "궁병 %d명 (%d개 부대)" % [archers, archer_units])
	_expect("나머지는 창병", army.units[0].kind_name() == "창병", army.units[0].kind_name())


## 몇십 명짜리 출정 (사용자 요청 2027-01-02): 10명 단위로 병종을 섞고, 들판에서 끝까지 싸우고, 머릿수가 맞는지
func _check_small() -> void:
	print("[10명 단위 출정과 전투]")
	var draws := 0
	var wrong := []
	var odd := []
	var wins := [0, 0]
	var t := 0
	for mix: Array in [[10, 0, 0], [10, 10, 0], [10, 0, 10], [30, 10, 10], [47, 20, 10], [70, 20, 20], [90, 0, 30], [150, 30, 40], [230, 130, 20]]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var armies: Array[Army] = []
		for c in 2:
			world.cities[c].realm = c
			world.cities[c].food = 1000000.0
			world.cities[c].horses = 200
		for c in 2:
			var a := Expedition.dispatch(world, c, mix[0], 1 - c, false, -1, mix[1], mix[2])
			var got := [0, 0, 0]
			for u in a.units:
				got[0] += u.alive_count
				got[1] += u.alive_count if u.cavalry else 0
				got[2] += u.alive_count if u.archer else 0
			if got != mix or a.horses() != mix[1]:
				wrong.append([mix, got])
			armies.append(a)
		WarSystem.start_field(world, armies[0], armies[1])
		var b: Battle = world.war.battles[0].battle
		while not b.finished and b.tick < GameConfig.MAX_BATTLE_TICKS:
			b.step()
		t = maxi(t, b.tick)
		if b.winner >= 0:
			wins[b.winner] += 1
		else:
			draws += 1
		for side in 2:
			if b.killed[side] > mix[0] or b.killed[side] < 0:
				odd.append([mix, b.killed])
	_expect("고른 인원 그대로 병종이 섞임", wrong.is_empty(), str(wrong))
	_expect("작은 들판 전투도 승부가 남", draws <= 2 and t < GameConfig.MAX_BATTLE_TICKS, "승 %s · 무승부 %d · 가장 긴 전투 %d틱" % [wins, draws, t])
	_expect("전사자가 보낸 인원을 넘지 않음", odd.is_empty(), str(odd))
	# 몇십 명으로 성을 바로 강습해도 끝이 남
	for men: int in [30, 70]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var b := SiegeBattle.create_siege_from_units(world, 0, ArmyBuilder.build(world, 0, men, 0, {}, null, 0, 10), 2)
		while not b.finished and b.tick < GameConfig.MAX_BATTLE_TICKS:
			b.step()
		_expect("%d명의 공성전도 끝남" % men, b.finished and b.tick < GameConfig.MAX_BATTLE_TICKS, b.summary())


## 공성전 궁병 (2026-12-15): 수비 병사 일부가 궁병, 공격측 궁병은 매립하지 않고 성벽 위를 쏨 (성가퀴 뒤라 덜 맞음)
func _check_siege() -> void:
	print("[공성전 궁병]")
	var results := []
	for with_archers in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var units := ArmyBuilder.build(world, 0, 1200, 0)
		if with_archers:
			Expedition.arm_archers(units, 400)
		var b := SiegeBattle.create_siege_from_units(world, 0, units, 2)
		if with_archers:
			var garrison := 0
			var garrison_archers := 0
			for u in b.units:
				if u.side == 1:
					garrison += u.alive_count
					garrison_archers += u.alive_count if u.archer else 0
			_expect("수비 병사 일부가 궁병", garrison_archers > 0 and garrison_archers <= garrison / 2, "수비 %d명 중 궁병 %d명" % [garrison, garrison_archers])
		var archer_worked := false
		var shot_before_breach := 0
		var dead_before_breach := 0  # 성문이 뚫리기 전 수비측 전사 (화살 효과. 뚫린 뒤는 백병전이 대부분)
		while not b.finished and b.tick < GameConfig.MAX_BATTLE_TICKS:
			var d0: int = b.killed[1]
			b.step()
			if not b.breached:
				dead_before_breach += b.killed[1] - d0
			for u in b.units:
				if u.side == 0 and u.archer and u.shot_target != null and not b.breached:
					shot_before_breach += 1
		var defenders_dead: int = b.killed[1]
		var arrow_hits := 0
		for u in b.units:
			if u.side == 0 and u.archer:
				for h in u.hits:
					arrow_hits += h
		results.append([b.killed[0], defenders_dead, b.winner, b.tick, dead_before_breach, arrow_hits])
		print("   공격 1,200명%s: %s" % [" (궁병 400)" if with_archers else " (모두 창병)", b.summary()])
		if with_archers:
			_expect("공격측 궁병이 성문이 뚫리기 전에 성벽 위를 쏨", shot_before_breach > 0, "%d번(부대×틱)" % shot_before_breach)
	# 2026-12-18 (10명 단위·사다리 공성): 궁병 400명은 사다리를 오를 창병 400명을 대신하므로 성벽 위 백병전 피해가 줄어
	# 돌파 전 전사 비교는 맞지 않음. 대신 화살이 실제로 수비병을 맞혔는지(맞힌 수)를 봄. 전사 비교는 참고로 찍음
	_expect("궁병 화살이 성벽 위 수비병을 맞힘", results[1][5] >= 50, "화살 맞힘 %d번 (돌파 전 수비 전사 %d → %d, 전체 %d → %d)" % [results[1][5], results[0][4], results[1][4], results[0][1], results[1][1]])


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
