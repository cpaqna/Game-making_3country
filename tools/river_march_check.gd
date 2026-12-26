extends SceneTree
## 병사가 배로 출정하고 물러나기(2026-12-25, RiverMarch) 점검 도구: 길 고르기·배 모자람·타고 내리기·하류/상류·남의 나루·
## 내려서 걸어가기·포위 때 남는 배·배로 물러남·강 위 마주침·중간 강 줄지어 가기·AI 판단
## 실행: godot --headless --path . --script res://tools/river_march_check.gd   (전국의 현 지도. 실패 시 종료코드 1)

const LIU_YAN := 7

var _failed := 0
var world: World
var base := -1
var jiangling := -1


func _init() -> void:
	world = World.create_new(191)
	world.player_realm = LIU_YAN
	jiangling = _id("강릉")
	for c in world.cities:  # 삼협 앞까지 유언 땅이라고 치고
		if c.id != jiangling and world.water_links.has(c.id) and c.world_pos.x < world.cities[jiangling].world_pos.x and c.world_pos.y > 780.0 \
				and (c.realm == LIU_YAN or c.realm == RealmData.NONE or c.commandery == "남군"):
			c.realm = LIU_YAN
	base = Commandery.base(world, _id("강주"))
	_check_plan()
	_check_trip()
	_check_land_part()
	_check_retreat()
	_check_meeting()
	_check_waves()
	_check_force()
	_check_operation()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _id(city_name: String) -> int:
	for c in world.cities:
		if c.name == city_name:
			return c.id
	return -1


## 파군에 배와 곡식을 넉넉히 두고, 병사 수대로 다시 셈
func _reset(boats: int) -> void:
	var store := world.store
	for pid in store.living_ids():  # 앞 점검에서 나간 사람을 돌려놓고, 병사가 모자라면 백성으로 채움
		if store.army_id[pid] >= 0:
			store.set_army(pid, PopulationStore.NO_ID)
	world.war.armies.clear()
	world.war.blockades.clear()
	world.war.battles.clear()
	world.groups.clear()
	for c in Commandery.group(world, base):
		world.cities[c].boats = boats if world.water_links.has(c) else 0
		world.cities[c].food = 2e6
		var n := 0
		for pid in store.people_of(PackedInt32Array([c])):
			if store.role[pid] == PopulationStore.Role.SOLDIER:
				n += 1
			elif n < 90 and store.role[pid] == PopulationStore.Role.FARMER and store.gender[pid] == PopulationStore.Gender.MALE:
				store.set_role(pid, PopulationStore.Role.SOLDIER, world.today)
				n += 1
	EconomySystem.take_census(world, PackedInt32Array(Commandery.group(world, base)))


## 모든 성과 군대의 배 합
func _all_boats() -> int:
	var n := 0
	for c in world.cities:
		n += c.boats
	for a in world.war.armies:
		n += a.boats
	return n


## 군대가 state 가 될 때까지 WarSystem 의 행군만 돌림. 걸린 날
func _walk(army: Army, days: int, until: Callable) -> int:
	for d in days:
		if until.call():
			return d
		world.today += 1
		if army.state == Army.State.MUSTER:
			Muster.daily(world, army)
		elif army.state == Army.State.MARCH:
			WarSystem._march(world, army)
	return days


func _send(count: int, dst: int, train: bool = true) -> Army:
	return Expedition.dispatch(world, base, count, dst, train, -1, 0, 0, false, true)


func _check_plan() -> void:
	print("[길과 배]")
	_reset(30)
	var r := RiverMarch.plan(world, base, jiangling)
	_expect("강주에서 강릉까지 배로 가는 길", not r.is_empty() and r.all_boat, "%.1f일 (걸으면 %d일, 수레를 끌면 %d일)" % [r.get("days", 0.0),
			Realms.route_days(world, base, jiangling), int(Realms.route_days(world, base, jiangling) / GameConfig.CART_SPEED_FACTOR)])
	var need := RiverMarch.needs(r, 400, 0, true)
	_expect("병사 400명에 드는 배 = 태울 배 + 군량 배", need.boats == 8 + need.food_boats and need.food_boats > 0, "%d척 (군량 %d척)" % [need.boats, need.food_boats])
	_expect("기병은 자리를 더 차지함", RiverMarch.boats_for(400, 400) == 40)
	_expect("AI 도 강을 따라 내려갈 땐 배를 고름", RiverMarch.worth(world, base, jiangling, 400, 0))
	_reset(1)
	_expect("배가 모자라면 못 떠남", RiverMarch.problem(world, base, jiangling, 400, 0, true) != "" and _send(400, jiangling) == null
			and not RiverMarch.worth(world, base, jiangling, 400, 0), RiverMarch.problem(world, base, jiangling, 400, 0, true))
	# 가운데 나루가 남의 땅이면 그 앞에서 내려 걸어감
	_reset(30)
	var mid: int = r.path[r.path.size() - 2]
	var owner := world.cities[mid].realm
	world.cities[mid].realm = 0
	var r2 := RiverMarch.plan(world, base, jiangling)
	_expect("가운데 나루가 남의 땅이면 배로 지나가지 못함", r2.is_empty() or not r2.path.slice(0, -1).has(mid) or r2.sail[r2.path.find(mid) - 1] == 0,
			"%s 가 막힘 → %s" % [world.cities[mid].name, "뱃길 없음" if r2.is_empty() else "%s" % [r2.sail]])
	world.cities[mid].realm = owner


