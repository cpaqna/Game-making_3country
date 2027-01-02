extends SceneTree
## 시간 흐름(TimeManager)과 하루 진행(Simulation)을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/time_check.gd


## 몇 번 불렸는지 세기만 하는 점검용 시스템
class CountingSystem extends SimSystem:
	var days := 0
	var months := 0
	var years := 0
	var quarters := 0
	func on_quarter(_world: World) -> void: quarters += 1
	func on_day(_world: World) -> void: days += 1
	func on_month_start(_world: World) -> void: months += 1
	func on_year_start(_world: World) -> void: years += 1


var failures := 0


func _init() -> void:
	_check_time_manager()
	_check_simulation()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, actual, expected) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	print("%s %s: %s (기대값 %s)" % ["OK " if ok else "실패", label, actual, expected])


func _check_time_manager() -> void:
	var t := TimeManager.new()
	_expect("1배속 1초 = 1때(6시간)", t.advance(1.0), 1)
	t.set_speed(4)
	_expect("4배속 1초 = 4때(하루)", t.advance(1.0), 4)
	t.set_speed(2)
	_expect("2배속 0.25초 두 번 = 0때 후 1때", [t.advance(0.25), t.advance(0.25)], [0, 1])
	t.set_speed(3)
	_expect("목록에 없는 배속(3)은 무시", t.speed, 2)

	t.toggle_manual_pause()
	_expect("스페이스바 일시정지 중엔 진행 0", t.advance(10.0), 0)
	t.request_pause("내정")
	t.toggle_manual_pause()
	_expect("스페이스바를 풀어도 창이 열려 있으면 멈춤", t.is_paused(), true)
	t.release_pause("내정")
	_expect("창을 닫으면 다시 흐름", t.is_paused(), false)

	t.set_speed(4)
	_expect("오래 멈췄다 와도 한 번에 최대 때 수만", t.advance(100.0), GameConfig.MAX_QUARTERS_PER_FRAME)


func _check_simulation() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := Simulation.new(world)
	var counter := CountingSystem.new()
	sim.add_system(counter)
	_expect("시작 날짜", world.date_text(), "190년 1월 1일")
	sim.step_days(29)
	_expect("29일 뒤", world.date_text(), "190년 1월 30일")
	sim.step_day()
	_expect("30일 뒤 (다음 달)", world.date_text(), "190년 2월 1일")
	sim.step_days(330)
	_expect("360일 뒤 (새해)", world.date_text(), "191년 1월 1일")
	_expect("날이 바뀌지 않는 때는 하루 세 번", counter.quarters, 360 * 3)
	sim.step_quarter()
	sim.step_quarter()
	_expect("12시간 뒤", world.time_text(), "191년 1월 1일 낮")
	_expect("시각을 날 수로", world.now(), 360.5)
	sim.step_day()
	_expect("낮에 하루를 진행하면 다음 날 새벽까지", world.time_text(), "191년 1월 2일 새벽")
	counter.days -= 1
	_expect("on_day 호출 횟수", counter.days, 360)
	_expect("on_month_start 호출 횟수", counter.months, 12)
	_expect("on_year_start 호출 횟수", counter.years, 1)
