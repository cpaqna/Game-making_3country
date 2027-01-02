extends SceneTree
## 뱃길(2026-12-24, Waterways·SupplyRoute·ConvoyRelay·Boats) 점검 도구: 강 따라 이어진 나루·상류/하류 속도·배와 수레 갈아 싣기·
## 짐꾼 없는 나루·남의 나루가 막는 강·군대 보급·AI 배 짓기·배로 늘어나는 보급 한도
## 실행: godot --headless --path . --script res://tools/waterway_check.gd   (전국의 현 지도. 약 40초, 실패 시 종료코드 1)

const LIU_YAN := 7
const CHENGDU := 12

var _failed := 0
var world: World


func _init() -> void:
	world = World.create_new(191)
	world.player_realm = LIU_YAN
	_check_network()
	_check_relay()
	_check_blocked()
	_check_fleet()
	_check_army()
	_check_ai()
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


## 배만으로 가는 일수 (누구 땅이든)
func _sail(a: int, b: int) -> float:
	return SupplyRoute.plan(world, b, Realms.ANY_REALM).days(a, SupplyRoute.WATER)


func _check_network() -> void:
	print("[뱃길 그물]")
	var jiangzhou := _id("강주")
	var jiangling := _id("강릉")
	_expect("성도에서 민강·장강으로 강주, 강릉까지 이어짐", _sail(CHENGDU, jiangzhou) < INF and _sail(CHENGDU, jiangling) < INF,
			"성도→강주 %.1f일 · 성도→강릉 %.1f일" % [_sail(CHENGDU, jiangzhou), _sail(CHENGDU, jiangling)])
	_expect("거슬러 오르면 훨씬 느림", _sail(jiangling, CHENGDU) > _sail(CHENGDU, jiangling) * 1.4, "강릉→성도 %.1f일" % _sail(jiangling, CHENGDU))
	_expect("낙양에서 황하·제수로 평원까지", _sail(_id("낙양"), _id("평원")) < INF, "%.1f일" % _sail(_id("낙양"), _id("평원")))
	_expect("양양에서 한수로 남정까지", _sail(_id("양양"), _id("남정")) < INF, "%.1f일" % _sail(_id("양양"), _id("남정")))
	var ok := true
	for key: Vector2i in world.waterways:
		ok = ok and Waterways.line(world, key.x, key.y).size() >= 2 and Waterways.days(world, key.x, key.y) > 0.0 \
				and Waterways.days(world, key.y, key.x) < INF
	_expect("모든 뱃길에 그림 점과 양쪽 일수가 있음", ok, "%d구간" % world.waterways.size())


## 성도에서 배로 가다가 나루에서 수레로 갈아 싣고, 강에서 떨어진 현까지
func _check_relay() -> void:
	print("[갈아 싣기]")
	for c in world.cities:  # 이 점검 동안 파군·건위군은 확실히 유언 땅
		if c.commandery in ["파군", "건위군", "촉군"]:
			c.realm = LIU_YAN
	world.groups.clear()
	var inland := -1
	var from := world.cities[CHENGDU]
	from.boats = 60
	from.food = 5e6
	for c in world.cities:
		if c.commandery in ["파군", "건위군"] and not world.water_links.has(c.id):
			var r := SupplyRoute.plan(world, c.id, LIU_YAN)
			if r.best_mode(CHENGDU) == SupplyRoute.WATER and r.leg(CHENGDU, SupplyRoute.WATER).end != c.id:
				inland = c.id
				break
	_expect("강에서 떨어진 파군·건위군의 현까지 배로 가서 갈아 싣는 길을 고름", inland >= 0, world.cities[maxi(inland, 0)].name)
	if inland < 0:
		return
	var to := world.cities[inland]
	var hub: int = SupplyRoute.plan(world, inland, LIU_YAN).leg(CHENGDU, SupplyRoute.WATER).end
	var before := to.food
	var total := _food_everywhere()
	var r := ReliefConvoys.send(world, CHENGDU, inland, 6000.0)
	_expect("배 수송대가 떠남", r.cargo > 0.0 and world.war.armies[-1].boats > 0, "%d척 · 짐 %d · 약 %d일" % [world.war.armies[-1].boats, r.cargo, r.days])
	var relayed := false
	var on_river := true
	for d in 120:
		for a in world.war.armies.duplicate():
			Convoys.march(world, a)
			relayed = relayed or (a.carts > 0 and a.home_city == hub)
			on_river = on_river and (a.boats == 0 or not a.is_on_road() or Waterways.has(world, a.from_city(), a.to_city()))
		world.war.armies = world.war.armies.filter(func(a: Army) -> bool: return a.state != Army.State.DONE)
	_expect("나루에서 수레 수송대로 이어짐", relayed, world.cities[hub].name)
	_expect("배는 뱃길로만 다님", on_river)
	_expect("식량이 강에서 떨어진 현에 닿음", to.food - before > 4500.0, "%s +%d" % [to.name, int(to.food - before)])
	_expect("새로 생긴 식량이 없음 (수송인이 먹은 만큼 줄어듦)", _food_everywhere() < total, "%d → %d" % [int(total), int(_food_everywhere())])
	_expect("배가 성도로 돌아옴", world.war.armies.is_empty() and from.boats == 60, "%d척" % from.boats)
	# 짐꾼이 없는 나루는 갈아 싣는 곳으로 고르지 않음
	var farmers: int = world.cities[hub].census.farmers
	world.cities[hub].census.farmers = 0
	var other: Dictionary = SupplyRoute.plan(world, inland, LIU_YAN).leg(CHENGDU, SupplyRoute.WATER)
	_expect("짐꾼이 없는 나루에서는 갈아 싣지 않음", other.end != hub, world.cities[other.end].name)
	world.cities[hub].census.farmers = farmers


