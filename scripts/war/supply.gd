class_name Supply
extends RefCounted
## 보급: 치중대와 수송대 (Phase 4-⑤, 1부)
##
## [치중대] 출정할 때 병사는 각자 SOLDIER_CARRY_DAYS 일분을 들고, 수레가 TRAIN_DAYS 일분(먼 길이면 도착까지 먹을 만큼)을 더 싣고 함께 떠납니다.
##   수레 한 대 = CART_CAPACITY 일분, 수송인 CART_CREW 명. 수레는 따로 세지 않고(2026-12-22: 수레 재고를 없앰, 백성의 소 수레를 징발한 셈)
##   성에서 뽑을 수 있는 짐꾼 수가 한도입니다: 백성 × PORTER_MAX_SHARE 명까지 (porter_carts). 수송인은 고향 도시의 실제 사람(15~55세 남자 백성)이고,
##   출정 동안 도시 인구 조사에서 빠지며 하루 1일분씩 먹습니다. 수레가 있으면 군대가 수레 속도로 느려집니다.
## [수송대] (움직임은 Convoys) 군대의 군량이 SUPPLY_REORDER_DAYS 일보다 적게 남으면, 가장 가까운 내 도시들이 수레를 보내
##   SUPPLY_CONVOY_DAYS 일분을 가져다줍니다 (짐꾼 한도 안에서). 수송인은 오가는 길 내내 먹으므로, 먼 곳일수록 실제로 닿는 양이 줄고
##   너무 멀면 보낼 수 없습니다. 수송대는 내 도시만 지나는 길로 다니고, 군량을 건넨 뒤 빈 수레로 돌아옵니다.
## [약탈] 길 위에서 적군이 수송대를 만나면 덮칩니다. 수송인은 흩어져 고향으로 도망치고, 덮친 군대의 방식(Army.raid_policy)에 따라
##   수레째 끌고 감(군량 전부, 대신 느려지고 쫓아온 주인에게 야전에서 지면 되찾김) / 일부만 챙기고 불태움 / 모두 불태움
## [배] 강으로 갈 수 있는 데까지는 배(BOAT_CAPACITY, 사공 BOAT_CREW)로 갑니다. 나루에서 수레와 갈아 실음 (SupplyRoute). 배는 성마다 가진 척수만큼 (군주 식량으로 만듦, Boats).

const Role := PopulationStore.Role


# ─────────────────────────────────────────────
# 치중대 (출정할 때)
# ─────────────────────────────────────────────

## 이 성에서 지금 더 꾸릴 수 있는 수레 수 = (백성 + 나가 있는 짐꾼) × PORTER_MAX_SHARE - 나가 있는 짐꾼, ÷ CART_CREW.
## 백성 수는 매달 인구 조사 값, 나가 있는 짐꾼(porters_out)은 인구 조사 때 세고 짐꾼을 뽑을 때마다 더함
static func porter_carts(city: CityData) -> int:
	var out: int = city.census.get("porters_out", 0)
	var limit := int((int(city.census.get("farmers", 0)) + out) * GameConfig.PORTER_MAX_SHARE)
	return maxi(limit - out, 0) / GameConfig.CART_CREW


## 병사 count 명이 days 일분(기본 TRAIN_DAYS)을 싣고 가려면 필요한 수레 수 (수송인 자신이 먹을 몫까지 계산)
static func carts_needed(count: int, days: int = GameConfig.TRAIN_DAYS) -> int:
	var f := GameConfig.FOOD_PER_PERSON_PER_DAY
	var need := days * count * GameConfig.MARCH_FOOD_MULTIPLIER * f
	var net := maxf(GameConfig.CART_CAPACITY - days * GameConfig.CART_CREW * GameConfig.CREW_FOOD_MULTIPLIER * f, 1.0)
	return ceili(need / net)


