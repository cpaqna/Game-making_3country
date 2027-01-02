extends SceneTree
## 보급(Phase 4-⑤ 1부) 점검 도구: 치중대·수레 속도·수송대 보급·약탈·너무 먼 보급선·수레 만들기
## 실행: godot --headless --path . --script res://tools/supply_check.gd   (약 1분, 실패 시 종료코드 1)

const JINLIU := 0
const JINAN := 1
const LUOYANG := 3
const YINGCHUAN := 14

var _failed := 0


func _init() -> void:
	_check_train()
	_check_speed()
	_check_convoy()
	_check_raid()
	_check_carts_built()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _new_world() -> Array:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	sim.add_system(ConstructionSystem.new())
	sim.add_system(WarSystem.new())
	return [world, sim]


## 치중대: 수레 수(병사 1,000명 → 약 140대), 수송인은 실제 사람이고 도시에서 빠짐
func _check_train() -> void:
	print("[치중대]")
	var n := Supply.carts_needed(1000)
	_expect("병사 1,000명의 수레 약 140대", n >= 130 and n <= 150, "%d대 · 수송인 %d명 (%.1f:1)" % [n, n * 2, 1000.0 / (n * 2)])
	var pair := _new_world()
	var world: World = pair[0]
	var jl := world.cities[JINLIU]
	var limit0 := Supply.porter_carts(jl)
	var army := Expedition.dispatch(world, JINLIU, 600, LUOYANG)
	_expect("짐꾼을 뽑은 만큼 진류에서 더 꾸릴 수 있는 수레가 줄어듦", army.carts > 0 and Supply.porter_carts(jl) == limit0 - army.carts,
			"%d → %d대" % [limit0, Supply.porter_carts(jl)])
	var ok := army.crew.size() == army.carts * GameConfig.CART_CREW
	for pid in army.crew:
		ok = ok and world.store.army_id[pid] == army.id and world.store.gender[pid] == PopulationStore.Gender.MALE
	_expect("수송인 = 수레 × 2, 군대 번호가 적힘", ok, "%d명" % army.crew.size())
	EconomySystem.take_census(world)
	var in_city := 0
	for id in world.store.size():
		if world.store.alive[id] == 1 and world.store.city_id[id] == JINLIU and world.store.army_id[id] < 0:
			in_city += 1
	_expect("인구 조사에서 병사·수송인이 빠짐", jl.census.population == in_city, "%d명" % in_city)
	_expect("군량 = 병사 휴대 10일 + 수레", army.food_days() > 20.0, "%.0f일분" % army.food_days())


## 수레가 있으면 수레 속도로 느려짐
func _check_speed() -> void:
	print("[수레 속도]")
	var arrive := []
	for with_train in [false, true]:
		var pair := _new_world()
		var world: World = pair[0]
		var sim: Simulation = pair[1]
		var army := Expedition.dispatch(world, JINLIU, 300, JINAN, with_train)
		var days := 0
		while army.state == Army.State.MARCH and days < 40:
			sim.step_day()
			days += 1
		arrive.append(days)
	_expect("치중대가 있으면 수레 속도(보병 19km, 수레 12.5km)로 늦어짐", arrive[1] >= arrive[0] * 1.3, "경장 %d일 · 치중대 %d일" % arrive)


