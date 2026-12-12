extends SceneTree
## 성벽 내구도와 군역 관리를 화면 없이 점검하는 도구입니다. (사용자 결정 2026-12-12)
## 실행: godot --headless --path . --script res://tools/wall_check.gd   (실패 시 종료코드 1)

const S := CityMap.Structure
var failures := 0


func _init() -> void:
	_check_idle_upkeep()
	_check_building_decay()
	_check_gold_upkeep()
	_check_siege_effect()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _sim(world: World) -> Simulation:
	var sim := Simulation.new(world)
	sim.add_system(EconomySystem.new(world))
	sim.add_system(ConstructionSystem.new())
	return sim


## 공사가 없으면 노역으로 성벽을 관리해서 낡지 않고, 낡은 성벽은 회복됨
func _check_idle_upkeep() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[0]
	city.wall_condition = 80.0
	for d in 90:
		sim.step_day()
	_expect("평시 노역으로 성벽 관리·회복", city.wall_condition > 95.0 and city.gate_condition >= 99.0,
		"성벽 80%% → %.0f%%, 필요 관리량 %.0f / 노역 %.0f" % [city.wall_condition, Walls.upkeep_need(city), city.daily.work])


## 방어건물을 짓는 동안은 성벽이 서서히 낡고, 성문은 거의 안 낡음
func _check_building_decay() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[0]
	city.gold = 1e6
	_order_walls(world, 0, 5)
	for d in 120:
		sim.step_day()
	_expect("공사 중엔 성벽이 낡음", city.wall_condition < 90.0, "120일 뒤 성벽 %.1f%%" % city.wall_condition)
	_expect("성문은 거의 안 낡음", city.gate_condition > 97.0, "성문 %.1f%%" % city.gate_condition)


## 금으로 관리를 켜면 공사 중에도 낡지 않고 금이 듦
func _check_gold_upkeep() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[0]
	city.gold = 1e6
	city.wall_upkeep_gold = true
	_order_walls(world, 0, 5)
	var g := city.gold
	for d in 60:
		sim.step_day()
	_expect("금으로 관리하면 안 낡음", city.wall_condition >= 99.9, "성벽 %.1f%%, 하루 금 %.0f" % [city.wall_condition, city.daily.get("upkeep_gold", 0.0)])
	_expect("대신 금이 듦", city.daily.get("upkeep_gold", 0.0) > 0.0, "")


## 공성전: 낡은 성문은 내구도가 낮음
func _check_siege_effect() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	world.cities[1].gate_condition = 30.0
	world.cities[1].wall_condition = 20.0
	var b := SiegeBattle.create_siege(world, 0, 500, 1)
	var hp: float = b.siege.gate_hp.values()[0]
	_expect("낡은 성문은 빨리 부서짐", absf(hp - GameConfig.GATE_HP * 0.3) < 1.0, "성문 내구도 %.0f / %.0f" % [hp, GameConfig.GATE_HP])
	_expect("낡은 성벽 위 사격은 약함", Walls.shot_share(world.cities[1]) < 0.7, "사격 배율 %.2f" % Walls.shot_share(world.cities[1]))


## 성안 빈 칸에 판축성벽 n 칸 착공
func _order_walls(world: World, city_id: int, n: int) -> void:
	var m := world.cities[city_id].map
	var placed := 0
	for y in m.height:
		for x in m.width:
			if placed < n and m.is_buildable(x, y) and m.is_inside_wall(x, y):
				if ConstructionSystem.order(world, city_id, x, y, S.WALL) == "":
					placed += 1


func _expect(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
