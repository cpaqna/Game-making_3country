class_name Simulation
extends RefCounted
## 시간을 진행시키는 "시뮬레이션 엔진"입니다.
##
## 시간은 한 때(6시간)씩 나아가고, 네 때가 차면 하루가 넘어갑니다. (사용자 요청 2027-01-02)
##   - 때마다: 전투 틱 → 시스템의 on_quarter (군대·수송대·척후가 그만큼 움직임, WarSystem)
##   - 날이 바뀌는 때: world.today += 1 뒤, 등록된 시스템들의 하루 일을 순서대로 실행 (SimSystem 참고).
##     마지막 6시간의 행군은 WarSystem.on_day 안에서 함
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


## 오늘 지금 때가 끝날 때까지 돌아야 할 전투 틱 수 (하루 시작부터 센 것)
func ticks_due() -> int:
	return (world.quarter + 1) * GameConfig.BATTLE_TICKS_PER_QUARTER


## 하루를 진행합니다. (낮에 부르면 오늘 남은 때를 마저 지나 다음 날 새벽까지)
func step_day() -> void:
	while not step_quarter():
		pass


## 한 때(6시간)를 진행합니다. 날이 바뀌었으면 true
func step_quarter() -> bool:
	# 이번 때에 남은 전투 틱을 먼저 끝냄 (Phase 4-③ 시계 하나). 내 전투를 볼 때는 GameLoop 가 이미 조금씩 돌려 둠.
	# 어느 쪽이든 "때가 바뀌기 전에, 그때까지의 틱"이 같은 순서로 돌아서 결과가 같습니다.
	while world.war.tick_in_day < ticks_due():
		WarSystem.battle_tick(world)
	if world.quarter < GameConfig.QUARTERS_PER_DAY - 1:
		world.quarter += 1
		for system in _systems:
			system.on_quarter(world)
		return false
	world.quarter = 0
	_next_day()
	return true


## 날짜를 하루 넘기고 모든 시스템의 하루 일을 함
func _next_day() -> void:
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
