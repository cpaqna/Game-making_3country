extends SceneTree
## 정보와 척후(Phase 4-⑥) 점검 도구: 정보망 거리·척후 보내기/살피기/불러들이기/잡힘/군량 떨어짐·백성의 보고·AI 의 정보와 척후
## 실행: godot --headless --path . --script res://tools/intel_check.gd   (약 1분, 실패 시 종료코드 1)

const JINLIU := 0
const LUOYANG := 3
const CHENGDU := 12

var _failed := 0


func _init() -> void:
	_check_intel_range()
	_check_scout_trip()
	_check_scout_caught()
	_check_scout_food()
	_check_farmer_report()
	_check_ai_intel()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## AI 군주 없이 (적 움직임을 점검 도구가 정함)
func _new_world() -> Array:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	sim.add_system(WarSystem.new())
	sim.step_days(2)  # 첫 인구 조사
	return [world, sim]


## 정보망: 내 도시·가까운 성은 자세히, 먼 성은 모름. 교화도·상업이 높을수록 멀리
func _check_intel_range() -> void:
	print("[정보망]")
	var pair := _new_world()
	var world: World = pair[0]
	var me := world.player_realm
	var jinliu := world.cities[JINLIU]
	var r := Intel.intel_range(jinliu)
	_expect("진류 정보망 거리 계산", r > GameConfig.INTEL_RANGE_BASE, "%.0f (교화도 %d)" % [r, int(jinliu.education)])
	_expect("내 도시는 언제나 앎", Intel.knows_city(world, me, JINLIU))
	_expect("가까운 낙양은 앎", Intel.knows_city(world, me, LUOYANG))
	_expect("먼 성도는 모름", not Intel.knows_city(world, me, CHENGDU))
	var far := _farthest_known_gap(world, me)
	jinliu.education = 100.0
	_expect("교화도를 올리면 정보망이 넓어짐", Intel.intel_range(jinliu) > r, "%.0f → %.0f" % [r, Intel.intel_range(jinliu)])
	_expect("대략 인구 글자", Intel.rough_count(23456) == "약 2.5만" and Intel.rough_count(3200) == "약 3천", Intel.rough_count(23456))
	_expect("모르는 성의 보고서엔 병사 수가 없음", str(CityReport.city_brief(world, CHENGDU)).find("병사") < 0 and far >= 0)


## (보조) 모르는 도시가 하나 이상 있는지
func _farthest_known_gap(world: World, me: int) -> int:
	for c in world.cities:
		if not Intel.knows_city(world, me, c.id):
			return c.id
	return -1


