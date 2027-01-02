class_name SupplyRequest
extends RefCounted
## 이 파일이 하는 일: 플레이어가 길 위의 군대에게 추가 수레대를 보냅니다. (사용자 결정 2027-01-02)
##
## "군량이 떨어져 가면 근처 현성이나 여력이 되는 성에서 추가 수레대를 보낼 수 있게 하자"
##   - 보낼 수 있는 성(options): 내 땅 길로 이어지고 짐꾼(또는 배)과 식량이 있는 성, 가까운 순. 비축 목표(StockPolicy)를 넘는 식량이 "여유"
##   - 보내기(send): 고른 성에서 수송대(Convoys._send)가 떠나 지도의 길을 걸어감. 규칙은 저절로 떠나는 수송대와 같음 (호위·습격·갈아 싣기)
##   - 저절로 부르기(Army.auto_supply)는 그대로 켜져 있고, 직접 보낸 수레대가 군량이 떨어지기 전에 닿으면 그만큼 있는 것으로 침
##   - 알림(watch): 군량이 SUPPLY_LOW_DAYS 일분 아래인데 제때 닿을 수레대가 없으면 한 번 알림


## 수레대를 받을 수 있는 군대인지
static func can_receive(army: Army) -> bool:
	return not army.is_convoy() and not army.sally and army.state != Army.State.DONE and army.mission == Army.Mission.ATTACK


## 보낼 수 있는 성 목록 (빨리 닿는 순). 가까운 SUPPLY_PICK_NEAR 곳에, 여유 있는 성은 SUPPLY_PICK_RICH 곳까지 더
static func options(world: World, army: Army) -> Array[Dictionary]:
	var route := SupplyRoute.plan(world, army.anchor_city(), army.realm)
	var all: Array[Dictionary] = []
	for c in Realms.cities_of(world, army.realm):
		var o := _offer(world, route, c)
		if not o.is_empty():
			all.append(o)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.days < b.days if a.days != b.days else a.src < b.src)
	var out: Array[Dictionary] = []
	var rich := 0
	for o in all:
		var has_spare: bool = o.spare >= o.load.cap
		if out.size() < GameConfig.SUPPLY_PICK_NEAR or (has_spare and rich < GameConfig.SUPPLY_PICK_RICH):
			out.append(o)
			rich += 1 if has_spare else 0
	return out


## 성 c 가 보낼 수 있는 것: Convoys._leg_from 에 {"load": 한 대 몫, "units": 낼 수 있는 수레(배), "most": 건넬 수 있는 군량, "spare": 비축 목표를 넘는 식량}
## 을 더한 사전. 못 보내면 빈 사전
static func _offer(world: World, route: SupplyRoute, c: int) -> Dictionary:
	var city := world.cities[c]
	var mode := route.best_mode(c)
	if mode < 0 or world.war.besieged(c):
		return {}
	var from := Convoys._leg_from(world, route, c, mode, null)
	var load := Convoys.load_of(from.boat, from.leg_days)
	if load.net < load.cap * GameConfig.SUPPLY_MIN_NET:
		return {}  # 너무 멀어 오가며 다 먹음
	var units := mini(city.boats if from.boat else Supply.porter_carts(city), from.fleet)
	units = mini(units, int(city.food * GameConfig.MARCH_FOOD_MAX_SHARE / load.cap))
	if units <= 0:
		return {}
	from.load = load
	from.units = units
	from.most = minf(units * load.net, from.limit)
	from.spare = maxf(city.food - StockPolicy.goal(world, city), 0.0)
	return from


## 군량 amount 를 실을 수레(배) 수
static func units_for(o: Dictionary, amount: float) -> int:
	return clampi(ceili(amount / o.load.net), 1, o.units)


## 성 c 에서 군량 amount 만큼 수레대를 보냄. 떠난 수송대를 돌려줌 (못 보내면 null)
static func send(world: World, army: Army, c: int, amount: float) -> Army:
	if not can_receive(army) or world.cities[c].realm != army.realm or amount <= 0.0:
		return null
	var o := _offer(world, SupplyRoute.plan(world, army.anchor_city(), army.realm), c)
	if o.is_empty() or Convoys._send(world, army.realm, o, null, amount, o.load, army.id, army) <= 0.0:
		return null
	var convoy: Army = world.war.armies[-1]
	convoy.by_hand = true
	army.supply_warned = false
	return convoy


# ─────────────────────────────────────────────
# 오고 있는 수레대
# ─────────────────────────────────────────────

## 이 군대로 군량을 싣고 가는 수송대들
static func incoming(world: World, army: Army) -> Array[Army]:
	return world.war.armies.filter(func(a: Army) -> bool:
		return a.is_convoy() and a.supply_for == army.id and a.mission == Army.Mission.SUPPLY and a.state != Army.State.DONE)


## 지금 자리에서 길 끝까지 남은 날
static func days_left(world: World, army: Army) -> float:
	var sum := 0.0
	for i in range(army.leg, army.path.size() - 1):
		var a := army.path[i]
		var b := army.path[i + 1]
		var by_water := (army.is_convoy() and army.boats > 0) or (i < army.sail.size() and army.sail[i] == 1)
		var d := Waterways.days(world, a, b) if by_water and Waterways.has(world, a, b) else Realms.travel_days(world, a, b) / army.speed_factor()
		sum += d * (1.0 - army.progress if i == army.leg else 1.0)
	return sum


## 수송대가 군대에 닿을 때까지 남은 날. 갈아 싣는 길이면 그 뒤에 남은 길도 더함
static func eta(world: World, convoy: Army, army: Army) -> float:
	var d := days_left(world, convoy)
	if convoy.relay:
		d += GameConfig.TRANSSHIP_DAYS + SupplyRoute.plan(world, army.anchor_city(), army.realm).best_days(convoy.path[-1])
	return d


## 군량이 떨어지기 전에 닿는, 직접 보낸 수레대의 짐까지 친 군량 일수 (Convoys.order_convoys 가 이만큼은 더 부르지 않음)
static func expected_days(world: World, army: Army) -> float:
	var food := army.food
	for c in incoming(world, army):
		if c.by_hand and eta(world, c, army) <= army.food_days():
			food += c.cargo
	return food / maxf(army.daily_food(), 0.001)


## 내 군대의 군량이 바닥나 가는데 제때 닿을 수레대가 없으면 한 번 알림 (WarSystem 이 매일 부름)
static func watch(world: World) -> void:
	for army in world.war.armies:
		if army.realm != world.player_realm or not can_receive(army):
			continue
		var left := army.food_days()
		if left >= GameConfig.SUPPLY_LOW_DAYS:
			army.food_warned = false
			continue
		if army.food_warned:
			continue
		if world.cities[army.target_city].realm == army.realm and days_left(world, army) <= left:
			continue  # 곧 내 성에 들어감
		var soonest := INF
		for c in incoming(world, army):
			soonest = minf(soonest, eta(world, c, army))
		if soonest <= left:
			continue
		army.food_warned = true
		var text := "%s: 군량이 %d일분 남음. %s" % [army.label, int(left),
				"오는 수레대가 없음" if soonest == INF else "수레대는 %d일 뒤에나 닿음" % ceili(soonest)]
		world.war.reports.push_front({"day": world.today, "city": army.anchor_city(), "realm": army.realm, "pos": army.world_pos(world),
				"seen_day": world.today, "text": text, "kind": "domestic", "army": army.id})
		world.war.report_serial += 1
		world.war.add_log(world, text)
