class_name Treasury
extends RefCounted
## 세력 전체의 물자를 다루는 도우미 (Phase 4-⑥ 외교). 물자는 도시마다 따로 있으므로,
## 세력이 금·식량·군수·말을 내거나 받을 때 여러 도시에 나눠 처리합니다.
##   - 낼 때: 가진 것이 많은 도시부터
##   - 받을 때: 그 세력에서 인구가 가장 많은 도시(도읍 역할)로


static func total(world: World, realm: int, kind: String) -> float:
	var t := 0.0
	for id in Realms.cities_of(world, realm):
		t += get_amount(world.cities[id], kind)
	return t


static func total_gold(world: World, realm: int) -> float:
	return total(world, realm, "gold")


## 세력이 kind 를 amount 만큼 냄 (많이 가진 도시부터). 실제로 낸 양을 돌려줌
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


static func pay_gold(world: World, realm: int, amount: float) -> float:
	return pay(world, realm, "gold", amount)


## 세력이 kind 를 받음 (가장 큰 도시로). 도시가 없으면 아무 일도 없음
static func receive(world: World, realm: int, kind: String, amount: float) -> void:
	var cap := capital(world, realm)
	if cap >= 0:
		set_amount(world.cities[cap], kind, get_amount(world.cities[cap], kind) + amount)


static func receive_gold(world: World, realm: int, amount: float) -> void:
	receive(world, realm, "gold", amount)


## 세력에서 인구가 가장 많은 도시 (없으면 -1)
static func capital(world: World, realm: int) -> int:
	var best := -1
	for id in Realms.cities_of(world, realm):
		if best < 0 or world.cities[id].census.population > world.cities[best].census.population:
			best = id
	return best


static func get_amount(c: CityData, kind: String) -> float:
	match kind:
		"food":
			return c.food
		"goods":
			return c.goods
		"horses":
			return float(c.horses)
		_:
			return c.gold


static func set_amount(c: CityData, kind: String, v: float) -> void:
	match kind:
		"food":
			c.food = v
		"goods":
			c.goods = v
		"horses":
			c.horses = roundi(v)  # 말은 한 필 단위
		_:
			c.gold = v
