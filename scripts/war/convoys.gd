class_name Convoys
extends RefCounted
## 수송대: 뒤쪽 도시에서 앞쪽 군대·영채로 군량을 나르는 흐름 (Phase 4-⑤)
##
## [언제] 군대의 군량이 (SUPPLY_REORDER_DAYS + 수송대가 닿는 날) 일분보다 적고 가까운 영채에서 꺼낼 수도 없을 때,
##        또는 영채의 군량이 (근처 군대 소비 × DEPOT_REORDER_DAYS)보다 적을 때
## [어디서] 내 도시만 지나는 길로 이어진 가장 가까운 내 도시 (모자라면 그 둘레 CONVOY_MAX_CITIES 곳까지 나눠서)
## [무엇으로] 배로 갈 수 있는 데까지 배(많이 실음, 하류로 빠름), 나머지는 소 수레. 나루에 닿으면 그 성에서 갈아 실음 (SupplyRoute, ConvoyRelay)
## [얼마나] 수송인은 오가는 길 내내 먹음 → 멀수록 실제로 닿는 양이 줄고, 너무 멀면 보낼 수 없음
## [어떻게] 도시에 닿거나 같은 길에서 군대·영채를 만나면 건네고, 빈 수레로 돌아옴.
##          길에서 적군(행군 중이거나 영채 수비대)을 만나면 약탈당함 (Supply.raid)

const NO_TARGET := -1


static func order_convoys(world: World) -> void:
	for army in world.war.armies:
		if army.is_convoy() or army.sally or army.state == Army.State.DONE or army.mission != Army.Mission.ATTACK or not army.auto_supply:
			continue
		# 수송대가 닿는 데 걸리는 날만큼 미리 주문 (멀리 있는 군대가 수송대를 기다리며 굶지 않게, 2026-12-19)
		if army.food_days() >= GameConfig.SUPPLY_REORDER_DAYS + GameConfig.SUPPLY_LEAD_MAX_DAYS \
				or _has_convoy(world, army.id, NO_TARGET):
			continue
		if SupplyRequest.expected_days(world, army) >= GameConfig.SUPPLY_REORDER_DAYS + lead_days(world, army):
			continue
		if Depots.nearest_with_food(world, army) != null:
			continue  # 가까운 영채에서 꺼내 먹음
		send_to_army(world, army)
	for depot in world.war.depots:
		if depot.food >= Depots.reorder_level(world, depot) or _has_convoy(world, NO_TARGET, depot.id):
			continue
		send_to_depot(world, depot)


## 가장 가까운 내 도시에서 이 군대(가 향하는 도시)까지 걸리는 날 (수레·배 중 빠른 쪽, 최대 SUPPLY_LEAD_MAX_DAYS)
static func lead_days(world: World, army: Army) -> float:
	var best := float(GameConfig.SUPPLY_LEAD_MAX_DAYS)
	# 성마다 따로 길을 찾지 않고, 목적지에서 거꾸로 한 번만 퍼져 나가며 잼 (2026-12-24)
	var route := SupplyRoute.plan(world, army.anchor_city(), army.realm)
	for c in Realms.cities_of(world, army.realm):
		best = minf(best, route.best_days(c))
	return best


static func _has_convoy(world: World, army_id: int, depot_id: int) -> bool:
	for a in world.war.armies:
		if not a.is_convoy() or a.by_hand or a.state == Army.State.DONE or a.mission != Army.Mission.SUPPLY:
			continue
		if (army_id != NO_TARGET and a.supply_for == army_id) or (depot_id != NO_TARGET and a.supply_depot == depot_id):
			return true
	return false


static func send_to_army(world: World, army: Army) -> bool:
	# 다음 수송대가 닿을 때까지 버틸 만큼 (먼 곳이면 SUPPLY_CONVOY_DAYS 보다 많이: 수송대 사이에 굶지 않게)
	var days := maxf(GameConfig.SUPPLY_CONVOY_DAYS, lead_days(world, army) + GameConfig.SUPPLY_REORDER_DAYS)
	var amount := days * army.daily_food()
	return _dispatch(world, army.realm, [army.anchor_city()] as Array[int], null, amount, army.id, army)


static func send_to_depot(world: World, depot: Depot) -> bool:
	var amount := minf(GameConfig.SUPPLY_CONVOY_DAYS * Depots.consumption(world, depot), GameConfig.DEPOT_CAPACITY - depot.food)
	if amount <= 0.0:
		return false
	return _dispatch(world, depot.realm, [depot.a, depot.b] as Array[int], depot, amount, NO_TARGET, depot)


