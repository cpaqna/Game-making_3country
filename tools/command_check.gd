extends SceneTree
## 이 파일이 하는 일: 천인장·장군의 지휘(BattleCommand)를 점검합니다. (사용자 결정 2027-01-01)
## 실행: godot --headless --path . --script res://tools/command_check.gd   (약 30초. 실패하면 종료코드 1)

const Rank := PopulationStore.Rank
const State := BattleUnit.State
var failures := 0


func _init() -> void:
	_check_groups()
	_check_shares()
	_check_fall()
	_check_appoint()
	_check_impact()
	print("결과: %s" % ("모두 통과" if failures == 0 else "%d개 실패" % failures))
	quit(1 if failures > 0 else 0)


## 시험용 군대: 모든 병사의 능력이 같고 백부장 통솔 50. 첫 백인단 지휘관만 general 통솔의 장군 (음수면 장군 없음)
func _army(world: World, city: int, side: int, count: int, general: float) -> Array[BattleUnit]:
	var store := world.store
	var units := ArmyBuilder.build(world, city, count, side)
	for u in units:
		u.morale = 80.0
		for id in u.members:
			store.might[id] = 40
			store.stamina[id] = 100
			store.leadership[id] = 50
			store.rank[id] = Rank.COMMONER
		store.rank[u.commander_id()] = Rank.CENTURION
	if general >= 0.0:
		store.rank[units[0].commander_id()] = Rank.GENERAL
		store.leadership[units[0].commander_id()] = general
	return units


func _battle(seed_value: int, count: int, g0: float, g1: float) -> Battle:
	var world := World.create_new(300, GameConfig.TESTBED_CITY_COUNT)
	world.rng.seed = seed_value
	return Battle.create_from_units(world, [0, 1], _army(world, 0, 0, count, g0), _army(world, 1, 1, count, g1))


## 군은 최대 5천 명, 천인대는 최대 1천 명. 모든 백인단이 하나씩에만 속함
func _check_groups() -> void:
	print("[편성]")
	var world := World.create_new(300, GameConfig.TESTBED_CITY_COUNT)
	for n in [7, 12, 50, 120]:
		var list: Array[BattleUnit] = []
		for i in n:  # 사람 한 명짜리 백인단 (묶는 규칙만 봄)
			var u := BattleUnit.new()
			u.members.append(i)
			u.alive.append(1)
			u.commander = 0
			world.store.rank[i] = Rank.CENTURION
			list.append(u)
		var groups := BattleCommand.organize(world.store, list)
		var corps := groups.filter(func(g): return g.corps)
		var regiments := groups.filter(func(g): return not g.corps)
		var sizes_ok: bool = corps.all(func(g): return g.companies.size() <= 50) and regiments.all(func(g): return g.companies.size() <= 10)
		var in_corps := 0
		var in_regiment := 0
		for g in groups:
			if g.corps:
				in_corps += g.companies.size()
			else:
				in_regiment += g.companies.size()
		_expect("백인단 %d개" % n, sizes_ok and in_corps == n and in_regiment == n and corps.size() == ceili(n / 50.0),
				"군 %d개, 천인대 %d개" % [corps.size(), regiments.size()])
		_expect("장군 계급이 없는 1천 명 이하는 천인장만", corps.all(func(g): return (g.leader >= 0) == (n > 10)), "")


## 통솔 몫: 백부장 > 천인장, 대리는 절반, 모두 같으면 그대로, 네 가지에 모두 미침
func _check_shares() -> void:
	print("[통솔이 미치는 몫]")
	var b := _battle(1, 1500, 90.0, 50.0)
	var store := b.world.store
	var c: BattleUnit = b.companies.filter(func(u): return u.side == 0 and not BattleCommand.leads_group(u))[0]
	var other: BattleUnit = b.companies.filter(func(u): return u.side == 1 and not BattleCommand.leads_group(u))[0]
	_expect("지휘관이 모두 같으면 그대로", is_equal_approx(BattleCommand.lead(store, other), 50.0), "")
	var high := BattleCommand.lead(store, c)
	_expect("장군 통솔이 백인단에 섞임", is_equal_approx(high, 50.0 + 40.0 * GameConfig.COMMAND_CORPS_SHARE), "%.1f" % high)
	_expect("낮은 장군은 늦게 따르고 사기를 더 잃고 대열이 흐트러짐", _compare(b, c), "")
	# 천인장 몫은 백부장보다 적음
	store.leadership[c.corps.leader] = 50
	store.leadership[c.regiment.leader] = 90
	var acting := BattleCommand.lead(store, c) - 50.0
	c.regiment.real = true
	var chiliarch := BattleCommand.lead(store, c) - 50.0
	store.leadership[c.regiment.leader] = 50
	store.leadership[c.commander_id()] = 90
	var centurion := BattleCommand.lead(store, c) - 50.0
	_expect("천인장은 백부장보다 적게, 대리는 더 적게", centurion > chiliarch and chiliarch > acting and acting > 0.0,
			"백부장 +%.1f, 천인장 +%.1f, 대리 천인장 +%.1f" % [centurion, chiliarch, acting])


