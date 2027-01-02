extends SceneTree
## 지나친 현성의 습격 점검 도구 (2027-01-01, ConvoyRaids·ConvoyEscort)
## 습격과 빼앗은 식량·둘러싸인 성/동맹/정책/빈 수레/예물은 안 건드림·호위 인원과 억지력·호위와의 야전·호위 귀환·막힌 길 돌아서기·적 성에서 붙잡힘·AI 기억
## 실행: godot --headless --path . --script res://tools/raid_check.gd   (전국의 현 지도, 약 40초, 실패 시 종료코드 1)

const ME := 0
const FOE := 1

var _failed := 0
var world: World
var a := -1  # 보내는 내 성
var b := -1  # 받는 내 성
var c := -1  # 길 곁의 적 성


func _init() -> void:
	world = World.create_new(190)
	EconomySystem.take_census(world)
	world.player_realm = ME
	world.today = GameConfig.AI_WAR_START_DAY  # 준비 기간이 끝난 뒤
	_pick_place()
	_check_seize()
	_check_left_alone()
	_check_screen()
	_check_escort()
	_check_field(true)
	_check_field(false)
	_check_closed_road()
	_check_people()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 길 a~b 곁에 제3의 성 c 가 있는 곳을 골라 a·b 는 내 땅, c 는 적 땅으로. 둘레의 다른 성은 모두 주인 없음
func _pick_place() -> void:
	for city in world.cities:
		city.realm = RealmData.NONE
	for city in world.cities:
		for nb in city.neighbors:
			for other in ConvoyRaids.near_leg(world, city.id, nb, false):
				if a < 0 and other != city.id and other != nb and not city.neighbors.is_empty() and int(city.census.soldiers) + int(city.census.farmers) > 600 \
						and _distance(city.id, nb, other) < GameConfig.RAID_REACH * 0.5:
					a = city.id
					b = nb
					c = other
	world.cities[a].realm = ME
	world.cities[b].realm = ME
	world.cities[c].realm = FOE
	world.groups.clear()
	_soldiers(a, 200)
	_soldiers(c, 100)
	print("[자리] %s → %s, 길 곁의 적 성 %s" % [world.cities[a].name, world.cities[b].name, world.cities[c].name])


func _distance(x: int, y: int, other: int) -> float:
	return Geometry2D.get_closest_point_to_segment(world.cities[other].world_pos, world.cities[x].world_pos, world.cities[y].world_pos) \
			.distance_to(world.cities[other].world_pos)


## 이 성의 병사를 딱 n 명으로 맞춤
func _soldiers(city_id: int, n: int) -> void:
	var store := world.store
	var have := 0
	for id in store.resident_ids(city_id):
		if store.alive[id] == 0 or store.city_id[id] != city_id or store.army_id[id] >= 0:
			continue
		if store.role[id] == PopulationStore.Role.SOLDIER:
			have += 1
			if have > n:
				store.set_role(id, PopulationStore.Role.FARMER, 0)
	for id in store.resident_ids(city_id):
		if have >= n:
			break
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.army_id[id] < 0 and store.role[id] == PopulationStore.Role.FARMER \
				and store.gender[id] == PopulationStore.Gender.MALE and world.today - store.birth_day[id] > 18 * GameConfig.DAYS_PER_YEAR:
			store.set_role(id, PopulationStore.Role.SOLDIER, 0)
			have += 1
	EconomySystem.take_census(world, PackedInt32Array([city_id]))


## a → b 로 식량 수송대를 하나 보내 c 에 가장 가까운 자리까지 옮겨 놓음
func _convoy(escort: bool) -> Army:
	for army in world.war.armies:
		army.state = Army.State.DONE
	world.war.armies.clear()
	world.cities[a].policy["escort"] = escort
	world.cities[a].food = 100000.0
	world.cities[c].next_raid_day = 0
	ReliefConvoys.send(world, a, b, 2000.0)
	var v: Army = world.war.armies[0]
	var p := world.cities[a].world_pos
	var q := world.cities[b].world_pos
	v.progress = clampf((world.cities[c].world_pos - p).dot(q - p) / (q - p).length_squared(), 0.05, 0.95)
	return v


