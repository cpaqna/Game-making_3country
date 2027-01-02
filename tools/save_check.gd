extends SceneTree
## 이 파일이 하는 일: 저장과 불러오기 점검 (2027-01-02)
##   - 저장했다 불러온 세계가 저장할 때와 한 바이트도 다르지 않은지
##   - 불러와서 이어 한 결과가 저장하지 않고 그냥 이어 한 결과와 똑같은지 (들판 전투·공성전·포위가 벌어지는 도중에도)
##   - 저장할 줄 모르는 클래스가 없는지, 깨진 파일·빈자리·자동 저장 자리
## 실행: godot --headless --path . --script res://tools/save_check.gd   (약 1분, 실패 시 종료코드 1)
##   FULL=1 을 주면 전국의 현 지도로도 점검 (1분쯤 더)

const FOLDER := "user://saves_check"
## 전투가 벌어질 때까지 기다리는 최대 일수, 불러온 뒤 견주며 이어 하는 일수
const WAIT_DAYS := 1080
const GO_ON_DAYS := 20

var _failed := 0


func _init() -> void:
	SaveGame.folder = FOLDER
	_check_files()
	_check_wars()
	if OS.get_environment("FULL") != "":
		_check_full()
	_clean()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _clean() -> void:
	for slot in SaveGame.manual_slots() + SaveGame.auto_slots():
		SaveGame.erase(slot)
	DirAccess.remove_absolute(FOLDER)


func _loop(world: World, fresh: bool) -> GameLoop:
	var g := GameLoop.new()
	g._start(world, fresh)
	return g


## 시험장으로 파일 다루기
func _check_files() -> void:
	print("[저장 파일]")
	_clean()
	var g := _loop(World.create_new(7, GameConfig.TESTBED_CITY_COUNT), true)
	var w := g.world
	_expect("빈자리", SaveGame.peek("1").is_empty() and SaveGame.latest() == "" and SaveGame.read("1") == null)
	_expect("저장", SaveGame.write(w, "1", 7), SaveGame.problem)
	var head := SaveGame.peek("1")
	_expect("목록에 날짜와 세력", head.get("date", "") == w.date_text() and head.get("realm", "") == w.realms[w.player_realm].name, str(head))
	_expect("뒤에서 쓰는 저장", SaveGame.write(w, "auto1", 7, false) and SaveGame.finish() and not SaveGame.peek("auto1").is_empty())
	_expect("자동 저장은 빈자리부터", SaveGame.next_auto() == "auto2")
	SaveGame.write(w, "auto2", 7)
	SaveGame.write(w, "auto3", 7)
	_expect("다 차면 가장 오래된 자리", SaveGame.next_auto() == "auto1" and SaveGame.latest() == "auto3", SaveGame.next_auto())
	g.simulation.step_days(3)
	SaveGame.write(w, "1", 7)
	_expect("덮어쓰기", SaveGame.peek("1").date == w.date_text())
	var bytes := FileAccess.get_file_as_bytes(SaveGame.path_of("1"))
	var f := FileAccess.open(SaveGame.path_of("2"), FileAccess.WRITE)
	f.store_buffer(bytes.slice(0, bytes.size() / 2))  # 쓰다가 끊긴 파일
	f.close()
	_expect("반만 있는 파일은 거절", SaveGame.read("2") == null and SaveGame.problem != "", SaveGame.problem)
	f = FileAccess.open(SaveGame.path_of("3"), FileAccess.WRITE)
	f.store_string("이것은 저장 파일이 아닙니다.")
	f.close()
	_expect("다른 파일은 거절", SaveGame.peek("3").has("broken") and SaveGame.read("3") == null, SaveGame.problem)
	SaveGame.erase("1")
	_expect("지우기", SaveGame.peek("1").is_empty())
	g.free()


## 현 없는 옛 지도에서 AI 끼리 싸우게 두고, 전투 종류마다 한 번씩 그 도중에 저장
func _check_wars() -> void:
	print("[전투 도중 저장]")
	var w := World.create_new(190, GameConfig.NO_COUNTIES)
	w.player_realm = -1
	var g := _loop(w, true)
	var seen := {}
	while w.today < WAIT_DAYS and seen.size() < 3:
		g.simulation.step_quarter()
		for what in _going_on(w):
			if seen.has(what):
				continue
			seen[what] = true
			for i in 7:  # 한 때의 전투 틱이 도는 가운데 (전령도 달리는 중)
				WarSystem.battle_tick(w)
			for wb in w.war.battles:
				BattleOrders.dispatch(wb.battle, 0, BattleOrders.Order.CHARGE)
			g = _compare(g, what, GO_ON_DAYS)
			w = g.world
			break
	_expect("들판 전투, 공성전, 포위를 모두 점검", seen.size() == 3, str(seen.keys()))
	g.free()


func _going_on(w: World) -> Array[String]:
	var out: Array[String] = []
	for wb in w.war.battles:
		out.append("공성전" if wb.kind == WarBattle.Kind.SIEGE else "들판 전투")
	if not w.war.blockades.is_empty():
		out.append("포위")
	return out


func _check_full() -> void:
	print("[전국의 현]")
	var w := World.create_new(190)
	w.player_realm = -1
	var g := _loop(w, true)
	while w.today < 120 and w.war.battles.is_empty():
		g.simulation.step_quarter()
	_compare(g, "전국 (군대 %d, 전투 %d)" % [w.war.armies.size(), w.war.battles.size()], 12).free()


## 저장 → 불러오기 → 두 세계를 같은 날수만큼 이어 가며 견줌. 불러온 쪽을 돌려줌
func _compare(g: GameLoop, what: String, days: int) -> GameLoop:
	var at := g.world.time_text()
	_expect("%s 도중 저장" % what, SaveGame.write(g.world, "1", 190), SaveGame.problem)
	var loaded := SaveGame.read("1")
	if loaded == null:
		_expect("불러오기", false, SaveGame.problem)
		return g
	_expect("불러온 세계가 그대로", _gap(g.world, loaded) == "", _gap(g.world, loaded))
	var h := _loop(loaded, false)
	g.simulation.step_days(days)
	h.simulation.step_days(days)
	var gap := _gap(g.world, loaded)
	_expect("%s부터 %d일 이어 한 결과가 같음" % [at, days], gap == "", gap if gap != "" else loaded.time_text())
	g.free()
	return h


## 두 세계가 처음으로 다른 곳 (같으면 "")
func _gap(a: World, b: World) -> String:
	var x := SaveCodec.new().pack(a)
	var y := SaveCodec.new().pack(b)
	if x == y:
		return ""
	var p: Dictionary = bytes_to_var(x)
	var q: Dictionary = bytes_to_var(y)
	if p.state != q.state:
		print("    무작위 계산기가 어긋남")
	for i in mini(p.table.size(), q.table.size()):
		if var_to_bytes(p.table[i]) == var_to_bytes(q.table[i]):
			continue
		for part in [1, 2]:
			if p.table[i][part] is Dictionary:
				for f: String in p.table[i][part]:
					if var_to_bytes(p.table[i][part][f]) != var_to_bytes(q.table[i][part].get(f)):
						return "%d번 %s.%s: %s / %s" % [i, p.table[i][0], f, str(p.table[i][part][f]).left(150), str(q.table[i][part].get(f)).left(150)]
		return "%d번 %s: %s / %s" % [i, p.table[i][0], str(p.table[i]).left(200), str(q.table[i]).left(200)]
	return "줄 수 %d / %d" % [p.table.size(), q.table.size()]
