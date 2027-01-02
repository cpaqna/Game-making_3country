class_name RiverMarch
extends RefCounted
## 이 파일이 하는 일: 병사가 배를 타고 강으로 출정하고 물러나기 (사용자 결정 2026-12-25: "병사도 배를 타고 출정하자")
##
## 근거: 삼국지 선주전(관우가 배 수백 척으로 한수를 내려감, 제갈량 등이 장강을 거슬러 오름), 문제기(조비의 수군이 영수·와수로 회수에 나감)
##
## [길] 집결지 → (걸어서) 묶음의 나루 → 배로 강을 따라 → 내릴 나루 → (걸어서) 목적지. 그중 가장 빨리 닿는 길 하나를 고름 (plan)
##   - 뱃길은 우리 편 나루만 지나감. 사이에 남의 나루가 있으면 그 앞 우리 나루에서 내려 걸어감. 목적지가 나루면 그 성 앞까지 감
##     (가는 사이 남의 땅이 된 나루에 닿으면 거기서 내려 싸움: WarSystem._arrive 그대로)
##   - "막는 나루를 차지하며 감"(force, 사용자 요청 2026-12-26)을 고르면 남의 나루로도 지나감: 닿는 나루마다 포위(또는 강습)해 차지하고,
##     수비대를 남긴 뒤 나머지가 다시 배로 목적지까지 감 (Army.push_on, go_on). 지면 보통 군대처럼 물러남
## [배] 묶음(Commandery)의 나루마다 가진 배가 사공과 함께 탈 나루로 모임 (모이는 날도 셈). 한 척에 TROOPS_PER_BOAT 명, 말 한 필은 HORSE_SEATS 명 자리.
##   - 목적지가 나루면 군량도 배에 싣고(수레 없음), 내려서 더 걸어야 하면 치중대 수레를 싣고 감 (한 척에 CARTS_PER_BOAT 대)
##   - 배가 모자라면 그 병력은 배로 못 감 (problem). 병사를 줄이거나 걸어가야 함
##   - 중간 강은 한 번에 MID_RIVER_FLEET 척씩 줄지어 지나가므로 배가 많으면 그만큼 늦음 (waves)
## [타고 내리기] 타는 데 EMBARK_DAYS, 내리는 데 LAND_DAYS. 내려서 더 걸어가면 배는 빈 배로 고향에 돌아감. 목적지가 나루면 군대 곁에 머묾
## [물러나기] 타고 온 배가 있으면 배로 돌아감. 거슬러 오르는 길이 너무 느리면 걸어감 (home_route)
## [강 위에서] 뱃길 위의 군대는 땅의 길을 걷는 군대와 마주치지 않음. 적 선단과 마주치면 강가에 내려 야전


# ─────────────────────────────────────────────
# 길과 배 고르기
# ─────────────────────────────────────────────