## 척후를 보내 자리에 닿으면 둘레가 보이고, 불러들이면 돌아와 다시 도시 사람이 됨
func _check_scout_trip() -> void:
	print("[척후 다녀오기]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var me := world.player_realm
	var home := world.cities[JINLIU]
	# 진류에서 서쪽으로 하루 반 거리 (아무 성과도 멀리)
	var spot := home.world_pos + Vector2(-25, 20)
	_expect("그 자리는 원래 안 보임", not Vision.sees(world, me, spot + Vector2(10, 0)))
	var soldiers0: int = home.census.soldiers
	var problem := Scouts.send(world, me, spot)
	_expect("척후를 보냄", problem == "" and world.war.scouts.size() == 1, problem)
	if world.war.scouts.is_empty():
		return
	var s := world.war.scouts[0]
	_expect("가장 가까운 내 도시(진류)에서 감", s.home_city == JINLIU)
	_expect("척후병 %d명은 출정 표시 (인구 조사에서 빠짐)" % GameConfig.SCOUT_SIZE,
		s.members.size() == GameConfig.SCOUT_SIZE and world.store.army_id[s.members[0]] == s.id and home.census.soldiers == soldiers0 - GameConfig.SCOUT_SIZE)
	sim.step_days(3)
	_expect("자리에 닿아 살핌", s.state == Scout.State.WATCH, Scout.STATE_NAMES[s.state])
	_expect("척후 둘레가 보임", Vision.sees(world, me, spot + Vector2(10, 0)))
	Scouts.recall(world, s)
	sim.step_days(4)
	_expect("불러들이면 돌아옴", world.war.scouts.is_empty())
	var back := true
	for pid in s.members:
		if world.store.alive[pid] == 1 and (world.store.army_id[pid] != PopulationStore.NO_ID or world.store.city_id[pid] != JINLIU):
			back = false
	_expect("척후병이 다시 진류 사람이 됨", back)


## 적 도시 바로 앞에 오래 숨어 있으면 들켜 잡힘
func _check_scout_caught() -> void:
	print("[척후 잡힘]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var me := world.player_realm
	var spot := world.cities[LUOYANG].world_pos + Vector2(3, 0)  # 낙양(적) 성 바로 앞
	Scouts.send(world, me, spot)
	var s := world.war.scouts[0]
	var caught := false
	for d in 30:
		sim.step_day()
		if world.war.scouts.is_empty():
			caught = true
			break
	_expect("적 성 앞의 척후는 결국 잡힘", caught and s.alive_count(world.store) == 0)
	var logged := false
	for line in world.war.log:
		if line.find("잡힘") >= 0:
			logged = true
	_expect("잡혔다는 소식", logged)


## 군량이 돌아갈 몫만 남으면 스스로 돌아옴
func _check_scout_food() -> void:
	print("[척후 군량]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var me := world.player_realm
	var spot := world.cities[JINLIU].world_pos + Vector2(-25, 20)
	Scouts.send(world, me, spot)
	var s := world.war.scouts[0]
	var food0 := world.cities[JINLIU].food
	sim.step_days(GameConfig.SCOUT_FOOD_DAYS - 1)
	_expect("군량이 떨어져 가면 돌아오는 중", s.state == Scout.State.BACK or s.state == Scout.State.DONE, Scout.STATE_NAMES[s.state])
	sim.step_days(3)
	_expect("돌아와 목록에서 빠짐", world.war.scouts.is_empty())
	_expect("굶지 않고 돌아옴 (남은 군량 0 이상)", s.food >= 0.0, "%.1f" % s.food)
	_expect("진류 식량 계산이 이어짐", world.cities[JINLIU].food > 0.0 and food0 > 0.0)


## 적군이 성 밖 들판에 들어오면, 백성이 달려와 늦게 알림
func _check_farmer_report() -> void:
	print("[백성의 보고]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var me := world.player_realm
	var enemy := Expedition.dispatch(world, LUOYANG, 500, JINLIU, false)
	_expect("낙양 군대가 진류로 출진", enemy != null)
	if enemy == null:
		return
	var first_seen := -1
	var first_report := -1
	var report_text := ""
	for d in 15:
		sim.step_day()
		if first_seen < 0 and not world.war.pending_reports.is_empty():
			first_seen = world.today
		if first_report < 0 and not world.war.reports.is_empty():
			first_report = world.today
			report_text = str(world.war.reports[0].text)
		if enemy.state != Army.State.MARCH:
			break
	_expect("들판에 들어온 적을 백성이 봄", first_seen >= 0 or first_report >= 0)
	_expect("보고는 본 날보다 늦게 닿음", first_report > 0 and (first_seen < 0 or first_report > first_seen),
		"본 날 %d, 닿은 날 %d" % [first_seen, first_report])
	_expect("보고에 방향·세력·대략 숫자", report_text.find("진류 백성의 보고") >= 0 and report_text.find("쪽") >= 0
		and report_text.find(Realms.realm_name(world, enemy.realm)) >= 0, report_text)
	_expect("새 보고 번호가 늘어남 (팝업용)", world.war.report_serial >= 1)
	var serial := world.war.report_serial
	_expect("같은 군대를 매일 다시 보고하지는 않음", serial <= 1 + 15 / GameConfig.FARMER_REPORT_COOLDOWN, "보고 %d건" % serial)
	# 내 시야 안의 적은 보고하지 않음: 척후를 적 진로에 두고 다시 시험
	var pair2 := _new_world()
	var w2: World = pair2[0]
	var sim2: Simulation = pair2[1]
	var watch := w2.cities[JINLIU].world_pos.lerp(w2.cities[LUOYANG].world_pos, 0.2)
	Scouts.send(w2, w2.player_realm, watch)
	var e2 := Expedition.dispatch(w2, LUOYANG, 500, JINLIU, false)
	var reported := false
	for d in 15:
		sim2.step_day()
		if not w2.war.pending_reports.is_empty():
			reported = true
		for r in w2.war.reports:
			if r.get("kind", "") != "domestic":  # 내정 알림(포위당함 등)은 백성의 보고가 아님
				reported = true
		if e2.state != Army.State.MARCH:
			break
	_expect("이미 척후가 보고 있는 적은 백성이 따로 보고하지 않음", not reported)


## AI 도 아는 만큼만: 모르는 성은 어림, 척후를 보내 알아내고 기억, 못 본 적군은 위협으로 세지 않음
func _check_ai_intel() -> void:
	print("[AI 의 정보]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	var liuyan := world.realms[7]  # 유언군: 성도 하나
	var changan := 4
	_expect("유언군은 먼 장안을 모름", not Intel.knows_city(world, liuyan.id, changan))
	var guess := Intel.believed_soldiers(world, liuyan.id, changan)
	_expect("모르는 성은 인구로 어림", absf(guess - world.cities[changan].census.population * GameConfig.AI_GUESS_SOLDIER_SHARE) < 0.01,
		"어림 %d (실제 %d)" % [int(guess), world.cities[changan].census.soldiers])
	AiScouts.plan(world, liuyan)
	var mine: Scout = null
	for sc in world.war.scouts:
		if sc.realm == liuyan.id:
			mine = sc
	_expect("모르는 이웃 성에 AI 척후를 보냄", mine != null)
	if mine == null:
		return
	var target := Scouts._nearest_city(world, world.cities[changan].realm, mine.target, false)
	for d in 45:  # 성도→장안은 진령 산길이라 들판 이동이 느림 (지형 칸)
		sim.step_day()
		if mine.state == Scout.State.WATCH:
			break
	_expect("AI 척후가 자리에 닿음", mine.state == Scout.State.WATCH, Scout.STATE_NAMES[mine.state])
	var watched := -1
	for c in world.cities:
		if c.realm != liuyan.id and Intel.knows_city(world, liuyan.id, c.id) and c.world_pos.distance_to(mine.pos) < GameConfig.VISION_SCOUT:
			watched = c.id
	_expect("척후 덕분에 그 성을 알게 됨", watched >= 0 and target >= 0, world.cities[watched].name if watched >= 0 else "")
	Intel.remember(world, liuyan)
	_expect("알아낸 병력을 기억함", watched >= 0 and liuyan.known_soldiers.has(watched))
	# 멀리서 오는 적군은 아직 모름 → 위협으로 세지 않음. 들판에 들어오면 알아챔
	var dong := world.cities[LUOYANG].realm
	var t0 := AiWar.threat_to(world, LUOYANG)
	world.cities[JINLIU].policy["escort"] = false  # 호위가 진류를 떠나면 이웃 위협이 함께 줄어 셈이 섞임 (2027-01-01)
	var army := Expedition.dispatch(world, JINLIU, 500, LUOYANG, false)
	_expect("진류에서 막 떠난 군대는 낙양이 아직 모름", army != null and not Intel.sees_threat(world, dong, army)
		and AiWar.threat_to(world, LUOYANG) <= t0)  # (진류 병사가 빠져나가 오히려 줄어듦)
	var t1 := AiWar.threat_to(world, LUOYANG)
	var noticed := false
	for d in 10:
		sim.step_day()
		if army.state != Army.State.MARCH:
			break
		if Intel.sees_threat(world, dong, army):
			noticed = AiWar.threat_to(world, LUOYANG) >= t1 + army.alive_count() - 1
			break
	_expect("낙양 들판에 들어오면 알아채고 위협으로 셈", noticed)
