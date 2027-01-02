class_name WarOutcome
extends RefCounted
## 전투가 끝난 뒤 군대와 도시에 결과를 반영합니다. (Phase 4-③)
##
## 야전:  이긴 군대는 가던 길을 계속 가고, 진 군대(무승부면 둘 다)는 고향 쪽으로 물러남
## 공성전: 공격 측이 이기면 도시를 점령 → 도시 주인이 바뀌고, 군대는 그 도시에 들어가 주둔.
##         살아남은 수비병은 항복해 농민이 됨. 공격 측이 지면 고향으로 물러남
## 사람 데이터(전사·포로·체력)는 이미 Battle.finish() 가 반영했고, 여기서는 군대·도시만 정리합니다.

const Role := PopulationStore.Role


## 끝난 전투 하나를 정리합니다.
static func resolve(world: World, wb: WarBattle) -> void:
	wb.resolved = true
	if wb.kind == WarBattle.Kind.FIELD:
		_resolve_field(world, wb)
	else:
		_resolve_siege(world, wb)


static func _resolve_field(world: World, wb: WarBattle) -> void:
	var w := wb.battle.winner
	if wb.armies.size() == 2:  # 같은 두 군대가 곧바로 다시 맞붙지 않게 기록 (WarSystem._find_encounters)
		wb.armies[0].last_foe = wb.armies[1].id
		wb.armies[1].last_foe = wb.armies[0].id
		wb.armies[0].last_foe_day = world.today
		wb.armies[1].last_foe_day = world.today
	for side in wb.armies.size():
		var army := wb.armies[side]
		army.compact(world.store)
		if army.is_convoy():  # 호위가 싸운 수송대 (습격, 2027-01-01)
			ConvoyRaids.after_battle(world, army, wb.armies[1 - side], w >= 0 and side != w)
			continue
		if w >= 0 and side != w:
			Supply.recapture(world, army, wb.armies[w])  # 진 쪽이 빼앗아 끌고 가던 수레를 원래 주인이 되찾음
		if army.units.is_empty():
			Supply.scatter_train(world, army)
			army.state = Army.State.DONE
			world.war.add_log(world, "%s 전멸" % army.label)
			continue
		if BlockadeBattles.after_field(world, army, side == w):
			continue  # 출격대는 성으로, 이긴 포위군은 다시 포위로 (2026-12-19 포위전 2단계)
		if side == w:
			# 이긴 쪽은 가던 길을 계속 (영채 수비대는 다시 영채를 지킴)
			army.state = Army.State.CAMP if army.mission == Army.Mission.GUARD else Army.State.MARCH
		else:
			retreat(world, army)
	var text := "무승부" if w < 0 else "%s 승리" % Realms.realm_name(world, wb.armies[w].realm)
	world.war.add_log(world, "%s: %s (전사 %d · %d명)" % [wb.title(world), text, wb.battle.killed[0], wb.battle.killed[1]])


static func _resolve_siege(world: World, wb: WarBattle) -> void:
	var army := wb.armies[0]
	var city := world.cities[wb.city]
	army.compact(world.store)
	if wb.battle.winner == 0 and not army.units.is_empty():
		_surrender_defenders(world, wb.battle)
		capture(world, army, wb.city)
		return
	world.war.add_log(world, "%s: %s 수비 성공 (공격군 전사 %d명)" % [wb.title(world),
			Realms.realm_name(world, city.realm), wb.battle.killed[0]])
	if army.units.is_empty():
		Supply.scatter_train(world, army)
		army.state = Army.State.DONE
		return
	retreat(world, army)


## 함락된 도시에서 살아남은 수비병은 항복해 농민이 됨
static func _surrender_defenders(world: World, battle: Battle) -> void:
	var store := world.store
	for u in battle.units:
		if u.side != 1:
			continue
		for i in u.members.size():
			var pid := u.members[i]
			if u.alive[i] == 1 and store.alive[pid] == 1 and store.role[pid] == Role.SOLDIER:
				store.set_role(pid, Role.FARMER, world.today)
				store.set_rank(pid, PopulationStore.Rank.COMMONER)


