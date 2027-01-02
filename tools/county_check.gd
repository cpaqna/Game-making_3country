extends SceneTree
## 후한 현(2026-12-23) 점검 도구: 현 수·이름·길·주인·인구 두 번 세지 않음·지도가 서로 다른 그릇·
## 병사가 현에 흩어져 있다가 출정할 때 걸어와 모임·모으는 중 적이 오면 흩어짐·돌아온 병사는 제 현으로·
## 결산일에 고르게 나눔·작은 현 수비대·민병·현령과 과거 정원·군마다 같은 결산일
## 실행: godot --headless --path . --script res://tools/county_check.gd   (전국 지도와 현, 실패 시 종료코드 1)

const JINRYU := 0  # 진류 (조조)
const YE := 5  # 업
const JENAM := 1  # 제남
const COUNT := 800  # 출정 시험 병력

var _failed := 0


func _init() -> void:
	var world := World.create_new(190)
	EconomySystem.take_census(world)
	_check_data(world)
	_check_rules(world)
	_check_spread(world)
	_check_muster(world)
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _check_data(world: World) -> void:
	print("[현 자료]")
	_expect("성 1,006곳, 군 91개 (요동까지, 2027-01-02)", world.cities.size() == 1006 and world.commanderies.size() == 91, str(world.cities.size()))
	_expect("총 인구 95만~105만", world.store.alive_count > 950000 and world.store.alive_count < 1050000, str(world.store.alive_count))
	# 같은 이름의 현은 화면에서 군 이름이 붙거나 한자가 붙어 구별됨
	var names := {}
	var twins := PackedStringArray()
	for c in world.cities:
		var key := c.commandery + " " + c.name
		if names.has(key):
			twins.append(key)
		names[key] = true
	_expect("군 + 이름이 겹치는 현 없음", twins.is_empty(), ", ".join(twins))
	# 길로 모두 이어짐
	var seen := {0: true}
	var todo := [0]
	while not todo.is_empty():
		for nb in world.cities[todo.pop_back()].neighbors:
			if not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	_expect("모든 성이 길로 이어짐", seen.size() == world.cities.size(), "%d곳" % seen.size())
	# 같은 군의 현끼리는 그 군 안의 길로 이어짐 (2027-01-02: 위씨·부구가 진류와 끊겨 있었음). 산길이나 100km 넘게 먼 변방 현만 예외
	var cut := PackedStringArray()
	for seat in world.commanderies:
		var joined := _reach_inside(world, seat)
		for c in world.commanderies[seat]:
			if not joined.has(c):
				cut.append(world.cities[c].name)
	_expect("같은 군의 현끼리 길이 이어짐 (외딴 변방 현 30곳 이하만 예외)", cut.size() <= 30, "%d곳: %s" % [cut.size(), ", ".join(cut)])
	var slow := 0  # 들길: 도로와 겹치지 않고, 도로로 도는 것보다 빠른 곳만
	var by_road := RouteFinder.new()
	var bare := World.new()
	bare.cities = DataLoader.load_cities(0)
	for t: Vector2i in world.tracks:
		bare.cities[t.x].neighbors.erase(t.y)
		bare.cities[t.y].neighbors.erase(t.x)
	for t: Vector2i in world.tracks:
		if by_road.days_to(bare, t.x, t.y) < Realms.travel_days(world, t.x, t.y) * 0.97:  # 지형을 재는 간격이 조금 다름
			slow += 1
	_expect("벌판의 들길은 도로로 도는 것보다 빠름", world.tracks.size() > 200 and slow == 0, "들길 %d개, 느린 곳 %d" % [world.tracks.size(), slow])
	var whole := Commandery.group(world, JINRYU).size()
	_expect("진류군은 처음부터 한 묶음", whole == world.commanderies[JINRYU].size(), "%d곳" % whole)
	_expect("업은 한복, 제남은 한나라가 가지고 시작 (사용자 결정 2027-01-02)", Realms.realm_name(world, world.cities[YE].realm) == "한복군" and world.cities[JENAM].realm == RealmData.NONE)
	var undivided := world.cities.filter(func(c: CityData) -> bool: return c.seat < 0)
	_expect("군을 나누지 않은 성이 남지 않음", undivided.is_empty(), "%d곳" % undivided.size())
	# 군 인구를 현이 나눠 가짐: 치소가 군 전체 인구를 또 갖지 않음
	var double := 0
	for seat in world.commanderies:
		var sum := 0
		for c in world.commanderies[seat]:
			sum += world.cities[c].start_population
		if world.commanderies[seat].size() > 3 and world.cities[seat].start_population > sum * 3 / 4:  # 현이 4곳뿐인 군은 치소가 7분의 4
			double += 1
	_expect("치소가 군 인구를 혼자 갖고 있지 않음", double == 0, "잘못 %d곳" % double)
	# 틀에서 복사한 지도가 서로 다른 그릇인지
	var a := world.cities[20].map
	var b := world.cities[20 + GameConfig.COUNTY_MAP_VARIANTS].map
	var before := b.structure[0]
	a.structure[0] = CityMap.Structure.WALL if before != CityMap.Structure.WALL else CityMap.Structure.NONE
	_expect("현 지도는 저마다 따로 (한 곳을 고쳐도 다른 현은 그대로)", b.structure[0] == before)
	a.structure[0] = before