func _check_trip() -> void:
	print("[배로 출정]")
	_reset(30)
	var boats0 := _all_boats()
	var army := _send(400, jiangling)
	_expect("배로 떠남 (수레 없음)", army != null and army.boats > 0 and army.carts == 0 and army.sail.has(1),
			"배 %d척 · 군량 %d일분" % [army.boats, int(army.food_days())])
	_expect("사공은 실제 사람", army.crew.size() == army.boats * GameConfig.BOAT_CREW and world.store.army_id[army.crew[0]] == army.id)
	var start := world.today
	_walk(army, 200, func() -> bool: return army.sails() and army.progress > 0.0)
	_expect("나루에서 배에 오름", army.aboard and army.sails(), "%d일째 · %s" % [world.today - start, world.cities[army.from_city()].name])
	_expect("땅의 길 군대와는 마주치지 않는 자리", army.road_key() != army.pair_key())
	_walk(army, 200, func() -> bool: return army.state == Army.State.BLOCKADE)
	_expect("강릉에 닿아 내려 포위", army.state == Army.State.BLOCKADE and army.from_city() == jiangling, "%d일 만에" % (world.today - start))
	_expect("탈 배만 남기고 군량 배는 돌려보냄", army.boats == RiverMarch.boats_for(army.alive_count(), 0) and world.war.armies[-1].is_convoy()
			and world.war.armies[-1].boats > 0, "곁에 %d척 · 돌아가는 배 %d척" % [army.boats, world.war.armies[-1].boats])
	_expect("배 수가 그대로 맞음", _all_boats() == boats0, "%d척" % boats0)
	# 포위를 풀고 배로 돌아옴
	WarOutcome.retreat(world, army)
	_expect("물러날 때도 길을 비교해 고름", army.sail.is_empty() or army.sail[0] == 1, "거슬러 오름: %s" % ("배" if army.sail.has(1) else "걸어감 (강이 너무 느림)"))
	_walk(army, 300, func() -> bool: return army.state == Army.State.DONE)
	world.war.armies.erase(army)
	_expect("고향에 돌아와 흩어짐", army.state == Army.State.DONE and army.boats == 0)
	for d in 200:
		for a in world.war.armies.duplicate():
			if a.state == Army.State.MARCH:
				Convoys.march(world, a)
		world.war.armies = world.war.armies.filter(func(a: Army) -> bool: return a.state != Army.State.DONE)
	_expect("배도 모두 나루로 돌아옴", world.war.armies.is_empty() and _all_boats() == boats0, "%d척" % _all_boats())


## 강에서 떨어진 성: 가까운 나루에서 내려 수레를 끌고 걸어감
func _check_land_part() -> void:
	print("[내려서 걸어가기]")
	_reset(60)
	var dst := -1
	for c in world.cities:
		if c.realm != LIU_YAN and not world.water_links.has(c.id):
			var r := RiverMarch.plan(world, base, c.id)
			if not r.is_empty() and RiverMarch.worth(world, base, c.id, 300, 0):
				dst = c.id
				break
	_expect("강에서 떨어진 성으로도 배로 가다가 내려 걸어가는 것이 빠른 곳이 있음", dst >= 0, world.cities[maxi(dst, 0)].name)
	if dst < 0:
		return
	var army := _send(300, dst)
	_expect("치중대 수레를 싣고 떠남", army != null and army.carts > 0 and army.boats > 0, "배 %d척 · 수레 %d대" % [army.boats, army.carts])
	var boats := army.boats
	var carts := army.carts
	_walk(army, 300, func() -> bool: return army.leg > 0 and not army.sails() and not army.aboard and army.sail[army.leg - 1] == 1 or army.state != Army.State.MARCH and army.state != Army.State.MUSTER)
	_expect("내린 뒤 배는 돌아가고 수레는 끌고 감", army.boats == 0 and army.carts == carts and world.war.armies[-1].boats == boats
			and army.crew.size() == carts * GameConfig.CART_CREW, world.cities[army.from_city()].name)
	_walk(army, 300, func() -> bool: return army.state != Army.State.MARCH)
	_expect("걸어서 목적지에 닿음", army.from_city() == dst or army.state != Army.State.MARCH, Army.STATE_NAMES[army.state])


