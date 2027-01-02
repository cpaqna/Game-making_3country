extends SceneTree
## 이 파일이 하는 일: 천인장·장군의 지휘(BattleCommand)를 점검합니다. (사용자 결정 2027-01-01)
## 실행: godot --headless --path . --script res://tools/command_check.gd   (약 30초. 실패하면 종료코드 1)

const Rank := PopulationStore.Rank
const State := BattleUnit.State
var failures := 0


func _init() -> void:
	_check_groups()
	_check_shares()
	_check_rank()
	_check_fall()
	_check_appoint()
	_check_officers()
	_check_plan()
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
			store.experience[id] = 40.0
		for i in range(1, 10):
			store.rank[u.members[i]] = Rank.SQUAD_LEADER
		store.rank[u.commander_id()] = Rank.CENTURION
	for k in range(1, 1 + ceili(units.size() / 10.0)):
		store.rank[units[k].commander_id()] = Rank.CHILIARCH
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
		_expect("백부장뿐이면 장군·천인장 자리는 빔 (1천 명 넘으면 있어야 하는 자리)",
				groups.all(func(g): return g.leader < 0) and corps.all(func(g): return g.needed == (n > 10)), "")


## 지휘력 몫: 십인장 5 · 백부장 50 · 천인장 30 · 장군 15
func _check_shares() -> void:
	print("[지휘력의 몫]")
	var b := _battle(1, 1500, 50.0, 50.0)
	var store := b.world.store
	var c: BattleUnit = b.companies.filter(func(u): return u.side == 0 and not BattleCommand.leads_group(u))[0]
	var sq: BattleUnit = c.squads[2]
	for id in c.members:
		store.might[id] = 50
	_expect("모두 같으면 그대로", is_equal_approx(BattleCommand.lead(store, sq), 50.0), "%.1f" % BattleCommand.lead(store, sq))
	_expect("낮은 장군은 사기를 더 잃고 대열이 흐트러짐", _compare(b, c), "")
	store.leadership[c.corps.leader] = 50
	var out := []
	var base := BattleCommand.power_mult(store, sq)
	var stronger := true
	var loss := BattleTactics.morale_loss_factor(b, sq)
	for id in [sq.members[sq.sergeant], c.commander_id(), c.regiment.leader, c.corps.leader]:
		store.leadership[id] = 90
		store.might[id] = 90
		out.append(BattleCommand.lead(store, sq) - 50.0)
		stronger = stronger and BattleCommand.power_mult(store, sq) > base and BattleTactics.morale_loss_factor(b, sq) < loss
		store.leadership[id] = 50
		store.might[id] = 50
	var want := [2.0, 20.0, 12.0, 6.0]  # 40 × 몫
	_expect("십인장 5, 백부장 50, 천인장 30, 장군 15", range(4).all(func(k): return absf(out[k] - want[k]) < 0.01), str(out))
	_expect("네 사람 모두 병사의 전투력을 올리고 사기를 받침", stronger, "")
	# 대열 유지는 네 사람의 통솔과 경험만
	var k0 := BattleLine.discipline(store, c)
	store.experience[c.commander_id()] = 90.0
	var k1 := BattleLine.discipline(store, c)
	store.experience[c.commander_id()] = 40.0
	for j in c.members.size():
		if store.rank[c.members[j]] == Rank.COMMONER:
			store.experience[c.members[j]] = 90.0
	var k2 := BattleLine.discipline(store, c)
	for j in c.members.size():
		store.experience[c.members[j]] = 40.0
	_expect("대열 유지는 지휘관의 경험으로 오르고 평병사 경험으로는 그대로", k1 > k0 and is_equal_approx(k2, k0), "%.2f → %.2f" % [k0, k1])
	# 병사 개인: 무력 · 전투 경험 · 사기
	var i := 3
	var id := sq.members[i]
	var p0 := BattleCombat.power(store, sq, i, 1.0, b.world.today)
	store.set_experience(id, 60.0)
	var p1 := BattleCombat.power(store, sq, i, 1.0, b.world.today)
	store.set_experience(id, 40.0)
	store.might[id] = 75
	var p2 := BattleCombat.power(store, sq, i, 1.0, b.world.today)
	_expect("전투 경험과 무력이 개인 전투력을 올림", p1 > p0 * 1.05 and p2 > p0 * 1.4, "%.0f → 경험 60: %.0f, 무력 75: %.0f" % [p0, p1, p2])


