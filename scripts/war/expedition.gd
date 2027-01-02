class_name Expedition
extends RefCounted
## 출정: 도시의 병사로 군대를 꾸려 목표 도시를 향해 길을 떠나게 합니다. (Phase 4-③)
##
## 1. 길 찾기 (Realms.find_path, 행군 일수 합이 가장 적은 길)
## 2. 백인단 편성 (ArmyBuilder: 계급 높은 사람부터)
## 3. 부대원에게 군대 번호를 적음 (PopulationStore.army_id) → 도시 인구 조사에서 빠지고 군량을 먹음
## 4. 치중대(Supply): 소 수레와 수송인을 붙임. 먼 길이면 도착할 때까지 먹을 만큼 더 실음 (with_train 이 false 면 병사 휴대분만 들고 빠르게)
## 5. 군량을 고향 도시 식량에서 덜어 감 (병사 휴대분 + 수레 적재량, 최대 고향 식량의 절반)
## 6. 출정 비용: 병사 1명당 군주 비축 식량 DISPATCH_FOOD_PER_SOLDIER (기병은 CAVALRY_FOOD_EXTRA 더). 채비 값
##    (사용자 결정 2026-12-12: 병장기 없음, 2026-12-22: 금을 없애고 식량으로 냄)
## 7. 기병(cavalry 명): 도시의 말을 태워 앞쪽 부대들을 기병으로
## 8. 궁병(archers 명): 뒤쪽 부대들을 궁병으로 (화살값 ARCHER_FOOD_EXTRA). 나머지는 창병
##    (사용자 결정 2026-12-13: 창병·궁병·기병. 사용자 요청 2027-01-02: 백 명이 아니라 10명 단위로 → 병종마다 부대를 따로 꾸림, ArmyBuilder)
## 9. 군을 현으로 나눈 곳(2026-12-23 사용자 결정): 병사가 현마다 흩어져 있으니 묶음의 현들에서 끌어모음.
##    현마다 제 병사 몫의 비용·군량·짐꾼·말을 내고, 집결지에 다 모인 뒤 떠남 (Muster, Commandery)


## 출정 비용 (군주 비축 식량): 병사 count 명 중 기병 cavalry 명 (도시의 말 수까지만 셈), 궁병 archers 명
static func cost(city: CityData, count: int, cavalry: int = 0, archers: int = 0) -> float:
	var cav := mini(cavalry, mini(city.horses, count))
	var arc := mini(archers, count - cav)
	return count * GameConfig.DISPATCH_FOOD_PER_SOLDIER + cav * GameConfig.CAVALRY_FOOD_EXTRA + arc * GameConfig.ARCHER_FOOD_EXTRA


## 출정할 수 없는 까닭 (할 수 있으면 빈 글자)
static func problem(world: World, from_city: int, count: int, target: int, cavalry: int = 0, archers: int = 0,
		levy: PackedInt32Array = []) -> String:
	if from_city == target:
		return "같은 도시로는 출정할 수 없습니다."
	if world.cities[from_city].realm == RealmData.NONE:
		return "주인 없는 도시에서는 출정할 수 없습니다."
	if count < GameConfig.EXPEDITION_MIN:
		return "병사가 너무 적습니다 (최소 %d명)." % GameConfig.EXPEDITION_MIN
	if Realms.find_path(world, from_city, target).is_empty():
		return "길로 이어져 있지 않습니다."
	var city := world.cities[from_city]
	var price := cost_at(world, from_city, count, cavalry, archers, levy)
	var stock := food_in(world, sources(world, from_city, levy))
	if stock < price:
		return "출정 비용 식량 %d이 필요한데 %s 비축은 %d뿐입니다." % [int(price), city.name, int(stock)]
	return ""


## 병사를 징발하는 성들: levy 를 비우면 묶음의 현 모두(AI), 주면 그 가운데 같은 묶음인 곳만 (떠나는 성은 늘 들어감)
static func sources(world: World, from_city: int, levy: PackedInt32Array) -> PackedInt32Array:
	var group := Commandery.group(world, from_city)
	if levy.is_empty():
		return group
	var out := PackedInt32Array()
	for c in group:
		if c == from_city or levy.has(c):
			out.append(c)
	return out