## 강 한가운데에서 물러남 → 배로 돌아섬. 배에 오르기 전에 물러나면 배는 나루에
func _check_retreat() -> void:
	print("[물러나기]")
	_reset(30)
	var boats0 := _all_boats()
	var army := _send(300, jiangling)
	_walk(army, 200, func() -> bool: return army.sails() and army.progress > 0.2)
	var before := army.world_pos(world)
	WarOutcome.retreat(world, army)
	_expect("강 한가운데서 돌아서도 강 위", army.sails() and before.distance_to(army.world_pos(world)) < 0.5)
	_walk(army, 300, func() -> bool: return army.state == Army.State.DONE)
	_expect("돌아와 흩어짐", army.state == Army.State.DONE and world.cities[army.target_city].realm == LIU_YAN)
	world.war.armies.erase(army)
	for a in world.war.armies:
		Convoys._unload_home(world, a, a.home_city)
	world.war.armies.clear()
	_expect("배 수가 맞음", _all_boats() == boats0, "%d척" % boats0)
	army = _send(300, jiangling)
	WarOutcome.retreat(world, army)
	_expect("떠나기 전에 그만두면 배는 나루에 그대로", army.boats == 0 and _all_boats() == boats0)


## 강 위에서 두 선단이 마주침 → 야전. 땅의 길 군대와는 안 마주침
func _check_meeting() -> void:
	print("[강 위에서 마주침]")
	_reset(30)
	var a := _send(200, jiangling)
	_walk(a, 200, func() -> bool: return a.sails() and a.progress > 0.0)
	var b := _send(200, jiangling)
	b.realm = 0
	b.state = Army.State.MARCH
	b.path = [a.to_city(), a.from_city()] as Array[int]
	b.sail = PackedByteArray([0])
	b.progress = 1.0 - a.progress
	b.prev_road_t = b.road_t() + 0.1 * signf(b.road_t() - a.road_t() + 0.0001)
	WarSystem._find_encounters(world)
	_expect("강 위의 군대와 땅의 길 군대는 안 마주침", world.war.battles.is_empty())
	b.sail = PackedByteArray([1])
	b.aboard = true
	a.prev_road_t = a.road_t() - 0.1
	b.prev_road_t = b.road_t() + 0.1
	WarSystem._find_encounters(world)
	_expect("두 선단은 강가에 내려 야전", world.war.battles.size() == 1)
	if world.war.battles.is_empty():
		return
	var battle := world.war.battles[0].battle
	for t in 5000:
		if battle.finished:
			break
		battle.step()
	_expect("야전이 끝남", battle.finished, "%s · 전사 %d 대 %d" % [battle.summary(), battle.killed[0], battle.killed[1]])
	WarOutcome.resolve(world, world.war.battles[0])
	_expect("이긴 쪽은 계속 배로, 진 쪽은 물러남", a.state != Army.State.BATTLE and b.state != Army.State.BATTLE,
			"%s / %s" % [Army.STATE_NAMES[a.state], Army.STATE_NAMES[b.state]])


func _check_waves() -> void:
	print("[줄지어 가기]")
	_expect("큰 강은 한꺼번에", RiverMarch.waves(80, Waterways.NO_LIMIT) == 0.0)
	_expect("중간 강은 %d척씩" % GameConfig.MID_RIVER_FLEET, RiverMarch.waves(GameConfig.MID_RIVER_FLEET * 3, GameConfig.MID_RIVER_FLEET) == 2 * GameConfig.FLEET_GAP_DAYS)


