class_name Transport
extends RefCounted
## 이 파일이 하는 일: 플레이어가 내 성에서 내 성으로 식량·말·배를 골라 보냅니다. (사용자 요청 2027-01-02: "물자수송도 내가 임의로 할 수 있는 창")
##
##   - 식량: 달마다 저절로 오가는 식량 수송대(ReliefConvoys)와 같은 규칙. 배로 갈 수 있는 데까지 배, 배가 모자라면 남은 몫은 수레.
##     저절로 보내는 것과 달리 비축 목표(StockPolicy)를 보지 않으므로, 성을 비워서라도 보낼 수 있음
##   - 말: 짐꾼이 몰고 내 땅의 길을 걸어감. 말이 길에서 먹을 식량도 보내는 성이 냄
##   - 배: 사공이 빈 배를 몰고 내 나루만 지나 강으로 감. 배를 두고 사공은 걸어서 돌아옴
## 셋 다 Army(Kind.CONVOY, supply_city = 받을 성)라서 지도의 길을 실제로 가고, 적에게 빼앗길 수 있고, 호위가 붙습니다.
## 받을 성이 그사이 넘어가거나 포위되면 싣고 돌아옵니다. 움직임은 Convoys, 도착은 ReliefConvoys.arrive.

enum Goods { FOOD, HORSES, BOATS }
const NAMES := ["식량", "말", "배"]
const UNITS := ["", "필", "척"]


## 성이 가진 양
static func stock(city: CityData, goods: int) -> float:
	match goods:
		Goods.HORSES:
			return city.horses
		Goods.BOATS:
			return city.boats
	return city.food


## 보낼 수 있는 것: {"most": 닿는 양의 한도, "days": 닿는 날, "boat": 배로 가는지, "path": 첫 길, "relay": 갈아 싣는 성(-1 = 없음),
## "parts": 식량일 때 수단마다 ReliefConvoys.offer}. 못 보내면 {"most": 0, "why": 까닭}
static func offer(world: World, goods: int, from_id: int, to_id: int) -> Dictionary:
	var why := _problem(world, goods, from_id, to_id)
	if why != "":
		return {"most": 0.0, "why": why}
	match goods:
		Goods.HORSES:
			return _offer_horses(world, from_id, to_id)
		Goods.BOATS:
			return _offer_boats(world, from_id, to_id)
	return _offer_food(world, from_id, to_id)


static func _problem(world: World, goods: int, from_id: int, to_id: int) -> String:
	if from_id < 0 or to_id < 0:
		return "보낼 성과 받을 성을 고르세요."
	if from_id == to_id:
		return "보낼 성과 받을 성이 같습니다."
	var from := world.cities[from_id]
	var to := world.cities[to_id]
	if from.realm == RealmData.NONE or from.realm != to.realm:
		return "내 성끼리만 보낼 수 있습니다."
	for c: CityData in [from, to]:
		if world.war.besieged(c.id):
			return "%s이(가) 포위되어 드나들 수 없습니다." % c.name
	if goods == Goods.BOATS:
		for c: CityData in [from, to]:
			if Waterways.neighbors(world, c.id).is_empty():
				return "%s에는 뱃길이 닿지 않습니다." % c.name
	if stock(from, goods) < 1.0:
		return "%s에 보낼 %s 없습니다." % [from.name, ["식량이", "말이", "배가"][goods]]
	return ""