## 치소에서 그 군의 땅만 지나 닿는 현들
func _reach_inside(world: World, seat: int) -> Dictionary:
	var seen := {seat: true}
	var todo := [seat]
	while not todo.is_empty():
		for nb in world.cities[todo.pop_back()].neighbors:
			if not seen.has(nb) and world.cities[nb].seat == seat:
				seen[nb] = true
				todo.append(nb)
	return seen


func _check_rules(world: World) -> void:
	print("[현 규칙]")
	var one_day := true
	for seat in world.commanderies:
		for c in world.commanderies[seat]:
			one_day = one_day and world.cities[c].settle_day == world.cities[seat].settle_day
	_expect("한 군의 현은 결산일이 같음", one_day)
	var weak := 0
	for c in world.cities:
		if c.realm == RealmData.NONE and c.census.population >= GameConfig.MILITIA_MIN_POPULATION and Militia.defenders(c) <= 0:
			weak += 1
	_expect("주인 없는 성은 모두 지키는 백성(민병)이 있음 (변방의 거의 빈 현은 빼고)", weak == 0, "없는 곳 %d" % weak)
	var county := world.cities[Commandery.group(world, JINRYU)[1]]
	_expect("딸린 현은 현령이라 부르고 저절로 임명, 치소만 태수", Governors.title(county) == "현령" and Governors.is_auto_city(world, county)
			and Governors.title(world.cities[JINRYU]) == "태수" and not Governors.is_auto_city(world, world.cities[JINRYU]))
	_expect("작은 현의 문과 정원은 빈자리만 (억지 1명 없음)", ExamSeats.civil(county, int(county.census.adults), 1000) == county.census.adults / GameConfig.EXAM_EXTRA_PER_ADULTS)
	PopulationPolicy.set_tax(county, county.tax_rate)
	Commandery.set_soldier_target(world, county.id, 0.05)
	var same := true
	for c in Commandery.group(world, JINRYU):
		same = same and is_equal_approx(world.cities[c].role_targets["soldier"], 0.05)
	_expect("병사 비율은 함께 모이는 현 모두에 적용", same)
	Commandery.set_soldier_target(world, JINRYU, 0.08)


func _check_spread(world: World) -> void:
	print("[흩어져 있음]")
	var list := Commandery.group(world, JINRYU)
	var least := 1000000
	for c in list:
		least = mini(least, int(world.cities[c].census.soldiers))
	_expect("평소에는 모든 현에 병사가 있음", least > 0, "현 %d곳, 가장 적은 곳 %d명" % [list.size(), least])
	# 한 현의 병사를 치소로 몰아 두면 결산일에 다시 나뉨
	var store := world.store
	var c1 := list[1]
	for id in store.resident_ids(c1):
		if store.alive[id] == 1 and store.city_id[id] == c1 and store.role[id] == PopulationStore.Role.SOLDIER:
			store.set_city(id, JINRYU)
	EconomySystem.take_census(world)
	var total := Commandery.soldiers(world, JINRYU)
	var empty := int(world.cities[c1].census.soldiers)
	Commandery.spread(world, JINRYU)
	EconomySystem.take_census(world)
	_expect("한곳에 몰린 병사는 결산일에 현으로 나뉨", empty == 0 and world.cities[c1].census.soldiers > 0
			and Commandery.soldiers(world, JINRYU) == total, "%s %d명 → %d명, 합계 %d" % [world.cities[c1].name, empty, world.cities[c1].census.soldiers, total])


func _dispatch(world: World) -> Army:
	var target := -1
	for c in Commandery.group(world, JINRYU):
		for nb in world.cities[c].neighbors:
			if world.cities[nb].realm == RealmData.NONE:
				target = nb
	return Expedition.dispatch(world, JINRYU, COUNT, target)


