extends SceneTree
## 이 파일이 하는 일: 들판 전투의 대열 유지·에워싸기·망치와 모루(기병 우회)를 점검합니다. (사용자 요청 2026-12-28)
## 실행: godot --headless --path . --script res://tools/line_check.gd   (약 40초. 실패하면 종료코드 1)

const State := BattleUnit.State
const Stage := BattleCavalry.Stage
var failures := 0


func _init() -> void:
	_check_discipline()
	_check_keeping_line()
	_check_wrap()
	_check_hammer()
	_check_cavalry_first()
	_check_outcomes()
	print("결과: %s" % ("모두 통과" if failures == 0 else "%d개 실패" % failures))
	quit(1 if failures > 0 else 0)


## 한쪽 군대. spec = [인원, 기병 백인단 수, 궁병 백인단 수, 지휘관 통솔, 훈련도(무력과 전투 경험)]
func _army(world: World, city: int, side: int, spec: Array) -> Array[BattleUnit]:
	var units := ArmyBuilder.build(world, city, spec[0], side)
	for i in units.size():
		if i < spec[1]:
			units[i].cavalry = true
			units[i].horses = units[i].alive_count
		elif i < spec[1] + spec[2]:
			units[i].archer = true
		for id in units[i].members:
			world.store.might[id] = spec[4]
			world.store.experience[id] = spec[4]
			world.store.morale[id] = 100
			world.store.stamina[id] = 100
		world.store.leadership[units[i].commander_id()] = spec[3]
	return units


func _battle(seed_value: int, a: Array, b: Array) -> Battle:
	var world := World.create_new(300, GameConfig.TESTBED_CITY_COUNT)
	world.rng.seed = seed_value
	return Battle.create_from_units(world, [0, 1], _army(world, 0, 0, a), _army(world, 1, 1, b))


func _check_discipline() -> void:
	print("[진 유지력]")
	var keeps := []
	for v in [[30, 30], [80, 30], [30, 55], [80, 55]]:
		var b := _battle(1, [100, 0, 0, v[0], v[1]], [100, 0, 0, 50, 35])
		keeps.append(BattleLine.discipline(b.world.store, b.companies[0]))
	_expect("통솔이 높으면 오름", keeps[1] > keeps[0], "%.2f → %.2f" % [keeps[0], keeps[1]])
	_expect("훈련도가 높으면 오름", keeps[2] > keeps[0], "%.2f → %.2f" % [keeps[0], keeps[2]])
	_expect("둘 다 높으면 가장 높음", keeps[3] > keeps[1] and keeps[3] > keeps[2], "%.2f" % keeps[3])
	var b := _battle(1, [100, 0, 0, 80, 55], [100, 0, 0, 50, 35])
	var u := b.units[0]
	var calm := BattleLine.keep_now(b.companies[0], u)
	u.morale = 35.0
	_expect("사기가 떨어지면 함께 떨어짐", BattleLine.keep_now(b.companies[0], u) < calm, "")
	u.morale = 100.0
	u.order = BattleOrders.Order.CHARGE
	_expect("전군 돌격 명령이면 대열을 풀고 달려듦", BattleLine.keep_now(b.companies[0], u) == 0.0, "")


## 십들이 대열의 제자리에서 벗어난 평균 거리 (나아가서 맞붙기 시작할 때까지)
func _scatter(lead: int, might: int) -> float:
	var total := 0.0
	var n := 0
	for s in 3:
		var b := _battle(20 + s, [600, 0, 0, lead, might], [600, 0, 0, 55, 40])
		var fought := 0
		while not b.finished and fought < 8:
			b.step()
			if b.companies.any(func(c): return c.contact > 0):
				fought += 1
			for c in b.companies:
				if c.side == 0 and c.state == State.ADVANCE and b.tick > 10:
					for sq: BattleUnit in c.squads:
						if sq.is_fighting():
							total += sq.pos.distance_to(BattleLine.spot(b, c, sq, 1.0))
							n += 1
	return total / maxi(n, 1)


func _check_keeping_line() -> void:
	print("[대열 지키기]")
	var good := _scatter(80, 40)
	var poor := _scatter(25, 40)
	_expect("통솔이 높은 부대가 제자리를 더 잘 지킴", good < poor, "벗어난 거리 %.2f칸 대 %.2f칸" % [good, poor])


