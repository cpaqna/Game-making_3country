class_name Convoys
extends RefCounted
## 수송대: 뒤쪽 도시에서 앞쪽 군대·영채로 군량을 나르는 흐름 (Phase 4-⑤)
##
## [언제] 군대의 군량이 (SUPPLY_REORDER_DAYS + 수송대가 닿는 날) 일분보다 적고 가까운 영채에서 꺼낼 수도 없을 때,
##        또는 영채의 군량이 (근처 군대 소비 × DEPOT_REORDER_DAYS)보다 적을 때
## [어디서] 내 도시만 지나는 길로 이어진 가장 가까운 내 도시 (모자라면 그 둘레 CONVOY_MAX_CITIES 곳까지 나눠서)
## [무엇으로] 지나는 길이 모두 물길(data/waterways.json)이고 그 도시에 배가 있으면 배(빠르고 많이 실음), 아니면 소 수레
## [얼마나] 수송인은 오가는 길 내내 먹음 → 멀수록 실제로 닿는 양이 줄고, 너무 멀면 보낼 수 없음
## [어떻게] 도시에 닿거나 같은 길에서 군대·영채를 만나면 건네고, 빈 수레로 돌아옴.
##          길에서 적군(행군 중이거나 영채 수비대)을 만나면 약탈당함 (Supply.raid)

const NO_TARGET := -1


static func order_convoys(world: World) -> void:
	for army in world.war.armies:
		if army.is_convoy() or army.sally or army.state == Army.State.DONE or army.mission != Army.Mission.ATTACK:
			continue
		# 수송대가 닿는 데 걸리는 날만큼 미리 주문 (멀리 있는 군대가 수송대를 기다리며 굶지 않게, 2026-12-19)
		if army.food_days() >= GameConfig.SUPPLY_REORDER_DAYS + GameConfig.SUPPLY_LEAD_MAX_DAYS \
				or _has_convoy(world, army.id, NO_TARGET):
			continue
		if army.food_days() >= GameConfig.SUPPLY_REORDER_DAYS + lead_days(world, army):
			continue
		if Depots.nearest_with_food(world, army) != null:
			continue  # 가까운 영채에서 꺼내 먹음
		send_to_army(world, army)
	for depot in world.war.depots:
		if depot.food >= Depots.reorder_level(world, depot) or _has_convoy(world, NO_TARGET, depot.id):
			continue
		send_to_depot(world, depot)


## 가장 가까운 내 도시에서 수레로 이 군대(가 향하는 도시)까지 걸리는 날 (최대 SUPPLY_LEAD_MAX_DAYS)
static func lead_days(world: World, army: Army) -> float:
	var best := float(GameConfig.SUPPLY_LEAD_MAX_DAYS)
	var to := army.anchor_city()
	# 성마다 따로 길을 찾지 않고, 목적지에서 거꾸로 한 번만 퍼져 나가며 잼 (내 땅만 지나는 일수는 어느 쪽에서 재도 같음, 2026-12-24)
	var days := world.routes.days_within(world, to, army.realm)
	for c in Realms.cities_of(world, army.realm):
		if days[c] < RouteFinder.FAR:
			best = minf(best, days[c] / GameConfig.CART_SPEED_FACTOR)
	return best


