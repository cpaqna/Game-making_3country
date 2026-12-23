extends SceneTree
## 포위전(2026-12-19, Blockades) 점검 도구: 포위 시작·수확 끊김·굶주린 성의 함락·항복·내응·강습 명령·포위 풀기·
## 도착 즉시 강습·구원군 희망·AI 판단·군대 번호 정리
## 실행: godot --headless --path . --script res://tools/blockade_check.gd   (약 1~2분, 실패 시 종료코드 1)

const JINLIU := 0
const LUOYANG := 3
const YINGCHUAN := 14

var _failed := 0


func _init() -> void:
	_check_start_and_starve()
	_check_orders()
	_check_fall_kinds()
	_check_relief_and_ai()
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


## 진류 병사 전원을 영천으로 보내 포위가 시작될 때까지 진행. 돌려주는 값 = 군대
func _march_to_blockade(world: World, sim: Simulation, assault := false) -> Army:
	var army := Expedition.dispatch(world, JINLIU, world.cities[JINLIU].census.soldiers, YINGCHUAN, true, -1, 0, 0, assault)
	for d in 30:
		sim.step_day()
		if army.state != Army.State.MARCH:
			break
	return army


## 출정한 사람 중 군대가 사라졌는데 군대 번호가 남은 사람 수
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


## 도착하면 포위, 성 밖 수확이 끊기고 비축이 줄며, 식량이 바닥나면 성이 떨어짐
func _check_start_and_starve() -> void:
	print("[포위 시작과 굶주림] 진류 → 영천")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var yc := world.cities[YINGCHUAN]
	sim.step_day()  # 하루치 수확이 계산되도록
	var harvest_before: float = yc.daily.get("harvest", 0.0)
	var army := _march_to_blockade(world, sim)
	var b := world.war.blockade_at(YINGCHUAN)
	_expect("도착하면 공성전이 아니라 포위", army.state == Army.State.BLOCKADE and b != null and world.war.battles.is_empty(),
			Army.STATE_NAMES[army.state])
	sim.step_day()
	_expect("둘러싸인 성 표시 (식량 이송·상단 막힘)", yc.blockaded and world.war.besieged(YINGCHUAN))
	_expect("성 밖 수확이 끊김", harvest_before > 0.0 and float(yc.daily.get("harvest", 0.0)) < harvest_before * GameConfig.BLOCKADE_HARVEST_SHARE * 1.5,
			"%d → %d" % [int(harvest_before), int(yc.daily.get("harvest", 0.0))])
	# 비축을 열흘 남짓으로 줄여 굶주림을 빨리 봄
	yc.food = float(yc.daily.get("food_out", 0.0)) * 12.0
	var food0 := yc.food
	sim.step_day()
	_expect("백성도 성 창고를 나눠 먹어 비축이 줄어듦", yc.food < food0, "%d → %d" % [int(food0), int(yc.food)])
	var fell_day := -1
	for d in 240:  # 민병(Militia)이 버틸 마음을 더해 조금 더 오래 걸림
		sim.step_day()
		if world.war.blockade_at(YINGCHUAN) == null:
			fell_day = d
			break
	_expect("굶주린 성이 떨어짐 (항복 또는 내응)", fell_day >= 0, "포위 풀린 날 +%d일" % fell_day)
	var log := " / ".join(world.war.log.slice(0, 4))
	_expect("소식에 항복·내응이 남음", log.contains("항복") or log.contains("성문을 엶"), log)
	for d in 20:
		if world.war.battles.is_empty():
			break
		sim.step_day()
	print("    영천 주인: %s" % Realms.realm_name(world, yc.realm))
	_expect("군대 번호가 남은 사람 없음", _stale_army_members(world) == 0)


## 강습 명령·포위 풀기·도착 즉시 강습
func _check_orders() -> void:
	print("[명령] 강습·포위 풀기·도착 즉시 강습")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := _march_to_blockade(world, sim)
	var b := world.war.blockade_at(YINGCHUAN)
	var wb := Blockades.assault(world, b)
	_expect("강습: 공성전이 시작되고 포위는 끝남", wb != null and world.war.siege_at(YINGCHUAN) == wb
			and world.war.blockade_at(YINGCHUAN) == null and army.state == Army.State.BATTLE)
	_expect("강습 중에도 성은 둘러싸인 것으로 봄", world.war.besieged(YINGCHUAN))

	pair = _new_world()
	world = pair[0]
	sim = pair[1]
	army = _march_to_blockade(world, sim)
	b = world.war.blockade_at(YINGCHUAN)
	Blockades.lift(world, b)
	_expect("포위 풀기: 군대가 귀환", army.state == Army.State.MARCH and army.mission == Army.Mission.RETURN
			and world.war.blockade_at(YINGCHUAN) == null)
	sim.step_day()
	_expect("포위가 풀리면 성 표시도 풀림", not world.cities[YINGCHUAN].blockaded)

	pair = _new_world()
	world = pair[0]
	sim = pair[1]
	army = _march_to_blockade(world, sim, true)
	_expect("도착하면 바로 강습을 고른 군대는 곧바로 공성전", army.state == Army.State.BATTLE and world.war.siege_at(YINGCHUAN) != null
			and world.war.blockade_at(YINGCHUAN) == null)