## 계급이 모자라면 직을 못 맡고, 전투 중에 모두 전사했을 때만 대신 맡음
func _check_rank() -> void:
	print("[계급과 직]")
	var world := World.create_new(300, GameConfig.TESTBED_CITY_COUNT)
	var store := world.store
	var mine := _army(world, 0, 0, 1500, -1.0)
	store.leadership[mine[4].commander_id()] = 99  # 통솔만 높은 백부장
	store.rank[mine[5].commander_id()] = Rank.SQUAD_LEADER
	store.leadership[mine[5].commander_id()] = 99  # 백부장이 아닌 백인단 으뜸
	var b := Battle.create_from_units(world, [0, 1], mine, _army(world, 1, 1, 1500, 50.0))
	var corps: BattleCommand.Group = b.command.filter(func(g): return g.corps and g.company.side == 0 if g.company != null else g.corps)[0]
	_expect("장군 계급이 없으면 장군 자리는 빔", corps.leader < 0 and corps.needed, "")
	_expect("백부장 계급이 아니면 백부장 자리는 빔", is_equal_approx(float(BattleCommand.captain(store, mine[5])), -1.0), "")
	_expect("빈자리만큼 지휘력이 낮음", BattleCommand.lead(store, mine[6]) < 50.0, "%.1f" % BattleCommand.lead(store, mine[6]))
	var regiment: BattleCommand.Group = mine[0].regiment
	var chief := regiment.company
	var at := chief.commander
	# 살아서 달아나면 빈자리
	for sq: BattleUnit in chief.squads:
		sq.state = BattleUnit.State.ROUT
	chief.state = BattleUnit.State.ROUT
	BattleCommand.update(b)
	_expect("천인장이 달아나 살아 있으면 아무도 대신 못 맡음", regiment.leader < 0, "")
	for sq: BattleUnit in chief.squads:
		if sq.parent_idx.has(at):
			b.kill_member(sq, sq.parent_idx.find(at))
	BattleCommand.update(b)
	_expect("모두 전사하면 백부장이 대신 맡음", regiment.leader >= 0 and not regiment.real and store.rank[regiment.leader] < Rank.CHILIARCH, "")
	# 백부장이 전사하면 그 백인단에서 대신 맡음 / 십인장도 같음
	var c := mine[6]
	for sq: BattleUnit in c.squads:
		if sq.parent_idx.has(c.commander):
			b.kill_member(sq, sq.parent_idx.find(c.commander))
			break
	_expect("백부장이 전사하면 계급이 모자라도 이어받음", c.acting and BattleCommand.captain(store, c) == c.commander_id(), "")
	var squad: BattleUnit = c.squads[3]
	var first := squad.sergeant
	b.kill_member(squad, first)
	_expect("십인장이 전사하면 십에서 이어받음", first >= 0 and squad.sergeant >= 0 and squad.sergeant != first, "")


func _compare(b: Battle, c: BattleUnit) -> bool:
	var store := b.world.store
	var out := []
	for v in [95, 5]:
		store.leadership[c.corps.leader] = v
		out.append([BattleTactics.morale_loss_factor(b, c), BattleLine.discipline(store, c)])
	store.leadership[c.corps.leader] = 90
	return out[0][0] < out[1][0] and out[0][1] > out[1][1]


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
	_expect("남은 천인장이 이어받음", corps.leader >= 0 and corps.leader != old and not corps.real and b.generals_lost[0] == 1, "")
	b.run_to_end()
	_expect("전투가 끝나면 묶음이 풀림", b.companies.all(func(u): return u.corps == null and u.regiment == null), "")


