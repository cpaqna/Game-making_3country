class_name Treasury
extends RefCounted
## 세력 전체의 물자를 다루는 도우미 (Phase 4-⑥ 외교). 물자는 도시마다 따로 있으므로,
## 세력이 식량·말을 내거나 받을 때 여러 도시에 나눠 처리합니다. (2026-12-22: 금·군수물자를 없애고 값은 군주 식량으로)
##   - 낼 때: 가진 것이 많은 도시부터
##   - 받을 때: 그 세력에서 인구가 가장 많은 도시(도읍 역할)로
##   - 다른 세력에게 주는 식량은 바로 옮기지 않고 수송대가 길을 걸어가 닿아야 들어감 (send_food, ReliefConvoys).
##     수송인이 오가며 먹는 몫은 보내는 쪽이 더 내고, 길에서 약탈당할 수 있음


static func total(world: World, realm: int, kind: String) -> float:
	var t := 0.0
	for id in Realms.cities_of(world, realm):
		t += get_amount(world.cities[id], kind)
	return t


## 세력 전체 군주 식량
static func total_food(world: World, realm: int) -> float:
	return total(world, realm, "food")


## 세력이 kind 를 amount 만큼 냄 (많이 가진 도시부터, 그 자리에서 없어짐). 실제로 낸 양을 돌려줌
static func pay(world: World, realm: int, kind: String, amount: float) -> float:
	var ids := Realms.cities_of(world, realm)
	ids.sort_custom(func(x: int, y: int) -> bool: return get_amount(world.cities[x], kind) > get_amount(world.cities[y], kind))
	var left := amount
	for id in ids:
		if left <= 0.0:
			break
		var c := world.cities[id]
		var take := minf(get_amount(c, kind), left)
		set_amount(c, kind, get_amount(c, kind) - take)
		left -= take
	return amount - left


## 세력이 kind 를 받음 (가장 큰 도시로, 그 자리에서). 도시가 없으면 아무 일도 없음. 말처럼 바로 건네는 것에만 씀
static func receive(world: World, realm: int, kind: String, amount: float) -> void:
	var cap := capital(world, realm)
	if cap >= 0:
		set_amount(world.cities[cap], kind, get_amount(world.cities[cap], kind) + amount)


## from 세력이 to 세력의 도읍으로 식량 amount 를 수송대로 보냄 (식량이 많은 성부터). 실은 양(닿을 양)의 합을 돌려줌.
## 길이 없거나 너무 멀면 0 (그 성은 못 보냄). from_city >= 0 이면 그 성에서만, to_city >= 0 이면 도읍 대신 그 성으로
static func send_food(world: World, from: int, to: int, amount: float, from_city: int = -1, to_city: int = -1) -> float:
	var cap := capital(world, to) if to_city < 0 else to_city
	if cap < 0 or amount <= 0.0:
		return 0.0
	var ids: Array = [from_city] if from_city >= 0 else Array(Realms.cities_of(world, from))
	ids.sort_custom(func(x: int, y: int) -> bool: return world.cities[x].food > world.cities[y].food)
	var left := amount
	for id in ids:
		if left < 1.0:
			break
		if world.war.besieged(id):
			continue
		var r := ReliefConvoys.send(world, id, cap, left, to)
		left -= float(r.cargo)
	return amount - left


## from 세력이 to 세력에게 식량 amount 를 보낼 수 있는지 (가진 양 + 수송인 먹을 몫 어림, 길이 있는지)
static func can_send_food(world: World, from: int, to: int, amount: float) -> bool:
	var cap := capital(world, to)
	if cap < 0:
		return false
	if total_food(world, from) < amount * GameConfig.SEND_FOOD_RESERVE_MULT:
		return false
	for id in Realms.cities_of(world, from):
		if Realms.find_path(world, id, cap).size() >= 2:
			return true
	return false


## 세력에서 인구가 가장 많은 도시 (없으면 -1)
static func capital(world: World, realm: int) -> int:
	var best := -1
	for id in Realms.cities_of(world, realm):
		if best < 0 or world.cities[id].census.population > world.cities[best].census.population:
			best = id
	return best


static func get_amount(c: CityData, kind: String) -> float:
	match kind:
		"horses":
			return float(c.horses)
		_:
			return c.food


static func set_amount(c: CityData, kind: String, v: float) -> void:
	match kind:
		"horses":
			c.horses = roundi(v)  # 말은 한 필 단위
		_:
			c.food = v
