extends SceneTree
## 태수(Governors)와 문관의 일(Registry: 호구 장부·세금·징병) 점검 도구 (2026-12-23).
## 시작 태수 · 임명 규칙(군주·충성·다른 성에서 부임) · 빈자리(죽음·출정) · 태수 용인술 → 요직·장부율·빼돌림
## · 문관 수·행정·충성 → 장부율 · 장부율 → 세금·징병 · 함락 · AI 임명 · 플레이어는 직접/맡기기 · 태수는 직업 배분에서 안 빠짐
## 실행: godot --headless --path . --script res://tools/governor_check.gd   (전국 지도 seed 190, 약 20초, 실패 시 종료코드 1)

const Role := PopulationStore.Role

var _failed := 0
var world: World
var store: PopulationStore


func _init() -> void:
	world = World.create_new(190, GameConfig.NO_COUNTIES)
	store = world.store
	world.player_realm = world.cities[0].realm  # 조조군 (진류·제남)
	_check_start()
	_check_appoint()
	_check_quality()
	_check_effects()
	_check_capture()
	_check_auto()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 그 성의 태수 아닌 문관 하나 (행정이 가장 높은/낮은)
func _official(city: CityData, best: bool) -> int:
	var pick := -1
	for id in city.census.official_ids:
		if id == city.governor or world.bonds.has(id):
			continue
		if pick < 0 or (store.admin[id] > store.admin[pick]) == best:
			pick = id
	return pick


func _check_start() -> void:
	print("[시작]")
	var ruled := 0
	var owned := 0
	for c in world.cities:
		if c.realm >= 0:
			owned += 1
			if Governors.head(world, c) >= 0:
				ruled += 1
	_expect("주인 있는 성마다 태수나 군주가 다스림", ruled == owned, "%d/%d곳" % [ruled, owned])
	_expect("장부율은 목표에서 시작", is_equal_approx(world.cities[0].registered, world.cities[0].registry.target),
		"진류 %d%%" % roundi(world.cities[0].registered * 100))


func _check_appoint() -> void:
	print("[임명]")
	var home := world.cities[0]
	var far := world.cities[1]
	var ruler := world.realms[home.realm].ruler_id
	_expect("군주는 태수가 못 됨", Governors.appoint(world, far, ruler) != "")
	var id := _official(home, true)
	store.set_loyalty(id, 20)
	_expect("마음을 열지 않은 사람은 못 됨", Governors.appoint(world, far, id) != "")
	store.set_loyalty(id, 80)
	_expect("다른 세력 사람은 못 됨", Governors.appoint(world, world.cities[8], id) != "")
	var pop: int = far.census.population
	_expect("다른 성 문관을 임명", Governors.appoint(world, far, id) == "" and store.city_id[id] == far.id and far.census.population == pop + 1)
	_expect("부임하는 동안은 다스리지 못함", Governors.head(world, far) == -1 and far.governor_from > world.today, "%d일" % (far.governor_from - world.today))
	world.today += far.governor_from
	_expect("부임하면 다스림", Governors.head(world, far) == id)
	_expect("군주가 사는 빈 성은 군주가 직접", home.governor == -1 and Governors.head(world, home) == ruler)
	store.set_army(id, 9999)
	_expect("출정 중이면 자리는 지키되 일은 못 함", Governors.head(world, far) == -1 and far.governor == id)
	store.set_army(id, -1)
	# 문관을 0명으로 줄여도 태수는 남음
	RoleAllocator.set_target(world, far.id, "official", 0.001)
	_expect("문관을 크게 줄여도 태수는 물러나지 않음", store.role[id] == Role.OFFICIAL and far.governor == id, "문관 %d명 남음" % far.census.officials)
	var serial := world.war.report_serial
	LifecycleSystem.die(world, id)
	Governors.check_vacancies(world)
	_expect("태수가 죽으면 자리가 비고 알림", far.governor == -1 and world.war.report_serial == serial + 1)
	world.today = 0


