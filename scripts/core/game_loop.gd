class_name GameLoop
extends Node
## 게임의 "심장" 역할을 하는 노드입니다.
##
## 매 화면 프레임마다 TimeManager 에게 "며칠 지났는지" 묻고,
## 그만큼 Simulation 으로 하루씩 진행합니다.
## 화면 코드는 이 노드의 world / time / simulation 을 읽고, 신호(signal)를 받아 갱신합니다.

## 새 세계가 만들어졌을 때 (처음 시작, 다시 생성)
signal world_created
## 이번 프레임에 하루 이상 진행되었을 때
signal days_advanced
## 이번 프레임에 전투가 한 틱 이상 진행되었을 때 (내 전투가 있어 세상이 느려진 동안)
signal ticks_advanced

var world: World
var time := TimeManager.new()
var simulation: Simulation


## 새 게임 세계를 만듭니다. seed 가 같으면 같은 세계가 만들어집니다.
func new_world(seed: int) -> void:
	world = World.create_new(seed)
	simulation = Simulation.new(world)
	_register_systems()
	world_created.emit()


## 시뮬레이션 시스템들을 등록하는 곳. (다음 단계부터 여기에 한 줄씩 추가)
func _register_systems() -> void:
	simulation.add_system(WeatherSystem.new())    # 날씨: 성마다 맑음·비·큰비·눈 (전투·행군에 영향)
	simulation.add_system(LifecycleSystem.new())  # 나이·성인 발현·사망 (새해 집계 정리도 먼저)
	simulation.add_system(FamilySystem.new())     # 결혼·출산
	simulation.add_system(SuccessionSystem.new())  # 군주가 죽으면 아들이 이음 (2026-12-22)
	simulation.add_system(EconomySystem.new(world))  # 식량·물자·금, 직업 경험치, 월간 직업 인원 맞추기
	simulation.add_system(HorseSystem.new())      # 말: 산지는 새끼를 치고, 굶으면 줄어듦
	simulation.add_system(NaturalGrowthSystem.new())  # 농경지·이방·관시·나루터·병영·군창이 인구에 맞춰 저절로 생김
	simulation.add_system(FoodReliefSystem.new())  # 같은 세력 안 식량 자동 이송, 식량·땅 징조 알림
	simulation.add_system(MigrationSystem.new())  # 유민 발생·이동·정착 (경제 결산 결과를 보고 판단)
	simulation.add_system(BanditSystem.new())     # 도적: 치안 하락·노략·토벌·귀순 (패잔병이 도적이 됨)
	simulation.add_system(TalentSystem.new())     # 인재: 과거(해마다 3월)·공적 승진·특채
	simulation.add_system(ConstructionSystem.new())  # 백성 노역으로 방어건물 공사 진행
	simulation.add_system(DiplomacySystem.new())  # 외교: 동맹 기한·신의 회복·포로 명단 (매달)
	simulation.add_system(AiLordSystem.new())     # AI 군주: 매달 내정·건설·출정 판단
	simulation.add_system(WarSystem.new())        # 전투 틱·행군·마주침·공성·점령 (맨 끝)
	simulation.add_system(MerchantSystem.new())  # 상인 행렬: 곡식이 필요한 성이 상단을 보내 사 옴 (전쟁 중인 세력과는 거래 끊김)


## 내 세력이 끼어 있는 전투가 벌어지는 중인지 (그동안 세상 전체가 전투 속도로 느려짐)
func in_battle_time() -> bool:
	return world != null and world.war.has_active_battle_of(world, world.player_realm)


func _process(delta: float) -> void:
	if simulation == null:
		return
	if in_battle_time():
		_process_battle_time(delta)
		return
	var days := time.advance(delta)
	if days <= 0:
		return
	simulation.step_days(days)
	days_advanced.emit()


## 전투 시간: 프레임마다 전투를 몇 틱씩 진행하고, 하루치 틱이 차면 하루를 넘김.
## 전투가 하루에 진행하는 틱 수는 평소와 같으므로 결과도 같습니다.
func _process_battle_time(delta: float) -> void:
	var ticks := time.advance_ticks(delta)
	if ticks <= 0:
		return
	var day_passed := false
	for i in ticks:
		WarSystem.battle_tick(world)
		if world.war.tick_in_day >= GameConfig.BATTLE_TICKS_PER_DAY:
			simulation.step_day()
			day_passed = true
			if not in_battle_time():
				break  # 전투가 끝나면 평소 속도로 돌아감
	ticks_advanced.emit()
	if day_passed:
		days_advanced.emit()
