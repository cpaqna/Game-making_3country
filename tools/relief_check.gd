extends SceneTree
## 포위전 2단계(2026-12-19: 구원군·출격·군량 거리) 점검 도구.
## 먼 길 치중대·AI 출정 한도·수송대 미리 주문·구원군 야전(이김/짐)·출격과 귀환·AI 출격·AI 구원군·군대 번호 정리
## 실행: godot --headless --path . --script res://tools/relief_check.gd   (약 1분, 실패 시 종료코드 1)
##
## 전국 지도(seed 190): 진류(0, 플레이어) → 영천(14) 포위. 영천은 원래 공백지라 시험에서는 낙양(3)의 세력 땅으로 바꿔
## 낙양이 구원군을 보내게 함.

const JINLIU := 0
const LUOYANG := 3
const SHOUCHUN := 9
const CHANGSHA := 10
const YINGCHUAN := 14

var _failed := 0


func _init() -> void:
	_check_long_march()
	_check_convoy_lead()
	_check_relief_wins()
	_check_besieger_wins()
	_check_sally()
	_check_small_sally()
	_check_ai_sally()
	_check_ai_relief()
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
	world.cities[YINGCHUAN].realm = world.cities[LUOYANG].realm  # 영천을 낙양 세력 땅으로
	return [world, sim]


## 진류 병사 count 명으로 영천을 포위할 때까지 진행
func _blockade(world: World, sim: Simulation, count: int) -> Army:
	var army := Expedition.dispatch(world, JINLIU, count, YINGCHUAN)
	for d in 30:
		sim.step_day()
		if army.state != Army.State.MARCH:
			break
	return army


## 전투가 모두 끝날 때까지 (최대 days 일)
func _finish_battles(world: World, sim: Simulation, days: int = 10) -> void:
	for d in days:
		if world.war.battles.is_empty():
			return
		sim.step_day()


func _stale_army_members(world: World) -> int:
	var live := {}
	for a in world.war.armies:
		live[a.id] = true
	var bad := 0
	for id in world.store.size():
		var a := world.store.army_id[id]
		if a >= 0 and world.store.alive[id] == 1 and not live.has(a):
			bad += 1
	return bad


func _log_has(world: World, word: String) -> bool:
	for line in world.war.log:
		if str(line).contains(word):
			return true
	return false


## 먼 길이면 치중대가 더 싣고 가고, AI 는 수송대가 닿지 못할 곳에 출정하지 않음
func _check_long_march() -> void:
	print("[먼 길 치중대·AI 출정 한도]")
	var pair := _new_world()
	var world: World = pair[0]
	var near := Realms.find_path(world, JINLIU, YINGCHUAN)
	var far := Realms.find_path(world, JINLIU, 4)  # 진류 → 장안
	var dn := Supply.train_days_for(near, world)
	var df := Supply.train_days_for(far, world)
	_expect("가까운 길은 기본 수레 일수", dn == GameConfig.TRAIN_DAYS, "%d일" % dn)
	_expect("먼 길은 도착할 때까지 먹을 만큼 더 실음", df > dn and Supply.carts_needed(500, df) > Supply.carts_needed(500, dn),
			"%d일 · 병사 500명 수레 %d대 (가까운 길 %d대)" % [df, Supply.carts_needed(500, df), Supply.carts_needed(500, dn)])
	var army := Expedition.dispatch(world, JINLIU, 500, 4)
	var march := Realms.path_days(world, far) / GameConfig.CART_SPEED_FACTOR
	_expect("장안 원정군의 군량이 걷는 날보다 넉넉", army.food_days() >= march, "군량 %d일분, 걷는 날 %d일" % [int(army.food_days()), int(march)])
	_expect("AI: 수송대가 닿지 못할 먼 곳(수춘→장사)에는 출정 안 함", Supply.reach_count(world, SHOUCHUN, CHANGSHA, 500) == 0)
	_expect("AI: 가까운 곳(진류→영천)은 출정 가능", Supply.reach_count(world, JINLIU, YINGCHUAN, 500) == 500)
	world.cities[JINLIU].census.farmers = int(10 * GameConfig.CART_CREW / GameConfig.PORTER_MAX_SHARE)  # 짐꾼이 수레 10대 몫뿐
	world.cities[JINLIU].census.porters_out = 0
	var capped := Supply.reach_count(world, JINLIU, YINGCHUAN, 500)
	_expect("AI: 짐꾼이 모자라면 꾸릴 수 있는 만큼만", capped > 0 and capped < 500, "수레 10대 → %d명" % capped)