## 도시를 점령: 주인을 바꾸고 군대를 그 도시에 들여보냄
static func capture(world: World, army: Army, city_id: int) -> void:
	var city := world.cities[city_id]
	var old_realm := city.realm
	var old := Realms.realm_name(world, old_realm)
	city.realm = army.realm
	world.war.add_log(world, "%s 함락! %s → %s" % [city.name, old, Realms.realm_name(world, army.realm)])
	if old_realm != RealmData.NONE and Realms.cities_of(world, old_realm).is_empty():
		world.war.add_log(world, "%s 멸망 (마지막 도시 %s를 잃음)" % [old, city.name])
	Loyalty.on_capture(world, city_id, old_realm, army.realm)  # 문관·장교가 옛 주인에게 가거나 은거하거나 남음 (2026-12-22)
	Governors.vacate(world, city, "")  # 태수 자리는 새 주인이 다시 임명 (2026-12-23)
	world.groups.clear()
	if city.seat >= 0:
		# 새로 얻은 현은 군대를 보낸 곳과 같은 병사 비율을 씀 (한나라 땅이던 현은 한나라 비율이었음)
		city.role_targets["soldier"] = world.cities[army.home_city].role_targets["soldier"]
	# 구휼·녹봉도 군대를 보낸 곳과 같게 (옛 주인이 정한 값이 남지 않게, 2026-12-24)
	city.policy["relief"] = PopulationPolicy.is_on(world.cities[army.home_city], "relief")
	city.policy["stockpile"] = false
	FoodBook.clear(city)
	city.stock_days = -1.0  # 옛 주인이 따로 정한 비축은 없어지고 새 주인의 비축 정책을 따름 (2027-01-01)
	for key in ["escort", "raid"]:
		city.policy[key] = PopulationPolicy.is_on(world.cities[army.home_city], key)
	city.soldier_pay = world.cities[army.home_city].soldier_pay
	if not _leave_garrison(world, army, city_id):
		enter_city(world, army, city_id, true)
	Registry.on_capture(city)  # 장부를 볼 문관이 떠난 만큼 장부율이 바로 떨어짐
	FoodRelief.after_capture(world, city_id)  # 포위로 빈 창고를 새 주인이 곧바로 채움 (2026-12-20)


## 작은 현을 점령했을 때: 현이 감당할 만큼만 수비대로 남기고 나머지는 고향으로 돌아감 (2026-12-23).
## (성인 몇백 명인 현에 수천 명이 들어앉으면 먹일 것이 없고, 다음 결산일에 병사가 백성으로 흩어짐). 다 남아야 하면 false
static func _leave_garrison(world: World, army: Army, city_id: int) -> bool:
	var city := world.cities[city_id]
	var goes_on := RiverMarch.goes_on(army, city_id)  # 막는 나루를 뚫고 더 가는 군대 (2026-12-26)
	if (city.seat < 0 and not goes_on) or army.home_city == city_id:
		return false
	var keep := clampi(roundi(city.census.adults * GameConfig.COUNTY_GARRISON_SHARE), GameConfig.UNIT_SIZE, GameConfig.COUNTY_GARRISON_MAX)
	if goes_on:
		keep = GameConfig.PUSH_ON_GARRISON  # 갈 길이 남았으니 최소한만 (모자란 수비는 민병이 채움)
	var stay: Array[BattleUnit] = []
	var n := 0
	for i in range(army.units.size() - 1, -1, -1):  # 뒤쪽 백인단부터 (앞쪽은 기병·정예)
		if n >= keep:
			break
		stay.append(army.units[i])
		n += army.units[i].alive_count
	if army.alive_count() - n < GameConfig.UNIT_SIZE:
		return false
	# 남는 병사만 담은 임시 군대로 성에 들여보냄 (군량은 사람 수만큼 나눔)
	var guard := Army.new()
	guard.id = army.id
	guard.realm = army.realm
	guard.home_city = city_id
	guard.path = [city_id] as Array[int]
	guard.units = stay
	guard.food = army.food * n / maxi(army.alive_count(), 1)
	army.food -= guard.food
	army.units = army.units.filter(func(u: BattleUnit) -> bool: return not stay.has(u))
	enter_city(world, guard, city_id, true)
	if goes_on:
		world.war.add_log(world, "%s 나루에 수비대 %d명을 남기고 나머지 %d명은 %s(으)로 계속 감" % [city.name, n, army.alive_count(),
				world.cities[army.push_on].name])
		return RiverMarch.go_on(world, army, city_id)
	army.path = [city_id] as Array[int]
	army.sail = PackedByteArray()
	army.leg = 0
	army.progress = 0.0
	world.war.add_log(world, "%s에 수비대 %d명을 남기고 나머지 %d명은 돌아감" % [city.name, n, army.alive_count()])
	retreat(world, army, "돌아감")
	return true