static func _offer_food(world: World, from_id: int, to_id: int) -> Dictionary:
	var city := world.cities[from_id]
	var route := SupplyRoute.plan(world, to_id, city.realm)
	var first := route.best_mode(from_id)
	if first < 0:
		return {"most": 0.0, "why": "내 땅으로 이어진 길이 없습니다."}
	var out := {"most": 0.0, "parts": []}
	var food := city.food
	for mode in ([SupplyRoute.WATER, SupplyRoute.LAND] if first == SupplyRoute.WATER else [SupplyRoute.LAND]):
		var part := ReliefConvoys.offer(world, from_id, route, mode, food)
		if part.is_empty():
			continue
		part.units = mini(part.room, mini(city.boats, _hands(city, GameConfig.BOAT_CREW)) if part.leg.boat else Supply.porter_carts(city))
		part.most = minf(part.units * part.load.net, part.limit)
		if part.most < 1.0:
			continue
		if out.parts.is_empty():
			out.merge({"boat": part.leg.boat, "path": part.leg.path, "days": route.days(from_id, mode), "relay": part.leg.end if part.leg.end != to_id else -1})
		part.days = route.days(from_id, mode)
		out.parts.append(part)
		out.most += part.most
		food -= part.units * part.load.cap
	if out.parts.is_empty():
		out.why = "짐을 나를 사람이나 식량이 모자라거나, 너무 멀어 오가며 다 먹습니다."
	return out


static func _offer_horses(world: World, from_id: int, to_id: int) -> Dictionary:
	var city := world.cities[from_id]
	var path := Realms.find_path(world, from_id, to_id, city.realm)
	if path.size() < 2:
		return {"most": 0.0, "why": "내 땅으로 이어진 길이 없습니다. 말은 걸어서만 갑니다."}
	var days := Realms.path_days(world, path)
	var most := mini(city.horses, Supply.porter_carts(city) * _team())
	most = mini(most, int(city.food / _trail_food(1.0, 1.0 / GameConfig.HORSES_PER_HERDER, days)))
	return {"most": float(most), "days": days, "boat": false, "path": path, "relay": -1, "why": "" if most > 0 else "말을 몰 사람이나 길에서 먹을 식량이 모자랍니다."}


static func _offer_boats(world: World, from_id: int, to_id: int) -> Dictionary:
	var city := world.cities[from_id]
	var path := Waterways.home_path(world, from_id, to_id, city.realm, true)
	if path.size() < 2 or path[-1] != to_id:
		return {"most": 0.0, "why": "내 나루로만 이어진 뱃길이 없습니다."}
	var days := 0.0
	for i in path.size() - 1:
		days += Waterways.days(world, path[i], path[i + 1])
	var most := mini(city.boats, _hands(city, GameConfig.BOAT_CREW))
	most = mini(most, int(city.food / _trail_food(0.0, GameConfig.BOAT_CREW, days)))
	return {"most": float(most), "days": days, "boat": true, "path": path, "relay": -1, "why": "" if most > 0 else "배를 몰 사람이나 길에서 먹을 식량이 모자랍니다."}


## 이 성 백성으로 꾸릴 수 있는 조 수 (한 조 per 명)
static func _hands(city: CityData, per: int) -> int:
	return Supply.porter_carts(city) * GameConfig.CART_CREW / per


## 짐꾼 한 조(수레 한 대를 끌 사람들)가 모는 말 수
static func _team() -> int:
	return GameConfig.HORSES_PER_HERDER * GameConfig.CART_CREW


## 말 herd 필(가는 길만)과 사람 crew 명(오가는 길)이 먹을 식량
static func _trail_food(herd: float, crew: float, days: float) -> float:
	var d := maxf(days, 1.0)
	return herd * GameConfig.HORSE_FOOD_PER_DAY * d + crew * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * 2.0 * d


## amount 를 보내면 드는 것 (창에 보여 줌): {"carts", "boats", "crew", "food": 보내는 성에서 빠지는 식량, "days": 모두 닿는 날}
static func load_out(goods: int, o: Dictionary, amount: float) -> Dictionary:
	var out := {"carts": 0, "boats": 0, "crew": 0, "food": 0.0, "days": o.days}
	match goods:
		Goods.HORSES:
			out.crew = ceili(amount / _team()) * GameConfig.CART_CREW
			out.food = _trail_food(amount, out.crew, o.days)
		Goods.BOATS:
			out.boats = int(amount)
			out.crew = out.boats * GameConfig.BOAT_CREW
			out.food = _trail_food(0.0, out.crew, o.days)
		_:
			var left := amount
			for part: Dictionary in o.parts:
				if left < 1.0 or (out.crew > 0 and left < GameConfig.RELIEF_MIN_AMOUNT):
					break
				var put := minf(left, part.most)
				var n := mini(ceili(put / part.load.net), part.units)
				out["boats" if part.leg.boat else "carts"] += n
				out.crew += n * (GameConfig.BOAT_CREW if part.leg.boat else GameConfig.CART_CREW)
				out.food += n * part.load.crew + put
				out.days = maxf(out.days, part.days)
				left -= put
	return out


