class_name Supply
extends RefCounted
## 보급: 치중대와 수송대 (Phase 4-⑤, 1부)
##
## [치중대] 출정할 때 병사는 각자 SOLDIER_CARRY_DAYS 일분을 들고, 소 수레가 TRAIN_DAYS 일분을 더 싣고 함께 떠납니다.
##   수레 한 대 = CART_CAPACITY 일분, 수송인 CART_CREW 명. 수송인은 고향 도시의 실제 사람(역부 → 농민 순)이고,
##   출정 동안 도시 인구 조사에서 빠지며 하루 1일분씩 먹습니다. 수레가 있으면 군대가 수레 속도로 느려집니다.
## [수송대] 군대의 군량이 SUPPLY_REORDER_DAYS 일보다 적게 남으면, 가장 가까운 내 도시가 수레를 보내
##   SUPPLY_CONVOY_DAYS 일분을 가져다줍니다. 수송인은 오가는 길 내내 먹으므로, 먼 곳일수록 실제로 닿는 양이 줄고
##   너무 멀면 보낼 수 없습니다. 수송대는 내 도시만 지나는 길로 다니고, 군량을 건넨 뒤 빈 수레로 돌아옵니다.
## [약탈] 길 위에서 적군이 수송대를 만나면 덮칩니다. 수송인은 흩어져 고향으로 도망치고, 덮친 군대의 방식(Army.raid_policy)에 따라
##   수레째 끌고 감(군량 전부, 대신 느려지고 쫓아온 주인에게 야전에서 지면 되찾김) / 일부만 챙기고 불태움 / 모두 불태움
## [수레 만들기] 매달 1일, 도시마다 모자란 수레를 군수물자로 조금씩 만듭니다 (한도 = 인구 × CARTS_PER_PERSON).

const Role := PopulationStore.Role


# ─────────────────────────────────────────────
# 치중대 (출정할 때)
# ─────────────────────────────────────────────

## 병사 count 명이 TRAIN_DAYS 일분을 싣고 가려면 필요한 수레 수 (수송인 자신이 먹을 몫까지 계산)
static func carts_needed(count: int) -> int:
	var f := GameConfig.FOOD_PER_PERSON_PER_DAY
	var need := GameConfig.TRAIN_DAYS * count * GameConfig.MARCH_FOOD_MULTIPLIER * f
	var net := GameConfig.CART_CAPACITY - GameConfig.TRAIN_DAYS * GameConfig.CART_CREW * GameConfig.CREW_FOOD_MULTIPLIER * f
	return ceili(need / net)


## 출정할 때 싣고 가는 군량 = 병사 휴대분 + 수레 적재량 (단 고향 식량의 MARCH_FOOD_MAX_SHARE 까지)
static func starting_food(count: int, carts: int, city_food: float) -> float:
	var carry := count * GameConfig.SOLDIER_CARRY_DAYS * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY
	return minf(carry + carts * GameConfig.CART_CAPACITY, city_food * GameConfig.MARCH_FOOD_MAX_SHARE)


## 군대에 치중대를 붙임: 수레를 도시에서 빼고, 수송인을 뽑아 군대 번호를 적음. 실제로 붙인 수레 수를 돌려줌
static func attach_train(world: World, army: Army, city_id: int, want_carts: int) -> int:
	var city := world.cities[city_id]
	var carts := mini(want_carts, city.carts)
	if carts <= 0:
		return 0
	var crew := pick_crew(world, city_id, carts * GameConfig.CART_CREW)
	carts = mini(carts, crew.size() / GameConfig.CART_CREW)
	crew.resize(carts * GameConfig.CART_CREW)
	for pid in crew:
		world.store.set_army(pid, army.id)
	city.carts -= carts
	army.carts = carts
	army.crew = crew
	city.census.population -= crew.size()
	city.census.adults -= crew.size()
	return carts


## 수송인 n 명을 고름: 그 도시의 15~55세 남성 중 역부 먼저, 그다음 농민 (군대에 속하지 않은 사람만)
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
	for wanted in [Role.LABORER, Role.FARMER]:
		for id in store.size():
			if out.size() >= n:
				return out
			if alive[id] == 1 and city_arr[id] == city_id and army_arr[id] < 0 and role_arr[id] == wanted \
					and gender_arr[id] == PopulationStore.Gender.MALE and birth[id] >= oldest and birth[id] <= youngest:
				out.append(id)
	return out


