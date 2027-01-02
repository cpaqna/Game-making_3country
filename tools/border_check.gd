extends SceneTree
## 국경 방어선 점검 도구 (2027-01-01, BorderGuard): 맞닿은 현·뒷줄 현 찾기·병사 몫·동맹이면 풀림·석 달 유지·국경 창고 먼저 채우기·가까운 성부터 보내기
## 실행: godot --headless --path . --script res://tools/border_check.gd   (전국의 현 지도, 약 40초, 실패 시 종료코드 1)

var _failed := 0
var world: World
var base := -1   # 시험할 군의 집결지
var front := -1  # 적과 맞닿은 현
var inner := -1  # 안쪽 현
var foe := -1    # 적이 가진 이웃 성


func _init() -> void:
	world = World.create_new(191)
	EconomySystem.take_census(world)
	_pick_place()
	_check_levels()
	_check_share()
	_check_muster()
	_check_relief()
	_check_months()
	_check_peace()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 나루 요충지가 없고 현이 많은 군을 골라, 바깥 이웃 성 하나만 적 땅으로, 나머지 남의 성은 모두 주인 없음으로
func _pick_place() -> void:
	for realm in world.realms:
		for b in Commandery.bases_of(world, realm.id):
			if base < 0 and Commandery.group(world, b).size() >= 8 and Commandery.soldiers(world, b) >= 200 and KeyPorts.group_garrison(world, b) == 0:
				for c in Commandery.group(world, b):
					for n in world.cities[c].neighbors:
						if world.cities[n].realm == RealmData.NONE:
							base = b
							front = c
							foe = n
	var me := world.cities[base].realm
	for c in world.cities:
		if c.realm != me:
			c.realm = RealmData.NONE
	world.cities[foe].realm = (me + 1) % world.realms.size()
	world.groups.clear()
	for c in Commandery.group(world, base):
		if BorderGuard.level(world, c) == BorderGuard.INNER:
			inner = c
	print("[자리] %s, 맞닿은 현 %s, 적 성 %s" % [Commandery.label(world, base), world.cities[front].name, world.cities[foe].name])


func _check_levels() -> void:
	print("[국경 찾기]")
	var bad := 0
	for c in Commandery.group(world, base):
		var touch: bool = world.cities[c].neighbors.has(foe)
		var behind := false
		for n in world.cities[c].neighbors:
			behind = behind or (world.cities[n].realm == world.cities[c].realm and world.cities[n].neighbors.has(foe))
		var right := BorderGuard.FRONT if touch else (BorderGuard.SECOND if behind else BorderGuard.INNER)
		bad += 1 if BorderGuard.level(world, c) != right else 0
	_expect("맞닿은 현·뒷줄 현·안쪽 현이 맞음", bad == 0 and BorderGuard.level(world, front) == BorderGuard.FRONT and inner >= 0)


## 백성 어른 한 명에 병사 몇 명인지
func _density(c: int) -> float:
	var n: Dictionary = world.cities[c].census
	return float(n.soldiers) / maxf(int(n.adults) - int(n.soldiers), 1.0)


func _check_share() -> void:
	print("[병사 나누기]")
	var total := Commandery.soldiers(world, base)
	var sum := 0.0
	for c in Commandery.group(world, base):
		sum += Commandery.want(world, c, total)
	_expect("현마다의 몫을 더하면 묶음 병사 수", absf(sum - total) < 1.0, "%.1f / %d" % [sum, total])
	var people := Commandery.adults(world, base)
	var homes := float(int(world.cities[front].census.adults) - int(world.cities[front].census.soldiers))
	_expect("병사가 아주 많아도 작은 현에 다 몰리지 않음",
			Commandery.want(world, front, people) - homes / (people - total) * people <= homes * GameConfig.BORDER_MAX_SHARE + 1.0)
	var before := _density(front)
	Commandery.spread(world, base)
	EconomySystem.take_census(world, Commandery.group(world, base))
	_expect("결산일에 맞닿은 현으로 병사가 모임", _density(front) > _density(inner) * 2.0 and Commandery.soldiers(world, base) == total,
			"백성 어른 100명당 %.1f명 → %.1f명, 안쪽 현 %.1f명" % [before * 100, _density(front) * 100, _density(inner) * 100])


