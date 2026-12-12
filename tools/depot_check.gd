extends SceneTree
## 보급 2부(Phase 4-⑤) 점검 도구: 영채 세우기·군량 꺼내기·영채로 가는 수송대·수비대 야전·빼앗김·둔전·배 수송·현지 조달·시야
## 실행: godot --headless --path . --script res://tools/depot_check.gd   (약 1분, 실패 시 종료코드 1)

const JINLIU := 0
const LUOYANG := 3
const HAPI := 13
const YINGCHUAN := 14

var _failed := 0


func _init() -> void:
	_check_build_and_draw()
	_check_depot_convoy()
	_check_attack()
	_check_duntian()
	_check_boats()
	_check_forage()
	_check_vision()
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
	sim.add_system(GearSystem.new())
	sim.add_system(MigrationSystem.new())
	sim.add_system(ConstructionSystem.new())
	sim.add_system(WarSystem.new())
	return [world, sim]


## 길 위에서 영채를 세우고, 본대는 가벼워지고, 가까운 군대가 군량을 꺼내 감
func _check_build_and_draw() -> void:
	print("[영채 세우기]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := Expedition.dispatch(world, JINLIU, 800, LUOYANG)
	sim.step_days(3)
	var units0 := army.units.size()
	var food0 := army.food
	var carts_home := world.cities[JINLIU].carts
	var problem := Depots.build(world, army)
	_expect("영채를 세움", problem == "" and world.war.depots.size() == 1, problem)
	if world.war.depots.is_empty():
		return
	var depot := world.war.depots[0]
	var guard := depot.guard(world)
	_expect("수비대를 남김 (백인단 약 20%)", guard != null and guard.units.size() >= 1 and army.units.size() == units0 - guard.units.size(),
			"수비대 %d명" % (guard.alive_count() if guard else 0))
	_expect("남는 군량은 창고로", depot.food > 0.0 and absf(depot.food + army.food + guard.food - food0) < 1.0, "창고 %d" % int(depot.food))
	_expect("치중대는 고향으로 → 본대가 빨라짐", army.carts == 0 and army.speed_factor() == 1.0 and world.cities[JINLIU].carts > carts_home)
	army.food = 0.0
	sim.step_day()
	_expect("가까운 군대가 영채에서 군량을 꺼내 감", army.food > army.daily_food() * 5, "%d일분" % int(army.food_days()))


## 영채 군량이 줄면 뒤쪽 도시가 영채로 수송대를 보내 채움
func _check_depot_convoy() -> void:
	print("[영채 수송대]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := Expedition.dispatch(world, JINLIU, 800, LUOYANG)
	sim.step_days(3)
	Depots.build(world, army)
	var depot := world.war.depots[0]
	depot.food = 10.0
	army.state = Army.State.DONE  # 본대는 떠난 것으로 (수비대만 남음)
	var sent := false
	var filled := false
	for d in 30:
		sim.step_day()
		for a in world.war.armies:
			if a.is_convoy() and a.supply_depot == depot.id:
				sent = true
		if depot.food > 1000.0:
			filled = true
			break
	_expect("영채로 수송대 출발", sent)
	_expect("수송대가 영채를 채움", filled, "창고 %d · %s" % [int(depot.food), world.war.log[0] if not world.war.log.is_empty() else ""])


## 적군이 영채에 닿으면: 수비대가 있으면 야전, 없으면 빼앗김
func _check_attack() -> void:
	print("[영채 공격]")
	for guarded in [true, false]:
		var pair := _new_world()
		var world: World = pair[0]
		var sim: Simulation = pair[1]
		var army := Expedition.dispatch(world, JINLIU, 800, LUOYANG)
		sim.step_days(3)
		Depots.build(world, army)
		var depot := world.war.depots[0]
		army.state = Army.State.DONE
		if not guarded:
			depot.guard(world).state = Army.State.DONE
		var enemy := Expedition.dispatch(world, LUOYANG, 600, JINLIU, false, Army.RaidPolicy.HAUL)
		var food0 := enemy.food
		var fought := false
		for d in 8:
			sim.step_day()
			for wb in world.war.battles:
				if wb.kind == WarBattle.Kind.FIELD:
					fought = true
			if fought or not world.war.depots.has(depot):
				break
		if guarded:
			_expect("수비대가 있으면 그 자리에서 야전", fought)
		else:
			_expect("수비대가 없으면 영채를 빼앗김", not world.war.depots.has(depot) and enemy.food > food0,
					world.war.log[0] if not world.war.log.is_empty() else "")


## 둔전: 세운 지 90일이 지나면 수비병이 농사지어 군량이 늘어남
func _check_duntian() -> void:
	print("[둔전]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := Expedition.dispatch(world, JINLIU, 800, LUOYANG)
	sim.step_days(3)
	Depots.build(world, army)
	var depot := world.war.depots[0]
	army.state = Army.State.DONE
	depot.built_day -= GameConfig.DUNTIAN_START_DAYS
	var guard := depot.guard(world)
	guard.food = guard.daily_food() * 20
	depot.food = 100.0
	sim.step_day()
	_expect("둔전으로 군량이 늘어남", depot.food > 100.0, "창고 %d (수비대 %d명)" % [int(depot.food), guard.alive_count()])


## 물길로만 이어진 곳은 배로 나름 (진류 → 하비: 변수·사수)
func _check_boats() -> void:
	print("[물길 수송]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	world.cities[HAPI].realm = 0  # 하비를 적 땅으로
	var army := Expedition.dispatch(world, JINLIU, 300, HAPI, false)
	sim.step_days(2)
	army.food = 0.0
	sim.step_day()
	var convoy: Army = null
	for a in world.war.armies:
		if a.is_convoy():
			convoy = a
	_expect("배 수송대가 출발", convoy != null and convoy.boats > 0 and convoy.carts == 0,
			"%s" % (world.war.log[0] if not world.war.log.is_empty() else ""))
	_expect("배는 수레보다 빠름", convoy != null and convoy.speed_factor() > GameConfig.CART_SPEED_FACTOR)


## 현지 조달: 적 도시 앞에서 기다리는 군대가 들판에서 거둠
func _check_forage() -> void:
	print("[현지 조달]")
	var pair := _new_world()
	var world: World = pair[0]
	var army := Expedition.dispatch(world, JINLIU, 600, YINGCHUAN, false)
	army.leg = army.path.size() - 1
	army.progress = 0.0
	army.state = Army.State.WAIT
	var city := world.cities[YINGCHUAN]
	var food0 := army.food
	var city_food0 := city.food
	var sec0 := city.security
	Depots.forage(world, army)
	_expect("군대가 거두고 도시 식량·치안이 줄어듦", army.food > food0 and city.food < city_food0 and city.security < sec0,
			"거둔 양 %d" % int(army.food - food0))


## 시야: 내 도시·군대 둘레만 보이고, 멀리 있는 적은 안 보임
func _check_vision() -> void:
	print("[시야]")
	var pair := _new_world()
	var world: World = pair[0]
	var me := world.player_realm
	_expect("내 도시 성루 거리는 보임", Vision.sees(world, me, world.cities[JINLIU].world_pos + Vector2(GameConfig.VISION_CITY - 1.0, 0)))
	_expect("성 밖 들판은 안 보임 (Phase 4-⑥)", not Vision.sees(world, me, world.cities[JINLIU].world_pos + Vector2(20, 0)))
	_expect("멀리 성도 곁은 안 보임", not Vision.sees(world, me, world.cities[12].world_pos + Vector2(10, 0)))
	var enemy := Expedition.dispatch(world, 12, 300, 4, false)  # 성도 → 장안 (멀리)
	_expect("멀리 있는 적군은 안 보임", enemy != null and not Vision.sees_army(world, me, enemy))
	var mine := Expedition.dispatch(world, JINLIU, 100, LUOYANG, false)
	_expect("내 군대는 언제나 보임", Vision.sees_army(world, me, mine))