func _check_quality() -> void:
	print("[문관의 질과 수]")
	var city := world.cities[8]  # 완 (문관 많음)
	var gov := city.governor
	var admin := store.admin[gov]
	store.judgment[gov] = 100.0
	Registry.refresh(world, city)
	var wise := city.registry.duplicate()
	store.judgment[gov] = 0.0
	Registry.refresh(world, city)
	var fool := city.registry.duplicate()
	_expect("태수 용인술이 높으면 장부율이 높고 세금이 덜 샘", wise.target > fool.target and wise.graft < fool.graft,
		"용인 100: 장부 %.2f·샘 %.2f / 0: %.2f·%.2f" % [wise.target, wise.graft, fool.target, fool.graft])
	store.judgment[gov] = 50.0
	Registry.refresh(world, city)
	var base: float = city.registry.target
	store.admin[gov] = 0.0
	Registry.refresh(world, city)
	_expect("태수 본인의 행정도 일을 맡음", city.registry.target < base, "%.2f → %.2f" % [base, city.registry.target])
	store.admin[gov] = admin
	var ids: PackedInt32Array = city.census.official_ids
	city.census.official_ids = ids.slice(0, ids.size() / 3)
	Registry.refresh(world, city)
	_expect("문관이 1/3이면 장부율이 크게 낮음", city.registry.target < base - 0.15, "%.2f → %.2f (자리 %d/%d)" % [base, city.registry.target,
		city.registry.filled, city.registry.posts])
	city.census.official_ids = ids
	for id in ids:
		store.set_loyalty(id, GameConfig.CAPTURED_LOYALTY)
	Registry.refresh(world, city)
	_expect("마음을 열지 않은 문관은 일을 덜 함", city.registry.target < base - 0.15, "%.2f → %.2f" % [base, city.registry.target])
	for id in ids:
		store.set_loyalty(id, GameConfig.START_LOYALTY)
	Registry.refresh(world, city)


func _check_effects() -> void:
	print("[장부율 → 세금·징병]")
	var city := world.cities[8]
	city.registered = 1.0
	city.registry.graft = 0.0
	Taxation.daily(city)
	var full: float = city.daily.food_in
	var home: float = city.daily.civil_food
	city.registered = 0.5
	city.registry.graft = 0.2
	Taxation.daily(city)
	_expect("장부율 50%·빼돌림 20% → 세금 40%", is_equal_approx(city.daily.food_in / full, 0.4), "%.0f → %.0f" % [full, city.daily.food_in])
	_expect("빠진 세금 일부는 백성 집에 남음", city.daily.civil_food >= home)
	var before: int = city.census.soldiers
	RoleAllocator.rebalance_city(world, city.id)
	EconomySystem.take_census(world, [city.id])
	_expect("장부율이 낮아도 있던 병사를 돌려보내지 않음", city.census.soldiers >= before * 0.99, "%d → %d명" % [before, city.census.soldiers])
	RoleAllocator.set_target(world, city.id, "soldier", 0.2)
	var workers: int = city.census.adults
	_expect("장부에 오른 만큼만 새로 뽑음 (목표 20% × 50%)", absf(float(city.census.soldiers) / workers - 0.1) < 0.005,
		"성인의 %.1f%%" % (float(city.census.soldiers) / workers * 100))
	_expect("채울 만큼 채웠으면 다시 맞추지 않음", not RoleAllocator.needs_rebalance(world, city))
	city.registered = 0.5
	city.registry.target = 1.0
	Registry.drift(city)
	_expect("장부율은 한 달에 조금씩 오름", is_equal_approx(city.registered, 0.5 + GameConfig.REGISTRY_UP_PER_MONTH))


func _check_capture() -> void:
	print("[함락]")
	var city := world.cities[11]  # 양양 → 조조군
	var before := city.registered
	var old := city.realm
	city.realm = world.cities[0].realm
	Loyalty.on_capture(world, city.id, old, city.realm)
	Governors.vacate(world, city, "")
	EconomySystem.take_census(world, [city.id])
	Registry.on_capture(city)
	_expect("빼앗은 성은 태수가 없고 장부율이 떨어짐", city.governor == -1 and city.registered < before - 0.1, "%.2f → %.2f" % [before, city.registered])


func _check_auto() -> void:
	print("[저절로 임명]")
	var mine := world.cities[11]
	var ai := world.cities[14]  # 영천 (주인 없음) → 동탁군
	ai.realm = world.cities[3].realm
	for id in ai.census.official_ids:
		store.set_loyalty(id, GameConfig.CAPTURED_LOYALTY)
	Governors.monthly(world)
	_expect("AI 는 마땅한 사람이 없는 성에 다른 성 문관을 보냄", ai.governor >= 0 and ai.governor_from > world.today,
		store.names[ai.governor] if ai.governor >= 0 else "")
	_expect("플레이어 성은 비워 둠", mine.governor == -1)
	world.realms[mine.realm].auto_governor = true
	Governors.monthly(world)
	_expect("맡기기를 켜면 채움", mine.governor >= 0)