## 가장 빨리 닿는 뱃길 출정로. 없으면 빈 사전.
## {"path": 성 순서, "sail": 구간마다 배인지, "days": 집결지를 떠나 닿을 때까지 (타고 내리는 날 포함, 배 기다림·줄지어 가는 날 제외),
##  "port": 타는 나루, "walk": 거기까지 걷는 날, "all_boat": 목적지까지 배로 닿는지, "boats": 모을 수 있는 배,
##  "blocks": 싸워 차지해야 할 나루들 (force 일 때만), "from": [[모이는 날, 나루], ...] 가까운 순, "fleet": 한 번에 지나갈 수 있는 배}
static func plan(world: World, base: int, dst: int, with_train: bool = true, force: bool = false) -> Dictionary:
	var key := ["뱃길 출정", base, dst, with_train, force]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var realm := world.cities[base].realm
	var ports: Array[int] = []
	for c in Commandery.group(world, base):
		if usable_boats(world.cities[c]) > 0 and world.water_links.has(c):
			ports.append(c)
	var best := INF
	var best_port := -1
	var best_land := -1
	for p in ports:
		var tree := _tree(world, p, realm, force)
		var walk := maxf(Realms.route_days(world, base, p), 0.0)
		for land: int in tree.dist:
			if land == p or (land != dst and not world.diplomacy.friendly(world.cities[land].realm, realm)):
				continue
			var rate := GameConfig.CART_SPEED_FACTOR if with_train and land != dst else 1.0  # 내려서도 걸으면 수레를 끌고 감
			var after := 0.0
			if land != dst:
				var rest := Realms.route_days(world, dst, land)
				if rest < 0:
					continue
				after = GameConfig.LAND_DAYS + rest / rate
			var total: float = walk / rate + GameConfig.EMBARK_DAYS + tree.dist[land] + after
			if total < best:
				best = total
				best_port = p
				best_land = land
	if best_port < 0:
		return ThinkMemo.keep(key, {})
	var river: Array[int] = [best_land]
	var prev: Dictionary = _tree(world, best_port, realm, force).prev
	while river[0] != best_port:
		river.push_front(prev[river[0]])
	var fleet := Waterways.NO_LIMIT
	for i in river.size() - 1:
		fleet = mini(fleet, Waterways.fleet(world, river[i], river[i + 1]))
	var blocks: Array[int] = []
	for c in river.slice(1, -1):
		if _blocked(world, c, realm):
			blocks.append(c)
	best -= blocks.size() * GameConfig.FORCE_PORT_DAYS  # 길 고를 때만 친 값. 싸우는 날은 미리 알 수 없음
	var path := Realms.find_path(world, base, best_port)
	var sail := PackedByteArray()
	sail.resize(path.size() - 1)
	for c in river.slice(1):
		path.append(c)
		sail.append(1)
	if best_land != dst:
		for c in Realms.find_path(world, best_land, dst).slice(1):
			path.append(c)
			sail.append(0)
	var from := []
	var boats := 0
	for p in ports:
		var d: float = _tree(world, p, realm).dist.get(best_port, INF)
		if d < INF:
			from.append([d, p])
			boats += usable_boats(world.cities[p])
	from.sort()
	var walk_days := Realms.route_days(world, base, best_port) / (GameConfig.CART_SPEED_FACTOR if with_train and best_land != dst else 1.0)
	return ThinkMemo.keep(key, {"path": path, "sail": sail, "days": best, "port": best_port, "walk": walk_days,
			"all_boat": best_land == dst, "boats": boats, "from": from, "fleet": fleet, "blocks": blocks})


## 이 나루에서 지금 띄울 수 있는 배: 가진 배, 사공을 백성에서 뽑을 수 있는 만큼
static func usable_boats(city: CityData) -> int:
	return mini(city.boats, int(int(city.census.get("farmers", 0)) * GameConfig.PORTER_MAX_SHARE) / GameConfig.BOAT_CREW)


## 나루 p 에서 우리 편 나루만 지나 배로 닿는 모든 나루까지의 날 {"dist", "prev"}. 남의 나루에는 닿기만 하고 지나가지 못함
## (force 면 하나마다 FORCE_PORT_DAYS 를 더 치고 지나감)
static func _tree(world: World, p: int, realm: int, force: bool = false) -> Dictionary:
	var key := ["뱃길 나무", p, realm, force]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var dist := {p: 0.0}
	var prev := {}
	var open: Array[int] = [p]
	while not open.is_empty():
		var at := 0
		for i in open.size():
			if dist[open[i]] < dist[open[at]] or (dist[open[i]] == dist[open[at]] and open[i] < open[at]):
				at = i
		var c: int = open.pop_at(at)
		var extra := 0.0
		if c != p and _blocked(world, c, realm):
			if not force:
				continue
			extra = GameConfig.FORCE_PORT_DAYS
		for nb in Waterways.neighbors(world, c):
			var d: float = dist[c] + extra + Waterways.days(world, c, nb)
			if d < dist.get(nb, INF):
				dist[nb] = d
				prev[nb] = c
				if not open.has(nb):
					open.append(nb)
	return ThinkMemo.keep(key, {"dist": dist, "prev": prev})