func _days(n: int) -> void:
	for i in n:
		world.today += 1
		ConvoyRaids.daily(world)


func _check_seize() -> void:
	print("[습격]")
	var v := _convoy(false)
	var crew := v.crew.duplicate()
	var load := v.cargo + v.food
	var before := world.cities[c].food
	_days(20)
	_expect("호위 없는 수송대는 짐을 빼앗기고 그 성 창고로 들어감", v.state == Army.State.DONE and absf(world.cities[c].food - before - load) < 1.0,
			"식량 %d" % int(world.cities[c].food - before))
	_expect("수송인은 흩어져 살아 돌아감", Array(crew).all(func(p: int) -> bool: return world.store.army_id[p] < 0 and world.store.alive[p] == 1))
	_expect("당한 쪽은 그 성을 기억함 (AI 가 먼저 치려 함)", absf(ConvoyRaids.lost_to(world, ME, c) - load) < 1.0)
	_expect("내 수송대가 당하면 알림이 뜸", not world.war.reports.is_empty(), "" if world.war.reports.is_empty() else str(world.war.reports[0].text))


## 습격하면 안 되는 경우들
func _check_left_alone() -> void:
	print("[덮치지 않는 경우]")
	var v := _convoy(false)
	world.cities[c].blockaded = true
	_days(30)
	_expect("둘러싸인 성은 나오지 못함", v.cargo > 0.0)
	world.cities[c].blockaded = false
	world.cities[c].policy["raid"] = false
	_days(30)
	_expect("길목 습격을 끈 성은 나오지 않음", v.cargo > 0.0)
	world.cities[c].policy["raid"] = true
	v.deliver_realm = FOE
	_days(30)
	_expect("예물 수송대는 건드리지 않음", v.cargo > 0.0)
	v.deliver_realm = -1
	_soldiers(c, 10)
	_days(30)
	_expect("병사가 거의 없는 성은 나오지 못함", v.cargo > 0.0)
	_soldiers(c, 100)
	var cargo := v.cargo
	v.cargo = 0.0
	_days(30)
	_expect("빈 수레는 덮치지 않음", v.state == Army.State.MARCH)
	v.cargo = cargo
	_days(30)
	_expect("막던 것이 사라지면 다시 덮침", v.state == Army.State.DONE)


## 적 성과 수송대 사이에 내 성이 있으면 그 너머로는 못 나옴 (사용자 지적 2027-01-02)
func _check_screen() -> void:
	print("[사이에 낀 내 성]")
	var d := -1
	for city in world.cities:
		if city.realm == RealmData.NONE and int(city.census.soldiers) + int(city.census.farmers) > 300:
			d = city.id
			break
	var mid := world.cities[d]
	var old := mid.world_pos
	var v := _convoy(false)
	mid.world_pos = world.cities[c].world_pos.lerp(v.world_pos(world), 0.5)
	mid.realm = ME
	_soldiers(d, 50)
	world.raid_legs.clear()
	_days(30)
	_expect("사이에 내 성이 있으면 뒤편 수송대는 못 덮침", v.cargo > 0.0)
	_soldiers(d, 0)
	_days(30)
	_expect("그 성에 병사가 없으면 막지 못함", v.state == Army.State.DONE)
	_soldiers(d, 50)
	v = _convoy(false)
	mid.world_pos = world.cities[c].world_pos * 2.0 - v.world_pos(world)
	world.raid_legs.clear()
	_days(30)
	_expect("적 성 뒤편의 내 성은 막지 못함", v.state == Army.State.DONE)
	mid.world_pos = old
	mid.realm = RealmData.NONE
	world.raid_legs.clear()