## 막는 나루를 싸워 차지하며 감: 닿으면 멈춰 포위 → 차지하면 수비대를 남기고 다시 배로 → 목적지까지
func _check_force() -> void:
	print("[막는 나루를 차지하며 가기]")
	_reset(40)
	var route := RiverMarch.plan(world, base, jiangling)
	var mid: int = route.path[route.path.size() - 3]
	world.cities[mid].realm = RealmData.NONE
	world.groups.clear()
	var around := RiverMarch.plan(world, base, jiangling)
	var r := RiverMarch.plan(world, base, jiangling, true, true)
	_expect("고르지 않으면 돌아가거나 내려 걷고, 고르면 그 나루를 뚫는 길", around.get("blocks", []).is_empty() and r.blocks == ([mid] as Array[int]) and r.all_boat,
			"막는 나루 %s · %.1f일 (싸우는 날 빼고)" % [world.cities[mid].name, r.days])
	var army := Expedition.dispatch(world, base, 600, jiangling, true, -1, 0, 0, false, true, true)
	_expect("떠남", army != null and army.push_on == jiangling)
	var boats := army.boats
	_walk(army, 300, func() -> bool: return army.state == Army.State.BLOCKADE or army.state == Army.State.DONE or army.from_city() == mid)
	if army.state == Army.State.BLOCKADE:
		_expect("막는 나루에 닿아 포위, 배와 군량은 그대로 데리고 있음", army.from_city() == mid and army.boats == boats and army.at_city() and army.anchor_city() == mid)
		Blockades._take(world, world.war.blockade_at(mid), "점검: 항복")
	var left := army.alive_count()
	_expect("차지하고 수비대를 남긴 뒤 계속 감", world.cities[mid].realm == LIU_YAN and left < 600 and left > 0 and army.state == Army.State.MARCH
			and army.target_city == jiangling and army.boats == boats, "%d명이 계속 감 · %s 병사 %d명" % [left, world.cities[mid].name, world.cities[mid].census.soldiers])
	_walk(army, 300, func() -> bool: return army.from_city() == jiangling and army.state != Army.State.MARCH)
	_expect("배로 목적지까지 가 포위", army.from_city() == jiangling and army.state == Army.State.BLOCKADE and army.aboard, Army.STATE_NAMES[army.state])
	WarOutcome.retreat(world, army)
	_expect("물러나면 더 가지 않음", army.push_on == -1 and army.mission == Army.Mission.RETURN)
	# 강습으로 뚫기: 공성전에서 이기면 계속, 지면 물러남
	_reset(40)
	world.cities[mid].realm = RealmData.NONE
	world.groups.clear()
	EconomySystem.take_census(world, PackedInt32Array(Commandery.group(world, base)))
	var b := Expedition.dispatch(world, base, 500, jiangling, true, -1, 0, 0, true, true, true)
	_expect("강습하며 뚫는 군대도 떠남", b != null)
	if b == null:
		return
	_walk(b, 300, func() -> bool: return b.state == Army.State.BATTLE or b.leg > 0 and b.from_city() == jiangling)
	if b.state == Army.State.BATTLE:
		var wb := world.war.battles[-1]
		for t in 6000:
			if wb.battle.finished:
				break
			wb.battle.step()
		WarOutcome.resolve(world, wb)
		var won := wb.battle.winner == 0
		_expect("공성전 뒤: 이기면 계속, 지면 물러남", (b.state == Army.State.MARCH and b.target_city == jiangling) if won
				else (b.mission == Army.Mission.RETURN or b.state == Army.State.DONE), "%s · %s · 목적지 %s · 남은 %d명 · 나루 병사 %d명 · %s" % [Army.STATE_NAMES[b.state], Army.MISSION_NAMES[b.mission], world.cities[b.target_city].name, b.alive_count(), world.cities[mid].census.soldiers, world.war.log.slice(0, 5)])
	else:
		_expect("싸우지 않고 차지하고 지나감", world.cities[mid].realm == LIU_YAN)


## 보급로를 여는 작전: 지금과 나루를 차지했을 때를 견주고, AI 는 막는 나루부터 노림
func _check_operation() -> void:
	print("[보급로 작전]")
	_reset(40)
	var route := RiverMarch.plan(world, base, jiangling)
	var mid: int = route.path[route.path.size() - 3]
	var before := Supply.flow_soldiers(world, base, jiangling)
	world.cities[mid].realm = RealmData.NONE
	world.groups.clear()
	var now := Supply.flow_soldiers(world, base, jiangling)
	var open := Supply.open_flow(world, base, jiangling)
	_expect("나루가 막히면 지금 보급로로 먹일 병사가 줄고, 차지하면 되돌아옴", now < before * 0.7 and open.fed > now * GameConfig.OPEN_ROUTE_GAIN
			and open.blocks == ([mid] as Array[int]), "막히기 전 %d명 · 지금 %d명 · %s 차지하면 %d명" % [int(before), int(now), world.cities[mid].name, int(open.fed)])
	ThinkMemo.begin()
	var ops := AiOperation.plan(world, world.realms[LIU_YAN], [] as Array[int], 1.0)
	ThinkMemo.end()
	_expect("AI 도 강릉을 노리고 막는 나루부터 고름", ops.has(mid), "%s" % ops)
	world.cities[mid].realm = LIU_YAN
	world.groups.clear()
	_expect("막는 나루가 없으면 차지할 나루도 없음", Supply.open_flow(world, base, jiangling).blocks.is_empty())