static func _has_convoy(world: World, army_id: int, depot_id: int) -> bool:
	for a in world.war.armies:
		if not a.is_convoy() or a.state == Army.State.DONE or a.mission != Army.Mission.SUPPLY:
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
static func _dispatch(world: World, realm: int, ends: Array[int], depot: Depot, amount: float, army_id: int, who: Variant) -> bool:
	var reach: Array[PackedInt32Array] = []  # 끝점마다 내 땅만 지나 닿는 일수 (거꾸로 한 번에 잼)
	for e in ends:
		reach.append(world.routes.days_within(world, e, realm))
	var tried := {}
	var left := amount
	var limit := INF  # 첫 수송대보다 CONVOY_JOIN_DAYS 일 넘게 늦는 성은 부르지 않음
	var why := "내 도시와 이어진 길이 없어"
	for i in GameConfig.CONVOY_MAX_CITIES:
		var from := _nearest_source(world, realm, ends, reach, depot, tried, limit)
		if from.is_empty():
			break
		tried[from.src] = true
		var cap := GameConfig.BOAT_CAPACITY if from.boat else GameConfig.CART_CAPACITY
		var per := GameConfig.BOAT_CREW if from.boat else GameConfig.CART_CREW
		# 오가는 일수 동안 수송인이 먹을 몫을 빼고, 한 대(척)가 실제로 건넬 수 있는 양
		var round_trip := maxf(2.0 * float(from.days), 1.0)
		var crew_food := per * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * round_trip
		var net := cap - crew_food
		if net < cap * 0.1:
			why = "보급선이 너무 길어 (%s에서 왕복 %d일)" % [world.cities[from.src].name, int(round_trip)]
			break
		if limit == INF:
			limit = float(from.days) + GameConfig.CONVOY_JOIN_DAYS
		left -= _send(world, realm, from, depot, left, net, crew_food, army_id, who)
		if left < amount * GameConfig.CONVOY_ENOUGH_SHARE:
			break
	if left >= amount:
		if not tried.is_empty() and limit < INF:
			why = "수레, 수송인, 식량이 모자라"
		return _warn(world, who, why)
	who.supply_warned = false
	return true


## 가장 빨리 닿는 내 도시와 길 (배로 갈 수 있으면 배 속도로 셈. 이미 보낸 성과 짐꾼·식량이 없는 성은 뺌.
## 영채면 영채가 있는 길의 반대쪽 끝까지 이어서, 가는 길에 영채를 지나게 함). 없으면 {}
static func _nearest_source(world: World, realm: int, ends: Array[int], reach: Array[PackedInt32Array], depot: Depot,
		tried: Dictionary, limit: float) -> Dictionary:
	var best := {}
	var best_days := limit
	for c in Realms.cities_of(world, realm):
		var city := world.cities[c]
		if tried.has(c) or city.food * GameConfig.MARCH_FOOD_MAX_SHARE < GameConfig.CART_CAPACITY \
				or (city.boats <= 0 and Supply.porter_carts(city) <= 0):
			continue
		# 배가 있으면 배 속도로 가도 지금까지 찾은 가장 빠른 길보다 못한 성은 길을 찾아볼 것도 없음 (2026-12-24 속도 개선)
		var fastest := GameConfig.BOAT_SPEED_FACTOR if city.boats > 0 else GameConfig.CART_SPEED_FACTOR
		for i in ends.size():
			if reach[i][c] >= RouteFinder.FAR or reach[i][c] / fastest >= best_days:
				continue
			var p := Realms.find_path(world, c, ends[i], realm)
			if p.is_empty():
				continue
			if depot != null:
				p.append(depot.b if ends[i] == depot.a else depot.a)
			var boat := city.boats > 0 and _all_water(world, p)
			var days := Realms.path_days(world, p) / (GameConfig.BOAT_SPEED_FACTOR if boat else GameConfig.CART_SPEED_FACTOR)
			if days < best_days:
				best_days = days
				best = {"src": c, "path": p, "boat": boat, "days": days}
	return best


## 한 성에서 수송대 하나를 떠나보냄 (net = 한 대가 건네는 양, crew_food = 한 대의 수송인이 오가며 먹는 양). 돌려주는 값 = 실은 군량
static func _send(world: World, realm: int, from: Dictionary, depot: Depot, amount: float, net: float, crew_food: float,
		army_id: int, who: Variant) -> float:
	var city := world.cities[from.src]
	var by_boat: bool = from.boat
	var path: Array[int] = from.path
	var want := mini(ceili(amount / net), int(city.food * GameConfig.MARCH_FOOD_MAX_SHARE / (net + crew_food)))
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
	convoy.prev_road_t = convoy.road_t()
	convoy.food = crew_food * n
	convoy.cargo = net * n
	city.food -= convoy.food + convoy.cargo
	convoy.label = "%s %s 수송대%s" % [Realms.realm_name(world, realm), city.name, " (배)" if by_boat else ""]
	world.war.armies.append(convoy)
	if realm == world.player_realm:
		world.war.add_log(world, "%s 출발: %s %d%s → %s (군량 %d)" % [convoy.label, "배" if by_boat else "수레", n,
				"척" if by_boat else "대", who.label, int(convoy.cargo)])
	return convoy.cargo