## 치중대를 도시에 풀어 줌: 수송인은 그 도시 사람이 되고, 수레는 그 도시 창고로
static func release_train(world: World, army: Army, city_id: int) -> void:
	for pid in army.crew:
		if world.store.alive[pid] == 1:
			world.store.set_army(pid, PopulationStore.NO_ID)
			world.store.set_city(pid, city_id)
	world.cities[city_id].carts += army.carts + army.hauled_carts
	army.crew = PackedInt32Array()
	army.carts = 0
	army.hauled_carts = 0


## 군대가 전멸했을 때: 수송인은 수레를 버리고 가장 가까운 내 도시(없으면 그 자리 도시)로 흩어짐
static func scatter_train(world: World, army: Army) -> void:
	if army.crew.is_empty():
		return
	var here := army.from_city()
	var dest: int = WarOutcome.fallback_city(world, army, here)
	army.carts = 0
	army.hauled_carts = 0
	release_train(world, army, dest if dest >= 0 else here)


# ─────────────────────────────────────────────
# 수송대
# ─────────────────────────────────────────────

## 군량이 떨어져 가는 군대마다 수송대를 보냄 (이미 가는 수송대가 있으면 안 보냄)
static func order_convoys(world: World) -> void:
	for army in world.war.armies:
		if army.is_convoy() or army.state == Army.State.DONE or army.mission != Army.Mission.ATTACK:
			continue
		if army.food_days() >= GameConfig.SUPPLY_REORDER_DAYS or _has_convoy(world, army.id):
			continue
		send_convoy(world, army)


static func _has_convoy(world: World, army_id: int) -> bool:
	for a in world.war.armies:
		if a.is_convoy() and a.supply_for == army_id and a.state != Army.State.DONE:
			return true
	return false


## 가장 가까운 내 도시에서 수송대를 보냄. 보냈으면 true
static func send_convoy(world: World, army: Army) -> bool:
	var anchor := army.anchor_city()
	var src := -1
	var path: Array[int] = []
	for c in Realms.cities_of(world, army.realm):
		var p := Realms.find_path(world, c, anchor, army.realm)
		if not p.is_empty() and (src < 0 or Realms.path_days(world, p) < Realms.path_days(world, path)):
			src = c
			path = p
	if src < 0:
		return _warn(world, army, "돌아갈 내 도시와 이어진 길이 없어")
	var city := world.cities[src]
	# 수레 속도로 오가는 일수, 수레 한 대가 실제로 건넬 수 있는 양
	var round_trip := 2.0 * Realms.path_days(world, path) / GameConfig.CART_SPEED_FACTOR
	var crew_food_per_cart := GameConfig.CART_CREW * GameConfig.CREW_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * round_trip
	var net := GameConfig.CART_CAPACITY - crew_food_per_cart
	if net < GameConfig.CART_CAPACITY * 0.1:
		return _warn(world, army, "보급선이 너무 길어 (%s에서 왕복 %d일)" % [city.name, int(round_trip)])
	var want := ceili(GameConfig.SUPPLY_CONVOY_DAYS * army.daily_food() / net)
	want = mini(want, int(city.food * GameConfig.MARCH_FOOD_MAX_SHARE / GameConfig.CART_CAPACITY))
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	if attach_train(world, convoy, src, want) <= 0:
		return _warn(world, army, "%s에 수레나 수송인, 식량이 없어" % city.name)
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = army.realm
	convoy.home_city = src
	convoy.target_city = anchor
	convoy.mission = Army.Mission.SUPPLY
	convoy.supply_for = army.id
	convoy.path = path
	convoy.prev_road_t = convoy.road_t()
	convoy.food = crew_food_per_cart * convoy.carts
	convoy.cargo = net * convoy.carts
	city.food -= convoy.food + convoy.cargo
	convoy.label = "%s %s 수송대" % [Realms.realm_name(world, army.realm), city.name]
	world.war.armies.append(convoy)
	army.supply_warned = false
	world.war.add_log(world, "%s 출발: 수레 %d대 → %s (군량 %d)" % [convoy.label, convoy.carts, army.label, int(convoy.cargo)])
	return true