## 치중대가 실을 일수: 목적지까지 수레 속도로 걷는 날 + SUPPLY_ARRIVE_SPARE_DAYS 를 병사 휴대분으로 못 채우는 만큼
## (최소 TRAIN_DAYS). 먼 길일수록 수레가 많이 필요함 (2026-12-19 포위전 2단계: 먼 원정이 도착하자마자 굶던 문제)
static func train_days_for(path: Array[int], world: World) -> int:
	return train_days(Realms.path_days(world, path))


## 행군 days 일 걸리는 곳까지 갈 치중대가 실을 군량 일수
static func train_days(days: float) -> int:
	var march := days / GameConfig.CART_SPEED_FACTOR
	return maxi(GameConfig.TRAIN_DAYS, ceili(march + GameConfig.SUPPLY_ARRIVE_SPARE_DAYS - GameConfig.SOLDIER_CARRY_DAYS))


## 수레로 march 일 걸리는 곳에 수송대를 보낼 때 한 대가 실제로 건네는 몫 (0~1, 나머지는 오가는 수송인이 먹음)
static func line_net_share(march: float) -> float:
	var crew_food := GameConfig.CART_CREW * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * 2.0 * march
	return 1.0 - crew_food / GameConfig.CART_CAPACITY


## 수송대는 집결지가 아니라 앞쪽 현에서 떠나므로, 아래 두 함수는 묶음(Commandery)의 현마다 목적지까지의 거리를 따로 잼
## (2026-12-24: 집결지에서만 재서, 현이 국경에 붙어 있어도 "보급선이 너무 멀다"고 보던 문제. 성도→한중)

## src 묶음의 어느 현에서든 dst 까지 수송대가 군량을 건넬 수 있는 보급선인지 (AI_SUPPLY_MIN_NET 이상 남음)
static func line_ok(world: World, src: int, dst: int) -> bool:
	return flow_soldiers(world, src, dst) >= 0.0


## 포위하며 버티는 동안 src 묶음의 현들이 수송대로 계속 먹일 수 있는 병사 수. 닿는 현이 하나도 없으면 -1.
## 병사 1명을 먹이려면 수레가 (하루 군량 × 오가는 날 ÷ 한 대가 건네는 양) 대 늘 길 위에 있어야 함 (현지 조달 몫은 뺌)
static func flow_soldiers(world: World, src: int, dst: int) -> float:
	var key := ["보급", src, dst]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var need_per_day := (GameConfig.MARCH_FOOD_MULTIPLIER - GameConfig.FORAGE_PER_SOLDIER) * GameConfig.FOOD_PER_PERSON_PER_DAY
	var fed := -1.0
	for c in Commandery.group(world, src):
		var days := Realms.route_days(world, c, dst)
		if days < 0:
			continue
		var march := days / GameConfig.CART_SPEED_FACTOR
		var share := line_net_share(march)
		if share >= GameConfig.AI_SUPPLY_MIN_NET:
			var carts_per := need_per_day * 2.0 * march / (GameConfig.CART_CAPACITY * share)
			fed = maxf(fed, 0.0) + porter_carts(world.cities[c]) / maxf(carts_per, 0.0001)
	var by_boat: float = _boat_flow(world, src, dst, need_per_day, false).fed
	if by_boat > 0.0:
		fed = maxf(fed, 0.0) + by_boat
	return ThinkMemo.keep(key, fed)


## 막는 남의 나루를 차지했을 때 src 묶음이 dst 앞의 군대를 먹일 수 있는 병사 수와, 그러려면 차지할 나루 {"fed", "blocks"} (가는 순서대로).
## 뱃길이 막혀 있지 않으면 blocks 는 빈 배열 (사용자 요청 2026-12-26: 보급로를 잴 때 나루를 차지하는 경우도 견줌)
static func open_flow(world: World, src: int, dst: int) -> Dictionary:
	var need_per_day := (GameConfig.MARCH_FOOD_MULTIPLIER - GameConfig.FORAGE_PER_SOLDIER) * GameConfig.FOOD_PER_PERSON_PER_DAY
	return _boat_flow(world, src, dst, need_per_day, true)


