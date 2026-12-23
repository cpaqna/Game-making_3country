class_name Simulation
extends RefCounted
## 하루를 진행시키는 "시뮬레이션 엔진"입니다. (1일 = 1틱)
##
## 하는 일:
##   1. 날짜를 하루 넘김 (world.today += 1)
##   2. 등록된 시스템들을 순서대로 실행 (SimSystem 참고)
##
## 지금은 등록된 시스템이 없어서 날짜만 흐릅니다.
## 다음 단계에서 생애주기·경제·유민 이동 시스템을 add_system 으로 붙입니다.
## 화면이 있든 없든 똑같이 동작합니다. (설계서 4-D 단일 엔진 원칙)

## 하루가 지날 때마다 알려 줍니다
signal day_passed(today: int)

var world: World
var _systems: Array[SimSystem] = []


func _init(p_world: World) -> void:
	world = p_world


## 시스템을 등록합니다. 등록한 순서대로 실행됩니다.
func add_system(system: SimSystem) -> void:
	_systems.append(system)


## 하루를 진행합니다.
func step_day() -> void:
	# 오늘 남은 전투 틱을 먼저 끝냄 (Phase 4-③ 시계 하나). 내 전투를 볼 때는 GameLoop 가 이미 조금씩 돌려 둠.
	# 어느 쪽이든 "날짜가 바뀌기 전에, 하루치 틱"이 같은 순서로 돌아서 결과가 같습니다.
	while world.war.tick_in_day < GameConfig.BATTLE_TICKS_PER_DAY:
		WarSystem.battle_tick(world)
	world.war.tick_in_day = 0
	world.today += 1
	var new_month := world.get_day_of_month() == 1
	var new_year := new_month and world.get_month() == 1
	var due := SettleDays.due_today(world)  # 오늘 월간 결산을 하는 성들 (성마다 날이 다름)
	for system in _systems:
		if new_year:
			system.on_year_start(world)
		if new_month:
			system.on_month_start(world)
		if not due.is_empty():
			system.on_city_month(world, due)
		system.on_day(world)
	day_passed.emit(world.today)


## 여러 날을 한꺼번에 진행합니다. (빨리 감기, 점검 도구용)
func step_days(count: int) -> void:
	for i in count:
		step_day()