## 길의 모든 구간이 물길인지
static func _all_water(world: World, path: Array[int]) -> bool:
	if path.size() < 2:
		return false
	for i in path.size() - 1:
		if not world.waterways.has(Vector2i(mini(path[i], path[i + 1]), maxi(path[i], path[i + 1]))):
			return false
	return true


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

## 수송대 하루: 수송인이 먹고, 수레(배) 속도로 가고, 도시에 닿으면 건네기·갈아타기·돌아오기
static func march(world: World, convoy: Army) -> void:
	convoy.food = maxf(convoy.food - convoy.daily_food(), 0.0)
	convoy.prev_road_t = convoy.road_t()
	if convoy.is_on_road():
		convoy.progress += convoy.speed_factor() / Realms.travel_days(world, convoy.from_city(), convoy.to_city())
		if convoy.progress < 1.0:
			return
		convoy.leg += 1
		convoy.progress = 0.0
		convoy.prev_road_t = convoy.road_t()
	if not convoy.is_on_road():
		_arrived(world, convoy, convoy.from_city())


static func _arrived(world: World, convoy: Army, node: int) -> void:
	if convoy.mission == Army.Mission.RETURN:
		if world.cities[node].realm == convoy.realm:
			_unload_home(world, convoy, node)
		else:
			_go_home(world, convoy, node)  # 돌아왔더니 도시가 넘어감 → 다른 내 도시로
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
	elif not target.is_on_road() and target.anchor_city() == node:
		deliver(world, convoy, target)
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
	convoy.crew = army.crew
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
	army.crew = PackedInt32Array()
	world.war.armies.append(convoy)
	_go_home(world, convoy, here)


## 집으로 (또는 가장 가까운 내 도시로) 길을 잡음. 길 한가운데면 그 자리에서 돌아섬. 갈 곳이 없으면 그 자리에 풀어 줌
static func _go_home(world: World, convoy: Army, node: int) -> void:
	convoy.mission = Army.Mission.RETURN
	var mid_road := convoy.is_on_road() and convoy.progress > 0.0
	var dest: int = WarOutcome.fallback_city(world, convoy, node)
	if dest < 0 or (dest == node and not mid_road):
		_unload_home(world, convoy, node)
		return
	var rest := Realms.find_path(world, node, dest)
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
	city.food += convoy.food + convoy.cargo
	convoy.food = 0.0
	convoy.cargo = 0.0
	Supply.release_train(world, convoy, city_id)
	convoy.state = Army.State.DONE


# ─────────────────────────────────────────────
# 길 위에서 만남: 약탈 / 군대 마중 / 영채 도착
# ─────────────────────────────────────────────

static func find_meetings(world: World) -> void:
	for convoy in world.war.armies:
		if not convoy.is_convoy() or convoy.state != Army.State.MARCH or not convoy.is_on_road():
			continue
		var done := false
		for other in world.war.armies:
			if other.is_convoy() or other.state == Army.State.DONE or not other.is_on_road():
				continue
			if other.road_key() != convoy.road_key() or not close(convoy, other):
				continue
			if not world.diplomacy.friendly(other.realm, convoy.realm) and (other.state == Army.State.MARCH or other.state == Army.State.CAMP):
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
		if depot != null and depot.road_key() == convoy.road_key() and close_to(convoy, depot.t):
			deliver_depot(world, convoy, depot)


## 같은 길에서 가까이 있거나 어제오늘 사이에 서로 지나침
static func close(a: Army, b: Army) -> bool:
	var now := a.road_t() - b.road_t()
	var before := a.prev_road_t - b.prev_road_t
	return absf(now) <= GameConfig.ENCOUNTER_RANGE or now * before < 0.0


## 길 위 한 지점(t)에 가까이 왔거나 지나침
static func close_to(a: Army, t: float) -> bool:
	var now := a.road_t() - t
	var before := a.prev_road_t - t
	return absf(now) <= GameConfig.ENCOUNTER_RANGE or now * before < 0.0