## 그 묶음의 배로 먹일 수 있는 병사 수 (2026-12-24): 강을 따라 배로 가서 나루에서 갈아 싣는 만큼.
## 나루에서 목적지까지 남은 길은 그 나루 성의 짐꾼이 나를 수 있는 만큼만 (나루마다 한 번만 셈).
## force 면 막는 나루를 차지했다고 치고, 가장 많이 나르는 나루의 길을 여는 만큼만 셈
static func _boat_flow(world: World, src: int, dst: int, need_per_day: float, force: bool) -> Dictionary:
	var ports: Array[int] = []
	for c in Commandery.group(world, src):
		if world.cities[c].boats > 0 and c != dst:
			ports.append(c)
	if ports.is_empty():
		return {"fed": 0.0, "blocks": [] as Array[int]}
	var realm := world.cities[src].realm
	var key := ["수송로", dst, realm, force]
	var route: SupplyRoute = ThinkMemo.data[key] if ThinkMemo.on and ThinkMemo.data.has(key) \
			else ThinkMemo.keep(key, SupplyRoute.plan(world, dst, realm, false, force))
	var open: Array[int] = []  # 차지할 나루: 배로 가장 많이 나를 수 있는 나루에서 떠나는 길
	if force:
		var most := 0.0
		for c in ports:
			if route.days(c, SupplyRoute.WATER) == INF:
				continue
			var l := route.leg(c, SupplyRoute.WATER)
			var n: float = mini(world.cities[c].boats, l.fleet) * Convoys.load_of(true, l.days).net / maxf(l.days, 0.5)
			if n > most:
				most = n
				open = route.blocks(c, realm)
	var at_hub := {}  # 갈아 싣는 나루(또는 목적지) → 배로 거기까지 먹일 수 있는 병사 수
	for c in ports:
		if route.days(c, SupplyRoute.WATER) == INF:
			continue
		if force and route.blocks(c, realm).any(func(p: int) -> bool: return not open.has(p)):
			continue
		var leg := route.leg(c, SupplyRoute.WATER)
		var load := Convoys.load_of(true, leg.days)
		if load.net >= load.cap * GameConfig.AI_SUPPLY_MIN_NET:
			at_hub[leg.end] = at_hub.get(leg.end, 0.0) + mini(world.cities[c].boats, leg.fleet) * load.net / (need_per_day * maxf(2.0 * leg.days, 1.0))
	var fed := 0.0
	for hub: int in at_hub:
		if hub == dst:
			fed += at_hub[hub]
			continue
		var leg := route.leg(hub, SupplyRoute.LAND)
		var share := line_net_share(leg.days)
		if leg.end == dst and share >= GameConfig.AI_SUPPLY_MIN_NET:
			var carts := porter_carts(world.cities[hub])
			fed += minf(at_hub[hub] * share, carts * GameConfig.CART_CAPACITY * share / (need_per_day * maxf(2.0 * leg.days, 1.0)))
	return {"fed": fed, "blocks": open}


## AI 출정 한도: src 에서 dst 까지 치중대를 끌고 가 도착할 때 군량이 남고, 그 뒤에도 수송대로 먹일 수 있는 병사 수 (want 이하).
## 보급선이 너무 길면(어느 현의 수송대도 AI_SUPPLY_MIN_NET 을 못 건넴) 0
static func reach_count(world: World, src: int, dst: int, want: int) -> int:
	var route := Realms.route_days(world, src, dst)
	var fed := flow_soldiers(world, src, dst)
	if route < 0 or fed < 0.0:
		return 0
	return mini(train_count(world, src, route, want), int(fed))


