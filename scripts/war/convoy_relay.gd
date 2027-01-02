class_name ConvoyRelay
extends RefCounted
## 갈아 싣기: 배로 온 짐을 나루에서 수레로, 수레로 온 짐을 배로 옮겨 이어 보냄 (2026-12-24, 길 고르기는 SupplyRoute)


## 갈아 싣는 나루에 닿음: 짐을 그 성 창고에 부리고, 그 성의 짐꾼(배)이 그만큼을 이어서 나름 (남은 길은 지금 형편으로 다시 고름).
## 짐꾼이 모자라 못 실은 몫은 창고에 남음 → 군대가 다시 주문하면 여기서 떠남. 짐을 부린 수송대는 돌아감
static func run(world: World, convoy: Army, node: int) -> void:
	if world.cities[node].realm != convoy.realm or world.war.besieged(node):
		Convoys._go_home(world, convoy, node)  # 나루가 넘어가거나 포위됨 → 싣고 돌아감
		return
	var cargo := convoy.cargo
	world.cities[node].move_food(cargo, FoodBook.Why.RECEIVED)
	convoy.cargo = 0.0
	if convoy.supply_city >= 0:
		var before := world.war.armies.size()
		ReliefConvoys.send(world, node, convoy.supply_city, cargo)
		for i in range(before, world.war.armies.size()):
			world.war.armies[i].by_hand = convoy.by_hand
	else:
		_relay_to(world, convoy, node, cargo)
	Convoys._go_home(world, convoy, node)


static func _relay_to(world: World, convoy: Army, node: int, cargo: float) -> void:
	var depot := world.war.find_depot(convoy.supply_depot) if convoy.supply_depot != Convoys.NO_TARGET else null
	var target := world.war.find_army(convoy.supply_for) if depot == null else null
	if depot == null and (target == null or target.state == Army.State.DONE):
		return  # 받을 군대·영채가 사라짐 → 짐은 나루 창고에
	var ends: Array[int] = []
	ends.append_array([depot.a, depot.b] if depot != null else [target.anchor_city()])
	var best := {}
	for e in ends:
		var route := SupplyRoute.plan(world, e, convoy.realm, depot != null)
		var mode := route.best_mode(node)
		if mode >= 0 and (best.is_empty() or route.days(node, mode) < best.days):
			best = Convoys._leg_from(world, route, node, mode, depot)
	if best.is_empty():
		return
	var load := Convoys.load_of(best.boat, best.leg_days)
	if load.net >= load.cap * GameConfig.SUPPLY_MIN_NET and Convoys._send(world, convoy.realm, best, depot, cargo * load.net / load.cap, load, convoy.supply_for, depot if depot != null else target, 1.0) > 0.0:
		world.war.armies[-1].by_hand = convoy.by_hand