func _food_everywhere() -> float:
	var t := 0.0
	for c in world.cities:
		t += c.food
	for a in world.war.armies:
		t += a.food + a.cargo
	return t


## 사이에 남의 나루가 있으면 그 강으로는 못 감
func _check_blocked() -> void:
	print("[남의 나루]")
	var jiangzhou := _id("강주")
	var open := SupplyRoute.plan(world, jiangzhou, LIU_YAN).days(CHENGDU, SupplyRoute.WATER)
	var leg: Dictionary = SupplyRoute.plan(world, jiangzhou, LIU_YAN).leg(CHENGDU, SupplyRoute.WATER)
	var mid: int = leg.path[leg.path.size() / 2]
	world.cities[mid].realm = 6
	var shut: Dictionary = SupplyRoute.plan(world, jiangzhou, LIU_YAN).leg(CHENGDU, SupplyRoute.WATER)
	_expect("가운데 나루를 빼앗기면 그 앞에서 막힘", open < INF and not shut.path.has(mid), "%s" % world.cities[mid].name)
	world.cities[mid].realm = LIU_YAN


## 척당 짐은 같고, 큰 강은 여러 척이 함께, 중간 강은 몇 척까지만
func _check_fleet() -> void:
	print("[강 크기와 선단]")
	var moved := {}
	for pair in [["중간 강 (민강)", "성도", "무양(건위)"], ["큰 강 (장강)", "강주", "지(파)"]]:
		var a := _id(pair[1])
		var b := _id(pair[2])
		world.cities[a].realm = LIU_YAN
		world.cities[b].realm = LIU_YAN
		world.cities[a].boats = 40
		world.cities[a].food = 5e6
		world.war.armies.clear()
		ReliefConvoys.send(world, a, b, 70000.0)
		var c: Army = world.war.armies[0]
		moved[pair[0]] = c
		_expect("%s 선단" % pair[0], c.boats == GameConfig.MID_RIVER_FLEET if pair[0].begins_with("중간") else c.boats > GameConfig.MID_RIVER_FLEET,
				"%s→%s %d척" % [pair[1], pair[2], c.boats])
		_expect("한 척의 짐은 같음", c.boats > 0 and absf((c.cargo + c.food) / c.boats - GameConfig.BOAT_CAPACITY) < GameConfig.BOAT_CAPACITY * 0.1,
				"%d일분" % int((c.cargo + c.food) / maxi(c.boats, 1)))
	world.war.armies.clear()


