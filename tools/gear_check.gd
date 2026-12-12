extends SceneTree
## 군수품(병장기 한 벌, 쓰면 닳는 소모품)을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/gear_check.gd   (실패 시 종료코드 1)

var failures := 0


func _init() -> void:
	_check_start()
	_check_resupply()
	_check_march_wear()
	_check_battle_effect()
	_check_capture()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _world() -> World:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	return world


## 시작: 병사가 군수품을 갖추고, 닳는 날은 고르게 흩어져 있음
func _check_start() -> void:
	var world := _world()
	var c := world.cities[0]
	_expect("시작 때 병사가 군수품을 갖춤", c.census.soldiers_geared == c.census.soldiers, CityReport.gear_text(c))
	var first_month := 0
	for id in world.store.size():
		if world.store.alive[id] == 1 and world.store.role[id] == PopulationStore.Role.SOLDIER \
				and world.store.gear_until[id] < GameConfig.DAYS_PER_MONTH:
			first_month += 1
	var soldiers := 0
	for city in world.cities:
		soldiers += city.census.soldiers
	_expect("한꺼번에 닳지 않음 (첫 달에 닳는 병사는 약 1/12)", first_month < soldiers / 6, "%d / %d명" % [first_month, soldiers])


## 닳은 군수품은 매달 군수물자로 새로 갖춤. 보급을 끄거나 군수물자가 없으면 못 갖춤
func _check_resupply() -> void:
	var world := _world()
	var c := world.cities[0]
	var worn := _soldiers_of(world, 0, 50)
	for id in worn:
		world.store.set_gear(id, -1)
	var goods := c.goods
	Gear.monthly(world)
	var ok := true
	for id in worn:
		if not Gear.has_gear(world.store, id, world.today):
			ok = false
	_expect("닳은 병사에게 새 군수품", ok and c.goods < goods and c.last_gear_made >= worn.size(),
		"%d벌, 군수 %d → %d" % [c.last_gear_made, int(goods), int(c.goods)])
	for id in worn:
		world.store.set_gear(id, -1)
	c.make_arms = false
	Gear.monthly(world)
	_expect("보급을 끄면 안 갖춤", not Gear.has_gear(world.store, worn[0], world.today) and c.gear_short >= worn.size(), "모자람 %d명" % c.gear_short)
	c.make_arms = true
	c.goods = 0.0
	Gear.monthly(world)
	_expect("군수물자가 없으면 못 갖춤", not Gear.has_gear(world.store, worn[0], world.today) and c.last_gear_made == 0)


## 출정 중에는 더 빨리 닳음
func _check_march_wear() -> void:
	var world := World.create_new(190)  # 출정은 전국 지도(세력이 있는 도시)에서
	EconomySystem.take_census(world)
	var army := Expedition.dispatch(world, 0, 100, 3, false)
	_expect("출정", army != null, Expedition.problem(world, 0, 100, 3))
	if army == null:
		return
	var ids := army.member_ids()
	var home_id := _soldiers_of(world, 0, 1)[0]
	var before: int = world.store.gear_until[ids[0]]
	var home_before: int = world.store.gear_until[home_id]
	Gear.monthly(world)
	var lost: int = before - world.store.gear_until[ids[0]]
	_expect("출정 중인 군수품이 더 닳음", lost == int(GameConfig.DAYS_PER_MONTH * (GameConfig.GEAR_MARCH_WEAR - 1.0)),
		"%d일 더 닳음" % lost)
	_expect("주둔 중인 병사는 그대로", world.store.gear_until[home_id] >= home_before)


## 같은 병사라도 군수품이 없으면 크게 불리
func _check_battle_effect() -> void:
	var ratios := []
	for bare in [false, true]:
		var world := _world()
		if bare:
			for id in world.store.size():
				if world.store.city_id[id] == 1:
					world.store.set_gear(id, -1)
		var b := Battle.create_field(world, 0, 1000, 1, 1000)
		b.run_to_end()
		ratios.append(float(b.killed[1]) / maxi(b.killed[0], 1))
		print("   ", "제남 맨몸 " if bare else "모두 갖춤 ", b.summary())
	_expect("맨몸이면 교환비가 크게 나빠짐", ratios[1] > ratios[0] * 1.5, "제남 전사 ÷ 진류 전사 %.2f → %.2f" % ratios)


## 포로가 되면 군수품을 빼앗김
func _check_capture() -> void:
	var world := _world()
	var b := Battle.create_field(world, 0, 1000, 1, 300)
	var losers := PackedInt32Array()
	for u in b.units:
		if u.side == 1:
			losers.append_array(u.members)
	b.run_to_end()
	var captured := 0
	var stripped := true
	for id in losers:
		if world.store.alive[id] == 1 and world.store.role[id] == PopulationStore.Role.FARMER and world.store.city_id[id] == 0:
			captured += 1
			if world.store.gear_until[id] >= 0:
				stripped = false
	_expect("포로는 군수품을 빼앗김", captured > 0 and stripped, "포로 %d명" % captured)


func _soldiers_of(world: World, city_id: int, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for id in world.store.size():
		if out.size() >= n:
			break
		if world.store.alive[id] == 1 and world.store.city_id[id] == city_id and world.store.army_id[id] < 0 \
				and world.store.role[id] == PopulationStore.Role.SOLDIER:
			out.append(id)
	return out


func _expect(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
