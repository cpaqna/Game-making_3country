extends SceneTree
## 출정 군량과 추가 수레대 점검 (사용자 결정 2027-01-02): 정한 일수만큼 실림·수레와 짐꾼·적으면 수레 없음·한도·배·
## 직접 보낸 수레대가 길을 걸어 닿음·저절로 부르기와 겹치지 않음·끄기·군량 부족 알림. 전국의 현 지도 사용.
## 실행: godot --headless --path . --script res://tools/provision_check.gd   (약 40초, 실패 시 종료코드 1)

var _failed := 0
var world: World
var base := -1
var target := -1


func _init() -> void:
	world = World.create_new(190)
	EconomySystem.take_census(world)
	_pick_base()
	_check_days()
	_check_limits()
	_check_boats()
	_check_send()
	_check_auto()
	_check_watch()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 현이 여럿인 내 군과, 길로 이어진 남의 땅
func _pick_base() -> void:
	for c in Commandery.bases_of(world, world.player_realm):
		if Commandery.soldiers(world, c) >= 400 and Commandery.group(world, c).size() > 2:
			base = c
	for c in Commandery.group(world, base):
		world.cities[c].food = 300000.0
		for n in world.cities[c].neighbors:
			if world.cities[n].realm != world.player_realm:
				target = n
	print("떠나는 성 %s → %s" % [world.cities[base].name, world.cities[target].name])


func _go(count: int, days: int, cavalry: int = 0) -> Army:
	return Expedition.dispatch(world, base, count, target, true, -1, cavalry, 0, false, false, false, -1, [], days)


func _clear() -> void:
	for a in world.war.armies:
		for pid in a.member_ids():
			world.store.set_army(pid, PopulationStore.NO_ID)
		for pid in a.crew:
			world.store.set_army(pid, PopulationStore.NO_ID)
	world.war.armies.clear()
	EconomySystem.take_census(world)
	for c in Commandery.group(world, base):
		world.cities[c].food = 300000.0


func _check_days() -> void:
	print("[며칠분을 가져갈지]")
	var before := 0
	for d in [5, 20, 40, 70]:
		var f0 := Commandery.food(world, base)
		var a := _go(300, d)
		var paid := f0 - Commandery.food(world, base) - 300 * GameConfig.DISPATCH_FOOD_PER_SOLDIER
		_expect("%d일분을 고르면 %d일분" % [d, d], absf(a.food_days() - d) < 0.6, "%.1f일분 · 수레 %d대" % [a.food_days(), a.carts])
		_expect("실은 만큼 비축에서 빠짐", absf(paid - a.food) < 1.0, "%d" % int(paid))
		if d == 5:
			_expect("병사가 지고 갈 만큼이면 수레 없이 빠르게", a.carts == 0 and a.speed_factor() == 1.0)
		else:
			_expect("많을수록 수레가 늚, 수레마다 짐꾼", a.carts > before and a.crew.size() == a.carts * GameConfig.CART_CREW)
		var p := Provisions.plan(300, 0, d, {}, 9999, 1e9)
		_expect("출정 창의 어림과 같음", p.carts == a.carts and absf(p.food - a.food) < 1.0, "%d대" % p.carts)
		before = a.carts
		_clear()


func _check_limits() -> void:
	print("[한도]")
	var most := Provisions.max_days(1000, 0, {}, 60, 1e9)
	_expect("꾸릴 수 있는 수레까지만", Provisions.carts_for(1000, 0, most) <= 60 and Provisions.carts_for(1000, 0, most + 1) > 60, "수레 60대로 %d일분" % most)
	var poor := Provisions.max_days(1000, 0, {}, 9999, 40000.0)
	_expect("비축의 절반까지만", Provisions.plan(1000, 0, poor, {}, 9999, 40000.0).food <= 20000.0, "비축 4만으로 %d일분" % poor)
	_expect("기병은 말이 먹는 만큼 수레가 더 듦", Provisions.carts_for(300, 300, 30) > Provisions.carts_for(300, 0, 30))


func _check_boats() -> void:
	print("[배에 싣기]")
	var route := {"all_boat": true, "days": 10.0, "boats": 999, "fleet": 999}
	var few := RiverMarch.needs(route, 400, 0, true, 15)
	var many := RiverMarch.needs(route, 400, 0, true, 60)
	_expect("오래 먹을수록 군량 배가 늚", many.food_boats > few.food_boats and many.boats == RiverMarch.boats_for(400, 0) + many.food_boats, "%d → %d척" % [few.food_boats, many.food_boats])
	var eat := Provisions.daily(400, 0, 0, many.boats)
	_expect("배 자리가 60일분에 넉넉함", Provisions.carried(400) + many.food_boats * GameConfig.BOAT_CAPACITY >= 60 * eat)
	route.all_boat = false
	var carts := RiverMarch.needs(route, 400, 0, true, 40)
	_expect("내려서 걸으면 수레를 싣고 감", carts.carts > 0 and carts.boats > RiverMarch.boats_for(400, 0), "수레 %d대 · 배 %d척" % [carts.carts, carts.boats])