## 수송대가 닿는 날만큼 미리 주문
func _check_convoy_lead() -> void:
	print("[수송대 미리 주문]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := _blockade(world, sim, 600)
	var lead := Convoys.lead_days(world, army)
	army.food = army.daily_food() * (GameConfig.SUPPLY_REORDER_DAYS + lead - 2.0)
	Convoys.order_convoys(world)
	var sent := false
	for a in world.war.armies:
		sent = sent or (a.is_convoy() and a.supply_for == army.id)
	_expect("군량이 (%d일 + 수레로 닿는 %d일)보다 적으면 수송대 출발" % [GameConfig.SUPPLY_REORDER_DAYS, int(lead)], sent and lead > 0.0,
			"남은 군량 %d일분" % int(army.food_days()))


## 구원군이 포위군을 깨뜨림
func _check_relief_wins() -> void:
	print("[구원군이 이김] 진류 300명 포위 ← 낙양 구원군")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var besieger := _blockade(world, sim, 300)
	_expect("포위 시작", besieger.state == Army.State.BLOCKADE)
	var relief := Expedition.dispatch(world, LUOYANG, 700, YINGCHUAN)
	_expect("구원군 출발 → 성안에 희망", relief != null and Blockades.relief_coming(world, YINGCHUAN))
	var fought := false
	for d in 40:
		sim.step_day()
		fought = fought or _log_has(world, "구원군 도착")
		if world.war.blockade_at(YINGCHUAN) == null and world.war.battles.is_empty():
			break
	_expect("구원군이 성 앞에서 포위군과 야전", fought)
	_expect("포위가 풀림", world.war.blockade_at(YINGCHUAN) == null)
	_expect("진 포위군은 물러남", besieger.mission == Army.Mission.RETURN or besieger.state == Army.State.DONE,
			Army.MISSION_NAMES[besieger.mission])
	_expect("영천은 그대로 낙양 세력", world.cities[YINGCHUAN].realm == world.cities[LUOYANG].realm)
	for d in 3:
		sim.step_day()
	_expect("이긴 구원군은 성에 들어감", relief.state == Army.State.DONE, Army.STATE_NAMES[relief.state])
	_expect("군대 번호가 남은 사람 없음", _stale_army_members(world) == 0)


## 포위군이 구원군을 물리치고 다시 성을 둘러쌈
func _check_besieger_wins() -> void:
	print("[포위군이 이김] 진류 800명 포위 ← 낙양 100명")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var besieger := _blockade(world, sim, 800)
	var b := world.war.blockade_at(YINGCHUAN)
	var start := b.start_day
	var relief := Expedition.dispatch(world, LUOYANG, 100, YINGCHUAN)
	var fought := false
	for d in 30:
		sim.step_day()
		fought = fought or _log_has(world, "구원군 도착")
		if fought and world.war.battles.is_empty():
			break
	_expect("야전이 벌어짐", fought)
	_expect("이긴 포위군은 다시 포위", besieger.state == Army.State.BLOCKADE and world.war.blockade_at(YINGCHUAN) == b,
			Army.STATE_NAMES[besieger.state])
	_expect("포위 날짜는 이어짐", b.start_day == start)
	_expect("진 구원군은 물러나거나 전멸", relief.mission == Army.Mission.RETURN or relief.state == Army.State.DONE)


## 출격: 성안 병사가 나가 싸우고 살아남은 사람은 성으로 돌아옴
func _check_sally() -> void:
	print("[출격] 영천 수비가 진류 포위군에게")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var besieger := _blockade(world, sim, 600)
	var b := world.war.blockade_at(YINGCHUAN)
	var before := int(world.cities[YINGCHUAN].census.soldiers)
	b.last_sally_day = world.today  # AI 가 따로 나가지 않게
	var wb := BlockadeBattles.sally(world, b)
	_expect("출격대가 나가 야전", wb != null and wb.kind == WarBattle.Kind.FIELD and b.fighting())
	var sally_army: Army = wb.armies[0] if wb != null else null
	_expect("출격대 = 성안 병사의 %d%%" % int(GameConfig.SALLY_SHARE * 100.0),
			sally_army != null and absi(sally_army.alive_count() - int(before * GameConfig.SALLY_SHARE)) <= 10,
			"%d명 중 %d명" % [before, sally_army.alive_count() if sally_army else 0])
	_expect("야전 중에는 강습할 수 없음", Blockades.assault(world, b) == null)
	_finish_battles(world, sim)
	sim.step_day()
	_expect("출격대는 성으로 돌아옴", sally_army != null and sally_army.state == Army.State.DONE)
	var home := 0
	for id in world.store.size():
		if world.store.alive[id] == 1 and world.store.city_id[id] == YINGCHUAN and world.store.role[id] == PopulationStore.Role.SOLDIER \
				and world.store.army_id[id] < 0:
			home += 1
	print("    출격 뒤 영천 병사 %d명 (전: %d), 포위군 %s %d명" % [home, before, Army.STATE_NAMES[besieger.state], besieger.alive_count()])
	_expect("돌아온 병사가 다시 영천 병사로", home > 0 and home <= before)
	_expect("군대 번호가 남은 사람 없음", _stale_army_members(world) == 0)


## 병사가 몇십 명뿐인 성도 출격 (사용자 지적 2027-01-02: 전에는 143명 미만이면 늘 막혔음), 버튼은 될 때만 보임
func _check_small_sally() -> void:
	print("[몇십 명 출격]")
	for left: int in [60, 12, 5]:
		var pair := _new_world()
		var world: World = pair[0]
		_blockade(world, pair[1], 600)
		var b := world.war.blockade_at(YINGCHUAN)
		world.player_realm = world.cities[YINGCHUAN].realm
		var n := 0
		for id in world.store.resident_ids(YINGCHUAN):
			if world.store.city_id[id] == YINGCHUAN and world.store.role[id] == PopulationStore.Role.SOLDIER and world.store.army_id[id] < 0:
				n += 1
				if n > left:
					world.store.set_role(id, PopulationStore.Role.FARMER, world.today)
		EconomySystem.take_census(world, PackedInt32Array([YINGCHUAN]))
		var why := BlockadeBattles.sally_problem(world, b)
		var button := str(BlockadeReport.cards(world)).contains("o%d" % YINGCHUAN)
		var want := BlockadeBattles.sally_count(world, b)
		var wb := BlockadeBattles.sally(world, b)
		if left >= GameConfig.EXPEDITION_MIN:
			_expect("병사 %d명: %d명 출격" % [left, want], wb != null and button and wb.armies[0].alive_count() == want, why)
		else:
			_expect("병사 %d명: 못 나가고 까닭이 보임" % left, wb == null and not button and why != "", why)


## AI 성은 포위군이 적으면 스스로 출격
func _check_ai_sally() -> void:
	print("[AI 출격] 진류 100명 포위 → 영천 수비가 나옴")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	_blockade(world, sim, 100)
	var sallied := false
	for d in 5:
		sim.step_day()
		sallied = sallied or _log_has(world, "출격!")
	_expect("포위군보다 넉넉하면 AI 성이 출격", sallied)


## AI 구원군: 이길 만큼 모이면 보내고, 못 모으면 보내지 않음
func _check_ai_relief() -> void:
	print("[AI 구원군]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	_blockade(world, sim, 600)
	var realm := world.realms[world.cities[LUOYANG].realm]
	world.cities[LUOYANG].food = 0.0
	world.cities[4].food = 0.0  # 장안도
	AiRelief.plan(world, realm)
	_expect("출정 비용을 못 내 모자라면 보내지 않음", not Blockades.relief_coming(world, YINGCHUAN))
	world.cities[LUOYANG].food = 1000000.0
	world.cities[4].food = 1000000.0
	AiRelief.plan(world, realm)
	var sent := 0
	for a in world.war.armies:
		if a.realm == realm.id and a.target_city == YINGCHUAN and a.mission == Army.Mission.ATTACK:
			sent += a.alive_count()
	var need: float = 600 * GameConfig.AI_RELIEF_RATIO - world.cities[YINGCHUAN].census.soldiers * GameConfig.AI_RELIEF_GARRISON_SHARE
	_expect("포위당한 성에 이길 만큼 구원군", sent >= need, "%d명 (필요 %d명)" % [sent, int(need)])
	var relief_cities := 0
	for a in world.war.armies:
		if a.label.contains("구원군"):
			relief_cities += 1
	AiRelief.plan(world, realm)
	var again := 0
	for a in world.war.armies:
		if a.label.contains("구원군"):
			again += 1
	_expect("이미 구원군이 가는 중이면 더 보내지 않음", again == relief_cities, "%d → %d" % [relief_cities, again])