## 출정 때 정한 사람이 계급에 맞는 직을 맡음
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
	var seniors := Array(list).filter(func(id): return world.store.rank[id] >= Rank.CHILIARCH)
	var pick: int = seniors[-1]
	world.cities[from].food = 1.0e9
	var army := Expedition.dispatch(world, from, 1200, target, false, -1, 0, 0, false, false, false, pick)
	_expect("출정함", army != null, Expedition.problem(world, from, 1200, target))
	if army == null:
		return
	var groups := BattleCommand.organize(world.store, army.units)
	_expect("고른 사람이 장군이나 천인장을 맡음", groups.any(func(g): return g.leader == pick and g.real), world.store.names[pick])
	_expect("백부장 이상만 고를 수 있음", Array(list).all(func(id): return world.store.rank[id] >= Rank.CENTURION), "%d명" % list.size())


## 병력에 맞는 만큼만 장교가 따라감 (사용자 지적 2027-01-02: 백 명을 보냈는데 백부장이 거의 다 감)
func _check_officers() -> void:
	print("[따라가는 장교 수]")
	for men: int in [30, 100, 300, 1200]:
		var world := World.create_new(190, GameConfig.NO_COUNTIES)
		var store := world.store
		var best := world.cities[0]
		for c in world.cities:
			if c.realm >= 0 and c.census.soldiers > best.census.soldiers:
				best = c
		var target: int = best.neighbors[0]
		best.food = 1.0e9
		var centurion := -1
		for id in BattleCommand.candidates(world, best.id, 999):
			if store.rank[id] == Rank.CENTURION and id != best.governor:
				centurion = id
		var army := Expedition.dispatch(world, best.id, men, target, false, -1, 0, 0, false, false, false, centurion if men <= 100 else -1)
		_expect("%d명 출정함" % men, army != null and army.alive_count() == men, Expedition.problem(world, best.id, men, target))
		if army == null:
			continue
		var n := {}
		for id in army.member_ids():
			n[store.rank[id]] = int(n.get(store.rank[id], 0)) + 1
		var chiefs: int = n.get(Rank.CENTURION, 0) + n.get(Rank.CHILIARCH, 0) + n.get(Rank.GENERAL, 0)
		_expect("지휘관은 부대마다 하나, 십인장은 열에 하나", chiefs <= army.units.size() and n.get(Rank.SQUAD_LEADER, 0) <= ceili(men / 10.0),
				"백인단 %d · 장군 %d · 천인장 %d · 백부장 %d · 십인장 %d" % [army.units.size(), n.get(Rank.GENERAL, 0), n.get(Rank.CHILIARCH, 0), n.get(Rank.CENTURION, 0), n.get(Rank.SQUAD_LEADER, 0)])
		if men <= 100:
			_expect("고른 백부장이 이끌고 나감", centurion >= 0 and army.units[0].commander_id() == centurion and army.units[0].chief, "")
		_expect("태수는 성에 남음", store.army_id[best.governor] < 0, "")
		_expect("백부장이 이끄는 부대", army.units.all(func(u): return store.rank[u.commander_id()] >= Rank.CENTURION), "")


