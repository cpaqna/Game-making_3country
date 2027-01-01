extends SceneTree
## 비축 정책 점검 도구 (2027-01-01, StockPolicy·StockSteward): 성 종류마다 일수·예외·국경 중성·모자랄 때 고르게 줄이기·나라 식량 셈·이송·대사농의 알림·AI 일수
## 실행: godot --headless --path . --script res://tools/stock_check.gd   (전국의 현 지도, 약 30초, 실패 시 종료코드 1)

var _failed := 0
var world: World
var me := -1
var realm: RealmData


func _init() -> void:
	world = World.create_new(191)
	EconomySystem.take_census(world)
	# 성이 가장 많은 세력을 플레이어로
	for r in world.realms:
		if me < 0 or Realms.cities_of(world, r.id).size() > Realms.cities_of(world, me).size():
			me = r.id
	world.player_realm = me
	realm = world.realms[me]
	_check_days()
	_check_short()
	_check_outlook()
	_check_relief()
	_check_steward()
	_check_ai()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _mine() -> Array[int]:
	return Realms.cities_of(world, me)


## 모든 내 성에 목표의 share 배를 쌓음
func _fill_all(share: float) -> void:
	for c in _mine():
		world.cities[c].food = StockPolicy.want(world, world.cities[c]) * share
	StockPolicy.changed(world, me)


func _check_days() -> void:
	print("[일수]")
	realm.stock_days = {"border": 200.0, "small": 50.0, "medium": 100.0, "large": 300.0}
	var bad := 0
	var seen := {}
	for c in _mine():
		var city := world.cities[c]
		var own: float = [50.0, 100.0, 300.0][city.map.castle]
		var right := maxf(own, 200.0) if BorderGuard.level(world, c) != BorderGuard.INNER else own
		seen[StockPolicy.key_of(world, city)] = true
		bad += 1 if StockPolicy.days_of(world, city) != right else 0
	_expect("크기와 국경에 맞는 일수 (국경 중성·대성은 많은 쪽)", bad == 0 and seen.size() >= 3, "%d곳, 종류 %s" % [_mine().size(), seen.keys()])
	var one := world.cities[_mine()[0]]
	one.stock_days = 20.0
	_expect("따로 정한 성은 정책과 상관없음", StockPolicy.days_of(world, one) == 20.0)
	one.stock_days = -1.0
	_expect("창고 한도를 넘게는 안 쌓음", StockPolicy.want(world, one, {"border": 1e7, "small": 1e7, "medium": 1e7, "large": 1e7}) <= float(one.facilities.food_capacity))
	realm.stock_days = StockPolicy.default_days()


func _check_short() -> void:
	print("[모자랄 때]")
	_fill_all(0.5)
	var total := 0.0
	var goal := 0.0
	for c in _mine():
		total += world.cities[c].food
		goal += StockPolicy.goal(world, world.cities[c])
	_expect("반만 있으면 모든 성의 목표가 반", absf(StockPolicy.fill(world, me) - 0.5) < 0.01 and absf(goal - total) < total * 0.01,
			"%d%%, 목표 합 %d / 가진 것 %d" % [int(StockPolicy.fill(world, me) * 100), int(goal), int(total)])
	_fill_all(2.0)
	_expect("넉넉하면 목표 그대로", StockPolicy.fill(world, me) == 1.0)


func _check_outlook() -> void:
	print("[나라 식량 셈]")
	_fill_all(1.5)
	var now := StockPolicy.outlook(world, me)
	var year := StockPolicy.outlook(world, me, {"border": 360.0, "small": 360.0, "medium": 360.0, "large": 360.0})
	_expect("모두 1년치로 바꿔 보면 모자람을 미리 앎", now.have >= now.need and year.have < year.need and year.fill < 1.0,
			"가진 것 %d, 지금 목표 %d, 1년치 %d (%d%%)" % [int(now.have), int(now.need), int(year.need), int(year.fill * 100)])
	_expect("미리 셈해도 정책은 그대로", realm.stock_days == StockPolicy.default_days())
	realm.food_log = [now.have + now.have * 0.1, now.have]
	var o := StockPolicy.outlook(world, me)
	_expect("지난 한 달 변동과 남은 달", o.known and absf(o.month + now.have * 0.1) < 1.0 and absf(StockPolicy.months_left(o) - (o.have - o.need) / (now.have * 0.1)) < 0.01,
			"변동 %d, %.1f달 뒤" % [int(o.month), StockPolicy.months_left(o)])