## 우리 배가 그냥 지나갈 수 없는 나루인지 (남의 땅이거나, 우리 편 성이 포위당해 있음)
static func _blocked(world: World, c: int, realm: int) -> bool:
	return not world.diplomacy.friendly(world.cities[c].realm, realm) or world.war.besieged(c)


## 병사 count 명(그중 기병 cavalry)이 이 길로 갈 때 필요한 것: {"boats": 배 모두, "food_boats": 그중 군량 실을 배, "carts": 싣고 갈 수레, "food": 군량 어림}
## days > 0 이면 그만큼 먹을 군량을 실음 (Provisions), 아니면 닿을 때까지 먹을 만큼
static func needs(route: Dictionary, count: int, cavalry: int, with_train: bool, days: int = 0) -> Dictionary:
	var f := GameConfig.FOOD_PER_PERSON_PER_DAY
	var daily := count * GameConfig.MARCH_FOOD_MULTIPLIER * f + cavalry * GameConfig.HORSE_FOOD_PER_DAY
	var men := boats_for(count, cavalry)
	var out := {"boats": men, "food_boats": 0, "carts": 0, "food": daily * GameConfig.SOLDIER_CARRY_DAYS}
	if not with_train:
		return out
	if days > 0:
		if route.all_boat:
			out.food_boats = Provisions.food_boats_for(count, cavalry, days, men)
			out.boats += out.food_boats
		else:
			for i in 2:  # 수레를 싣는 배의 사공도 먹으므로 한 번 더 셈
				out.carts = Provisions.carts_for(count, cavalry, days, out.boats)
				out.boats = men + ceili(float(out.carts) / GameConfig.CARTS_PER_BOAT)
		out.food = days * Provisions.daily(count, cavalry, out.carts, out.boats)
		return out
	var extra := maxi(GameConfig.TRAIN_DAYS, ceili(route.days + GameConfig.SUPPLY_ARRIVE_SPARE_DAYS - GameConfig.SOLDIER_CARRY_DAYS))
	if route.all_boat:
		var crew := GameConfig.BOAT_CREW * GameConfig.CREW_FOOD_MULTIPLIER * f * extra  # 사공 한 척분이 먹는 몫
		out.food_boats = ceili((daily * extra + men * crew) / maxf(GameConfig.BOAT_CAPACITY - crew, 1.0))
		out.food += out.food_boats * GameConfig.BOAT_CAPACITY
		out.boats += out.food_boats
	else:
		out.carts = Supply.carts_needed(count, extra)
		out.food += out.carts * GameConfig.CART_CAPACITY
		out.boats += ceili(float(out.carts) / GameConfig.CARTS_PER_BOAT)
	return out


## 사람과 말을 태우는 데 드는 배
static func boats_for(count: int, horses: int) -> int:
	return ceili((count + horses * GameConfig.HORSE_SEATS) / float(GameConfig.TROOPS_PER_BOAT))


## 이 길로 보낼 수 있는 병사 수 (want 이하, 배와 묶음의 군주 식량 한도)
static func max_men(world: World, base: int, route: Dictionary, want: int, cavalry_share: float, with_train: bool = true) -> int:
	var food := Commandery.food(world, base) * GameConfig.MARCH_FOOD_MAX_SHARE
	var n := want / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
	while n > 0:
		var need := needs(route, n, int(n * cavalry_share), with_train)
		if need.boats <= route.boats and need.food <= food:
			break
		n -= GameConfig.EXPEDITION_STEP
	return n


## 배가 줄지어 지나가느라 더 걸리는 날 (중간 강은 한 번에 fleet 척씩)
static func waves(boats: int, fleet: int) -> float:
	return maxi(ceili(float(boats) / fleet) - 1, 0) * GameConfig.FLEET_GAP_DAYS


## boats 척이 타는 나루에 다 모이는 데 걸리는 날
static func gather_days(route: Dictionary, world: World, boats: int) -> float:
	for f in route.from:
		boats -= usable_boats(world.cities[f[1]])
		if boats <= 0:
			return f[0]
	return route.from[-1][0]