## 군대 보급: 강릉으로 간 유언군에게 배로 군량이 감
func _check_army() -> void:
	print("[군대 보급]")
	var jiangling := _id("강릉")
	for c in world.cities:  # 삼협 앞까지 유언 땅이라고 치고
		if c.id != jiangling and world.water_links.has(c.id) and c.world_pos.x < world.cities[jiangling].world_pos.x and c.world_pos.y > 780.0:
			c.realm = LIU_YAN
	world.groups.clear()
	var boats := []
	for c in world.cities:
		boats.append(c.boats)
		if c.realm == LIU_YAN:
			c.boats = 0
	var base := Commandery.base(world, _id("강주"))
	var without := Supply.flow_soldiers(world, base, jiangling)
	for c in world.cities:
		c.boats = boats[c.id] + (20 if c.realm == LIU_YAN and world.water_links.has(c.id) else 0)
	var with_boats := Supply.flow_soldiers(world, base, jiangling)
	_expect("배가 있으면 파군에서 강릉까지 먹일 수 있는 병사가 늘어남", with_boats > maxf(without, 0.0) + 300.0,
			"수레만 %d명 → 배까지 %d명" % [int(without), int(with_boats)])
	for c in world.cities:
		if c.realm == LIU_YAN:
			c.food = maxf(c.food, 200000.0)
	var army := Army.new()
	army.id = world.war.next_army_id
	world.war.next_army_id += 1
	army.realm = LIU_YAN
	army.home_city = base
	army.path = [jiangling] as Array[int]
	army.target_city = jiangling
	army.state = Army.State.WAIT
	army.label = "점검 군대"
	var unit := BattleUnit.new()
	unit.alive_count = 300  # 군량 소비만 재려는 가짜 부대
	army.units.append(unit)
	world.war.armies.append(army)
	_expect("군대로 가는 배 수송대가 떠남", Convoys.send_to_army(world, army) and world.war.armies[-1].boats > 0, world.war.armies[-1].label)
	for d in 90:
		for a in world.war.armies.duplicate():
			if a.is_convoy():
				Convoys.march(world, a)
		if army.food > 0.0:
			break
	_expect("군대가 군량을 받음", army.food > 0.0, "%d (%d일분)" % [int(army.food), int(army.food_days())])
	# 군대 짐을 나루에서 이어 보내기: 배 수송대가 강주에 닿았다고 치고
	world.war.armies = [army] as Array[Army]
	var hub := _id("강주")
	var c := Army.new()
	c.id = 999999
	c.kind = Army.Kind.CONVOY
	c.realm = LIU_YAN
	c.home_city = hub
	c.supply_for = army.id
	c.cargo = 5000.0
	c.path = [hub] as Array[int]
	var food0 := world.cities[hub].food
	ConvoyRelay.run(world, c, hub)
	var next: Army = world.war.armies[-1]
	_expect("군대로 가던 짐이 나루에서 새 수송대로 이어짐", next.supply_for == army.id and next.cargo > 3000.0
			and is_equal_approx(world.cities[hub].food + next.cargo + next.food, food0 + 5000.0), "%s · 짐 %d" % [next.label, int(next.cargo)])
	world.war.armies.clear()


## AI: 병사가 현에 흩어져 있어도 묶음을 보고 배를 지음
func _check_ai() -> void:
	print("[AI 배 짓기]")
	var base := Commandery.base(world, CHENGDU)
	for c in Commandery.group(world, base):
		world.cities[c].boats = 0
		world.cities[c].food = FoodRelief.daily_need(world.cities[c]) * 100.0
	Boats.month_start(world)
	_expect("비축이 적으면 안 지음", Boats.ai_plan(world, base) == 0)
	for c in Commandery.group(world, base):
		world.cities[c].food = FoodRelief.daily_need(world.cities[c]) * 1500.0
	var built := Boats.ai_plan(world, base)
	_expect("비축이 넉넉하면 군의 나루 성들이 배를 지음", built > 0, "병사 %d명 · 이번 달 %d척" % [Commandery.soldiers(world, base), built])
	for i in 60:
		Boats.month_start(world)
		for c in Commandery.group(world, base):
			world.cities[c].food = FoodRelief.daily_need(world.cities[c]) * 1500.0
		Boats.ai_plan(world, base)
	var have := 0
	for c in Commandery.group(world, base):
		have += world.cities[c].boats
	_expect("끝없이 짓지는 않음", have <= ceili(Commandery.soldiers(world, base) * (GameConfig.AI_BOATS_PER_SOLDIER + GameConfig.AI_BOATS_PER_SOLDIER_MAX)),
			"%d척에서 멈춤" % have)
