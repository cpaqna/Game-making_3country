extends SceneTree
## 인재 이동(TalentMoves) 점검 도구 (2027-01-02): 떠남·걷는 동안·닿음·태수 자리·정원과 따로 셈·막힌 성·돌아가기·죽음·군주와 수도·나라가 없어짐
## 실행: godot --headless --path . --script res://tools/talent_move_check.gd   (현까지 있는 전국 지도, 약 30초, 실패 시 종료코드 1)

var _failed := 0
var world: World
var store: PopulationStore
var me := 0


func _init() -> void:
	world = World.create_new(190)
	store = world.store
	world.player_realm = world.cities[0].realm
	me = world.player_realm
	var mine := Realms.cities_of(world, me)
	var from := world.cities[0]
	var to := world.cities[mine[1]]
	var civil := _free(from, 2)
	var total := _heads()
	# 떠남
	var gov := civil[0]
	from.governor = gov
	from.governor_from = 0
	var officials := int(from.census.officials)
	var there := int(to.census.officials)
	_expect("보냄", TalentMoves.send(world, civil, to.id) == "", "%s → %s" % [from.name, to.name])
	_expect("떠난 성의 문관이 줄고 태수 자리가 빔", int(from.census.officials) == officials - 2 and from.governor == -1, "")
	_expect("걷는 동안은 어느 성에서도 일하지 않음", not from.census.official_ids.has(gov) and not to.census.official_ids.has(gov), "")
	_expect("걷는 동안 또 보낼 수 없음", TalentMoves.send(world, PackedInt32Array([gov]), mine[2]) != "", TalentMoves.problem(world, me, gov))
	_expect("걷는 동안 태수로 못 세움", Governors.problem(world, to, gov) != "", "")
	EconomySystem.take_census(world, PackedInt32Array([from.id, to.id]))
	_expect("다시 세어도 같은 수", int(from.census.officials) == officials - 2 and int(to.census.officials) == there, "")
	var days: int = Governors.travel_days(world, from.id, to.id)
	world.today += days - 1
	TalentMoves.daily(world)
	_expect("닿기 전날에는 아직", days < 2 or store.city_id[gov] == from.id, "%d일 길" % days)
	world.today += 1
	TalentMoves.daily(world)
	_expect("걷는 날만큼 뒤에 닿음", store.city_id[gov] == to.id and store.army_id[gov] < 0 and world.talent_moves.is_empty(), "")
	_expect("새 성의 문관이 늘고 일함", int(to.census.officials) == there + 2 and to.census.official_ids.has(gov), "")
	_expect("닿았다고 알림", world.war.reports[0].text.contains("도착"), world.war.reports[0].text)
	_expect("사람 수는 그대로", _heads() == total, "")
	# 정원과 따로 셈
	RoleAllocator.rebalance_city(world, to.id)
	EconomySystem.take_census(world, PackedInt32Array([from.id, to.id]))
	_expect("작은 성에서도 옮겨 온 문관이 물러나지 않음", store.role[civil[0]] == PopulationStore.Role.OFFICIAL and store.role[civil[1]] == PopulationStore.Role.OFFICIAL, "문관 %d명" % to.census.officials)
	_expect("원래 있던 문관도 그대로", int(to.census.officials) >= there + 2, "")
	# 막힌 성
	var other := -1
	for c in world.cities:
		if c.realm != me:
			other = c.id
			break
	_expect("남의 성으로는 못 감", TalentMoves.send(world, civil, other) != "", "")
	_expect("백성은 못 옮김", TalentMoves.problem(world, me, _farmer(from)) != "", "")
	# 가는 사이 그 성을 잃음
	var goal := world.cities[mine[3]]
	TalentMoves.send(world, civil, goal.id)
	goal.realm = world.cities[other].realm
	world.groups.clear()
	world.today = int(world.talent_moves[0].arrive)
	TalentMoves.daily(world)
	_expect("잃은 성이면 가까운 내 성으로 돌아섬", world.talent_moves.size() == 1 and world.cities[world.talent_moves[0].to].realm == me, world.war.reports[0].text)
	# 길에서 한 사람이 죽음
	store.kill(civil[1])
	world.today = int(world.talent_moves[0].arrive)
	TalentMoves.daily(world)
	_expect("죽은 사람은 빼고 닿음", world.talent_moves.is_empty() and world.cities[store.city_id[gov]].realm == me and store.army_id[gov] < 0, "")
	# 군주 = 수도
	var ruler := world.realms[me].ruler_id
	var old := Realms.capital(world, me)
	var seat: int = mine[1] if mine[1] != old else mine[2]
	_expect("군주도 옮김", TalentMoves.send(world, PackedInt32Array([ruler]), seat) == "", "")
	world.today = int(world.talent_moves[0].arrive)
	TalentMoves.daily(world)
	_expect("군주가 옮기면 수도도 옮겨짐", Realms.capital(world, me) == seat and seat != old, "%s → %s" % [world.cities[old].name, world.cities[seat].name])
	# 나라가 없어짐
	TalentMoves.send(world, PackedInt32Array([gov]), seat if store.city_id[gov] != seat else old)
	for c in Realms.cities_of(world, me):
		world.cities[c].realm = world.cities[other].realm
	world.today = int(world.talent_moves[0].arrive)
	TalentMoves.daily(world)
	_expect("나라가 없어지면 떠난 성에 남음", world.talent_moves.is_empty() and store.army_id[gov] < 0, "")
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _free(city: CityData, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for id in city.census.official_ids:
		if id != world.realms[me].ruler_id and out.size() < n:
			out.append(id)
	return out


func _farmer(city: CityData) -> int:
	for id in store.resident_ids(city.id):
		if store.alive[id] == 1 and store.role[id] == PopulationStore.Role.FARMER:
			return id
	return -1


func _heads() -> int:
	var n := 0
	for c in world.cities:
		n += int(c.census.population)
	return n


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1
