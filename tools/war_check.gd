extends SceneTree
## 실시간 군대(Phase 4-③) 점검 도구: 출정·행군·군량·공성전·점령·길 위 야전·퇴각·시계 하나(재현성)
## 실행: godot --headless --path . --script res://tools/war_check.gd   (약 1~2분, 실패 시 종료코드 1)

const JINLIU := 0
const LUOYANG := 3
const YINGCHUAN := 14

var _failed := 0


func _init() -> void:
	_check_march_and_siege()
	_check_empty_city()
	_check_field_encounter()
	_check_one_clock()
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


## 출정한 사람 중 아직 군대 번호가 남은 사람 수 (군대가 사라졌는데 번호가 남으면 잘못)
func _stale_army_members(world: World) -> int:
	var live := {}
	for a in world.war.armies:
		live[a.id] = true
	var bad := 0
	for id in world.store.size():
		var a := world.store.army_id[id]
		if a >= 0 and (world.store.alive[id] == 0 or not live.has(a)):
			if world.store.alive[id] == 1:
				bad += 1
	return bad


## 진류 → 영천(공백지, 5일): 행군·군량·도착하면 공성전·결과 반영
func _check_march_and_siege() -> void:
	print("[행군과 공성전] 진류 → 영천")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var jl := world.cities[JINLIU]
	var soldiers_before: int = jl.census.soldiers
	var food_before := jl.food
	var army := Expedition.dispatch(world, JINLIU, soldiers_before, YINGCHUAN, true, -1, 0, 0, true)  # 바로 강습 (포위는 blockade_check)
	_expect("군대 출발", army != null and world.war.armies.size() == 1)
	var n := army.alive_count()
	_expect("병사 전원 출정, 진류 인구 조사에서 빠짐", jl.census.soldiers == 0 and n > 800, "%d명" % n)
	_expect("군량을 진류 식량에서 덜어 감", army.food > 0.0 and jl.food < food_before, "군량 %d" % int(army.food))
	var food0 := army.food
	var steps := []
	for i in GameConfig.QUARTERS_PER_DAY:  # 6시간마다 조금씩 (사용자 요청 2027-01-02)
		sim.step_quarter()
		steps.append(army.progress)
	var per_day := 1.0 / WarSystem.leg_days(world, army)
	_expect("6시간마다 하루 거리의 1/4 씩 나아감", absf(steps[0] - per_day / 4.0) < 0.001 and steps[0] < steps[1] and steps[1] < steps[2] and steps[2] < steps[3], str(steps))
	_expect("하루에 걷는 거리는 그대로", absf(army.progress - per_day) < 0.01, "%.3f / %.3f" % [army.progress, per_day])
	_expect("하루 행군: 길 위에 있음", army.progress > 0.0 and army.progress < 1.0, "%.2f" % army.progress)
	var expect_food := n * 1.5 + army.crew.size() * GameConfig.CREW_FOOD_MULTIPLIER
	_expect("하루 군량 = 병사 × 1.5 + 수송인 × 1", absf(food0 - army.food - expect_food) < 1.0, "%.0f" % (food0 - army.food))
	var started_siege := false
	var days := 0
	while days < 80 and (not world.war.armies.is_empty() or not world.war.battles.is_empty()):
		sim.step_day()
		days += 1
		if not world.war.battles.is_empty():
			started_siege = true
	_expect("도착해서 공성전이 벌어짐", started_siege)
	var yc := world.cities[YINGCHUAN]
	print("    %d일 뒤: 영천 주인 %s, 진류 병사 %d, 소식: %s" % [days + 1, Realms.realm_name(world, yc.realm), jl.census.soldiers,
			" / ".join(world.war.log.slice(0, 3))])
	_expect("전쟁이 끝남 (군대·전투 정리)", world.war.armies.is_empty() and world.war.battles.is_empty())
	_expect("군대 번호가 남은 사람 없음", _stale_army_members(world) == 0)
	if yc.realm == 3:
		_expect("점령: 영천이 조조군 도시, 주둔군 있음", yc.census.soldiers > 0, "주둔 %d명" % yc.census.soldiers)
	else:
		_expect("수비 성공이면 살아남은 군대는 진류로 돌아옴", jl.census.soldiers > 0, "%d명" % jl.census.soldiers)