func _check_escort() -> void:
	print("[호위]")
	world.realms[ME].known_soldiers[c] = [100, 0]
	var had := int(world.cities[a].census.soldiers)
	var v := _convoy(true)
	var n := v.alive_count()
	_expect("습격대(50명)에 맞설 만큼 호위가 붙음", n >= 40 and n <= 50, "%d명" % n)
	_expect("그만큼 성의 병사가 줄어듦", int(world.cities[a].census.soldiers) == had - n)
	_soldiers(c, 60)  # 많이 나와도 42명
	_days(30)
	_expect("호위가 든든하면 덤비지 않음", v.cargo > 0.0 and v.state == Army.State.MARCH)
	v.progress = 0.99
	for i in 60:
		world.today += 1
		if v.state != Army.State.DONE:
			Convoys.march(world, v)
	_expect("짐을 건네고 호위도 함께 집에 돌아옴", v.state == Army.State.DONE and int(world.cities[a].census.soldiers) == had,
			"%d명" % int(world.cities[a].census.soldiers))


## 호위보다 많은 습격대와 야전: 어느 쪽이 이기든 뒷정리가 맞는지. strong = 호위가 이기게 습격대 사기를 꺾음
func _check_field(strong: bool) -> void:
	print("[호위와 야전: %s]" % ("호위가 이김" if strong else "습격대가 이김"))
	_soldiers(c, 74)  # 가장 많이 나와도 51명 → 호위 26명이 늘 맞설 만함
	_soldiers(a, 65)
	world.realms[ME].known_soldiers[c] = [74, 0]
	var v := _convoy(true)
	var load := v.cargo
	_days(20)
	_expect("맞설 만하면 길에서 야전", v.state == Army.State.BATTLE and world.war.battles.size() == 1 and world.war.battles[0].raid,
			"호위 %d명" % v.alive_count())
	if world.war.battles.is_empty():
		return
	var wb := world.war.battles[0]
	_expect("작은 싸움은 세상을 느리게 하지 않음", not world.war.has_active_battle_of(world, ME))
	for u in wb.battle.units:
		if u.side == (1 if strong else 0):
			u.morale = 1.0
	while not wb.battle.finished:
		wb.battle.step()
	WarOutcome.resolve(world, wb)
	world.war.battles.clear()
	_expect(wb.battle.summary().split(" | ")[0], wb.battle.winner == (0 if strong else 1))
	if strong:
		_expect("이기면 짐을 지키고 계속 감", v.cargo == load and v.state == Army.State.MARCH)
	else:
		_expect("지면 짐을 빼앗김", v.cargo == 0.0 and v.state == Army.State.DONE)
	_expect("습격대는 성으로 돌아감", world.war.armies.all(func(x: Army) -> bool: return not x.sally or x.state == Army.State.DONE))


func _check_closed_road() -> void:
	print("[막힌 길]")
	var v := _convoy(false)
	world.cities[c].policy["raid"] = false
	world.cities[b].realm = FOE
	var food := world.cities[a].food
	var cargo := v.cargo
	for i in 60:
		if v.state != Army.State.DONE:
			Convoys.march(world, v)
	_expect("가던 성이 적에게 넘어가면 싣고 돌아옴", v.state == Army.State.DONE and world.cities[a].food >= food + cargo - 1.0)
	world.cities[b].realm = ME
	# 가운데 성이 적 땅이면 지나가지 못함
	v = _convoy(false)
	_soldiers(b, 60)
	world.cities[b].realm = FOE
	v.path.append(a)
	v.cargo = 0.0
	v.mission = Army.Mission.RETURN
	v.progress = 0.99
	Convoys.march(world, v)
	_expect("적이 지키는 성을 그대로 통과하지 못하고 붙잡힘", v.state == Army.State.DONE)
	world.cities[b].realm = ME
	world.cities[c].policy["raid"] = true


## 끝난 뒤 아무도 사라진 군대에 묶여 있지 않은지
func _check_people() -> void:
	print("[사람]")
	var live := {}
	for x in world.war.armies:
		if x.state != Army.State.DONE:
			live[x.id] = true
	# 시험이 억지로 지운 수송대(_convoy)의 사람은 빼고, 마지막 장면의 군대만 봄
	var lost := 0
	for p in world.store.size():
		if world.store.alive[p] == 1 and world.store.army_id[p] == world.war.next_army_id - 1 and not live.has(world.store.army_id[p]):
			lost += 1
	_expect("끝난 수송대에 묶인 사람 없음", lost == 0, "%d명" % lost)