## 길만 걷고 먹게 하여 하루씩
func _day() -> void:
	world.today += 1
	for a in world.war.armies:
		a.trail.clear()
	for a in world.war.armies.duplicate():
		if a.is_convoy():
			if a.state == Army.State.MARCH:
				Convoys.march(world, a)
		else:
			WarSystem._supply(world, a)
	Convoys.find_meetings(world)
	world.war.armies = world.war.armies.filter(func(a: Army) -> bool: return a.state != Army.State.DONE)


## 목표 성 앞에 진을 친 군대 (포위 중이라 치고 세워 둠)
func _camped(days: int) -> Army:
	var a := _go(300, days)
	a.contingents.clear()
	a.leg = a.path.size() - 1
	a.progress = 0.0
	a.state = Army.State.WAIT
	return a


func _check_send() -> void:
	print("[추가 수레대]")
	var a := _camped(12)
	var list := SupplyRequest.options(world, a)
	_expect("보낼 수 있는 성이 빨리 닿는 순으로", list.size() > 1 and list[0].days <= list[1].days, "%d곳" % list.size())
	var o := list[0]
	for x in list:
		if x.days > 1.5 and not x.relay and not x.boat:
			o = x
			break
	var city := world.cities[o.src]
	var f0 := city.food
	var want := minf(20 * a.daily_food(), o.most)
	var convoy := SupplyRequest.send(world, a, o.src, want)
	_expect("고른 성에서 수레대가 떠남", convoy != null and convoy.home_city == o.src and convoy.cargo >= want - 1.0 and convoy.by_hand,
			"%s 수레 %d대 · 군량 %d" % [city.name, convoy.carts, int(convoy.cargo)])
	_expect("그 성 비축에서 나감", absf(f0 - city.food - convoy.food - convoy.cargo) < 1.0)
	var eta := SupplyRequest.eta(world, convoy, a)
	var pos := convoy.world_pos(world)
	var cargo := convoy.cargo
	var moved := false
	var days := 0
	while SupplyRequest.incoming(world, a).size() > 0 and days < 60:
		var food := a.food
		_day()
		days += 1
		if days == 1:
			moved = convoy.world_pos(world) != pos
		if convoy.cargo <= 0.0:
			_expect("군대에 군량을 건넴", absf(a.food - food - cargo + a.daily_food()) < 1.0, "%d일 만에, 이제 %.0f일분" % [days, a.food_days()])
	_expect("지도에서 날마다 움직임", moved)
	_expect("알려 준 도착일과 맞음", absf(days - eta) <= 1.0, "%.1f일 예상, %d일" % [eta, days])
	_expect("짐을 건네고 빈 수레로 돌아감", convoy.cargo <= 0.0 and convoy.mission == Army.Mission.RETURN or convoy.state == Army.State.DONE)
	_clear()


func _check_auto() -> void:
	print("[저절로 부르는 수송대와 함께]")
	var a := _camped(7)
	a.auto_supply = false
	Convoys.order_convoys(world)
	_expect("끄면 저절로 안 부름", SupplyRequest.incoming(world, a).is_empty())
	a.auto_supply = true
	var o := SupplyRequest.options(world, a)[0]
	SupplyRequest.send(world, a, o.src, minf(60 * a.daily_food(), o.most))
	var enough := SupplyRequest.expected_days(world, a) >= GameConfig.SUPPLY_REORDER_DAYS + Convoys.lead_days(world, a)
	Convoys.order_convoys(world)
	_expect("직접 보낸 것이 넉넉하면 더 안 부름", enough and SupplyRequest.incoming(world, a).size() == 1, "%.0f일분 예상" % SupplyRequest.expected_days(world, a))
	_clear()
	a = _camped(5)
	a.food = a.daily_food() * 3
	SupplyRequest.send(world, a, o.src, 1.0)
	Convoys.order_convoys(world)
	_expect("직접 보낸 것이 모자라면 저절로도 부름", SupplyRequest.incoming(world, a).size() > 1, "%d개" % SupplyRequest.incoming(world, a).size())
	_clear()


func _check_watch() -> void:
	print("[군량 부족 알림]")
	var a := _camped(20)
	a.auto_supply = false
	var n := world.war.report_serial
	SupplyRequest.watch(world)
	_expect("넉넉하면 조용함", world.war.report_serial == n)
	a.food = a.daily_food() * 4
	SupplyRequest.watch(world)
	SupplyRequest.watch(world)
	_expect("바닥나 가면 한 번만 알림", world.war.report_serial == n + 1 and world.war.reports[0].army == a.id, world.war.reports[0].text)
	a.food_warned = false
	var o := SupplyRequest.options(world, a)[0]
	SupplyRequest.send(world, a, o.src, minf(20 * a.daily_food(), o.most))
	SupplyRequest.watch(world)
	_expect("제때 닿을 수레대가 있으면 조용함", world.war.report_serial == n + 1, "%.1f일 뒤" % o.days)
	_clear()