## 지휘관을 골라 보냄 (사용자 요청 2027-01-02, OfficerPlan): 부대마다 백부장과 천인장, 비운 자리는 저절로, 다른 현에 사는 사람도
func _check_plan() -> void:
	print("[지휘관 고르기]")
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var store := world.store
	var best := world.cities[0]
	for c in world.cities:
		if c.realm >= 0 and c.census.soldiers > best.census.soldiers:
			best = c
	var target: int = best.neighbors[0]
	best.food = 1.0e9
	best.horses = 1000
	var list := BattleCommand.candidates(world, best.id, 999)
	var low: Array[int] = []  # 통솔이 낮은 백부장들 (저절로는 안 뽑힐 사람)
	for i in range(list.size() - 1, -1, -1):
		if store.rank[list[i]] == Rank.CENTURION and low.size() < 3:
			low.append(list[i])
	var chiliarch := -1  # 통솔이 가장 낮은 천인장
	for id in list:
		if store.rank[id] == Rank.CHILIARCH:
			chiliarch = id
	if chiliarch < 0:
		chiliarch = low.pop_back()
		store.rank[chiliarch] = Rank.CHILIARCH
	var plan := OfficerPlan.new()
	var kinds := ArmyBuilder.unit_kinds(620, 120, 100)
	plan.set_post(OfficerPlan.Post.CAPTAIN, 1, low[0], kinds.size())
	plan.set_post(OfficerPlan.Post.CAPTAIN, kinds.size() - 1, low[1], kinds.size())
	plan.set_post(OfficerPlan.Post.CHILIARCH, 0, chiliarch, kinds.size())
	var army := Expedition.dispatch(world, best.id, 620, target, false, -1, 120, 100, false, false, false, -1, [], 0, plan)
	_expect("고른 백부장이 고른 부대를 이끎", army != null and army.units.size() == kinds.size() and army.alive_count() == 620
			and army.units[1].commander_id() == low[0] and army.units[1].cavalry and army.units[-1].commander_id() == low[1] and army.units[-1].archer,
			"부대 %d개: %s" % [kinds.size(), ", ".join(kinds)])
	var regiments := BattleCommand.organize(store, army.units).filter(func(g): return not g.corps)
	_expect("고른 천인장이 천인대를 맡음", regiments.size() == 1 and regiments[0].leader == chiliarch and regiments[0].real, store.names[regiments[0].leader])
	_expect("비운 부대는 저절로 백부장이 이끎", army.units.all(func(u): return store.rank[u.commander_id()] >= Rank.CENTURION), "")
	var officers := 0
	for id in army.member_ids():
		officers += 1 if store.rank[id] >= Rank.CENTURION else 0
	_expect("지휘관은 여전히 부대마다 하나", officers == army.units.size(), "%d명" % officers)
	# 총지휘와 천인장을 따로 고르면 천인장 자리는 천인장으로 고른 사람 것
	army.units[0].chief = true
	store.rank[army.units[0].commander_id()] = Rank.GENERAL
	var both := BattleCommand.organize(store, army.units)
	_expect("총지휘와 천인장이 따로 맡음", both[0].leader == army.units[0].commander_id() and both[1].leader == chiliarch, "")
	# 명단 다루기: 사람이 부대보다 많아지지 않고, 병력이 바뀌면 같은 병종의 부대를 따라감
	var p := OfficerPlan.of(7)
	p.set_post(OfficerPlan.Post.CAPTAIN, 0, 8, 1)
	_expect("부대 하나면 백부장이 곧 이끄는 사람", p.general == -1 and p.captains == {0: 8}, "")
	p.refit(["창병"], ["기병", "창병", "궁병"], 1)
	_expect("기병이 더해지면 창병 부대를 따라감", p.captains == {1: 8}, str(p.captains))
	p.set_post(OfficerPlan.Post.CAPTAIN, 2, 8, 3)
	_expect("한 사람은 부대 하나만", p.captains == {2: 8}, str(p.captains))
	p.set_post(OfficerPlan.Post.GENERAL, 0, 9, 3)
	_expect("총지휘는 비어 있는 앞 부대를 맡음", p.seats(3) == {2: 8, 0: 9}, str(p.seats(3)))
	# 징발하지 않은 현에 사는 백부장도 혼자 걸어와 이끎
	var counties := World.create_new(191)
	for id in Realms.cities_of(counties, 0):
		var city := counties.cities[id]
		if city.census.soldiers < 20 or Commandery.group(counties, id).size() < 2:
			continue
		var from_other := -1
		for pid in BattleCommand.candidates(counties, id, 999):
			if counties.store.city_id[pid] != id:
				from_other = pid
		if from_other < 0:
			continue
		city.food = 1.0e9
		var goal := -1
		for n in counties.cities:
			if n.realm != city.realm and Realms.route_days(counties, id, n.id) > 0.0:
				goal = n.id
				break
		var one := OfficerPlan.new()
		one.set_post(OfficerPlan.Post.CAPTAIN, 0, from_other, 1)
		var small := Expedition.dispatch(counties, id, 20, goal, false, -1, 0, 0, false, false, false, -1, [id], 0, one)
		_expect("다른 현의 백부장이 걸어와 이끎", small != null and small.alive_count() == 20 and small.units[0].commander_id() == from_other,
				"%s에서 20명, 백부장은 %s" % [city.name, counties.cities[counties.store.city_id[from_other]].name])
		return
	_expect("다른 현의 백부장이 걸어와 이끎", false, "시험할 현을 못 찾음")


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