## 군대가 도시에 들어가 주둔: 부대원은 그 도시 사람이 되고, 남은 군량은 그 도시 창고로, 말은 그 도시 마구간으로
## stay = true 면 가까운 현 병사도 제 현으로 돌아가지 않고 이 성에 남음 (방금 점령한 성의 수비대)
static func enter_city(world: World, army: Army, city_id: int, stay: bool = false) -> void:
	var store := world.store
	var city := world.cities[city_id]
	# 고향(함께 병사를 모으는 현들)으로 돌아온 병사는 제 현으로 흩어짐 (2026-12-23 사용자 결정: 평소에는 현에 흩어져 있음)
	var going_home := not stay and city.seat >= 0 and city.realm == army.realm and Commandery.same_group(world, army.home_city, city_id)
	var touched := {city_id: true}
	for u in army.units:
		for i in u.members.size():
			var pid := u.members[i]
			if u.alive[i] == 0 or store.alive[pid] == 0:
				continue
			store.set_army(pid, PopulationStore.NO_ID)
			if going_home and Commandery.same_group(world, store.city_id[pid], city_id):
				touched[store.city_id[pid]] = true
			else:
				store.set_city(pid, city_id)
			store.set_stamina(pid, maxi(int(u.hp[i]), 1))
		# 기병의 말은 이 도시 마구간으로
		city.horses += u.horses
		u.horses = 0
	# 치중대는 고향(내 도시일 때)으로 돌아가 원래 살던 곳에 풀림. 고향을 잃었으면 이 도시로
	RiverMarch.moor(world, army, city_id)  # 타고 온 배는 이 성 나루에
	var home := army.home_city if world.cities[army.home_city].realm == army.realm else city_id
	for c in Supply.release_train(world, army, home):
		touched[c] = true
	touched[home] = true
	city.move_food(army.food, FoodBook.Why.RETURNED)
	army.food = 0.0
	army.state = Army.State.DONE
	# 사람이 옮겨졌으니 이 성과 짐꾼이 돌아간 성의 인구 조사를 다시 함 (다른 성은 제 결산일에)
	EconomySystem.take_census(world, PackedInt32Array(touched.keys()))
	AiDeploy.on_arrival(world, city_id)


## 진 군대가 물러날 도시: 고향이 아직 내 것이면 고향, 아니면 길로 갈 수 있는 가장 가까운 내 도시 (없으면 -1)
## 적에게 포위된 성은 빼고 고름 (2026-12-22: 포위된 고향으로 물러난 작은 군대가 성에 못 들어가 날마다 포위군에 덤비고 지던 문제).
## 갈 곳이 포위된 성뿐이면 -1 (그 자리에서 흩어짐)
static func fallback_city(world: World, army: Army, from: int) -> int:
	if world.cities[army.home_city].realm == army.realm and world.war.blockade_at(army.home_city) == null \
			and Realms.route_days(world, from, army.home_city) >= 0:
		return army.home_city
	var best := -1
	var best_days := INF
	for c in Realms.cities_of(world, army.realm):
		if world.war.blockade_at(c) != null:
			continue
		var days := Realms.route_days(world, from, c)
		if days >= 0 and days < best_days:
			best = c
			best_days = days
	return best


## 물러나기: 길 위에 있으면 왔던 쪽으로 돌아서고, 도시에 있으면 그 도시에서 출발
static func retreat(world: World, army: Army, word: String = "물러남") -> void:
	army.mission = Army.Mission.RETURN
	army.push_on = -1
	army.state = Army.State.MARCH
	if army.is_on_road() and army.progress > 0.0:
		# 길 한가운데: 방향을 뒤집어 출발 도시 쪽으로
		var back := army.from_city()
		var ahead := army.to_city()
		var dest := fallback_city(world, army, back)
		if dest < 0:
			_disband_lost(world, army, back)
			return
		var river := RiverMarch.home_route(world, army, back, dest)  # 타고 온 배로 돌아감 (2026-12-25)
		var rest: Array[int] = river.path if not river.is_empty() else Realms.find_path(world, back, dest)
		var on_water := army.sails()
		army.path = [ahead, back] as Array[int]
		for i in range(1, rest.size()):
			army.path.append(rest[i])
		army.sail = PackedByteArray([1 if on_water else 0])
		army.sail.append_array(river.get("sail", PackedByteArray()))
		army.leg = 0
		army.progress = 1.0 - army.progress
		army.target_city = dest
	else:
		var here := army.from_city() if army.progress <= 0.0 else army.to_city()
		var dest := fallback_city(world, army, here)
		if dest < 0:
			_disband_lost(world, army, here)
			return
		var river := RiverMarch.home_route(world, army, here, dest)
		army.path = river.path if not river.is_empty() else Realms.find_path(world, here, dest)
		army.sail = river.get("sail", PackedByteArray())
		army.leg = 0
		army.progress = 0.0
		army.target_city = dest
	army.rest_until = 0.0
	if not army.aboard:
		RiverMarch.moor(world, army, army.path[0])  # 배에 오르기 전에 물러남: 배는 나루에 그대로
	army.prev_road_t = army.road_t()
	world.war.add_log(world, "%s, %s(으)로 %s%s" % [army.label, world.cities[army.target_city].name,
			"배를 타고 " if army.sail.has(1) else "", word])


## 돌아갈 내 도시가 하나도 없음: 그 자리 도시에 흩어져 농민이 됨
static func _disband_lost(world: World, army: Army, city_id: int) -> void:
	var store := world.store
	for pid in army.member_ids():
		store.set_role(pid, Role.FARMER, world.today)
		store.set_rank(pid, PopulationStore.Rank.COMMONER)
	army.carts = 0  # 갈 곳 없는 군대의 수레는 버려짐
	world.war.add_log(world, "%s, 돌아갈 곳이 없어 %s에 흩어짐" % [army.label, world.cities[city_id].name])
	enter_city(world, army, city_id)
