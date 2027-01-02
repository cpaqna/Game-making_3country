class_name Depots
extends RefCounted
## 영채 창고와 현지 조달 규칙 (Phase 4-⑤ 보급 2부)
##
## [영채 세우기] 길 위의 내 군대가 그 자리에 영채를 세웁니다 (build).
##   - 백인단의 DEPOT_GUARD_SHARE 만큼을 수비대로 남김 (수비대는 길 위에 머묾: Army.State.CAMP)
##   - 군대가 병사 휴대분(SOLDIER_CARRY_DAYS)보다 더 가진 군량은 창고에 부리고, 치중대(수레·수송인)는 고향으로 돌려보냄
##     → 본대는 가볍고 빨라지고, 뒤쪽 도시의 수송대는 이제 이 영채까지만 나르면 됨
## [하루] (daily)
##   - 영채에서 DEPOT_DRAW_DISTANCE 안의 내 군대는 군량을 DEPOT_TOPUP_DAYS 일분까지 꺼내 감
##   - 둔전: 세운 지 DUNTIAN_START_DAYS 일이 지나면 수비병이 농사지어 군량을 조금씩 만듦
##   - 적군이 영채에 닿으면: 수비대가 있으면 그 자리에서 야전, 없으면 영채를 빼앗김(덮친 군대의 약탈 방식대로)
##   - 수비대도 군량도 없는 영채는 버려짐
## [현지 조달] (forage) 적 도시 앞에 머무는(공성·대기) 군대는 그 도시 들판에서 곡식을 거둠. 도시 식량이 줄고 치안이 떨어짐


## 군대가 지금 자리에 영채를 세움. 못 세우면 그 까닭을 돌려줌 (세우면 빈 글자)
static func build(world: World, army: Army) -> String:
	if army.is_convoy() or army.state == Army.State.DONE or army.mission != Army.Mission.ATTACK:
		return "출정 중인 군대만 영채를 세울 수 있습니다."
	if not army.is_on_road() or army.state == Army.State.BATTLE:
		return "길 위에서 싸우지 않을 때만 세울 수 있습니다."
	if army.boats > 0:
		return "배로 가는 군대는 강가에 영채를 세울 수 없습니다."
	if army.units.size() < 2:
		return "백인단이 2개 이상 있어야 수비대를 남길 수 있습니다."
	var war := world.war
	var depot := Depot.new()
	depot.id = war.next_depot_id
	war.next_depot_id += 1
	depot.realm = army.realm
	depot.a = mini(army.from_city(), army.to_city())
	depot.b = maxi(army.from_city(), army.to_city())
	depot.t = army.road_t()
	depot.built_day = world.today
	depot.label = "%s %s-%s 영채" % [Realms.realm_name(world, army.realm), world.cities[depot.a].name, world.cities[depot.b].name]
	# 수비대: 뒤쪽 백인단 몇 개를 떼어 냄
	var n := maxi(int(round(army.units.size() * GameConfig.DEPOT_GUARD_SHARE)), 1)
	var guard := Army.new()
	guard.id = war.next_army_id
	war.next_army_id += 1
	guard.realm = army.realm
	guard.home_city = army.home_city
	guard.mission = Army.Mission.GUARD
	guard.state = Army.State.CAMP
	guard.guard_of = depot.id
	guard.raid_policy = Army.RaidPolicy.SKIM
	guard.label = depot.label + " 수비대"
	for i in n:
		guard.units.append(army.units.pop_back())
	guard.path = [army.from_city(), army.to_city()] as Array[int]
	guard.progress = army.progress
	guard.prev_road_t = guard.road_t()
	for pid in guard.member_ids():
		world.store.set_army(pid, guard.id)
	depot.guard_id = guard.id
	# 군량: 본대·수비대는 휴대분만 갖고 나머지는 창고로
	var keep := Supply.carry_capacity(army)
	depot.food = maxf(army.food - keep, 0.0)
	army.food = minf(army.food, keep)
	guard.food = minf(depot.food, Supply.carry_capacity(guard))
	depot.food -= guard.food
	# 치중대는 고향(내 도시면)으로 돌아감 → 본대가 가벼워짐
	var home := army.home_city if world.cities[army.home_city].realm == army.realm else WarOutcome.fallback_city(world, army, army.from_city())
	if home >= 0:
		Supply.release_train(world, army, home)
	war.armies.append(guard)
	war.depots.append(depot)
	if army.realm == world.player_realm:
		war.add_log(world, "%s 세움: 수비대 %d명, 창고 군량 %d" % [depot.label, guard.alive_count(), int(depot.food)])
	return ""


## 영채 근처(DEPOT_DRAW_DISTANCE)에 있는 내 군대들의 하루 소비량 합 (최소 수비대 몫)
static func consumption(world: World, depot: Depot) -> float:
	var total := 0.0
	var pos := depot.world_pos(world)
	for a in world.war.armies:
		if a.realm == depot.realm and not a.is_convoy() and a.state != Army.State.DONE \
				and a.world_pos(world).distance_to(pos) <= GameConfig.DEPOT_DRAW_DISTANCE:
			total += a.daily_food()
	return maxf(total, 1.0)