func _check_relief() -> void:
	print("[국경 창고]")
	# 나라 식량은 모든 목표를 채우고도 남게, 맞닿은 현과 안쪽 현만 90일분 (목표: 국경 180, 안쪽 120)
	world.realms[world.cities[base].realm].stock_days = {"border": 180.0, "small": 120.0, "medium": 120.0, "large": 120.0}
	var give: CityData = null
	for c in Realms.cities_of(world, world.cities[base].realm):
		world.cities[c].food = FoodRelief.daily_need(world.cities[c]) * (90.0 if c == front or c == inner else 300.0) + (0.0 if c == front or c == inner else 20000.0)
		if c != front and c != inner:
			give = world.cities[c]
	_expect("보낼 성이 있음", give != null)
	# 보내기 전에 잰 가장 가까운 성 (보내고 나면 배가 줄어 일수가 달라짐)
	var route := SupplyRoute.plan(world, front, world.cities[front].realm)
	var days := {}
	for c in Realms.cities_of(world, world.cities[base].realm):
		if c != front and c != inner:
			days[c] = route.best_days(c)
	var nearest: float = days.values().min()
	var sent := FoodRelief._relieve(world)
	var to_front := sent.filter(func(s: Dictionary) -> bool: return s.to == front)
	_expect("90일분 남은 국경 현에는 미리 보냄", not to_front.is_empty() or FoodRelief.daily_need(world.cities[front]) * 90.0 < GameConfig.RELIEF_MIN_AMOUNT,
			"%d대" % to_front.size())
	_expect("90일분 남은 안쪽 현에는 아직 안 보냄", sent.filter(func(s: Dictionary) -> bool: return s.to == inner).is_empty())
	if not to_front.is_empty():
		_expect("가까운 성이 보냄", float(days.get(to_front[0].from, INF)) <= nearest + 0.01,
				"%s %.1f일, 가장 가까운 성 %.1f일" % [world.cities[to_front[0].from].name, days.get(to_front[0].from, INF), nearest])


## 출정해도 국경이 비지 않는지 (사용자 요청 2027-01-02)
func _check_muster() -> void:
	print("[출정]")
	var members := Commandery.group(world, base)
	var total := Commandery.soldiers(world, base)
	var hold := Muster.kept(world, front)
	var spare := total - Muster.kept_in(world, members)
	_expect("국경 현에는 남길 수비대가 있고 안쪽 현에는 없음", hold > 0 and Muster.kept(world, inner) == 0, "%d명 / %d명" % [hold, Muster.kept(world, inner)])
	_expect("묶음 병사의 절반 넘게는 데려갈 수 있음", spare * 2 > total, "%d명 중 %d명" % [total, spare])
	var takes := Muster.shares(world, members, spare)
	_expect("수비대를 뺀 병사를 모두 보내도 국경 현에 수비대가 남음", int(world.cities[front].census.soldiers) - int(takes[front]) >= hold, "%d명 뽑힘" % takes[front])
	var n := 0
	var all := Muster.shares(world, members, total)
	for c in all:
		n += all[c]
	_expect("모두 보내라고 하면 수비대도 데려감", n == total, "%d명" % n)


## 석 달 동안 실제로 돌려도 국경의 병사가 백성으로 돌아가거나 다달이 불어나지 않는지
func _check_months() -> void:
	print("[석 달]")
	world.player_realm = world.cities[base].realm
	var was := _density(front)
	var loop := GameLoop.new()
	loop.world = world
	loop.simulation = Simulation.new(world)
	loop._register_systems()
	loop.simulation.step_days(90)
	loop.free()
	_expect("국경 병사 밀도가 그대로 높음", _density(front) > _density(inner) * 1.8 and _density(front) < was * 1.8,
			"%.1f → %.1f, 안쪽 %.1f" % [was * 100, _density(front) * 100, _density(inner) * 100])


func _check_peace() -> void:
	print("[적이 사라지면]")
	world.cities[foe].realm = RealmData.NONE
	world.groups.clear()
	_expect("모두 안쪽 현이 됨", BorderGuard.level(world, front) == BorderGuard.INNER)
