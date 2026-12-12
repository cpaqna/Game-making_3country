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
	var world := World.create_new(190)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(ArmsSystem.new())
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
	var carts0 := jl.carts
	var army := Expedition.dispatch(world, JINLIU, 600, LUOYANG)
	_expect("수레가 진류에서 빠짐", jl.carts == carts0 - army.carts, "%d → %d대" % [carts0, jl.carts])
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


## 수레가 있으면 행군이 두 배 느림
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
	_expect("치중대 동행이 약 두 배 오래 걸림", arrive[1] >= arrive[0] * 2 - 1, "경장 %d일 · 치중대 %d일" % arrive)


## 오래 머무는 군대에게 수송대가 와서 군량을 건네고, 빈 수레로 돌아옴
func _check_convoy() -> void:
	print("[수송대]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var jl := world.cities[JINLIU]
	# 진류군을 내 도시 제남으로 보내지 않고, 길 위에서 오래 머무는 상황 대신: 영천을 미리 우리 땅으로 만들고 그 앞에서 기다리게 함
	var army := Expedition.dispatch(world, JINLIU, 300, LUOYANG, false)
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
	var carts0 := jl.carts
	for d in 40:
		sim.step_day()
		if convoy.state == Army.State.DONE:
			break
	_expect("빈 수레로 돌아와 수송인·수레가 도시로", convoy.state == Army.State.DONE and jl.carts >= carts0 + convoy.carts,
			"진류 수레 %d대" % jl.carts)


## 적군이 길에서 수송대를 만나면 군량을 빼앗고 수레를 불태움
func _check_raid() -> void:
	print("[약탈]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	# 진류 → 낙양 쪽으로 가는 진류군(경장, 굶주림) 뒤로 수송대가 오고, 낙양 동탁군이 마주 옴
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
	# 수송대가 가는 길(진류 → 영천)에 적군을 마주 보냄: 영천에서 출발한 동탁군으로 꾸밈
	world.cities[YINGCHUAN].realm = 0
	var raider := Expedition.dispatch(world, YINGCHUAN, 100, JINLIU, false)
	army.state = Army.State.DONE  # 지켜 줄 본대는 없는 것으로
	var jl_carts := world.cities[JINLIU].carts
	var raided := false
	for d in 12:
		sim.step_day()
		if convoy.state == Army.State.DONE:
			raided = world.war.log.any(func(l: String) -> bool: return l.contains("약탈"))
			break
	_expect("수송대가 약탈당함", raided, world.war.log[0] if not world.war.log.is_empty() else "")
	_expect("빼앗긴 군량은 적군 차지", raider == null or raider.food > raider.daily_food() * 15, "%.0f일분" % (raider.food_days() if raider else 0.0))
	_expect("수레는 불타 돌아오지 않음", world.cities[JINLIU].carts == jl_carts, "%d대" % world.cities[JINLIU].carts)


## 매달 1일 모자란 수레를 군수물자로 만듦
func _check_carts_built() -> void:
	print("[수레 만들기]")
	var pair := _new_world()
	var world: World = pair[0]
	var jl := world.cities[JINLIU]
	jl.carts = 0
	var goods := jl.goods
	Supply.build_carts(world)
	_expect("수레를 만들고 군수물자를 씀", jl.carts > 0 and jl.goods < goods, "%d대, 군수 %d → %d" % [jl.carts, int(goods), int(jl.goods)])