## 수송대를 꾸려 보냄. who = 받는 쪽(Army 또는 Depot: label·supply_warned 를 씀).
## 가장 가까운 성부터, 짐꾼이나 식량이 모자라면 그다음 성도 나눠 보냄 (2026-12-24: 작은 현 하나가 큰 군대를 다 먹일 수 없던 문제)
## 한 성이 배로 다 못 실으면 같은 성에서 수레로도 보냄
static func _dispatch(world: World, realm: int, ends: Array[int], depot: Depot, amount: float, army_id: int, who: Variant) -> bool:
	var routes: Array[SupplyRoute] = []
	for e in ends:
		routes.append(SupplyRoute.plan(world, e, realm, depot != null))
	var tried := {}
	var left := amount
	var limit := INF  # 첫 수송대보다 CONVOY_JOIN_DAYS 일 넘게 늦는 성은 부르지 않음
	var why := "내 도시와 이어진 길이 없어"
	for i in GameConfig.CONVOY_MAX_CITIES:
		var from := _nearest_source(world, realm, routes, depot, tried, limit)
		if from.is_empty():
			break
		tried[Vector2i(from.src, int(from.boat))] = true
		if limit == INF:
			limit = float(from.days) + GameConfig.CONVOY_JOIN_DAYS
		var load := load_of(from.boat, from.leg_days)
		if load.net < load.cap * GameConfig.SUPPLY_MIN_NET:
			why = "보급선이 너무 길어 (%s에서 왕복 %d일)" % [world.cities[from.src].name, int(2.0 * from.leg_days)]
			break
		left -= _send(world, realm, from, depot, left, load, army_id, who)
		if left < amount * GameConfig.CONVOY_ENOUGH_SHARE:
			break
	if left >= amount:
		if not tried.is_empty() and limit < INF:
			why = "수레, 수송인, 식량이 모자라"
		return _warn(world, who, why)
	who.supply_warned = false
	return true


## 수레 한 대(배 한 척)가 one_way 일 걸리는 곳에 다녀올 때: {"cap": 싣는 양, "crew": 수송인이 오가며 먹는 양, "net": 건네는 양}
static func load_of(boat: bool, one_way: float) -> Dictionary:
	var cap := GameConfig.BOAT_CAPACITY if boat else GameConfig.CART_CAPACITY
	var per := GameConfig.BOAT_CREW if boat else GameConfig.CART_CREW
	var crew := per * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * maxf(2.0 * one_way, 1.0)
	return {"cap": cap, "crew": crew, "net": cap - crew}


## 가장 빨리 닿는 내 도시와 길, 수단 (이미 보낸 성과 짐꾼·배·식량이 없는 성은 뺌. 영채면 영채가 있는 길의 반대쪽 끝까지 이어서,
## 가는 길에 영채를 지나게 함). days = 끝까지 걸리는 날, leg_days = 이 수송대가 가는 날. 없으면 {}
static func _nearest_source(world: World, realm: int, routes: Array[SupplyRoute], depot: Depot, tried: Dictionary, limit: float) -> Dictionary:
	var src := -1
	var mode := SupplyRoute.LAND
	var route: SupplyRoute = null
	var best := limit
	for c in Realms.cities_of(world, realm):
		var city := world.cities[c]
		if city.food * GameConfig.MARCH_FOOD_MAX_SHARE < GameConfig.CART_CAPACITY:
			continue
		for m in [SupplyRoute.LAND, SupplyRoute.WATER]:
			if tried.has(Vector2i(c, m)) or (city.boats <= 0 if m == SupplyRoute.WATER else Supply.porter_carts(city) <= 0):
				continue
			for r in routes:
				if r.days(c, m) < best and (m == SupplyRoute.LAND or c != r.dst):
					best = r.days(c, m)
					src = c
					mode = m
					route = r
	if src < 0:
		return {}
	return _leg_from(world, route, src, mode, depot)