## 창병 900 대 400: 남는 백인단이 옆으로 돌아 적의 옆·뒤를 침
func _check_wrap() -> void:
	print("[에워싸기]")
	var wrapped := 0
	var side_hits := [0, 0]
	for s in 4:
		var b := _battle(40 + s, [900, 0, 0, 80, 45], [400, 0, 0, 55, 40])
		var seen := {}
		while not b.finished:
			b.step()
			for c in b.companies:
				if c.side == 0 and c.wrapping:
					seen[c] = true
			for u in b.units:
				if u.flanked_this_tick:
					side_hits[u.side] += 1
		wrapped += seen.size()
	_expect("남는 백인단이 적 옆으로 돌아감", wrapped > 0, "네 전투에서 %d개 백인단" % wrapped)
	_expect("적은 편이 옆·뒤를 더 맞음", side_hits[1] > side_hits[0], "많은 편 %d번 · 적은 편 %d번" % side_hits)


## 한쪽에만 기병: 보병이 맞붙을 때까지 기다렸다가 돌아서 적 뒤에서 들이침
func _check_hammer() -> void:
	print("[망치와 모루]")
	var behind := 0
	var early := 0
	var struck := 0
	for s in 4:
		var b := _battle(60 + s, [900, 2, 2, 75, 45], [700, 0, 2, 55, 40])
		var done := {}
		while not b.finished:
			b.step()
			var back := -INF  # 적 창병 대열 가운데
			var n := 0
			var mid := 0.0
			for e in b.companies:
				if e.side == 1 and not e.archer and e.is_on_field():
					mid += e.pos.x
					n += 1
			back = mid / maxi(n, 1)
			for c in b.companies:
				if c.cavalry and c.contact > 0 and not done.has(c) and n > 0:
					done[c] = true
					struck += 1
					behind += 1 if c.pos.x > back else 0
					early += 1 if not b.companies.any(func(o): return o.side == 0 and not o.cavalry and o.contact > 0) else 0
	_expect("기병이 창병 대열을 돌아 뒤쪽에서 들이침", behind >= struck * 0.7 and struck >= 6, "%d번 중 %d번" % [struck, behind])
	_expect("보병이 맞붙기 전에 먼저 뛰어들지 않음", early <= struck * 0.25, "%d번 중 %d번" % [struck, early])


## 양쪽에 기병이 있으면 기병끼리 먼저 싸움. 통솔이 아주 낮은 기병은 돌지 못하고 바로 달려듦
func _check_cavalry_first() -> void:
	print("[기병끼리 먼저]")
	var riders := 0
	var total := 0
	var swings := 0
	for s in 4:
		var b := _battle(80 + s, [900, 2, 2, 70, 40], [900, 2, 2, 70, 40])
		var done := {}
		while not b.finished and b.tick < 100:
			b.step()
			for c in b.companies:
				if c.cavalry and c.contact > 0 and not done.has(c):
					done[c] = true
					total += 1
					riders += 1 if c.foe != null and c.foe.cavalry else 0
		var raw := _battle(80 + s, [900, 2, 2, 20, 22], [900, 0, 2, 70, 40])
		while not raw.finished:
			raw.step()
			for c in raw.companies:
				if c.cavalry and c.swing == Stage.SWING:
					swings += 1
	_expect("기병은 적 기병부터 상대함", riders >= total * 0.7 and total > 0, "%d번 중 %d번" % [total, riders])
	_expect("서투른 기병은 돌지 못함", swings == 0, "")


## 이긴 횟수 [a, b, 무승부] (전투마다 자리를 바꿈)
func _wins(a: Array, b: Array, seeds: int) -> Array:
	var win := [0, 0, 0]
	for s in seeds:
		var flip := s % 2 == 1
		var battle := _battle(100 + s, b if flip else a, a if flip else b)
		battle.run_to_end()
		if battle.winner < 0:
			win[2] += 1
		else:
			win[battle.winner ^ int(flip)] += 1
	return win


func _check_outcomes() -> void:
	print("[전황]")
	var lead := _wins([600, 0, 0, 80, 40], [600, 0, 0, 30, 40], 8)
	_expect("병력이 같으면 대열을 잘 지키는 쪽이 이김", lead[0] >= 6, "%d승 %d패 %d무" % lead)
	var horse := _wins([900, 3, 2, 60, 40], [900, 1, 2, 60, 40], 16)
	_expect("기병이 우세한 쪽이 전투를 이김", horse[0] >= 10, "%d승 %d패 %d무" % horse)


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