## 반만 있는 나라에서 한 성이 비면 목표(줄어든 몫)까지 받고, 보내는 성도 제 목표는 남김
func _check_relief() -> void:
	print("[이송]")
	_fill_all(0.6)
	var poor := -1
	for c in _mine():
		if poor < 0 and StockPolicy.want(world, world.cities[c]) > 20000.0:
			poor = c
	world.cities[poor].food = 0.0
	for c in _mine():  # 군의 중심 성들은 조금 더 가짐 (나라 전체로는 그래도 모자람)
		if c != poor and world.cities[c].map.castle != CastleClass.SMALL:
			world.cities[c].food *= 1.5
	StockPolicy.changed(world, me)
	var sent := FoodRelief._relieve(world).filter(func(s: Dictionary) -> bool: return s.to == poor)
	var left := true
	for s in sent:
		left = left and world.cities[s.from].food >= StockPolicy.goal(world, world.cities[s.from]) * 0.8
	_expect("나라가 모자라도 빈 성은 받음", not sent.is_empty(), "%s, %d대" % [world.cities[poor].name, sent.size()])
	_expect("보낸 성도 제 목표 가까이 남김", left)
	world.war.armies.clear()


func _reports() -> int:
	return world.war.reports.filter(func(r: Dictionary) -> bool: return str(r.text).contains("대사농")).size()


func _check_steward() -> void:
	print("[대사농]")
	_fill_all(2.0)
	realm.food_log = []
	StockSteward.monthly(world)
	var id := realm.steward
	_expect("문관 가운데 대사농을 뽑음", id >= 0 and world.store.role[id] == PopulationStore.Role.OFFICIAL and id != realm.ruler_id, StockSteward.title(world, realm))
	_expect("넉넉하면 알리지 않음", _reports() == 0)
	for c in _mine():
		world.cities[c].food *= 0.35
	StockSteward.monthly(world)
	_expect("못 지키게 되면 대사농 이름으로 알림", _reports() == 1 and str(world.war.reports[0].text).begins_with("대사농"), str(world.war.reports[0].text))
	StockSteward.monthly(world)
	_expect("같은 형편이면 되풀이하지 않음", _reports() == 1)
	for c in _mine():
		world.cities[c].food *= 0.5
	StockSteward.monthly(world)
	_expect("더 나빠지면 다시 알림", _reports() == 2)
	_fill_all(0.5)
	StockSteward.monthly(world)
	_expect("모자란 줄 알고 정한 정책은 바로 알리지 않음", _reports() == 2)
	_fill_all(1.2)
	var have: float = StockPolicy.outlook(world, me).have
	realm.food_log = [have * 1.1, have]
	StockSteward.monthly(world)
	_expect("석 달 안에 모자랄 것 같으면 미리 알림", _reports() == 3, str(world.war.reports[0].text))
	world.store.set_role(id, PopulationStore.Role.FARMER, world.today)
	StockSteward.monthly(world)
	_expect("자리를 떠나면 다시 뽑음", realm.steward != id)


func _check_ai() -> void:
	print("[AI]")
	realm.food_log = []
	realm.stock_days = StockPolicy.default_days()
	_fill_all(1.0)
	StockPolicy.plan_ai(world, realm)
	var poor: Dictionary = realm.stock_days.duplicate()
	var o := StockPolicy.outlook(world, me)
	_expect("AI 는 가진 식량으로 채울 수 있게 정함", o.have >= o.need, "%s, %d%%" % [poor, int(o.fill * 100)])
	realm.stock_days = StockPolicy.default_days()
	_fill_all(3.0)
	StockPolicy.plan_ai(world, realm)
	_expect("넉넉하면 더 쌓고 국경이 가장 많음", realm.stock_days["small"] > poor["small"] and realm.stock_days["border"] >= realm.stock_days["large"], str(realm.stock_days))