## 그 성들의 군주 비축 식량
static func food_in(world: World, members: PackedInt32Array) -> float:
	var sum := 0.0
	for c in members:
		sum += world.cities[c].food
	return sum


static func horses_in(world: World, members: PackedInt32Array) -> int:
	var n := 0
	for c in members:
		n += world.cities[c].horses
	return n


## 출정 비용. 함께 병사를 모으는 현들(sources)의 말까지 셈
static func cost_at(world: World, from_city: int, count: int, cavalry: int = 0, archers: int = 0, levy: PackedInt32Array = []) -> float:
	var horses := horses_in(world, sources(world, from_city, levy))
	var cav := mini(cavalry, mini(horses, count))
	var arc := mini(archers, count - cav)
	return count * GameConfig.DISPATCH_FOOD_PER_SOLDIER + cav * GameConfig.CAVALRY_FOOD_EXTRA + arc * GameConfig.ARCHER_FOOD_EXTRA


## 군대를 만들어 떠나보냅니다. 실패하면 null
## with_train: 치중대(소 수레) 동행 여부. 동행하면 군량이 넉넉하지만 수레 속도로 느려짐
## raid_policy: 적 수송대를 만났을 때의 방식. -1 이면 치중대가 있으면 수레째, 없으면(빠른 기습) 일부만 챙김
## cavalry: 말을 태울 병사 수 (묶음의 말 수까지)
## archers: 궁병 수 (뒤쪽 부대들)
## by_boat: 강을 따라 배로 감 (RiverMarch, 2026-12-25). 배가 모자라면 실패
## force_ports: 막는 남의 나루를 하나씩 싸워 차지하며 감 (사용자 요청 2026-12-26). 아니면 막힌 곳 앞에서 내려 걸어감
## general: 총지휘로 삼을 병사 (-1 이면 계급·통솔 순으로 저절로, BattleCommand)
## officers: 총지휘와 함께 천인장·부대마다 백부장까지 고른 명단 (OfficerPlan, 주면 general 은 안 봄). AI 는 안 씀
## levy: 병사를 징발할 성들 (플레이어의 [집결] 창, 사용자 요청 2027-01-02). 비우면 묶음의 현 모두(AI). 말·짐꾼·비용·군량도 이 성들이 냄
## food_days: 가져갈 군량 일수 (Provisions, 사용자 결정 2027-01-02). 0 이면 닿을 때까지 먹을 만큼 알아서(AI). 정하면 치중대 여부도 이것으로 정해짐
## assault: true 면 적 성에 닿자마자 강습(공성전), false 면 먼저 성을 둘러싸 포위 (2026-12-19 포위전, Blockades)
static func dispatch(world: World, from_city: int, count: int, target: int, with_train: bool = true, raid_policy: int = -1,
		cavalry: int = 0, archers: int = 0, assault: bool = false, by_boat: bool = false, force_ports: bool = false,
		general: int = -1, levy: PackedInt32Array = [], food_days: int = 0, officers: OfficerPlan = null) -> Army:
	if problem(world, from_city, count, target, cavalry, archers, levy) != "":
		return null
	if food_days > 0:
		with_train = Provisions.needs_train(count, cavalry, food_days)
	if by_boat and RiverMarch.problem(world, from_city, target, count, cavalry, with_train, force_ports, food_days) != "":
		return null
	var river := RiverMarch.plan(world, from_city, target, with_train, force_ports) if by_boat else {}
	var city := world.cities[from_city]
	# 동맹 중인 세력의 도시로 출정 = 배신 (신의가 크게 깎이고 상대는 원한을 품음, Phase 4-⑥)
	if world.diplomacy.allied(city.realm, world.cities[target].realm):
		Alliances.betray(world, city.realm, world.cities[target].realm)
	# 현에 흩어진 병사를 끌어모음 (2026-12-23 사용자 결정, Muster). 군을 나누지 않은 성은 그 성 병사만
	var members := sources(world, from_city, levy)
	var takes := Muster.shares(world, members, count)
	cavalry = mini(cavalry, mini(count, horses_in(world, members)))
	if officers == null and general >= 0:
		officers = OfficerPlan.of(general)
	if officers != null:
		var homes := {}  # 고른 사람이 사는 성 → 몇 명
		for id in officers.people():
			var home := world.store.city_id[id]
			homes[home] = int(homes.get(home, 0)) + 1
			if not members.has(home):
				members.append(home)  # 징발하지 않는 현에 사는 사람은 혼자 걸어옴
		_make_room(takes, homes)
	var units := ArmyBuilder.build(world, from_city, count, 0, takes, officers, cavalry, mini(archers, count - cavalry))
	if units.is_empty():
		return null
	_gather_horses(world, from_city, members, cavalry)
	mount(city, units, cavalry)
	arm_archers(units, archers)
	var n_units := 0
	var n_cav := 0
	var n_arc := 0
	for u in units:
		n_units += u.alive_count
		n_cav += u.alive_count if u.cavalry else 0
		n_arc += u.alive_count if u.archer else 0
	var war := world.war
	var army := Army.new()
	army.id = war.next_army_id
	war.next_army_id += 1
	army.realm = city.realm
	army.home_city = from_city
	army.left_on = world.today
	army.target_city = target
	army.assault_on_arrival = assault  # 도착하면 포위 대신 바로 강습 (2026-12-19 포위전)
	army.units = units
	army.path = river.path if by_boat else Realms.find_path(world, from_city, target)
	army.prev_road_t = army.road_t()
	army.label = "%s %s 출진" % [Realms.realm_name(world, city.realm), city.name]
	var n := army.alive_count()
	# 성마다 실제로 뽑힌 인원
	var came := {}
	for c in members:
		came[c] = 0
	for pid in army.member_ids():
		came[world.store.city_id[pid]] += 1
		world.store.set_army(pid, army.id)
	# 출정 비용 (채비 값, 군주 비축 식량): 성마다 제 병사 몫
	var fee := n_units * GameConfig.DISPATCH_FOOD_PER_SOLDIER + n_cav * GameConfig.CAVALRY_FOOD_EXTRA + n_arc * GameConfig.ARCHER_FOOD_EXTRA
	_pay(world, members, came, n, fee)
	var need := RiverMarch.needs(river, n, n_cav, with_train, food_days) if by_boat else {}
	if by_boat:
		if need.carts > 0:
			_attach_trains(world, army, members, came, n, need.carts)
		RiverMarch.attach(world, army, river, need.boats)
		if not river.blocks.is_empty():
			army.push_on = target
	elif with_train:
		_attach_trains(world, army, members, came, n, Provisions.carts_for(n, n_cav, food_days) if food_days > 0 \
				else Supply.carts_needed(n, Supply.train_days_for(army.path, world)))
	# 군량을 실을 자리 (수레 몇 대 몫인지): 치중대 수레 + 군량 배
	var loads := army.carts + (roundi(need.food_boats * GameConfig.BOAT_CAPACITY / GameConfig.CART_CAPACITY) if by_boat else 0)
	army.raid_policy = raid_policy if raid_policy >= 0 else (Army.RaidPolicy.HAUL if army.carts > 0 else Army.RaidPolicy.SKIM)
	Provisions.load_food(world, army, members, came, loads, food_days)
	for c in members:
		var src := world.cities[c]
		# 도시 인구 조사 숫자에서 바로 빼 둠 (다음 달 인구 조사 때 다시 정확히 셈)
		src.census.population -= came[c]
		src.census.adults -= came[c]
		src.census.soldiers -= came[c]
	war.armies.append(army)
	Muster.begin(world, army, came)
	var days := ceili(river.days) if by_boat else ceili(Realms.path_days(world, army.path) / army.speed_factor())
	var horse_text := (", 기병 %d" % army.cavalry_count()) if army.horses() > 0 else ""
	horse_text += (", 궁병 %d" % n_arc) if n_arc > 0 else ""
	var gather_text := (", 현 %d곳의 병사와 배가 %d일 동안 모인 뒤" % [army.contingents.size(), army.muster_until - world.today]) \
			if army.state == Army.State.MUSTER else ""
	war.add_log(world, "%s에서 %s %d명%s 출진 → %s (식량 %d%s, 약 %d일, %s·수송인 %d명, 군량 %d일분)" % [city.name,
			Realms.realm_name(world, city.realm), n, horse_text, world.cities[target].name, int(fee), gather_text, days,
			("배 %d척" % army.boats) + (", 수레 %d대" % army.carts if army.carts > 0 else "") if by_boat else "수레 %d대" % army.carts, army.crew.size(), int(army.food_days())])
	return army