## src 에서 떠날 수송대가 갈 길 (끝까지 가는 수송대면 영채를 지나 길 반대쪽 끝까지 이음)
static func _leg_from(world: World, route: SupplyRoute, src: int, mode: int, depot: Depot) -> Dictionary:
	var leg := route.leg(src, mode)
	var path: Array[int] = leg.path
	var leg_days: float = leg.days
	if depot != null and leg.end == route.dst:
		path.append(depot.b if route.dst == depot.a else depot.a)
		leg_days += Realms.travel_days(world, depot.a, depot.b) / GameConfig.CART_SPEED_FACTOR
	return {"src": src, "path": path, "boat": leg.boat, "days": route.days(src, mode), "leg_days": leg_days, "relay": leg.end != route.dst,
			"limit": route.hub_limit(leg), "fleet": leg.fleet}


## 한 성에서 수송대 하나를 떠나보냄 (load = load_of, food_share = 그 성 식량 중 쓸 수 있는 몫). 돌려주는 값 = 실은 군량
static func _send(world: World, realm: int, from: Dictionary, depot: Depot, amount: float, load: Dictionary,
		army_id: int, who: Variant, food_share: float = GameConfig.MARCH_FOOD_MAX_SHARE) -> float:
	var city := world.cities[from.src]
	var by_boat: bool = from.boat
	var path: Array[int] = from.path
	var want := mini(ceili(minf(amount, from.limit) / load.net), int(city.food * food_share / load.cap))
	want = mini(want, from.fleet)  # 중간 강은 한 번에 몇 척까지만
	if want <= 0:
		return 0.0
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	var n := Supply.attach_train(world, convoy, city.id, want, by_boat)
	if n <= 0:
		return 0.0
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = realm
	convoy.home_city = city.id
	convoy.target_city = path[path.size() - 1]
	convoy.mission = Army.Mission.SUPPLY
	convoy.supply_for = army_id
	convoy.supply_depot = depot.id if depot != null else NO_TARGET
	convoy.path = path
	convoy.relay = from.relay
	convoy.prev_road_t = convoy.road_t()
	convoy.food = load.crew * n
	convoy.cargo = load.net * n
	city.move_food(-(convoy.food + convoy.cargo), FoodBook.Why.CONVOY)
	ConvoyEscort.attach(world, convoy, from.leg_days)
	convoy.label = "%s %s 수송대%s" % [Realms.realm_name(world, realm), city.name, " (배)" if by_boat else ""]
	world.war.armies.append(convoy)
	if realm == world.player_realm:
		world.war.add_log(world, "%s 출발: %s %d%s → %s (군량 %d)" % [convoy.label, "배" if by_boat else "수레", n,
				"척" if by_boat else "대", who.label, int(convoy.cargo)])
	return convoy.cargo


## 보낼 수 없을 때 한 번만 소식을 남김 (내 세력만)
static func _warn(world: World, who: Variant, why: String) -> bool:
	if not who.supply_warned:
		who.supply_warned = true
		if who.realm == world.player_realm:
			world.war.add_log(world, "%s: %s 수송대를 보낼 수 없음" % [who.label, why])
	return false


# ─────────────────────────────────────────────
# 움직임
# ─────────────────────────────────────────────

## 수송대가 share 일(1 = 하루)만큼 움직임: 수송인이 먹고, 수레(배) 속도로 가고, 도시에 닿으면 건네기·갈아타기·돌아오기
static func march(world: World, convoy: Army, share: float = 1.0) -> void:
	convoy.food = maxf(convoy.food - convoy.daily_food() * share, 0.0)
	ConvoyRaids.turn_back(world, convoy)  # 앞에 있는 성이 적에게 넘어갔으면 돌아섬 (2027-01-01)
	convoy.prev_road_t = convoy.road_t()
	var left := share  # 성에 닿고도 시간이 남으면 다음 길로 이어 감 (2027-01-02)
	while convoy.is_on_road():
		left = WarSystem._step(convoy, left, leg_time(world, convoy))
		if left < 0.0:
			return
		convoy.finish_leg()
		if convoy.is_on_road() and ConvoyRaids.stopped_at(world, convoy, convoy.from_city()):
			return  # 적이 지키는 성은 지나갈 수 없음
	if not convoy.is_on_road():
		_arrived(world, convoy, convoy.from_city())


## 지금 걷는 구간을 다 가는 데 걸리는 날 (배면 뱃길, 아니면 땅의 길)
static func leg_time(world: World, convoy: Army) -> float:
	if convoy.boats > 0 and Waterways.has(world, convoy.from_city(), convoy.to_city()):
		return Waterways.days(world, convoy.from_city(), convoy.to_city())
	return Realms.travel_days(world, convoy.from_city(), convoy.to_city()) / convoy.speed_factor()