## 지키는 병사가 없는 도시는 싸움 없이 점령
func _check_empty_city() -> void:
	print("[무혈 입성]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	for id in world.store.size():
		if world.store.city_id[id] == YINGCHUAN and world.store.role[id] == PopulationStore.Role.SOLDIER:
			world.store.set_role(id, PopulationStore.Role.FARMER)
	world.cities[YINGCHUAN].role_targets.soldier = 0.0
	EconomySystem.take_census(world)
	# 병사가 없어도 주인 없는 성은 민병이 지킴(Militia, 2026-12-23) → 백성이 굶는 성이라 싸우지 않고 항복
	world.cities[YINGCHUAN].civil_hunger = GameConfig.MILITIA_SURRENDER_HUNGER + 0.2
	Expedition.dispatch(world, JINLIU, 300, YINGCHUAN, false)  # 치중대 없이 빠르게 (5일)
	var fought := false
	for d in 10:
		sim.step_day()
		fought = fought or not world.war.battles.is_empty()
	_expect("굶는 성은 민병이 싸우지 않고 항복 → 싸움 없이 영천 점령", world.cities[YINGCHUAN].realm == 3 and not fought,
			Realms.realm_name(world, world.cities[YINGCHUAN].realm))


## 진류(조조) → 낙양, 낙양(동탁) → 진류 를 동시에: 같은 길에서 마주쳐 야전
func _check_field_encounter() -> void:
	print("[길 위의 야전] 진류 ↔ 낙양")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var a := Expedition.dispatch(world, JINLIU, 600, LUOYANG)
	var b := Expedition.dispatch(world, LUOYANG, 600, JINLIU)
	var met_day := -1
	var battle: WarBattle = null
	for d in 12:
		sim.step_day()
		if battle == null and not world.war.battles.is_empty():
			battle = world.war.battles[0]
			met_day = d + 1
	_expect("길 위에서 마주쳐 야전", battle != null and battle.kind == WarBattle.Kind.FIELD, "%d일째" % met_day)
	if battle == null:
		return
	var mid := world.cities[JINLIU].world_pos.lerp(world.cities[LUOYANG].world_pos, 0.5)
	_expect("두 도시 사이 길 한가운데쯤", battle.world_pos.distance_to(mid) < 30.0, str(battle.world_pos))
	var fm := battle.battle.field_map
	_expect("그 자리에 87m 상세 지형과 길이 생김", fm != null and fm.road.count(1) > 0,
			"" if fm == null else "길 %d칸, 가운데 %s" % [fm.road.count(1), WorldTerrain.NAMES[fm.kind_at(Vector2(fm.width, fm.height) / 2.0)]])
	for d in 30:
		sim.step_day()
	var w := battle.battle.winner
	print("    결과: %s / 소식: %s" % [battle.battle.summary(), " / ".join(world.war.log.slice(0, 3))])
	_expect("전투가 끝나고 정리됨", battle.resolved)
	if w >= 0:
		var loser := battle.armies[1 - w]
		_expect("진 쪽은 고향 쪽으로 물러나거나 전멸",
				loser.state == Army.State.DONE or loser.mission == Army.Mission.RETURN)
	# 무승부로 둘 다 물러나 같은 자리에서 등을 돌린 군대는 다시 맞붙지 않음 (2026-12-22: 날마다 야전이 되풀이되던 문제)
	var pair2 := _new_world()
	var w2: World = pair2[0]
	var a2 := Expedition.dispatch(w2, JINLIU, 600, LUOYANG)
	var b2 := Expedition.dispatch(w2, LUOYANG, 600, JINLIU)
	a2.progress = 0.5
	b2.progress = 0.5
	a2.prev_road_t = a2.road_t()
	b2.prev_road_t = b2.road_t()
	WarOutcome.retreat(w2, a2)
	WarOutcome.retreat(w2, b2)
	a2.last_foe = b2.id
	b2.last_foe = a2.id
	a2.last_foe_day = w2.today
	b2.last_foe_day = w2.today
	# 군량이 떨어지는 등으로 그 자리에 멈춰 있어도 (가까워지지 않으면) 다시 맞붙지 않음
	WarSystem._find_encounters(w2)
	var fights := w2.war.battles.size()
	for d in 5:
		pair2[1].step_day()
		fights += w2.war.battles.size()
	_expect("둘 다 물러난 군대는 멀어지며 다시 싸우지 않음", fights == 0, "야전 %d번" % fights)


## 시계 하나: 틱을 조금씩(내 전투를 볼 때) 돌려도, 하루에 몰아(평소) 돌려도 결과가 같음
func _check_one_clock() -> void:
	print("[시계 하나 · 재현성]")
	var results: Array[String] = []
	for mode in 2:
		var pair := _new_world()
		var world: World = pair[0]
		var sim: Simulation = pair[1]
		Expedition.dispatch(world, JINLIU, 900, YINGCHUAN)
		for d in 40:
			if mode == 0:
				sim.step_day()
			else:
				# 화면에서 내 전투를 볼 때처럼 틱 하나씩, 6시간치가 차면 한 때 넘김
				var day_over := false
				while not day_over:
					while world.war.tick_in_day < sim.ticks_due():
						WarSystem.battle_tick(world)
					day_over = sim.step_quarter()
		results.append("%s|%s|%d" % [Realms.realm_name(world, world.cities[YINGCHUAN].realm),
				world.war.log[0].get_slice("  ", 1) if not world.war.log.is_empty() else "", world.store.alive_count])
	print("    하루씩: %s\n    틱씩:   %s" % [results[0], results[1]])
	_expect("두 방식 결과가 같음", results[0] == results[1])