## 고른 지휘관이 사는 현에서 그 수만큼은 뽑게 함: 가장 넉넉히 뽑는 현의 자리를 하나씩 돌림 (homes: 성 번호 → 꼭 갈 사람 수)
static func _make_room(takes: Dictionary, homes: Dictionary) -> void:
	for home: int in homes:
		while int(takes.get(home, 0)) < homes[home]:
			var most := -1
			var spare := 0
			for c: int in takes:
				var extra := int(takes[c]) - int(homes.get(c, 0))
				if extra > spare:
					spare = extra
					most = c
			if most < 0:
				return
			takes[most] -= 1
			takes[home] = int(takes.get(home, 0)) + 1


## 출정 비용을 성마다 제 병사 몫만큼 냄. 제 몫을 못 내는 성이 있으면 나머지 성이 메움
static func _pay(world: World, members: PackedInt32Array, came: Dictionary, n: int, fee: float) -> void:
	var left := fee
	for c in members:
		var part := minf(fee * came[c] / n, maxf(world.cities[c].food, 0.0))
		world.cities[c].move_food(-part, FoodBook.Why.DISPATCH)
		left -= part
	for c in members:
		var more := minf(left, maxf(world.cities[c].food, 0.0))
		world.cities[c].move_food(-more, FoodBook.Why.DISPATCH)
		left -= more