## 명령을 내린 날부터 닿을 때까지 (muster = 흩어진 병사가 모이는 날)
static func arrive_days(world: World, route: Dictionary, boats: int, muster: int) -> float:
	return maxf(muster + route.walk, gather_days(route, world, boats)) + route.days - route.walk + waves(boats, route.fleet)


## 배로 갈 수 없는 까닭 (갈 수 있으면 빈 글자)
static func problem(world: World, base: int, dst: int, count: int, cavalry: int, with_train: bool, force: bool = false, days: int = 0) -> String:
	var route := plan(world, base, dst, with_train, force)
	if route.is_empty():
		return "배로 갈 수 있는 길이 없습니다 (배가 있는 우리 나루에서 강으로 이어져야 합니다)."
	var need: int = needs(route, count, cavalry, with_train, days).boats
	if need > route.boats:
		return "배가 모자랍니다: %d척이 필요한데 쓸 수 있는 배는 %d척입니다. 병사를 줄이거나 배를 더 만들거나 걸어가야 합니다." % [need, route.boats]
	return ""


## AI: 이 병력이 모두 탈 배가 있고 걷는 것보다 빨리 닿으면 배로 감
static func worth(world: World, base: int, dst: int, count: int, cavalry: int, with_train: bool = true) -> bool:
	var route := plan(world, base, dst, with_train)
	if route.is_empty():
		return false
	var need: int = needs(route, count, cavalry, with_train).boats
	if need > route.boats:
		return false
	var muster := Muster.days(world, base, Commandery.group(world, base))
	var walk := muster + Realms.route_days(world, base, dst) / (GameConfig.CART_SPEED_FACTOR if with_train else 1.0)
	return arrive_days(world, route, need, muster) < walk


# ─────────────────────────────────────────────
# 떠나기 (Expedition.dispatch 가 부름)
# ─────────────────────────────────────────────

## 군대에 배와 사공을 붙임: 타는 나루에서 가까운 나루의 배부터. 배가 다 모일 때까지 집결지에서 기다림
static func attach(world: World, army: Army, route: Dictionary, boats: int) -> void:
	army.sail = route.sail
	army.port = route.port
	var left := boats
	var ready := 0.0
	for f in route.from:
		if left <= 0:
			break
		var n := Supply.attach_train(world, army, f[1], mini(left, usable_boats(world.cities[f[1]])), true)
		left -= n
		if n > 0:
			ready = f[0]
	army.boats_ready = world.today + ceili(ready)


# ─────────────────────────────────────────────
# 하루하루 (WarSystem._march 가 부름)
# ─────────────────────────────────────────────

## 구간을 시작하기 전: 배를 타거나 내림. 오늘 움직이지 못하면 true
static func before_leg(world: World, army: Army) -> bool:
	if army.progress <= 0.0:
		var by_water := army.sails()
		if by_water and not army.aboard:
			if army.boats <= 0:  # 배를 잃음 → 여기서부터 걸어감
				army.path = Realms.find_path(world, army.from_city(), army.target_city)
				army.leg = 0
				army.sail = PackedByteArray()
				return false
			army.aboard = true
			var fleet := Waterways.NO_LIMIT
			for i in range(army.leg, army.path.size() - 1):
				if army.sail[i] == 0:
					break
				fleet = mini(fleet, Waterways.fleet(world, army.path[i], army.path[i + 1]))
			army.rest_until = maxi(world.today, army.boats_ready) + ceili(GameConfig.EMBARK_DAYS + waves(army.boats, fleet))
			world.war.add_log(world, "%s, %s 나루에서 배 %d척에 오름" % [army.label, world.cities[army.from_city()].name, army.boats])
		elif not by_water and army.aboard:
			army.aboard = false
			army.rest_until = world.today + ceili(GameConfig.LAND_DAYS)
			world.war.add_log(world, "%s, %s에서 배를 내려 걸어감" % [army.label, world.cities[army.from_city()].name])
			send_boats_home(world, army, army.boats)
	return world.today < army.rest_until


