extends SceneTree
## 재력 쓰기 점검 (2026-12-24): 구휼(RefugeeRelief)·모병(Recruitment)·AI 의 판단·앞쪽 현부터 재는 보급선
## 실행: godot --headless --path . --script res://tools/wealth_check.gd  (전국의 현 지도 사용. 실패하면 종료코드 1)

const Role := PopulationStore.Role

var _failed := false


func _init() -> void:
	_check_relief()
	var world := World.create_new(7)  # 만드는 데 오래 걸려 아래 점검들이 함께 씀 (값을 안 바꾸는 점검부터)
	_check_supply_line(world)
	_check_stockpile(world)
	_check_pay(world)
	_check_ai(world)
	print("재력 점검: ", "실패" if _failed else "모두 통과")
	quit(1 if _failed else 0)


func _expect(what: String, ok: bool, detail: String = "") -> void:
	print("  [%s] %s %s" % ["통과" if ok else "실패", what, detail])
	_failed = _failed or not ok


func _find(world: World, name: String) -> CityData:
	for c in world.cities:
		if c.name == name:
			return c
	return null


## 그 성 백성 가운데 n 명을 유민으로 만들고 다시 셈
func _make_refugees(world: World, city: CityData, n: int) -> void:
	for id in world.store.people_of(PackedInt32Array([city.id])):
		if n <= 0:
			break
		if world.store.alive[id] == 1 and world.store.role[id] == Role.FARMER and world.store.army_id[id] < 0:
			world.store.set_role(id, Role.REFUGEE, world.today)
			n -= 1
	EconomySystem.take_census(world, PackedInt32Array([city.id]))


func _check_relief() -> void:
	print("[구휼]")
	var world := World.create_new(5)
	var home := world.cities[Realms.cities_of(world, world.player_realm)[0]]
	home.food = Taxation.lord_spending(home) * 1000.0
	RefugeeRelief.refresh(world)
	_expect("켜지 않으면 소문이 없음", world.relief_call.is_empty())
	home.policy["relief"] = true
	_expect("켜고 비축이 넉넉하면 구휼함", RefugeeRelief.is_active(home))
	RefugeeRelief.refresh(world)
	var days: PackedFloat32Array = world.relief_call.days
	var far := -1    # 한 달에 다 못 오는 곳
	var other := -1  # 다른 세력의 성
	for c in world.cities:
		if days[c.id] > GameConfig.RELIEF_WALK_DAYS + 5 and far < 0:
			far = c.id
		if days[c.id] > 0 and days[c.id] < GameConfig.RELIEF_CALL_DAYS and c.realm != home.realm:
			other = c.id
	_expect("소문이 다른 세력 땅까지 퍼짐", other >= 0 and RefugeeRelief.pull(world, other) > 0.0)
	_expect("일수가 길 찾기와 같음", absf(days[far] - Realms.route_days(world, far, home.id)) < 0.05, "%.1f일" % days[far])
	var stop := RefugeeRelief.walk_to(world, far)
	_expect("먼 곳에서는 한 달에 중간까지만 옴", stop >= 0 and stop != home.id and days[stop] < days[far], "남은 길 %d일" % days[stop])
	_make_refugees(world, home, 60)
	var lord := home.food
	var civil := home.civil_food
	RefugeeRelief.feed(home)
	RefugeeRelief.give_seed(home)
	_expect("군주 곡식이 줄어든 만큼 백성 곡식이 늚", home.food < lord and absf((lord - home.food) - (home.civil_food - civil)) < 0.5,
			"%d" % int(lord - home.food))
	home.food = Taxation.lord_spending(home) * 10.0
	_expect("비축이 모자라면 저절로 쉼", not RefugeeRelief.is_active(home))
	# 이웃의 유민이 실제로 모여드는지: 구휼을 켠 세계와 끈 세계를 견줌
	var got := {}
	for on in [false, true]:
		var w := World.create_new(5)
		var h := w.cities[home.id]
		h.policy["relief"] = on
		h.food = Taxation.lord_spending(h) * 2000.0
		for nb in h.neighbors:
			_make_refugees(w, w.cities[nb], 40)
		var sim := MigrationSystem.new()
		var came := 0
		for month in 4:
			w.today += GameConfig.DAYS_PER_MONTH
			sim.on_month_start(w)
			var all := PackedInt32Array(h.neighbors)
			all.append(h.id)
			sim.on_city_month(w, all)
			came = int(h.this_year.arrived)
		got[on] = came
	_expect("구휼하면 유민이 더 많이 찾아옴", got[true] > got[false] + 10, "끔 %d명, 켬 %d명" % [got[false], got[true]])


