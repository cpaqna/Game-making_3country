extends SceneTree
## 장수 능력 점검 도구 (사용자 결정 2026-12-13: 통솔 = 명령 속도·부대 사기·부대 지능, 무력 = 개인 전투력, 용사는 자기 백인단 사기만)
## 실행: godot --headless --path . --script res://tools/commander_check.gd

var failures := 0
const O := BattleOrders.Order


func _init() -> void:
	_check_reaction()
	_check_morale()
	_check_heroes()
	_check_targeting()
	_check_battle()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _battle(seed_value: int) -> Battle:
	var world := World.create_new(seed_value, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var a := ArmyBuilder.build(world, 0, 600, 0)
	var b := ArmyBuilder.build(world, 1, 600, 1)
	return Battle.create_from_units(world, [0, 1], a, b)


## 그 편 백인단 지휘관들의 통솔을 모두 lead 로 (시험용)
func _set_lead(b: Battle, side: int, lead: float) -> void:
	for u in b.units:
		if u.side == side:
			b.world.store.leadership[u.commander_id()] = lead


func _check_reaction() -> void:
	print("[명령 속도]")
	var b := _battle(190)
	var u := b.units[0]
	b.world.store.leadership[u.commander_id()] = 100.0
	var fast := BattleTactics.reaction_ticks(b, u)
	b.world.store.leadership[u.commander_id()] = 10.0
	var slow := BattleTactics.reaction_ticks(b, u)
	_expect("통솔이 높으면 바로 따르고 낮으면 늦음", fast == 0 and slow >= GameConfig.ORDER_DELAY_MAX_TICKS - 1, "통솔 100 → %d틱, 10 → %d틱" % [fast, slow])
	# 실제로 전령이 닿은 뒤 늦게 바뀜
	BattleOrders.dispatch(b, 0, O.HOLD)
	var arrived := -1
	var applied := -1
	for t in 60:
		b.step()
		if arrived < 0 and u.pending_order == O.HOLD:
			arrived = b.tick
		if applied < 0 and u.order == O.HOLD:
			applied = b.tick
	_expect("전령이 닿은 뒤 통솔만큼 기다렸다 따름", arrived > 0 and applied - arrived == slow, "닿음 %d틱 → 따름 %d틱" % [arrived, applied])


func _check_morale() -> void:
	print("[통솔과 사기]")
	var b := _battle(190)
	var u := b.units[0]
	u.heroes = 0
	b.world.store.leadership[u.commander_id()] = 100.0
	var high := BattleTactics.morale_loss_factor(b, u)
	b.world.store.leadership[u.commander_id()] = 0.0
	var low := BattleTactics.morale_loss_factor(b, u)
	_expect("통솔이 높으면 사기를 덜 잃음", high < low and is_equal_approx(low, 1.0), "잃는 사기 배율 통솔 100: %.2f, 0: %.2f" % [high, low])


func _check_heroes() -> void:
	print("[용사]")
	var b := _battle(190)
	var counts := []
	for u in b.units:
		counts.append(u.heroes)
	print("   백인단별 용사 수 (무력 %d 이상): %s" % [int(GameConfig.HERO_MIGHT), counts])
	var u := b.units[0]
	var store := b.world.store
	store.leadership[u.commander_id()] = 0.0
	u.heroes = 0
	var none := BattleTactics.morale_loss_factor(b, u)
	u.heroes = 2
	var two := BattleTactics.morale_loss_factor(b, u)
	u.heroes = 9
	var many := BattleTactics.morale_loss_factor(b, u)
	_expect("용사가 있으면 그 백인단은 사기를 덜 잃음 (한도 있음)", two < none and is_equal_approx(many, 1.0 - GameConfig.HERO_MORALE_CUT_MAX),
			"배율 0명 %.2f · 2명 %.2f · 9명 %.2f" % [none, two, many])
	# 용사가 쓰러지면 그 백인단만 사기 하락 (옆 백인단은 그대로)
	var hero_index := -1
	for i in u.members.size():
		if store.might[u.members[i]] < GameConfig.HERO_MIGHT and i != u.commander:
			hero_index = i
			break
	store.might[u.members[hero_index]] = 90.0
	u.heroes = 1
	var other := b.units[1]
	var before := [u.morale, other.morale]
	b.kill_member(u, hero_index)
	_expect("용사가 쓰러지면 자기 백인단만 사기 하락", u.morale == before[0] - GameConfig.HERO_DEATH_MORALE and other.morale == before[1] and u.heroes == 0,
			"사기 %.0f → %.0f, 옆 부대 %.0f → %.0f" % [before[0], u.morale, before[1], other.morale])


func _check_targeting() -> void:
	print("[부대 지능]")
	var b := _battle(190)
	var cav: BattleUnit = null
	var spear: BattleUnit = null
	var archer: BattleUnit = null
	for u in b.units:
		if u.side == 0 and cav == null:
			cav = u
		elif u.side == 1 and spear == null:
			spear = u
		elif u.side == 1 and archer == null:
			archer = u
	cav.cavalry = true
	archer.archer = true
	# 창병은 기병을 바라보며 4칸 앞, 궁병은 6칸 떨어진 옆쪽
	cav.pos = Vector2(20, 15)
	spear.pos = Vector2(24, 15)
	spear.facing = Vector2.LEFT
	archer.pos = Vector2(22, 21)
	for u in b.units:
		if u != cav and u != spear and u != archer:
			u.state = BattleUnit.State.GONE
	var store := b.world.store
	store.leadership[cav.commander_id()] = 10.0
	var dumb := BattleTactics.pick_target(b, cav)
	store.leadership[cav.commander_id()] = 90.0
	var smart := BattleTactics.pick_target(b, cav)
	_expect("통솔 낮은 기병은 가까운 창병에 달려듦", dumb == spear, dumb.kind_name())
	_expect("통솔 높은 기병은 창벽을 피해 궁병을 침", smart == archer, smart.kind_name())


## 같은 병사 600 대 600, 지휘관 통솔만 바꿔서 8번 합계: 통솔 높은 쪽이 잃은 병사(전사+포로) 교환비가 좋음
func _check_battle() -> void:
	print("[실제 전투]")
	var ratios := []
	var wins := []
	for high in [false, true]:
		var dead := [0, 0]
		var won := 0
		for s in range(1, 9):
			var b := _battle(190 + s)
			_set_lead(b, 0, 85.0 if high else 30.0)
			_set_lead(b, 1, 30.0)
			b.run_to_end()
			dead[0] += b.killed[0] + b.captured[0]
			dead[1] += b.killed[1] + b.captured[1]
			won += 1 if b.winner == 0 else 0
		wins.append(won)
		ratios.append(float(dead[1]) / maxi(dead[0], 1))
		print("   진류 지휘관 통솔 %d 대 30: 8번 중 %d번 승리, 잃은 병사(전사+포로) %d 대 %d" % [85 if high else 30, won, dead[0], dead[1]])
	_expect("통솔 높은 쪽이 유리", ratios[1] > ratios[0] * 1.2 and wins[1] > wins[0], "교환비 %.2f → %.2f, 승리 %d → %d번" % [ratios[0], ratios[1], wins[0], wins[1]])


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