## 항복(성안 병사가 새 주인 병사로)과 내응(성문이 부서진 채 강습)
func _check_fall_kinds() -> void:
	print("[항복과 내응]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := _march_to_blockade(world, sim)
	var yc := world.cities[YINGCHUAN]
	var garrison: int = yc.census.soldiers
	Blockades._take(world, world.war.blockade_at(YINGCHUAN), "시험: 항복")
	_expect("항복: 성이 포위군 세력에게 넘어감", yc.realm == army.realm and world.war.blockade_at(YINGCHUAN) == null)
	_expect("항복: 성안 병사는 흩어지지 않고 새 주인의 병사가 됨 + 포위군 입성", yc.census.soldiers >= garrison,
			"%d → %d명" % [garrison, yc.census.soldiers])

	pair = _new_world()
	world = pair[0]
	sim = pair[1]
	army = _march_to_blockade(world, sim)
	var wb := Blockades.assault(world, world.war.blockade_at(YINGCHUAN), true)
	var sb := wb.battle as SiegeBattle
	var all_open := true
	for g in sb.siege.gates:
		if sb.siege.gate_hp.get(sb.siege.map.index(g.x, g.y), 0.0) > 0.0:
			all_open = false
	_expect("내응: 모든 성문이 열린 채로 강습 시작", all_open)
	var d_morale := 0.0
	var n := 0
	for u in sb.units:
		if u.side == 1:
			d_morale += u.morale
			n += 1
	_expect("내응: 수비 사기가 꺾임", n > 0 and d_morale / n < 100.0 * GameConfig.BLOCKADE_BETRAY_MORALE + 1.0, "평균 %d" % int(d_morale / maxi(n, 1)))


## 구원군이 오면 압력이 줄고, AI 포위군은 오래 버티면 강습·사기가 무너지면 물러남
func _check_relief_and_ai() -> void:
	print("[구원군 희망과 AI 판단]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var army := _march_to_blockade(world, sim)
	var yc := world.cities[YINGCHUAN]
	var b := world.war.blockade_at(YINGCHUAN)
	yc.food = float(yc.daily.get("food_out", 0.0)) * 5.0  # 바닥이 보임
	var p0 := Blockades.pressure(world, b)
	# 영천 주인을 낙양 세력으로 바꾸고 낙양에서 구원군을 보냄
	yc.realm = world.cities[LUOYANG].realm
	var relief := Expedition.dispatch(world, LUOYANG, 300, YINGCHUAN)
	var p1 := Blockades.pressure(world, b)
	_expect("구원군이 오는 중이면 성이 떨어질 압력이 줄어듦", relief != null and Blockades.relief_coming(world, YINGCHUAN) and p1 < p0 * 0.5,
			"%.2f → %.2f" % [p0, p1])

	# AI 판단: 오래 포위했고 병력이 넉넉하면 강습
	pair = _new_world()
	world = pair[0]
	sim = pair[1]
	army = _march_to_blockade(world, sim)
	b = world.war.blockade_at(YINGCHUAN)
	b.start_day = world.today - GameConfig.AI_BLOCKADE_PATIENCE_DAYS - 1
	var ratio := float(b.soldiers()) / maxf(Militia.defense_power(world.cities[YINGCHUAN]), 1.0)
	Blockades._ai_decide(world, b)
	var assaulted := world.war.siege_at(YINGCHUAN) != null
	_expect("AI: 오래 포위했고 병력 비율이 넉넉하면 강습", assaulted == (ratio >= GameConfig.AI_LATE_ASSAULT_RATIO), "비율 %.1f" % ratio)

	pair = _new_world()
	world = pair[0]
	sim = pair[1]
	army = _march_to_blockade(world, sim)
	b = world.war.blockade_at(YINGCHUAN)
	for u in army.units:
		u.morale = GameConfig.AI_BLOCKADE_GIVEUP_MORALE - 5.0
	Blockades._ai_decide(world, b)
	_expect("AI: 사기가 무너지면 포위를 풀고 물러남", world.war.blockade_at(YINGCHUAN) == null and army.mission == Army.Mission.RETURN)