## 치중대만으로 꾸릴 수 있는 병사 수 (want 이하, route = 목적지까지 행군 일수): 목적지까지 걷는 날 + 여유만큼 실을 수레와 고향 식량 한도.
## 수송대 흐름은 따지지 않음 → 닿자마자 치는 짧은 출정(AiWar 의 기습 강습)에 씀 (2026-12-20)
static func train_count(world: World, src: int, route: float, want: int) -> int:
	var days := train_days(route)
	var carts_per := carts_needed(1000, days) / 1000.0
	var by_carts := int(Commandery.porter_carts(world, src) / maxf(carts_per, 0.0001))
	var food_per := GameConfig.SOLDIER_CARRY_DAYS * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY \
			+ carts_per * GameConfig.CART_CAPACITY
	var by_food := int(Commandery.food(world, src) * GameConfig.MARCH_FOOD_MAX_SHARE / food_per)
	return mini(want, mini(by_carts, by_food))


## 출정할 때 싣고 가는 군량 = 병사 휴대분 + 수레 적재량 (단 고향 식량의 MARCH_FOOD_MAX_SHARE 까지)
static func starting_food(count: int, carts: int, city_food: float) -> float:
	var carry := count * GameConfig.SOLDIER_CARRY_DAYS * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY
	return minf(carry + carts * GameConfig.CART_CAPACITY, city_food * GameConfig.MARCH_FOOD_MAX_SHARE)


## 군대에 치중대를 붙임: 수송인(사공)을 뽑아 군대 번호를 적음 (배는 도시에서 뺌). 실제로 붙인 수레(배) 수를 돌려줌
static func attach_train(world: World, army: Army, city_id: int, want: int, by_boat: bool = false) -> int:
	var city := world.cities[city_id]
	var per := GameConfig.BOAT_CREW if by_boat else GameConfig.CART_CREW
	var n := mini(want, city.boats if by_boat else porter_carts(city))
	if n <= 0:
		return 0
	var crew := pick_crew(world, city_id, n * per)
	n = mini(n, crew.size() / per)
	crew.resize(n * per)
	for pid in crew:
		world.store.set_army(pid, army.id)
	if by_boat:
		city.boats -= n
		army.boats += n
	else:
		army.carts += n
	army.crew.append_array(crew)  # 여러 현에서 차례로 붙일 수 있음 (Expedition)
	city.census["porters_out"] = int(city.census.get("porters_out", 0)) + crew.size()
	if not by_boat:
		city.census.farmers = maxi(int(city.census.farmers) - crew.size(), 0)  # 다음 인구 조사 전까지 짐꾼을 백성에서 빼 둠
	city.census.population -= crew.size()
	city.census.adults -= crew.size()
	return n


## 수송인 n 명을 고름: 그 도시의 15~55세 남성 백성 (군역으로 끌려 나감. 군대에 속하지 않은 사람만)
static func pick_crew(world: World, city_id: int, n: int) -> PackedInt32Array:
	var store := world.store
	var alive := store.alive
	var city_arr := store.city_id
	var army_arr := store.army_id
	var role_arr := store.role
	var gender_arr := store.gender
	var birth := store.birth_day
	var oldest := world.today - 55 * GameConfig.DAYS_PER_YEAR
	var youngest := world.today - 15 * GameConfig.DAYS_PER_YEAR
	var out := PackedInt32Array()
	for id in store.resident_ids(city_id):
		if out.size() >= n:
			return out
		if alive[id] == 1 and city_arr[id] == city_id and army_arr[id] < 0 and role_arr[id] == Role.FARMER \
				and gender_arr[id] == PopulationStore.Gender.MALE and birth[id] >= oldest and birth[id] <= youngest:
			out.append(id)
	return out


## 치중대를 도시에 풀어 줌: 수송인은 그 도시 사람이 되고, 배는 그 도시 나루로 (수레는 따로 세지 않음).
## 그 도시와 한 묶음인 현에서 온 수송인은 제 현으로 돌아감 (Commandery). 돌려주는 값: 사람이 들어간 성 번호들
static func release_train(world: World, army: Army, city_id: int) -> PackedInt32Array:
	var store := world.store
	var touched := PackedInt32Array()
	for pid in army.crew:
		if store.alive[pid] == 1:
			store.set_army(pid, PopulationStore.NO_ID)
			if not (world.cities[city_id].realm == army.realm and Commandery.same_group(world, store.city_id[pid], city_id)):
				store.set_city(pid, city_id)
			if not touched.has(store.city_id[pid]):
				touched.append(store.city_id[pid])
	world.cities[city_id].boats += army.boats
	army.crew = PackedInt32Array()
	army.carts = 0
	army.boats = 0
	army.hauled_carts = 0
	return touched