func _check_pay(world: World) -> void:
	print("[모병]")
	var home := world.cities[Commandery.bases_of(world, world.player_realm)[0]]
	var base_cost := Taxation.lord_spending(home)
	home.registered = 0.6
	var plain := Recruitment.draft_share(home)
	Recruitment.set_pay(world, home.id, 9.0)
	var same := true
	for c in Commandery.group(world, home.id):
		same = same and world.cities[c].soldier_pay == GameConfig.SOLDIER_PAY_MAX
	_expect("한 군의 현들이 같은 배수, 최대를 넘지 않음", same)
	var extra := int(home.census.soldiers) * GameConfig.SOLDIER_PAY_FOOD_PER_DAY * (GameConfig.SOLDIER_PAY_MAX - 1.0)
	_expect("녹봉만큼 비축이 더 나감", absf(Taxation.lord_spending(home) - base_cost - extra) < 0.01, "하루 +%.1f" % extra)
	_expect("장부 밖 백성도 지원함", Recruitment.draft_share(home) > plain and Recruitment.draft_share(home) <= 1.0,
			"%.2f → %.2f" % [plain, Recruitment.draft_share(home)])
	_expect("떨어진 사기가 더 빨리 돌아옴", Recruitment.morale_recovery(home) > GameConfig.FED_MORALE_RECOVERY)
	_make_refugees(world, home, 200)
	home.role_targets["soldier"] = 0.2
	var before := int(home.census.soldiers)
	var n := Recruitment.enlist(world, home)
	var counted := home.census.duplicate()
	EconomySystem.take_census(world, PackedInt32Array([home.id]))
	_expect("유민 남자가 병사로 지원함", n > 0 and int(home.census.soldiers) == before + n, "%d명" % n)
	_expect("바로 고친 숫자가 인구 조사와 같음", int(counted.soldiers) == int(home.census.soldiers))
	Recruitment.set_pay(world, home.id, 1.0)
	_expect("보통 녹봉이면 지원하지 않음", Recruitment.enlist(world, home) == 0)


func _check_ai(world: World) -> void:
	print("[AI 군주]")
	var realm: RealmData = null
	for r in world.realms:
		if r.id != world.player_realm and Realms.cities_of(world, r.id).size() > 3:
			realm = r
			break
	var base := world.cities[Commandery.bases_of(world, realm.id)[0]]
	var list := Commandery.group(world, base.id)
	var result := {}
	for days in [100.0, 3000.0]:
		for c in list:
			world.cities[c].food = Taxation.lord_spending(world.cities[c], 1.0) * days
		for c in list:
			AiDomestic.plan_roles(world, realm, world.cities[c])
		result[days] = [base.soldier_pay, base.role_targets.soldier]
	_expect("가난하면 보통 녹봉", result[100.0][0] == 1.0)
	_expect("넉넉하면 녹봉을 최대로, 병사도 더", result[3000.0][0] == GameConfig.SOLDIER_PAY_MAX and result[3000.0][1] > result[100.0][1],
			"병사 %.3f → %.3f" % [result[100.0][1], result[3000.0][1]])
	var relief := 0
	for c in list:
		relief += 1 if PopulationPolicy.is_on(world.cities[c], "relief") else 0
	_expect("넉넉하고 자리가 있으면 구휼도 함", relief > 0, "%d/%d곳" % [relief, list.size()])


func _check_stockpile(world: World) -> void:
	print("[군량 모으기]")
	var realm := _find(world, "성도").realm
	var bases := Commandery.bases_of(world, realm)
	var front := bases[1]
	for c in Realms.cities_of(world, realm):
		world.cities[c].food = Taxation.lord_spending(world.cities[c]) * (400.0 if not Commandery.group(world, front).has(c) else 100.0)
	_expect("켜지 않으면 안 보냄", FoodRelief._relieve(world).is_empty())
	for c in Commandery.group(world, front):
		world.cities[c].policy["stockpile"] = true
	var before := 0.0
	for c in world.cities:
		before += c.food
	var sent := FoodRelief._relieve(world)
	var after := 0.0
	for c in world.cities:
		after += c.food
	var load := 0.0
	for a in world.war.armies:
		load += a.food + a.cargo
	_expect("다른 군에서 수송대가 떠남", not sent.is_empty() and sent.all(func(t: Dictionary) -> bool:
		return t.to == front and not Commandery.group(world, front).has(t.from)), "%d대열" % sent.size())
	_expect("곡식이 생기거나 사라지지 않음", absf(before - after - load) < before * 0.0001)


func _check_supply_line(world: World) -> void:
	print("[촉의 보급선]")
	var chengdu := _find(world, "성도")
	var nanzheng := _find(world, "남정")
	var direct := Realms.route_days(world, chengdu.id, nanzheng.id)
	_expect("성도에서 검각·금우도로 한중에 닿음", direct > 0 and direct < 40, "%d일" % direct)
	var chencang := _find(world, "진창")
	_expect("한중에서 관중으로 넘어감", Realms.route_days(world, nanzheng.id, chencang.id) < 30,
			"%.1f일" % Realms.route_days(world, nanzheng.id, chencang.id))
	var fed := {}
	for b in Commandery.bases_of(world, chengdu.realm):
		fed[world.cities[b].name] = int(Supply.flow_soldiers(world, b, nanzheng.id))
	_expect("촉의 군 하나는 한중까지 보급할 수 있음", fed.values().max() > 0, str(fed))