## 수송대를 보낼 수 없을 때 한 번만 소식을 남김
static func _warn(world: World, army: Army, why: String) -> bool:
	if not army.supply_warned:
		army.supply_warned = true
		world.war.add_log(world, "%s: %s 수송대를 보낼 수 없음" % [army.label, why])
	return false


## 수송대 하루: 수송인이 먹고, 수레 속도로 가고, 도시에 닿으면 건네기·갈아타기·돌아오기
static func march_convoy(world: World, convoy: Army) -> void:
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
		_convoy_arrived(world, convoy, convoy.from_city())


static func _convoy_arrived(world: World, convoy: Army, node: int) -> void:
	if convoy.mission == Army.Mission.RETURN:
		if world.cities[node].realm == convoy.realm:
			_unload_home(world, convoy, node)
		else:
			_go_home(world, convoy, node)  # 돌아왔더니 도시가 넘어감 → 다른 내 도시로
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


## 군량을 건네고 돌아섬
static func deliver(world: World, convoy: Army, target: Army) -> void:
	target.food += convoy.cargo
	if target.realm == world.player_realm:
		world.war.add_log(world, "%s → %s 군량 %d 전달 (이제 %d일분)" % [convoy.label, target.label, int(convoy.cargo), int(target.food_days())])
	convoy.cargo = 0.0
	_go_home(world, convoy, convoy.from_city())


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
	release_train(world, convoy, city_id)
	convoy.state = Army.State.DONE


# ─────────────────────────────────────────────
# 약탈과 마중
# ─────────────────────────────────────────────

## 길 위 수송대 주변: 적군이 있으면 약탈당하고, 찾던 내 군대가 같은 길 가까이 있으면 그 자리에서 건넴
static func find_raids(world: World) -> void:
	for convoy in world.war.armies:
		if not convoy.is_convoy() or convoy.state != Army.State.MARCH or not convoy.is_on_road():
			continue
		for other in world.war.armies:
			if other.is_convoy() or other.state == Army.State.DONE or not other.is_on_road():
				continue
			if other.road_key() != convoy.road_key() or not _close(convoy, other):
				continue
			if other.realm != convoy.realm and other.state == Army.State.MARCH:
				raid(world, convoy, other)
				break
			if other.id == convoy.supply_for and convoy.mission == Army.Mission.SUPPLY:
				deliver(world, convoy, other)
				break


## 같은 길에서 가까이 있거나 어제오늘 사이에 서로 지나침
static func _close(a: Army, b: Army) -> bool:
	var now := a.road_t() - b.road_t()
	var before := a.prev_road_t - b.prev_road_t
	return absf(now) <= GameConfig.ENCOUNTER_RANGE or now * before < 0.0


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
			text = "수레 %d대째 끌고 감 (군량 %d, 느려짐)" % [convoy.carts, int(taken)]
		Army.RaidPolicy.SKIM:
			taken = minf(seized, carry_capacity(raider))
			text = "군량 %d만 챙기고 수레 %d대 불태움" % [int(taken), convoy.carts]
		_:
			text = "수레 %d대와 군량 %d 모두 불태움" % [convoy.carts, int(seized)]
	raider.food += taken
	world.war.add_log(world, "%s, %s에게 약탈당함! %s" % [convoy.label, Realms.realm_name(world, raider.realm), text])
	convoy.cargo = 0.0
	convoy.food = 0.0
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


# ─────────────────────────────────────────────
# 수레 만들기 (매달 1일)
# ─────────────────────────────────────────────

static func build_carts(world: World) -> void:
	for city in world.cities:
		var cap := int(city.census.population * GameConfig.CARTS_PER_PERSON)
		var n := mini(cap - city.carts, maxi(int(cap * GameConfig.CART_BUILD_SHARE), 1))
		n = mini(n, int(city.goods / GameConfig.CART_GOODS_COST))
		if n > 0:
			city.carts += n
			city.goods -= n * GameConfig.CART_GOODS_COST