static func _arrived(world: World, convoy: Army, node: int) -> void:
	if convoy.mission == Army.Mission.RETURN:
		if world.cities[node].realm == convoy.realm:
			_unload_home(world, convoy, node)
		else:
			_go_home(world, convoy, node)  # 돌아왔더니 도시가 넘어감 → 다른 내 도시로
		return
	if convoy.relay:
		ConvoyRelay.run(world, convoy, node)
		return
	if convoy.supply_depot != NO_TARGET:
		_go_home(world, convoy, node)  # 길 끝까지 왔는데 영채를 못 만남 (사라짐)
		return
	if convoy.supply_city >= 0:
		ReliefConvoys.arrive(world, convoy, node)  # 성 사이 식량 지원 (2026-12-22)
		return
	var target := world.war.find_army(convoy.supply_for)
	if target == null or target.state == Army.State.DONE:
		_go_home(world, convoy, node)
	elif target.at_city() and target.anchor_city() == node:
		deliver(world, convoy, target)
	elif convoy.boats > 0:
		ConvoyRelay.run(world, convoy, node)  # 배로 왔는데 군대가 옮겨 감 → 내 나루면 부려서 이어 보내고, 아니면 돌아감
	else:
		# 군대가 옮겨 감 → 지금 있는 곳으로 다시 길을 잡음
		var p := Realms.find_path(world, node, target.anchor_city(), convoy.realm)
		if p.size() < 2:
			_go_home(world, convoy, node)
			return
		convoy.path = p
		convoy.leg = 0
		convoy.target_city = target.anchor_city()


## 군대에게 군량을 건네고 돌아섬
static func deliver(world: World, convoy: Army, target: Army) -> void:
	target.food += convoy.cargo
	if target.realm == world.player_realm:
		world.war.add_log(world, "%s → %s 군량 %d 전달 (이제 %d일분)" % [convoy.label, target.label, int(convoy.cargo), int(target.food_days())])
	convoy.cargo = 0.0
	_go_home(world, convoy, convoy.from_city())


## 영채에 군량을 부리고 돌아섬 (창고가 차면 남은 것은 도로 싣고 감)
static func deliver_depot(world: World, convoy: Army, depot: Depot) -> void:
	var put := minf(convoy.cargo, GameConfig.DEPOT_CAPACITY - depot.food)
	depot.food += put
	convoy.cargo -= put
	if depot.realm == world.player_realm:
		world.war.add_log(world, "%s → %s 군량 %d (창고 %d)" % [convoy.label, depot.label, int(put), int(depot.food)])
	_go_home(world, convoy, convoy.from_city())


## 짐을 다 부린 치중대를 빈 수송대로 바꿔 고향으로 돌려보냄 (포위를 시작한 군대, Blockades.start).
## 돌아간 수레·수송인은 고향에서 다시 수송대로 쓰임 → 먼 포위도 수레가 모자라 굶지 않게 (2026-12-19)
static func send_train_home(world: World, army: Army) -> void:
	if army.carts <= 0 or army.crew.is_empty():
		return
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = army.realm
	convoy.home_city = army.home_city
	convoy.supply_for = NO_TARGET
	convoy.carts = army.carts
	var riders := army.crew.size() - army.boats * GameConfig.BOAT_CREW  # 배가 있으면 사공은 남음
	convoy.crew = army.crew.slice(0, riders)
	for pid in convoy.crew:
		world.store.set_army(pid, convoy.id)
	var here := army.from_city()
	convoy.path = [here] as Array[int]
	convoy.target_city = here
	convoy.label = "%s 빈 수레 (치중대 귀환)" % Realms.realm_name(world, army.realm)
	# 돌아가는 길에 수송인이 먹을 몫은 군대 군량에서 덜어 줌
	var home := Realms.find_path(world, here, army.home_city)
	var days := maxf(Realms.path_days(world, home) / GameConfig.CART_SPEED_FACTOR, 1.0) if not home.is_empty() else 1.0
	var need := convoy.daily_food() * days
	convoy.food = minf(need, army.food * 0.5)
	army.food -= convoy.food
	army.carts = 0
	army.crew = army.crew.slice(riders)
	world.war.armies.append(convoy)
	_go_home(world, convoy, here)


