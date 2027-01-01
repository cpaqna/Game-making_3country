extends SceneTree
## 진형 점검 도구 (2026-12-15: 전령으로 횡진·방진·봉시진을 바꿈, 들판 전투만)
## 실행: godot --headless --path . --script res://tools/formation_check.gd

var failures := 0
const O := BattleOrders.Order
const F := BattleFormation.Kind


func _init() -> void:
	_check_orders()
	_check_rules()
	_check_square_vs_cavalry()
	_check_wedge()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _battle(seed_value: int, kind_a: String, kind_b: String) -> Battle:
	var world := World.create_new(seed_value, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var a := ArmyBuilder.build(world, 0, 600, 0)
	var b := ArmyBuilder.build(world, 1, 600, 1)
	_arm(a, kind_a)
	_arm(b, kind_b)
	return Battle.create_from_units(world, [0, 1], a, b)


func _arm(units: Array[BattleUnit], kind: String) -> void:
	for u in units:
		if kind == "archer":
			u.archer = true
		elif kind == "cav":
			u.cavalry = true
			u.horses = u.alive_count


func _set_formation(b: Battle, side: int, f: int) -> void:
	for u in b.units:
		if u.side == side:
			u.formation = f


func _check_orders() -> void:
	print("[전령으로 진형 바꾸기]")
	var b := _battle(190, "spear", "spear")
	var avail := BattleOrders.available(b, 0)
	_expect("들판 전투에서 진형 명령을 쓸 수 있음", avail.has(O.FORM_SQUARE) and avail.has(O.FORM_WEDGE), str(avail))
	BattleOrders.dispatch(b, 0, O.HOLD)
	for t in 30:
		b.step()
	BattleOrders.dispatch(b, 0, O.FORM_SQUARE)
	for t in 40:
		b.step()
	var u: BattleUnit = b.units[0]
	_expect("전령이 닿으면 진형이 바뀌고 사수 명령은 그대로", u.formation == F.SQUARE and u.order == O.HOLD,
			"%s · 명령 %s" % [BattleFormation.NAMES[u.formation], BattleOrders.ORDER_NAMES[u.order]])
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var siege := SiegeBattle.create_siege(world, 0, 600, 2)
	_expect("공성전에는 진형 명령이 없음", not BattleOrders.available(siege, 0).has(O.FORM_SQUARE), "")


func _check_rules() -> void:
	print("[진형 규칙]")
	var u := BattleUnit.new()
	u.formation = F.SQUARE
	var sq_speed := BattleFormation.speed_mult(u)
	var sq_rear := BattleFormation.angle_mult(u, GameConfig.REAR_MULT)
	var sq_breaks := BattleFormation.breaks(u, GameConfig.FLANK_MULT)
	u.formation = F.WEDGE
	var wg_rear := BattleFormation.angle_mult(u, GameConfig.REAR_MULT)
	var wg_attack := BattleFormation.attack_mult(u)
	print("   방진: 속도 %.2f · 뒤를 맞으면 %.2f배 · 무너짐 %s | 봉시진: 뒤를 맞으면 %.2f배 · 치는 힘 %.2f" % [sq_speed, sq_rear, sq_breaks, wg_rear, wg_attack])
	_expect("방진은 느리고 뒤를 맞아도 덜 아프며 무너지지 않음", sq_speed < 1.0 and sq_rear < GameConfig.REAR_MULT and not sq_breaks, "")
	_expect("봉시진은 세게 치지만 뒤를 맞으면 더 아픔", wg_attack > 1.0 and wg_rear > GameConfig.REAR_MULT, "")
	u.formation = F.SQUARE
	_expect("방진에는 기병 돌격이 안 먹힘", not BattleCombat.charge_works(u, true), "")


## 궁병 600 이 기병 600 을 만나면: 방진을 짜면 덜 잃음 (세 번 합계)
func _check_square_vs_cavalry() -> void:
	print("[기병 앞의 방진]")
	var lost := []
	for square in [false, true]:
		var dead := [0, 0]
		for s in [1, 2, 3]:
			var b := _battle(190 + s, "cav", "archer")
			if square:
				_set_formation(b, 1, F.SQUARE)
			b.run_to_end()
			dead[0] += b.killed[0]
			dead[1] += b.killed[1] + b.captured[1]
		lost.append(dead)
		print("   궁병 %s 대 기병: 궁병 잃음 %d · 기병 전사 %d" % ["방진" if square else "횡진", dead[1], dead[0]])
	var r0: float = float(lost[0][0]) / maxi(lost[0][1], 1)
	var r1: float = float(lost[1][0]) / maxi(lost[1][1], 1)
	_expect("방진이면 기병 상대 교환비가 좋아짐", r1 > r0, "기병 전사 ÷ 궁병 잃음 %.2f → %.2f" % [r0, r1])


## 창병 600 대 창병 600, 한쪽이 봉시진: 정면 돌파에 유리 (여덟 번 합계)
## 진형의 효과만 보도록 두 편 병사의 능력을 같게 맞춤 (2027-01-01). 제남(1번 편)이 봉시진을 짬
func _check_wedge() -> void:
	print("[봉시진]")
	var ratios := []
	for wedge in [false, true]:
		var dead := [0, 0]
		for s in range(1, 9):
			var b := _battle(190 + s, "spear", "spear")
			_even(b)
			if wedge:
				_set_formation(b, 1, F.WEDGE)
			b.run_to_end()
			dead[0] += b.killed[0] + b.captured[0]
			dead[1] += b.killed[1] + b.captured[1]
		ratios.append(float(dead[0]) / maxi(dead[1], 1))
		print("   제남 %s 대 횡진: 잃음 %d 대 %d" % ["봉시진" if wedge else "횡진", dead[1], dead[0]])
	_expect("봉시진이면 정면 싸움 교환비가 좋아짐", ratios[1] > ratios[0], "%.2f → %.2f" % ratios)


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])


## 두 편 병사의 능력을 똑같이
func _even(b: Battle) -> void:
	var store := b.world.store
	for u in b.units:
		for id in u.members:
			store.might[id] = 40.0
			store.leadership[id] = 50.0
			store.experience[id] = 40.0
			store.birth_day[id] = b.world.today - 30 * GameConfig.DAYS_PER_YEAR
