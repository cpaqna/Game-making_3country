extends SceneTree
## 추격과 패잔병 수습 점검 도구 (BattlePursuit, 2026-12-15)
## 실행: godot --headless --path . --script res://tools/pursuit_check.gd

var failures := 0


func _init() -> void:
	_check_cavalry_chase()
	_check_mounted_escape()
	_check_fled()
	_check_battle()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _battle(seed_value: int) -> Battle:
	var world := World.create_new(seed_value, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var a := ArmyBuilder.build(world, 0, 600, 0)
	var b := ArmyBuilder.build(world, 1, 600, 1)
	return Battle.create_from_units(world, [0, 1], a, b)


## 진류(0)가 이겼고 제남(1)은 모두 패주 중인 상태로 끝냄. 제남이 쫓겨 잃은 수(베임+붙잡힘)
func _rout_and_finish(winner_cavalry: bool, loser_cavalry: bool, seed_value: int) -> Dictionary:
	var b := _battle(seed_value)
	for u in b.units:
		if u.side == 0:
			u.cavalry = winner_cavalry
		else:
			u.cavalry = loser_cavalry
			u.state = BattleUnit.State.ROUT
	b.winner = 0
	b.finish()
	return {"lost": b.killed[1] + b.captured[1], "killed": b.killed[1], "captured": b.captured[1], "power": BattlePursuit.power(b)}


func _check_cavalry_chase() -> void:
	print("[추격]")
	var foot := _rout_and_finish(false, false, 300)
	var horse := _rout_and_finish(true, false, 300)
	print("   보병만 쫓음: 세기 %.1f, 잃음 %d (베임 %d · 붙잡힘 %d)" % [foot.power, foot.lost, foot.killed, foot.captured])
	print("   기병으로 쫓음: 세기 %.1f, 잃음 %d (베임 %d · 붙잡힘 %d)" % [horse.power, horse.lost, horse.killed, horse.captured])
	_expect("패주병이 쫓겨 베이고 붙잡힘", foot.killed > 0 and foot.captured > 0, "베임 %d · 붙잡힘 %d" % [foot.killed, foot.captured])
	_expect("기병이 있으면 더 많이 잡힘", horse.lost > foot.lost * 1.5, "%d → %d명" % [foot.lost, horse.lost])


func _check_mounted_escape() -> void:
	var foot := _rout_and_finish(true, false, 301)
	var mounted := _rout_and_finish(true, true, 301)
	_expect("말 탄 패잔병은 덜 잡힘", mounted.lost < foot.lost * 0.7, "걷는 패잔병 %d · 말 탄 패잔병 %d명" % [foot.lost, mounted.lost])


## 흩어진 십: 이긴 쪽은 일부 다시 대열로(군대에 남음), 진 쪽은 쫓기고 나머지는 고향으로
func _check_fled() -> void:
	print("[흩어진 십]")
	var b := _battle(302)
	var store := b.world.store
	var ids := [[], []]
	for c in b.companies:  # 백인단마다 앞 세 십을 흩음
		for s in [0, 1, 2]:
			var u: BattleUnit = c.squads[s]
			BattleSquads.scatter(b, u)
			for i in u.members.size():
				if u.fled[i] == 1:
					ids[u.side].append(u.members[i])
					store.set_army(u.members[i], 5 + u.side)  # 출정 중이었다고 침
	b.winner = 0
	var fled_before: Array = b.fled.duplicate()
	b.finish()
	var stay := 0
	for id in ids[0]:
		if store.army_id[id] != PopulationStore.NO_ID:
			stay += 1
	var share := float(stay) / maxi(ids[0].size(), 1)
	_expect("이긴 쪽의 흩어진 병사는 일부 다시 대열로", absf(share - GameConfig.REGROUP_CHANCE) < 0.1 and b.regrouped[0] == stay,
			"%d명 중 %d명 (%.0f%%)" % [ids[0].size(), stay, share * 100.0])
	var caught: int = b.pursuit_killed[1] + b.captured[1]
	var home := 0
	for id in ids[1]:
		if store.alive[id] == 1 and store.army_id[id] == PopulationStore.NO_ID and store.city_id[id] == b.side_city[1]:
			home += 1
	_expect("진 쪽의 흩어진 병사는 쫓기고 나머지는 고향으로", caught > 0 and home > 0 and caught + home == ids[1].size() and b.fled[1] == home,
			"%d명 중 잡힘 %d · 고향 %d (이탈 %d → %d)" % [ids[1].size(), caught, home, fled_before[1], b.fled[1]])


func _check_battle() -> void:
	print("[실제 전투]")
	var ok := true
	var chased := 0
	var total := 0
	for s in range(1, 6):
		var b := _battle(310 + s)
		b.run_to_end()
		for side in [0, 1]:
			if b.killed[side] + b.captured[side] + b.escaped[side] + b.fled[side] != 600:
				ok = false
		var loser := 1 - b.winner if b.winner >= 0 else -1
		if loser >= 0:
			chased += b.pursuit_killed[loser] + b.captured[loser]
			total += b.killed[loser] + b.captured[loser]
		if s == 1:
			print("   " + b.summary())
	_expect("모두 처리됨 (전사·포로·귀환·이탈 합 = 출전)", ok, "5번")
	_expect("진 쪽 손실 중 추격 몫이 있음", chased > 0, "진 쪽 전사·포로 %d명 중 추격 %d명" % [total, chased])


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