## 오래 머무는 군대에게 수송대가 와서 군량을 건네고, 빈 수레로 돌아옴
func _check_convoy() -> void:
	print("[수송대]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var jl := world.cities[JINLIU]
	# 낙양으로 가는 길 위에 진을 치고 머물게 함 (공성전 결과와 상관없이 수송대가 찾아오는지만 봄)
	var army := Expedition.dispatch(world, JINLIU, 300, LUOYANG, false)
	army.state = Army.State.CAMP
	army.progress = 0.5
	army.prev_road_t = army.road_t()
	army.food = army.daily_food() * 3  # 군량이 거의 바닥
	sim.step_day()
	var convoy: Army = null
	for a in world.war.armies:
		if a.is_convoy():
			convoy = a
	_expect("군량이 떨어져 가면 수송대 출발", convoy != null and convoy.supply_for == army.id)
	if convoy == null:
		return
	print("    %s" % world.war.log[0])
	var cargo := convoy.cargo
	var food_before := army.food
	var delivered := false
	for d in 30:
		sim.step_day()
		if army.food > food_before + cargo * 0.5:
			delivered = true
			break
		food_before = army.food
	_expect("수송대가 군대를 따라잡아 군량 전달", delivered, "%s" % world.war.log[0])
	var crew := convoy.crew.duplicate()
	for d in 40:
		sim.step_day()
		if convoy.state == Army.State.DONE:
			break
	var home := true
	for pid in crew:
		home = home and (world.store.alive[pid] == 0 or (world.store.army_id[pid] < 0 and world.store.city_id[pid] == JINLIU))
	_expect("빈 수레로 돌아와 수송인이 도시로", convoy.state == Army.State.DONE and home, "수송인 %d명" % crew.size())


## 적군이 길에서 수송대를 만나면 덮침: 세 가지 방식 (수레째 / 일부만 / 모두 불태움)
func _check_raid() -> void:
	print("[약탈]")
	for policy in [Army.RaidPolicy.HAUL, Army.RaidPolicy.SKIM, Army.RaidPolicy.BURN]:
		_raid_once(policy)
	# 재탈환: 수레째 끌고 가던 군대가 원래 주인 군대에게 지면 수레·군량을 되찾김
	var loser := Army.new()
	loser.hauled_carts = 10
	loser.hauled_food = 2000.0
	loser.food = 2500.0
	loser.hauled_from = 3
	loser.label = "약탈군"
	var winner := Army.new()
	winner.realm = 3
	winner.label = "추격군"
	var pair := _new_world()
	Supply.recapture(pair[0], loser, winner)
	_expect("재탈환: 수레·군량을 되찾음", winner.hauled_carts == 10 and winner.food == 2000.0 and loser.hauled_carts == 0,
			"수레 %d대 · 군량 %d" % [winner.hauled_carts, int(winner.food)])


func _raid_once(policy: int) -> void:
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	# 진류 → 영천으로 가는 굶주린 진류군 뒤로 수송대가 오고, 영천(동탁군으로 꾸밈)에서 적군이 마주 옴
	var army := Expedition.dispatch(world, JINLIU, 200, YINGCHUAN, false)
	army.food = 0.0
	sim.step_day()
	var convoy: Army = null
	for a in world.war.armies:
		if a.is_convoy():
			convoy = a
	if convoy == null:
		_expect("수송대 출발", false)
		return
	world.cities[YINGCHUAN].realm = 0
	var raider := Expedition.dispatch(world, YINGCHUAN, 100, JINLIU, false, policy)
	army.state = Army.State.DONE  # 지켜 줄 본대는 없는 것으로
	var food0 := raider.food
	var carts := convoy.carts
	var raided := false
	for d in 12:
		sim.step_day()
		if convoy.state == Army.State.DONE:
			raided = world.war.log.any(func(l: String) -> bool: return l.contains("약탈"))
			break
	var name: String = Army.RAID_POLICY_NAMES[policy]
	_expect("[%s] 수송대가 약탈당함" % name, raided, world.war.log[0] if not world.war.log.is_empty() else "")
	var gain := raider.food - food0 + raider.daily_food() * 2  # 그사이 먹은 양을 대략 더함
	match policy:
		Army.RaidPolicy.HAUL:
			_expect("[%s] 수레를 끌고 가서 느려짐" % name, raider.hauled_carts == carts and raider.speed_factor() < 1.0,
					"수레 %d대 · 군량 %d일분" % [raider.hauled_carts, int(raider.food_days())])
		Army.RaidPolicy.SKIM:
			_expect("[%s] 병사가 질 수 있는 만큼만" % name, gain > 0.0 and gain <= Supply.carry_capacity(raider) + 1.0 \
					and raider.speed_factor() == 1.0, "얻은 군량 약 %d" % int(gain))
		_:
			_expect("[%s] 아무것도 갖지 않음" % name, raider.food <= food0 and raider.hauled_carts == 0)


## 짐꾼 한도 (2026-12-22: 수레 재고 없음): 백성 × PORTER_MAX_SHARE 명까지, 다 나가면 더 못 꾸림
func _check_carts_built() -> void:
	print("[짐꾼 한도]")
	var pair := _new_world()
	var world: World = pair[0]
	var jl := world.cities[JINLIU]
	var limit := Supply.porter_carts(jl)
	_expect("수레 한도 = 백성 × 짐꾼 몫 ÷ 수레당 수송인", limit == int(jl.census.farmers * GameConfig.PORTER_MAX_SHARE) / GameConfig.CART_CREW,
			"백성 %d → 수레 %d대" % [jl.census.farmers, limit])
	var convoy := Army.new()
	convoy.id = world.war.next_army_id
	world.war.next_army_id += 1
	var n := Supply.attach_train(world, convoy, JINLIU, limit * 2)
	_expect("한도까지만 꾸림", n <= limit and n > 0 and Supply.porter_carts(jl) <= 1, "%d대 꾸림, 남은 한도 %d" % [n, Supply.porter_carts(jl)])
