class_name ReliefConvoys
extends RefCounted
## 성과 성 사이 식량 지원 수송대 (2026-12-22, 사용자: "식량 수송은 수레나 배로 하기로 했잖아")
##
## 예전에는 FoodRelief 가 같은 세력 성의 식량을 그 자리에서 바로 옮겼습니다(함락 당일 90일분 채우기 포함).
## 이제는 보내는 성의 수레(물길로만 이어지면 배)와 수송인이 실제로 길을 걸어가고, 닿아야 창고에 들어갑니다.
##   - 수송대 = 군대 보급과 같은 Army(Kind.CONVOY, Mission.SUPPLY). supply_city 가 받을 성 번호
##   - 수송인은 오가는 동안 먹으므로 그만큼 덜 건넴 (예전의 "길에서 10% 줄어듦" 대신 실제로 먹는 양)
##   - 수레·배·수송인이 모자라면 그만큼만 보냄. 길에서 적 군대를 만나면 다른 수송대처럼 약탈당할 수 있음
##   - 닿았을 때 그 성이 남의 손에 넘어갔거나 포위되었으면 짐을 싣고 돌아감
## 움직임은 Convoys.march 가 하고, 도착하면 Convoys._arrived 가 arrive() 를 부릅니다.


## from_id 성에서 to_id 성으로 식량 amount(닿는 양 기준)를 보냄. 돌려주는 값: {cargo: 실은 양, days: 가는 일수} (못 보내면 cargo 0)
## deliver_realm >= 0 이면 다른 세력에게 보내는 식량 (외교 예물·몸값·교환, Treasury.send_food): 남의 땅도 지나감 (갈아 싣지는 않음)
## 배로 갈 수 있는 데까지는 배로 가서 나루에서 갈아 실음 (SupplyRoute). 배가 모자라면 남은 몫은 수레로도 보냄.
## route = 같은 to_id 로 여러 성이 보낼 때 한 번 잰 수송로를 같이 씀 (없으면 여기서 잼)
static func send(world: World, from_id: int, to_id: int, amount: float, deliver_realm: int = -1, route: SupplyRoute = null) -> Dictionary:
	var out := {"cargo": 0.0, "days": 0.0}
	var city := world.cities[from_id]
	if from_id == to_id or amount <= 0.0:
		return out
	if route == null:
		route = SupplyRoute.plan(world, to_id, city.realm if deliver_realm < 0 else Realms.ANY_REALM)
	var first := route.best_mode(from_id)
	if first < 0:
		return out
	_send_by(world, from_id, to_id, amount, deliver_realm, route, first, out)
	if first == SupplyRoute.WATER and amount - out.cargo >= GameConfig.RELIEF_MIN_AMOUNT and route.days(from_id, SupplyRoute.LAND) < INF:
		_send_by(world, from_id, to_id, amount - out.cargo, deliver_realm, route, SupplyRoute.LAND, out)
	return out


## 한 가지 수단으로 보낼 수 있는 것: {"leg": 길, "load": 한 대(척) 몫, "limit": 갈아 싣는 나루가 받아 낼 양, "room": 식량과 강이 허락하는 대(척) 수}.
## 수송인이 오가는 동안 거의 다 먹을 만큼 멀거나 길이 없으면 빈 사전. 짐꾼과 배 수는 아직 따지지 않음 (Supply.attach_train 이 봄)
static func offer(world: World, from_id: int, route: SupplyRoute, mode: int, food: float) -> Dictionary:
	if route.days(from_id, mode) == INF:
		return {}
	var leg := route.leg(from_id, mode)
	var load := Convoys.load_of(leg.boat, maxf(leg.days, 1.0))
	if leg.path.size() < 2 or load.net < load.cap * GameConfig.RELIEF_MIN_NET_SHARE:
		return {}
	return {"leg": leg, "load": load, "limit": route.hub_limit(leg), "room": mini(int(food / load.cap), leg.fleet)}


## 한 가지 수단으로 수송대 하나를 보내고 out 에 더함
static func _send_by(world: World, from_id: int, to_id: int, amount: float, deliver_realm: int, route: SupplyRoute, mode: int, out: Dictionary) -> void:
	var city := world.cities[from_id]
	var o := offer(world, from_id, route, mode, city.food)
	if o.is_empty():
		return
	var leg: Dictionary = o.leg
	var load: Dictionary = o.load
	var path: Array[int] = leg.path
	var by_boat: bool = leg.boat
	amount = minf(amount, o.limit)
	var want := mini(ceili(amount / load.net), o.room)
	if want <= 0:
		return
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	var n := Supply.attach_train(world, convoy, from_id, want, by_boat)
	if n <= 0:
		return
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = city.realm
	convoy.home_city = from_id
	convoy.target_city = leg.end
	convoy.relay = leg.end != to_id
	convoy.mission = Army.Mission.SUPPLY
	convoy.supply_for = -1
	convoy.supply_city = to_id
	convoy.deliver_realm = deliver_realm
	convoy.path = path
	convoy.prev_road_t = convoy.road_t()
	convoy.food = load.crew * n
	convoy.cargo = minf(load.net * n, amount)
	city.move_food(-(convoy.food + convoy.cargo), FoodBook.Why.SENT if deliver_realm < 0 else FoodBook.Why.GIFT)
	ConvoyEscort.attach(world, convoy, leg.days)
	convoy.label = "%s %s 식량 수송대%s" % [Realms.realm_name(world, city.realm), city.name, " (배)" if by_boat else ""]
	world.war.armies.append(convoy)
	out.cargo += convoy.cargo
	out.days = maxf(out.days, route.days(from_id, mode))


## 수송대가 길 끝(node)에 닿음: 받을 성이면 창고에 부리고 돌아섬, 아니면 싣고 돌아감
static func arrive(world: World, convoy: Army, node: int) -> void:
	var city := world.cities[node]
	var owner := convoy.realm if convoy.deliver_realm < 0 else convoy.deliver_realm
	if node == convoy.supply_city and city.realm == owner and not world.war.besieged(node):
		if convoy.cargo <= 0.0:
			Transport.unload(world, convoy, city)  # 플레이어가 보낸 말이나 배
			Convoys._go_home(world, convoy, node)
			return
		city.move_food(convoy.cargo, FoodBook.Why.RECEIVED)
		if city.realm == world.player_realm or convoy.realm == world.player_realm:
			world.war.add_log(world, "%s → %s 식량 %d 도착 (이제 %d일분)" % [convoy.label, city.name, int(convoy.cargo),
					int(city.food_reserve_days())])
		convoy.cargo = 0.0
	Convoys._go_home(world, convoy, node)


## to_id 성으로 가고 있는 식량 수송대의 짐 합계 (같은 성에 거듭 보내지 않게)
static func incoming(world: World, to_id: int) -> float:
	var total := 0.0
	for a in world.war.armies:
		if a.is_convoy() and a.mission == Army.Mission.SUPPLY and a.supply_city == to_id:
			total += a.cargo
	return total
