class_name GameLoop
extends Node
## 게임의 "심장" 역할을 하는 노드입니다.
##
## 매 화면 프레임마다 TimeManager 에게 "몇 때(6시간) 지났는지" 묻고,
## 그만큼 Simulation 으로 한 때씩 진행합니다.
## 화면 코드는 이 노드의 world / time / simulation 을 읽고, 신호(signal)를 받아 갱신합니다.

## 새 세계가 만들어졌을 때 (처음 시작, 다시 생성)
signal world_created
## 이번 프레임에 한 때(6시간) 이상 진행되었을 때 (군대가 움직임)
signal quarters_advanced
## 이번 프레임에 하루 이상 진행되었을 때 (quarters_advanced 다음에 부름)
signal days_advanced
## 이번 프레임에 전투가 한 틱 이상 진행되었을 때 (내 전투가 있어 세상이 느려진 동안)
signal ticks_advanced

var world: World
var time := TimeManager.new()
var simulation: Simulation
## 시계로는 지났지만 아직 계산하지 못한 때(6시간) 수 (계산이 무거우면 여러 프레임에 나눠 처리)
var _owed := 0


## 새 게임 세계를 만듭니다. seed 가 같으면 같은 세계가 만들어집니다.
func new_world(seed: int) -> void:
	_start(World.create_new(seed), true)


## 저장해 둔 세계를 이어서 합니다. (SaveGame.read 가 되살린 세계, 2027-01-02)
func resume_world(saved: World) -> void:
	_start(saved, false)


func _start(p_world: World, fresh: bool) -> void:
	world = p_world
	simulation = Simulation.new(world)
	_owed = 0
	_register_systems(fresh)
	world_created.emit()


## 시뮬레이션 시스템들을 등록하는 곳. (다음 단계부터 여기에 한 줄씩 추가)
## fresh: 새로 만든 세계면 첫 인구 조사를 함 (저장한 세계는 저장할 때의 값 그대로 이어야 결과가 달라지지 않음)
func _register_systems(fresh := true) -> void:
	simulation.add_system(WeatherSystem.new())    # 날씨: 성마다 맑음·비·큰비·눈 (전투·행군에 영향)
	simulation.add_system(LifecycleSystem.new())  # 나이·성인 발현·사망 (새해 집계 정리도 먼저)
	simulation.add_system(FamilySystem.new())     # 결혼·출산
	simulation.add_system(SuccessionSystem.new())  # 군주가 죽으면 아들이 이음 (2026-12-22)
	simulation.add_system(EconomySystem.new(world if fresh else null))  # 식량·물자·금, 직업 경험치, 월간 직업 인원 맞추기
	simulation.add_system(HorseSystem.new())      # 말: 산지는 새끼를 치고, 굶으면 줄어듦
	simulation.add_system(NaturalGrowthSystem.new())  # 농경지·이방·관시·나루터·병영·군창이 인구에 맞춰 저절로 생김
	simulation.add_system(FoodReliefSystem.new())  # 같은 세력 안 식량 자동 이송, 식량·땅 징조 알림
	simulation.add_system(MigrationSystem.new())  # 유민 발생·이동·정착 (경제 결산 결과를 보고 판단)
	simulation.add_system(BanditSystem.new())     # 도적: 치안 하락·노략·토벌·귀순 (패잔병이 도적이 됨)
	simulation.add_system(TalentSystem.new())     # 인재: 과거(해마다 3월)·공적 승진·특채
	simulation.add_system(GovernorSystem.new())   # 태수: 빈자리 확인(매일)·AI 임명(매달)·고과(1월)
	simulation.add_system(ConstructionSystem.new())  # 백성 노역으로 방어건물 공사 진행
	simulation.add_system(DiplomacySystem.new())  # 외교: 동맹 기한·신의 회복·포로 명단 (매달)
	simulation.add_system(AiLordSystem.new())     # AI 군주: 매달 내정·건설·출정 판단
	simulation.add_system(WarSystem.new())        # 전투 틱·행군·마주침·공성·점령 (맨 끝)


## 내 세력이 끼어 있는 전투가 벌어지는 중인지 (그동안 세상 전체가 전투 속도로 느려짐)
func in_battle_time() -> bool:
	return world != null and world.war.has_active_battle_of(world, world.player_realm)


func _process(delta: float) -> void:
	if simulation == null:
		return
	if in_battle_time():
		_owed = 0
		_process_battle_time(delta)
		return
	if time.is_paused():
		return
	var started := Time.get_ticks_usec()
	if _owed == 0:  # 밀린 때가 있으면 다 끝낼 때까지 시계가 기다림
		_owed = time.advance(delta)
	var stepped := false
	var day_passed := false
	while _owed > 0 and not _over_budget(started):
		if not _run_ticks(simulation.ticks_due(), started):
			break  # 이번 때의 전투가 무거움 → 나머지는 다음 프레임에
		day_passed = simulation.step_quarter() or day_passed
		_owed -= 1
		stepped = true
		if in_battle_time():
			_owed = 0  # 내 전투가 시작됨 → 전투 속도로
			break
	if not stepped and _owed == 0:
		# 남의 전투는 시간이 가는 동안 조금씩 미리 계산 (한꺼번에 몰아서 하면 화면이 멈춤, 2026-12-23)
		var done := simulation.ticks_due() - GameConfig.BATTLE_TICKS_PER_QUARTER
		_run_ticks(done + int(time.quarter_progress() * GameConfig.BATTLE_TICKS_PER_QUARTER), started)
	if stepped:
		quarters_advanced.emit()
	if day_passed:
		days_advanced.emit()


## 오늘 전투를 target 틱까지 진행. 이번 프레임에 쓸 시간을 넘기면 멈추고 false.
## 언제 나눠 돌리든 "때가 바뀌기 전에, 그때까지의 틱"이 같은 순서로 돌아서 결과는 같습니다.
func _run_ticks(target: int, started: int) -> bool:
	while world.war.tick_in_day < target:
		WarSystem.battle_tick(world)
		if world.war.tick_in_day < target and _over_budget(started):
			return false
	return true


## 이번 프레임에 계산에 쓸 시간을 다 썼는지
func _over_budget(started: int) -> bool:
	return Time.get_ticks_usec() - started > GameConfig.SIM_FRAME_BUDGET_MS * 1000.0


## 전투 시간: 프레임마다 전투를 몇 틱씩 진행하고, 6시간치 틱이 차면 한 때를 넘김.
## 전투가 하루에 진행하는 틱 수는 평소와 같으므로 결과도 같습니다.
func _process_battle_time(delta: float) -> void:
	var ticks := time.advance_ticks(delta)
	if ticks <= 0:
		return
	var started := Time.get_ticks_usec()
	var stepped := false
	var day_passed := false
	for i in ticks:
		WarSystem.battle_tick(world)
		if world.war.tick_in_day >= simulation.ticks_due():
			day_passed = simulation.step_quarter() or day_passed
			stepped = true
			if not in_battle_time():
				break  # 전투가 끝나면 평소 속도로 돌아감
		if _over_budget(started):
			break  # 큰 전투라 계산이 밀림 → 화면을 먼저 그리고 다음 프레임에 이어 함
	ticks_advanced.emit()
	if stepped:
		quarters_advanced.emit()
	if day_passed:
		days_advanced.emit()