## 플레이어의 출정 (사용자 요청 2027-01-02): 기본은 떠나는 현성의 병사만, [집결]에서 고른 현성이 있으면 그곳 병사까지
func _check_levy(world: World, list: PackedInt32Array) -> void:
	var from := list[1]
	var helper := list[2]
	var target := -1
	for nb in world.cities[JINRYU].neighbors:
		if not list.has(nb):
			target = nb
	if target < 0:
		target = world.cities.size() - 1
	for levy: PackedInt32Array in [PackedInt32Array([from]), PackedInt32Array([from, helper])]:
		var had := {}
		for c in list:
			had[c] = int(world.cities[c].census.soldiers)
		var count := Muster.soldiers(world, levy)
		var army := Expedition.dispatch(world, from, count, target, true, -1, 0, 0, false, false, false, -1, levy)
		_expect("현성 %d곳의 병사 %d명으로 출정" % [levy.size(), count], army != null and army.alive_count() == count)
		if army == null:
			continue
		var wrong := 0
		for c in list:
			if int(world.cities[c].census.soldiers) != (0 if levy.has(c) else had[c]):
				wrong += 1
		_expect("고르지 않은 현성의 병사는 그대로", wrong == 0, "어긋난 현 %d곳" % wrong)
		_expect("떠나는 성 병사만이면 바로 떠나고, 아니면 모이기를 기다림", (army.state == Army.State.MUSTER) == (levy.size() > 1))
		WarOutcome.enter_city(world, army, from)
		world.war.armies.erase(army)
		EconomySystem.take_census(world)


func _check_muster(world: World) -> void:
	print("[집결]")
	var list := Commandery.group(world, JINRYU)
	_check_levy(world, list)
	var before := Commandery.soldiers(world, JINRYU)
	var here := int(world.cities[JINRYU].census.soldiers)
	var own := {}  # 뽑히기 전에 살던 현
	for c in list:
		for id in world.store.resident_ids(c):
			if world.store.alive[id] == 1 and world.store.city_id[id] == c:
				own[id] = c
	var army := _dispatch(world)
	_expect("치소 병사보다 많은 병력을 모아 출정", army != null and army.alive_count() == COUNT and here < COUNT, "치소 %d명, 출정 %d명" % [here, COUNT])
	if army == null:
		return
	_expect("모이는 날이 걸림", army.state == Army.State.MUSTER and army.muster_until > world.today, "%d일" % (army.muster_until - world.today))
	_expect("떠난 만큼 현 병사가 줄어듦", Commandery.soldiers(world, JINRYU) == before - COUNT, "%d → %d" % [before, Commandery.soldiers(world, JINRYU)])
	var wait := army.muster_until - world.today
	for i in wait:
		Muster.daily(world, army)
		if i == 0:
			_expect("다 모이기 전에는 떠나지 않음", army.state == Army.State.MUSTER)
		world.today += 1
	Muster.daily(world, army)
	_expect("다 모이면 떠남", army.state == Army.State.MARCH and army.contingents.is_empty())
	# 돌아온 병사는 제 현으로
	WarOutcome.enter_city(world, army, JINRYU)
	world.war.armies.erase(army)
	EconomySystem.take_census(world)
	var moved := 0
	for id in own:
		if world.store.alive[id] == 1 and world.store.city_id[id] != own[id]:
			moved += 1
	_expect("돌아온 병사는 살던 현으로 흩어짐", moved == 0 and Commandery.soldiers(world, JINRYU) == before, "어긋난 사람 %d명" % moved)
	# 모으는 중에 집결지가 위험해지면 흩어짐
	army = _dispatch(world)
	world.today += 1
	Muster.on_threat(world, JINRYU)
	EconomySystem.take_census(world)
	_expect("집결지에 적이 닿으면 군대를 풀고 닿은 병사가 성을 지킴", army.state == Army.State.DONE and Commandery.soldiers(world, JINRYU) == before
			and world.cities[JINRYU].census.soldiers >= here, "치소 %d명 → %d명, 합계 %d (전 %d)" % [here, world.cities[JINRYU].census.soldiers,
			Commandery.soldiers(world, JINRYU), before])
	# 작은 현을 점령하면 수비대만 남기고 돌아감
	army = _dispatch(world)
	var t := army.target_city
	army.contingents = []
	army.state = Army.State.MARCH
	WarOutcome.capture(world, army, t)
	var city := world.cities[t]
	_expect("작은 현을 점령하면 수비대만 남기고 돌아감", city.realm == world.cities[JINRYU].realm and city.census.soldiers > 0
			and city.census.soldiers < COUNT and army.state != Army.State.MUSTER and army.alive_count() > 0,
			"%s 수비대 %d명, 돌아가는 병사 %d명" % [city.name, city.census.soldiers, army.alive_count()])
