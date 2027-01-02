extends SceneTree
## 같은 성을 노린 두 세력 점검 도구 (2027-01-02, 사용자: "유총군이 먼저 포위를 했거든. 그럼 조조가 도착하면 유총군을 쳐야 되잖아").
## 먼저 온 포위군과 야전·이기면 내 포위·지면 물러남·포위군 여럿과 차례로·동맹은 합류·AI 가 모자라면 돌아감·빈 성도 먼저 싸움
## 실행: godot --headless --path . --script res://tools/contest_check.gd   (약 30초, 실패 시 종료코드 1)
##
## 전국 지도(seed 190): 주인 없는 영천(14)을 낙양(3) 세력이 먼저 둘러싸고, 진류(0, 플레이어)가 뒤따라 옴.

const JINLIU := 0
const LUOYANG := 3
const YINGCHUAN := 14

var _failed := 0


func _init() -> void:
	_check_win()
	_check_lose()
	_check_two_besiegers()
	_check_ally()
	_check_ai_weak()
	_check_empty_city()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 전쟁만 도는 세계. 함락 운이 끼어들지 않게 영천에 수비 병사와 곡식을 넉넉히 둠
func _new_world() -> Array:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var sim := Simulation.new(world)
	sim.add_system(WarSystem.new())
	world.cities[YINGCHUAN].food = 1.0e7
	world.cities[YINGCHUAN].census.soldiers = 400  # 강습할 만큼 만만하지 않게 (인구 조사 시스템을 안 넣어 값이 그대로 남음)
	return [world, sim]


## src 의 병사 count 명이 이미 영천 앞에 닿은 것으로 함 (걷는 날을 기다리지 않게)
func _arrive(world: World, src: int, count: int) -> Army:
	var army := Expedition.dispatch(world, src, count, YINGCHUAN)
	army.state = Army.State.MARCH
	army.leg = army.path.size() - 1
	army.progress = 0.0
	WarSystem._arrive(world, army, YINGCHUAN)
	for b in world.war.blockades:
		b.last_sally_day = world.today  # 성안 병사의 출격은 여기서 보지 않음
	return army


func _foe_of(world: World, army: Army) -> Army:
	for wb in world.war.battles:
		if wb.kind == WarBattle.Kind.FIELD and wb.armies.has(army):
			return wb.armies[1] if wb.armies[0] == army else wb.armies[0]
	return null


func _finish(world: World, sim: Simulation) -> void:
	for d in 10:
		sim.step_day()
		if world.war.battles.is_empty():
			return


func _check_win() -> void:
	print("[뒤에 온 쪽이 이김] 낙양 100명 포위 ← 진류 600명")
	var pair := _new_world()
	var world: World = pair[0]
	var first := _arrive(world, LUOYANG, 100)
	_expect("낙양군이 먼저 포위", first.state == Army.State.BLOCKADE)
	var second := _arrive(world, JINLIU, 600)
	_expect("닿은 날 바로 포위군과 야전", _foe_of(world, second) == first and second.state == Army.State.BATTLE,
			Army.STATE_NAMES[second.state])
	_finish(world, pair[1])
	var b := world.war.blockade_at(YINGCHUAN)
	_expect("이긴 진류군이 성을 둘러쌈", second.state == Army.State.BLOCKADE and b != null and b.armies == ([second] as Array[Army]),
			Army.STATE_NAMES[second.state])
	_expect("포위 날짜는 새로 셈", b != null and b.days(world) <= 1)
	_expect("진 낙양군은 물러나거나 전멸", first.mission == Army.Mission.RETURN or first.state == Army.State.DONE)


func _check_lose() -> void:
	print("[먼저 온 쪽이 이김] 낙양 700명 포위 ← 진류(플레이어) 100명")
	var pair := _new_world()
	var world: World = pair[0]
	var first := _arrive(world, LUOYANG, 700)
	var b := world.war.blockade_at(YINGCHUAN)
	var second := _arrive(world, JINLIU, 100)
	_expect("플레이어 군대는 모자라도 싸움", _foe_of(world, second) == first)
	_finish(world, pair[1])
	_expect("낙양군은 다시 포위", first.state == Army.State.BLOCKADE and world.war.blockade_at(YINGCHUAN) == b)
	_expect("진 진류군은 물러나거나 전멸", second.mission == Army.Mission.RETURN or second.state == Army.State.DONE)


func _check_two_besiegers() -> void:
	print("[포위군 둘] 낙양 100명 + 50명 ← 진류 800명")
	var pair := _new_world()
	var world: World = pair[0]
	var big := _arrive(world, LUOYANG, 100)
	var small := _arrive(world, LUOYANG, 50)
	var mine := _arrive(world, JINLIU, 800)
	_expect("큰 포위군부터", _foe_of(world, mine) == big)
	var then := false
	for d in 15:
		pair[1].step_day()
		then = then or _foe_of(world, mine) == small
		if mine.state == Army.State.BLOCKADE:
			break
	_expect("이긴 뒤 남은 포위군과 또 싸움", then)
	_expect("모두 물리치고 성을 둘러쌈", mine.state == Army.State.BLOCKADE, Army.STATE_NAMES[mine.state])


func _check_ally() -> void:
	print("[동맹] 낙양과 진류가 동맹")
	var pair := _new_world()
	var world: World = pair[0]
	Alliances.make(world, world.cities[JINLIU].realm, world.cities[LUOYANG].realm)
	var first := _arrive(world, LUOYANG, 100)
	var second := _arrive(world, JINLIU, 100)
	_expect("싸우지 않고 함께 포위", world.war.battles.is_empty() and world.war.blockade_at(YINGCHUAN).armies.size() == 2)
	# 지키는 사람이 사라진 성에 우리 편 군대가 더 오면 먼저 온 포위군도 남겨지지 않음
	_empty(world)
	_arrive(world, JINLIU, 100)
	_expect("성이 떨어지면 함께 포위하던 군대도 정리", first.state != Army.State.BLOCKADE and second.state != Army.State.BLOCKADE
			and world.war.blockade_at(YINGCHUAN) == null, "%s · %s" % [Army.STATE_NAMES[first.state], Army.STATE_NAMES[second.state]])


func _check_ai_weak() -> void:
	print("[AI 가 뒤에 옴] 진류 600명 포위 ← 낙양")
	var pair := _new_world()
	var world: World = pair[0]
	_arrive(world, JINLIU, 600)
	var weak := _arrive(world, LUOYANG, 100)
	_expect("많이 모자라면 돌아감", world.war.battles.is_empty() and weak.mission == Army.Mission.RETURN)
	var strong := _arrive(world, LUOYANG, 500)
	_expect("해 볼 만하면 싸움", _foe_of(world, strong) != null)


func _check_empty_city() -> void:
	print("[지키는 사람이 없는 성] 포위군을 두고 몰래 들어가지 않음")
	var pair := _new_world()
	var world: World = pair[0]
	var first := _arrive(world, LUOYANG, 100)
	_empty(world)
	var second := _arrive(world, JINLIU, 300)
	_expect("성보다 포위군과 먼저 싸움", _foe_of(world, second) == first and world.cities[YINGCHUAN].realm == RealmData.NONE)


## 영천에 지키는 사람이 없는 것으로 함
func _empty(world: World) -> void:
	world.cities[YINGCHUAN].census.soldiers = 0
	world.cities[YINGCHUAN].census.farmers = 0
	world.cities[YINGCHUAN].census.population = 0