## 집으로 (또는 가장 가까운 내 도시로) 길을 잡음. 길 한가운데면 그 자리에서 돌아섬. 갈 곳이 없으면 그 자리에 풀어 줌
static func _go_home(world: World, convoy: Army, node: int) -> void:
	convoy.mission = Army.Mission.RETURN
	convoy.relay = false
	var mid_road := convoy.is_on_road() and convoy.progress > 0.0
	var rest: Array[int] = []
	if convoy.boats > 0:  # 배는 뱃길로만 돌아감. 갈 수 있는 내 나루가 없으면 배를 버리고 걸어감
		rest = Waterways.home_path(world, node, convoy.home_city, convoy.realm)
		if rest.is_empty():
			convoy.boats = 0
	var dest: int = rest[rest.size() - 1] if not rest.is_empty() else WarOutcome.fallback_city(world, convoy, node)
	if dest < 0 or (dest == node and not mid_road):
		_unload_home(world, convoy, node)
		return
	if rest.is_empty():
		rest = Realms.find_path(world, node, dest, convoy.realm)  # 되도록 내 땅으로만 (적 성을 지나면 붙잡힘)
	if rest.is_empty():
		rest = Realms.find_path(world, node, dest)
	if mid_road:
		# 길 한가운데: 방향을 뒤집어 지나온 도시(node) 쪽으로
		var path: Array[int] = [convoy.to_city(), node]
		for i in range(1, rest.size()):
			path.append(rest[i])
		convoy.path = path
		convoy.progress = 1.0 - convoy.progress
	else:
		convoy.path = rest
		convoy.progress = 0.0
	convoy.leg = 0
	convoy.target_city = dest
	convoy.prev_road_t = convoy.road_t()


static func _unload_home(world: World, convoy: Army, city_id: int) -> void:
	var city := world.cities[city_id]
	city.move_food(convoy.food + convoy.cargo, FoodBook.Why.RETURNED)
	convoy.food = 0.0
	convoy.cargo = 0.0
	city.horses += convoy.herd  # 건네지 못하고 몰고 돌아온 말
	convoy.herd = 0
	ConvoyEscort.release(world, convoy, city_id)
	Supply.release_train(world, convoy, city_id)
	convoy.state = Army.State.DONE


# ─────────────────────────────────────────────
# 길 위에서 만남: 약탈 / 군대 마중 / 영채 도착
# ─────────────────────────────────────────────

static func find_meetings(world: World) -> void:
	var others: Array[Army] = []  # 길 위의 군대와 그 길 (수송대마다 다시 고르지 않게 한 번만)
	var roads: Array[Vector2i] = []
	for a in world.war.armies:
		if not a.is_convoy() and a.is_on_road():
			others.append(a)
			roads.append(a.pair_key())
	for convoy in world.war.armies:
		if not convoy.is_convoy() or convoy.state != Army.State.MARCH or not convoy.is_on_road():
			continue
		var done := false
		var road := convoy.pair_key()
		var moved := not convoy.trail.is_empty()
		for i in others.size():
			var other := others[i]
			if other.state == Army.State.DONE or (roads[i] != road and not moved and other.trail.is_empty()):
				continue  # 다른 길에 있고 둘 다 길을 바꾸지 않음 → 만날 수 없음
			if not (roads[i] == road and RoadMeeting.close(convoy, other)) and not Army.passed(convoy, other) and not RoadMeeting.overtook(convoy, other):
				continue
			if not world.diplomacy.friendly(other.realm, convoy.realm) and (other.state == Army.State.MARCH or other.state == Army.State.CAMP):
				if convoy.last_foe == other.id and world.today - convoy.last_foe_day < GameConfig.FIELD_REENGAGE_DAYS:
					continue  # 방금 호위가 물리친 군대
				if convoy.alive_count() > 0 and convoy.alive_count() >= other.alive_count() * GameConfig.ESCORT_STAND_RATIO:
					WarSystem.start_field(world, convoy, other)  # 호위가 맞설 만하면 야전 (2027-01-01)
				else:
					Supply.raid(world, convoy, other)
				done = true
				break
			if other.id == convoy.supply_for and convoy.mission == Army.Mission.SUPPLY:
				deliver(world, convoy, other)
				done = true
				break
		if done or convoy.supply_depot == NO_TARGET or convoy.mission != Army.Mission.SUPPLY:
			continue
		var depot := world.war.find_depot(convoy.supply_depot)
		if depot != null and (depot.road_key() == convoy.road_key() and RoadMeeting.close_to(convoy, depot.t) or RoadMeeting.went_over(convoy, depot.road_key())):
			deliver_depot(world, convoy, depot)
