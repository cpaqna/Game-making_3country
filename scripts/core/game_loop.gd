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
	simulation.add_system(LifecycleSystem.new())  # 나이·성인 발현·사망 (새해 집계 정리도 먼저)
	simulation.add_system(FamilySystem.new())     # 결혼·출산
	simulation.add_system(EconomySystem.new(world))  # 식량·물자·금, 직업 경험치, 월간 직업 인원 맞추기
	simulation.add_system(ArmsSystem.new())       # 공방에서 병장기 제작 (인구 조사 직후)
	simulation.add_system(MigrationSystem.new())  # 유민 발생·이동·정착 (경제 결산 결과를 보고 판단)
	simulation.add_system(ConstructionSystem.new())  # 역부 작업력으로 공사 진행


func _process(delta: float) -> void:
	if simulation == null:
		return
	var days := time.advance(delta)
	if days <= 0:
		return
	simulation.step_days(days)
	days_advanced.emit()