func _compare(b: Battle, c: BattleUnit) -> bool:
	var store := b.world.store
	var out := []
	for v in [95, 5]:
		store.leadership[c.corps.leader] = v
		out.append([BattleTactics.reaction_ticks(b, c), BattleTactics.morale_loss_factor(b, c), BattleLine.discipline(store, c)])
	store.leadership[c.corps.leader] = 90
	return out[0][0] < out[1][0] and out[0][1] < out[1][1] and out[0][2] > out[1][2]


## 장군은 제 백인단 맨 뒤 십에 있고, 쓰러지면 그 군만 흔들리고 다음 사람이 이어받음
func _check_fall() -> void:
	print("[장군이 쓰러지면]")
	var b := _battle(2, 1500, 90.0, 50.0)
	var corps: BattleCommand.Group = b.command.filter(func(g): return g.corps and g.company.side == 0)[0]
	var old := corps.leader
	var last: BattleUnit = corps.company.squads[-1]
	_expect("장군은 제 백인단 맨 뒤 십에 있음", last.members.has(old), "")
	var far: BattleUnit = b.companies.filter(func(u): return u.side == 0 and u != corps.company)[0]
	var enemy: BattleUnit = b.companies.filter(func(u): return u.side == 1)[0]
	var before := [far.squads[0].morale, enemy.squads[0].morale]
	b.kill_member(last, last.members.find(old))
	BattleCommand.update(b)
	var lost: float = before[0] - far.squads[0].morale
	_expect("다른 백인단도 흔들리고 적은 그대로", lost >= GameConfig.MORALE_LOSS_GENERAL and enemy.squads[0].morale == before[1], "사기 -%.0f" % lost)
	_expect("남은 백부장이 대리로 이어받음", corps.leader >= 0 and corps.leader != old and not corps.real and b.generals_lost[0] == 1, "")
	b.run_to_end()
	_expect("전투가 끝나면 묶음이 풀림", b.companies.all(func(u): return u.corps == null and u.regiment == null), "")


## 출정 때 정한 사람이 장군을 맡음 (계급이 낮아도 대리로)
func _check_appoint() -> void:
	print("[장군 임명]")
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var from := -1
	var target := -1
	for c in world.cities:
		for n in c.neighbors:
			if c.realm >= 0 and world.cities[n].realm != c.realm and Commandery.soldiers(world, c.id) >= 1500:
				from = c.id
				target = n
	var list := BattleCommand.candidates(world, from, 12)
	var pick := list[list.size() - 1]
	world.cities[from].food = 1.0e9
	var army := Expedition.dispatch(world, from, 1200, target, false, -1, 0, 0, false, false, false, pick)
	_expect("출정함", army != null, Expedition.problem(world, from, 1200, target))
	if army == null:
		return
	var corps := BattleCommand.organize(world.store, army.units)[0]
	_expect("고른 사람이 장군을 맡음", corps.leader == pick and corps.real == (world.store.rank[pick] == Rank.GENERAL), world.store.names[pick])


## 같은 병사 1500 대 1500, 장군 통솔만 90 대 20. 자리를 바꿔 가며 12번
func _check_impact() -> void:
	print("[실제 전투]")
	var lost := [0, 0]
	var win := 0
	for s in 12:
		var flip := s % 2
		var b := _battle(50 + s / 2, 1500, 20.0 if flip else 90.0, 90.0 if flip else 20.0)
		b.run_to_end()
		win += 1 if b.winner == flip else 0
		for k in 2:
			lost[k ^ flip] += b.killed[k] + b.captured[k] + b.fled[k]
	_expect("장군 통솔이 높은 쪽이 병사를 덜 잃음", lost[0] < lost[1] * 0.95, "12번 중 %d승, 잃은 병사 %d 대 %d" % [win, lost[0], lost[1]])


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