## 보냄. 떠난 수송대들을 돌려줌 (못 보내면 빈 배열)
static func send(world: World, goods: int, from_id: int, to_id: int, amount: float) -> Array[Army]:
	var out: Array[Army] = []
	var o := offer(world, goods, from_id, to_id)
	amount = minf(amount, o.most)
	if amount < 1.0:
		return out
	var before := world.war.armies.size()
	if goods == Goods.FOOD:
		ReliefConvoys.send(world, from_id, to_id, amount)
	else:
		_drive(world, goods, from_id, to_id, int(amount), o)
	for i in range(before, world.war.armies.size()):
		var a := world.war.armies[i]
		a.by_hand = true
		out.append(a)
		world.war.add_log(world, "%s 출발 → %s (%s, %d일)" % [a.label, world.cities[to_id].name, load_text(a), maxi(ceili(o.days), 1)])
	return out


## 말 떼 또는 빈 배를 떠나보냄
static func _drive(world: World, goods: int, from_id: int, to_id: int, amount: int, o: Dictionary) -> void:
	var city := world.cities[from_id]
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	var by_boat := goods == Goods.BOATS
	var n := Supply.attach_train(world, convoy, from_id, amount if by_boat else ceili(float(amount) / _team()), by_boat)
	if n <= 0:
		return
	if by_boat:
		convoy.ferry = true
	else:
		convoy.carts = 0  # 짐꾼은 수레 없이 말을 몲 → 걷는 속도
		convoy.herd = mini(amount, n * _team())
		city.horses -= convoy.herd
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = city.realm
	convoy.home_city = from_id
	convoy.target_city = to_id
	convoy.mission = Army.Mission.SUPPLY
	convoy.supply_for = -1
	convoy.supply_city = to_id
	convoy.path = o.path
	convoy.prev_road_t = convoy.road_t()
	convoy.food = minf(_trail_food(convoy.herd, convoy.crew.size(), o.days), city.food)
	city.move_food(-convoy.food, FoodBook.Why.SENT)
	if not by_boat:
		ConvoyEscort.attach(world, convoy, o.days)
	convoy.label = "%s %s %s" % [Realms.realm_name(world, city.realm), city.name, "빈 배" if by_boat else "말 떼"]
	world.war.armies.append(convoy)


## 받을 성에 닿은 말과 배를 넘겨줌 (ReliefConvoys.arrive 가 부름). 사공은 걸어서 돌아감
static func unload(world: World, convoy: Army, city: CityData) -> void:
	if not convoy.has_load():
		return
	if city.realm == world.player_realm:
		world.war.add_log(world, "%s → %s %s 도착" % [convoy.label, city.name, load_text(convoy)])
	city.horses += convoy.herd
	convoy.herd = 0
	if convoy.ferry:
		city.boats += convoy.boats
		convoy.boats = 0
		convoy.ferry = false


## 수송대의 짐 한마디: "식량 1,200" / "말 30필" / "배 5척"
static func load_text(a: Army) -> String:
	if a.herd > 0:
		return "말 %d필" % a.herd
	if a.ferry:
		return "배 %d척" % a.boats
	return "식량 %d" % int(a.cargo)


## 이 성으로 짐을 싣고 오는 수송대들 (저절로 떠난 것도)
static func incoming(world: World, to_id: int) -> Array[Army]:
	return world.war.armies.filter(func(a: Army) -> bool:
		return a.is_convoy() and a.supply_city == to_id and a.mission == Army.Mission.SUPPLY and a.state != Army.State.DONE and a.has_load())