## 치중대: 성마다 제 병사 몫의 수레를 붙이고, 짐꾼이 모자란 성의 몫은 다른 성이 메움
static func _attach_trains(world: World, army: Army, members: PackedInt32Array, came: Dictionary, n: int, want: int) -> void:
	var left := want
	for c in members:
		left -= Supply.attach_train(world, army, c, mini(left, ceili(float(want) * came[c] / n)))
	for c in members:
		if left <= 0:
			break
		left -= Supply.attach_train(world, army, c, left)


## 기병에 태울 말을 묶음의 다른 현에서 집결지로 데려옴 (모자란 만큼만)
static func _gather_horses(world: World, rally: int, members: PackedInt32Array, want: int) -> void:
	for c in members:
		var lack := want - world.cities[rally].horses
		if lack <= 0:
			return
		if c != rally:
			var n := mini(lack, world.cities[c].horses)
			world.cities[c].horses -= n
			world.cities[rally].horses += n


## 앞쪽 백인단부터 말을 태움: 부대원 수만큼 말이 있고 cavalry 명을 넘지 않을 때까지
static func mount(city: CityData, units: Array[BattleUnit], cavalry: int) -> void:
	var left := mini(cavalry, city.horses)
	for u in units:
		if u.alive_count > left:
			break
		u.cavalry = true
		u.horses = u.alive_count
		left -= u.alive_count
		city.horses -= u.alive_count


## 뒤쪽 백인단부터 궁병으로: 기병이 아닌 부대를 archers 명을 넘지 않을 때까지 (화살은 ARCHER_VOLLEYS 번 일제 사격분)
static func arm_archers(units: Array[BattleUnit], archers: int) -> void:
	var left := archers
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if u.cavalry or u.alive_count > left:
			continue
		u.archer = true
		u.volleys = GameConfig.ARCHER_VOLLEYS
		left -= u.alive_count