## 군대가 전멸했을 때: 수송인은 수레를 버리고 가장 가까운 내 도시(없으면 그 자리 도시)로 흩어짐
static func scatter_train(world: World, army: Army) -> void:
	if army.crew.is_empty():
		return
	var here := army.from_city()
	var dest: int = WarOutcome.fallback_city(world, army, here)
	if not army.aboard:
		RiverMarch.moor(world, army, here)  # 아직 타지 않은 배는 나루에 그대로 있음
	army.carts = 0
	army.boats = 0
	army.hauled_carts = 0
	release_train(world, army, dest if dest >= 0 else here)


# ─────────────────────────────────────────────
# 약탈 (수송대 움직임·전달은 Convoys)
# ─────────────────────────────────────────────

## 적군이 수송대를 덮침. 수송인은 흩어져 도망치고, 군량·수레는 덮친 군대의 방식대로
static func raid(world: World, convoy: Army, raider: Army) -> void:
	var seized := convoy.cargo + convoy.food
	var taken := 0.0
	var text := ""
	match raider.raid_policy:
		Army.RaidPolicy.HAUL:
			taken = seized
			raider.hauled_carts += convoy.carts
			raider.hauled_food += taken
			raider.hauled_from = convoy.realm
			text = "수레 %d대째 끌고 감 (군량 %d, 느려짐)" % [convoy.carts, int(taken)] if convoy.boats <= 0 \
					else "배 %d척의 군량 %d 빼앗음" % [convoy.boats, int(taken)]
		Army.RaidPolicy.SKIM:
			taken = minf(seized, carry_capacity(raider))
			text = "군량 %d만 챙기고 수레 %d대 불태움" % [int(taken), convoy.carts]
		_:
			text = "수레 %d대와 군량 %d 모두 불태움" % [convoy.carts, int(seized)]
	if convoy.herd > 0:
		text += ", 말 %d필은 흩어져 잃음" % convoy.herd
		convoy.herd = 0
	raider.food += taken
	world.war.add_log(world, "%s, %s에게 약탈당함! %s" % [convoy.label, Realms.realm_name(world, raider.realm), text])
	convoy.cargo = 0.0
	convoy.food = 0.0
	ConvoyEscort.release(world, convoy, WarOutcome.fallback_city(world, convoy, convoy.from_city()))
	scatter_train(world, convoy)  # 수송인은 도망치고, 수송대의 수레는 주인을 잃음
	convoy.state = Army.State.DONE


## 병사들이 몸에 지고 갈 수 있는 군량 (SOLDIER_CARRY_DAYS 일분)
static func carry_capacity(army: Army) -> float:
	return army.alive_count() * GameConfig.SOLDIER_CARRY_DAYS * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY


## 야전에서 진 군대가 빼앗아 끌고 가던 수레를, 원래 주인 세력의 이긴 군대가 되찾음
static func recapture(world: World, loser: Army, winner: Army) -> void:
	if loser.hauled_carts <= 0 or loser.hauled_from != winner.realm:
		return
	var back := minf(loser.hauled_food, loser.food)
	loser.food -= back
	winner.food += back
	winner.hauled_carts += loser.hauled_carts
	winner.hauled_from = RealmData.NONE  # 제 것을 되찾았으니 다시 빼앗긴 것으로 치지 않음
	world.war.add_log(world, "%s, 빼앗겼던 수레 %d대·군량 %d 재탈환!" % [winner.label, loser.hauled_carts, int(back)])
	loser.hauled_carts = 0
	loser.hauled_food = 0.0
	loser.hauled_from = RealmData.NONE