## 이 아래로 줄면 수송대를 부름
static func reorder_level(world: World, depot: Depot) -> float:
	return consumption(world, depot) * GameConfig.DEPOT_REORDER_DAYS


## 군대 가까이에 군량이 남은 내 영채 (없으면 null)
static func nearest_with_food(world: World, army: Army) -> Depot:
	var pos := army.world_pos(world)
	var best: Depot = null
	for d in world.war.depots:
		if d.realm != army.realm or d.food < 1.0:
			continue
		var dist := d.world_pos(world).distance_to(pos)
		if dist <= GameConfig.DEPOT_DRAW_DISTANCE and (best == null or dist < best.world_pos(world).distance_to(pos)):
			best = d
	return best


static func daily(world: World) -> void:
	var war := world.war
	for depot in war.depots:
		_duntian(world, depot)
		_draw(world, depot)
	_drop_empty(world)


## 적군이 영채에 닿았는지 (6시간마다, WarSystem.advance)
static func watch(world: World) -> void:
	for depot in world.war.depots:
		_check_enemies(world, depot)
	_drop_empty(world)


static func _drop_empty(world: World) -> void:
	world.war.depots = world.war.depots.filter(func(d: Depot) -> bool: return d.food >= 1.0 or d.guard(world) != null)


## 둔전: 오래 머문 수비병이 농사지음
static func _duntian(world: World, depot: Depot) -> void:
	var g := depot.guard(world)
	if g == null or g.state != Army.State.CAMP or world.today - depot.built_day < GameConfig.DUNTIAN_START_DAYS:
		return
	depot.food = minf(depot.food + g.alive_count() * GameConfig.DUNTIAN_FOOD_PER_GUARD * GameConfig.FOOD_PER_PERSON_PER_DAY,
			GameConfig.DEPOT_CAPACITY)


## 근처 내 군대가 군량을 꺼내 감
static func _draw(world: World, depot: Depot) -> void:
	var pos := depot.world_pos(world)
	for a in world.war.armies:
		if depot.food < 1.0:
			return
		if a.realm != depot.realm or a.is_convoy() or a.state == Army.State.DONE:
			continue
		if a.world_pos(world).distance_to(pos) > GameConfig.DEPOT_DRAW_DISTANCE:
			continue
		var need := a.daily_food() * GameConfig.DEPOT_TOPUP_DAYS - a.food
		if need > 0.0:
			var take := minf(need, depot.food)
			a.food += take
			depot.food -= take


## 적군이 영채에 닿았는지: 수비대가 있으면 야전, 없으면 빼앗김
static func _check_enemies(world: World, depot: Depot) -> void:
	for a in world.war.armies:
		if world.diplomacy.friendly(a.realm, depot.realm) or a.is_convoy() or a.state != Army.State.MARCH or not a.is_on_road():
			continue
		if (a.road_key() != depot.road_key() or not RoadMeeting.close_to(a, depot.t)) and not RoadMeeting.went_over(a, depot.road_key()):
			continue
		var g := depot.guard(world)
		if g != null:
			if g.state == Army.State.CAMP:
				WarSystem.start_field(world, a, g)
			return
		capture(world, depot, a)
		return


## 수비대 없는 영채를 적군이 차지함: 덮친 군대의 약탈 방식대로 군량을 갖고, 영채는 불탐
static func capture(world: World, depot: Depot, raider: Army) -> void:
	var taken := 0.0
	match raider.raid_policy:
		Army.RaidPolicy.HAUL:
			taken = depot.food
		Army.RaidPolicy.SKIM:
			taken = minf(depot.food, Supply.carry_capacity(raider))
	raider.food += taken
	world.war.add_log(world, "%s, %s에게 넘어감! 군량 %d 빼앗기고 %d 불탐" % [depot.label, Realms.realm_name(world, raider.realm),
			int(taken), int(depot.food - taken)])
	depot.food = 0.0
	depot.guard_id = -1


## 현지 조달: 적(또는 주인 없는) 도시 앞에 머무는 군대가 그 도시 들판에서 곡식을 거둠
## (share 일치, 1 = 하루)
static func forage(world: World, army: Army, share: float = 1.0) -> void:
	if army.is_convoy() or not army.at_city():
		return
	if army.state != Army.State.WAIT and army.state != Army.State.BATTLE and army.state != Army.State.BLOCKADE:
		return
	var city := world.cities[army.from_city()]
	if world.diplomacy.friendly(city.realm, army.realm):
		return
	var take := minf(army.alive_count() * GameConfig.FORAGE_PER_SOLDIER * GameConfig.FOOD_PER_PERSON_PER_DAY,
			city.food * GameConfig.FORAGE_MAX_SHARE) * share
	if take <= 0.0:
		return
	city.move_food(-take, FoodBook.Why.ROBBED)
	army.food += take
