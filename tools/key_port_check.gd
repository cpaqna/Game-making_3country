extends SceneTree
## 요충지 나루(2026-12-26, KeyPorts) 점검 도구: 어느 나루가 요충지인지·값어치·병사 나누기·집결 때 남김·AI 병사 비율과 국경·적이 사라지면 풀림
## 실행: godot --headless --path . --script res://tools/key_port_check.gd   (전국의 현 지도. 약 1분. 실패 시 종료코드 1)

var _failed := 0
var world: World


func _init() -> void:
	world = World.create_new(191)
	_check_find()
	_check_spread()
	_check_muster()
	_check_months()
	_check_peace()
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


func _check_find() -> void:
	print("[요충지 찾기]")
	var bad := 0
	for r in world.realms:
		var ports := KeyPorts.of_realm(world, r.id)
		var total := 0
		var fixed := 0
		for c in Realms.cities_of(world, r.id):
			total += int(world.cities[c].census.soldiers)
		for c in ports:
			fixed += ports[c].garrison
			if world.cities[c].realm != r.id or not world.water_links.has(c) or ports[c].value < GameConfig.KEY_PORT_MIN_PEOPLE:
				bad += 1
		if fixed > total * GameConfig.KEY_PORT_REALM_SHARE:
			bad += 1
	_expect("요충지는 모두 내 나루이고, 붙박이 수비대는 세력 병사의 한도 안", bad == 0)
	var fort := _id("어복")
	_expect("삼협 어귀 어복은 유언의 요충지", not KeyPorts.info(world, fort).is_empty(), "%s" % KeyPorts.info(world, fort))
	# 뱃길 가운데 나루: 빼면 갈라지는 쪽 사람 수가 끊김 값과 같음
	var mid := _id("형양")
	_expect("형양은 빼앗기면 동탁의 황하 뱃길이 갈라짐", float(KeyPorts.info(world, mid).get("cut", 0.0)) > 0.0, "%s" % KeyPorts.info(world, mid))
	_expect("강가가 아닌 성은 요충지가 아님", KeyPorts.info(world, _id("진류")).is_empty() or world.water_links.has(_id("진류")))


func _check_spread() -> void:
	print("[병사 나누기]")
	var port := _id("등")
	var before: int = world.cities[port].census.soldiers
	var b := Commandery.base(world, port)
	var total := Commandery.soldiers(world, b)
	var sum := 0.0
	for c in Commandery.group(world, b):
		sum += Commandery.want(world, c, total)
	_expect("현마다의 몫을 더하면 묶음 병사 수", absf(sum - total) < 1.0, "%.1f / %d" % [sum, total])
	Commandery.spread(world, b)
	EconomySystem.take_census(world, Commandery.group(world, b))
	var after: int = world.cities[port].census.soldiers
	_expect("결산일에 요충지 나루로 병사가 모임", after >= KeyPorts.garrison(world, port) and after > before * 2 and Commandery.soldiers(world, b) == total,
			"%d명 → %d명 (붙박이 %d)" % [before, after, KeyPorts.garrison(world, port)])


func _check_muster() -> void:
	print("[집결]")
	var port := _id("등")
	var members := Commandery.group(world, port)
	var have: int = world.cities[port].census.soldiers
	var hold := KeyPorts.garrison(world, port)
	var total := Commandery.soldiers(world, port)
	# 국경 현에도 수비대가 남으므로(BorderGuard.hold), 수비대를 뺀 병사까지만 부름. 들길로 국경 현이 늘어 7할이 그보다 많아짐 (2027-01-02)
	var ask := mini(int((total - hold) * 0.7), total - Muster.kept_in(world, members))
	var some := Muster.shares(world, members, ask)
	_expect("수비대를 빼고도 묶음 병사의 반은 떠날 수 있음", ask > total / 2, "%d / %d" % [ask, total])
	_expect("출정해도 요충지 수비대는 남음", have - int(some[port]) >= hold, "%d명 중 %d명만 뽑힘" % [have, some[port]])
	var all := Muster.shares(world, members, total)
	var n := 0
	for c in all:
		n += all[c]
	_expect("모두 보내라고 하면 마지막에 수비대도 뽑음", n == total and int(all[port]) == have, "%d/%d" % [n, total])


## 석 달 동안 실제로 돌려 요충지 병사가 백성으로 돌아가거나 넘치지 않는지
func _check_months() -> void:
	print("[석 달]")
	world.player_realm = world.cities[_id("성도")].realm
	var loop := GameLoop.new()
	loop.world = world
	loop.simulation = Simulation.new(world)
	loop._register_systems()
	var port := _id("등")
	var realm := world.cities[port].realm
	_expect("AI 는 요충지가 있는 군을 국경으로 봄", AiDeploy.is_frontier(world, port))
	loop.simulation.step_days(90)
	loop.free()
	if world.cities[port].realm != realm or world.war.besieged(port):
		print("  (등이 그사이 싸움에 휘말려 건너뜀)")
		return
	var city := world.cities[port]
	var plain := Commandery.soldiers(world, port) * float(city.census.adults) / Commandery.adults(world, port)
	_expect("석 달 뒤에도 성인 수대로 나눈 것보다 많이 지킴", city.census.soldiers > plain * 1.3,
			"%d명 (성인 수대로면 %d명, 붙박이 %d)" % [city.census.soldiers, int(plain), KeyPorts.garrison(world, port)])


func _check_peace() -> void:
	print("[적이 없으면]")
	var realm := world.cities[_id("성도")].realm
	for c in world.cities:
		c.realm = realm
	world.groups.clear()
	_expect("모두 우리 땅이면 요충지가 없음", KeyPorts.of_realm(world, realm).is_empty())
