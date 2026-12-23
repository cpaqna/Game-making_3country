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
## deliver_realm >= 0 이면 다른 세력에게 보내는 식량 (외교 예물·몸값·교환, Treasury.send_food): 남의 땅도 지나감
static func send(world: World, from_id: int, to_id: int, amount: float, deliver_realm: int = -1) -> Dictionary:
	var out := {"cargo": 0.0, "days": 0.0}
	var city := world.cities[from_id]
	var through := city.realm if deliver_realm < 0 else Realms.ANY_REALM
	var path := Realms.find_path(world, from_id, to_id, through)
	if path.size() < 2 or amount <= 0.0:
		return out
	var by_boat := city.boats > 0 and Convoys._all_water(world, path)
	var cap := GameConfig.BOAT_CAPACITY if by_boat else GameConfig.CART_CAPACITY
	var per := GameConfig.BOAT_CREW if by_boat else GameConfig.CART_CREW
	var speed := GameConfig.BOAT_SPEED_FACTOR if by_boat else GameConfig.CART_SPEED_FACTOR
	var one_way := maxf(Realms.path_days(world, path) / speed, 1.0)
	# 수송인이 오가는 동안 먹을 몫을 빼고 한 대(척)가 건넬 수 있는 양
	var crew_food := per * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * 2.0 * one_way
	var net := cap - crew_food
	if net < cap * GameConfig.RELIEF_MIN_NET_SHARE:
		return out  # 너무 멀어 수송인이 거의 다 먹음
	var want := mini(ceili(amount / net), int(city.food / cap))
	if want <= 0:
		return out
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	var n := Supply.attach_train(world, convoy, from_id, want, by_boat)
	if n <= 0:
		return out
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = city.realm
	convoy.home_city = from_id
	convoy.target_city = to_id
	convoy.mission = Army.Mission.SUPPLY
	convoy.supply_for = -1
	convoy.supply_city = to_id
	convoy.deliver_realm = deliver_realm
	convoy.path = path
	convoy.prev_road_t = convoy.road_t()
	convoy.food = crew_food * n
	convoy.cargo = minf(net * n, amount)
	city.food -= convoy.food + convoy.cargo
	convoy.label = "%s %s 식량 수송대%s" % [Realms.realm_name(world, city.realm), city.name, " (배)" if by_boat else ""]
	world.war.armies.append(convoy)
	out.cargo = convoy.cargo
	out.days = one_way
	return out


## 수송대가 길 끝(node)에 닿음: 받을 성이면 창고에 부리고 돌아섬, 아니면 싣고 돌아감
static func arrive(world: World, convoy: Army, node: int) -> void:
	var city := world.cities[node]
	var owner := convoy.realm if convoy.deliver_realm < 0 else convoy.deliver_realm
	if node == convoy.supply_city and city.realm == owner and not world.war.besieged(node):
		city.food += convoy.cargo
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