## 빈 배 n 척을 사공과 함께 고향 나루로 돌려보냄
static func send_boats_home(world: World, army: Army, n: int) -> void:
	n = mini(n, mini(army.boats, army.crew.size() / GameConfig.BOAT_CREW))
	if n <= 0:
		return
	var here := army.from_city()
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	convoy.kind = Army.Kind.CONVOY
	convoy.realm = army.realm
	convoy.home_city = army.port
	convoy.supply_for = -1
	convoy.boats = n
	var keep := army.crew.size() - n * GameConfig.BOAT_CREW  # 사공은 명단 뒤쪽 (수레 수송인 다음에 붙임)
	convoy.crew = army.crew.slice(keep)
	army.crew = army.crew.slice(0, keep)
	army.boats -= n
	for pid in convoy.crew:
		world.store.set_army(pid, convoy.id)
	convoy.path = [here] as Array[int]
	convoy.target_city = here
	convoy.label = "%s 빈 배 (귀환)" % Realms.realm_name(world, army.realm)
	var days := 1.0
	var home := Waterways.home_path(world, here, army.port, army.realm)
	for i in home.size() - 1:
		days += Waterways.days(world, home[i], home[i + 1])
	convoy.food = minf(convoy.daily_food() * days, army.food * 0.5)
	army.food -= convoy.food
	world.war.armies.append(convoy)
	Convoys._go_home(world, convoy, here)


## 이 성을 차지한 뒤에도 더 갈 군대인지 (막는 나루를 차지하며 가는 중)
static func goes_on(army: Army, city_id: int) -> bool:
	return army.push_on >= 0 and army.push_on != city_id and army.mission == Army.Mission.ATTACK and army.is_on_road()


## 막던 나루가 우리 편이 됨 → 남은 길을 계속 감. 더 갈 군대가 아니면 false
static func go_on(world: World, army: Army, city_id: int) -> bool:
	if not goes_on(army, city_id) or not world.diplomacy.friendly(world.cities[city_id].realm, army.realm):
		return false
	army.target_city = army.push_on
	army.state = Army.State.MARCH
	return true


## 포위를 시작한 군대: 돌아갈 때 탈 배만 남기고 군량을 부린 배는 돌려보냄 (다음 수송에 쓰임)
static func release_spare(world: World, army: Army) -> void:
	if army.aboard:
		send_boats_home(world, army, army.boats - boats_for(army.alive_count(), army.horses()))


## 군대가 성에 들어가거나 흩어질 때: 배를 나루에 맴. 아직 타지 않았으면 배는 처음 모이던 나루에 있음
static func moor(world: World, army: Army, city_id: int) -> void:
	if army.is_convoy() or army.boats <= 0:
		return
	world.cities[city_id if army.aboard else army.port].boats += army.boats
	army.boats = 0
	army.aboard = false


# ─────────────────────────────────────────────
# 물러나기 (WarOutcome.retreat 가 부름)
# ─────────────────────────────────────────────

## 나루 here 에서 배로 돌아가 dest 성까지 가는 길 {"path", "sail"}. 배가 없거나, 남의 나루에 막히거나,
## 걷는 것보다 BOAT_PREFER 배 넘게 느리면 빈 사전 (걸어감)
static func home_route(world: World, army: Army, here: int, dest: int) -> Dictionary:
	if not army.aboard or army.boats <= 0:
		return {}
	var path := Waterways.home_path(world, here, army.port, army.realm)
	if path.size() < 2:
		return {}
	var days := 0.0
	for i in path.size() - 1:
		days += Waterways.days(world, path[i], path[i + 1])
		if i > 0 and not world.diplomacy.friendly(world.cities[path[i]].realm, army.realm):
			return {}
	var rest := Realms.find_path(world, path[-1], dest)
	if rest.is_empty() or days + Realms.path_days(world, rest) > Realms.route_days(world, here, dest) * GameConfig.BOAT_PREFER:
		return {}
	var sail := PackedByteArray()
	sail.resize(path.size() - 1)
	sail.fill(1)
	for c in rest.slice(1):
		path.append(c)
		sail.append(0)
	return {"path": path, "sail": sail}
