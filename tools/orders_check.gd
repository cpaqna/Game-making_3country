extends SceneTree
## 전령 명령을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/orders_check.gd

const O := BattleOrders.Order
const S := CityMap.Structure
var failures := 0


func _init() -> void:
	_check_delay()
	_check_hold()
	_check_withdraw()
	_check_fill()
	_check_burn()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 전령은 본진에서 달려가므로, 가까운 부대부터 차례로 명령이 바뀜
func _check_delay() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var b := Battle.create_field(world, 0, 2000, 1, 1000)
	var sent := BattleOrders.dispatch(b, 0, O.HOLD)
	var got := {}
	while got.size() < sent and b.tick < 60:
		b.step()
		for c in b.companies:  # 전령은 백인단마다 하나, 닿으면 그 백인단의 십들이 따름
			if c.side == 0 and not got.has(c) and c.squads.any(func(q: BattleUnit) -> bool: return q.order == O.HOLD):
				got[c] = b.tick
	var ticks := got.values()
	ticks.sort()
	_expect("전령 도착 시간차", sent == 20 and ticks.size() == sent and ticks[0] >= 1 and ticks[-1] > ticks[0],
			"전령 %d명, 첫 도착 %d틱, 마지막 %d틱" % [sent, ticks[0], ticks[-1]])


## 수비측이 진형 사수하면 공격측이 다가와서 싸우고, 받는 피해가 줄어 교환비가 좋아짐
func _check_hold() -> void:
	var ratios := []
	for hold in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var b := Battle.create_field(world, 0, 1000, 1, 1000)
		if hold:
			for u in b.units:
				if u.side == 1:
					BattleOrders.apply(u, O.HOLD)
		b.run_to_end()
		ratios.append(float(b.killed[0]) / maxi(b.killed[1], 1))
		print("   ", "사수 " if hold else "보통 ", b.summary())
	_expect("진형 사수 → 교환비 개선", ratios[1] > ratios[0], "공격측 전사 ÷ 수비측 전사 %.2f → %.2f" % ratios)


## 질 것 같을 때 후퇴 명령을 내리면 살아 돌아오는 병사가 많음
func _check_withdraw() -> void:
	var escaped := []
	for withdraw in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var b := Battle.create_field(world, 1, 600, 0, 2000)  # 제남 600 vs 진류 2,000 (질 싸움)
		for t in 35:  # 맞붙기 조금 전에 결정 (전령이 가는 시간 + 지휘관 통솔만큼 따르는 시간이 걸림)
			b.step()
		if withdraw:
			BattleOrders.dispatch(b, 0, O.WITHDRAW)
		b.run_to_end()
		escaped.append(b.escaped[0])
	_expect("후퇴 명령 → 생존 귀환 증가", escaped[1] > escaped[0], "제남 귀환 %d → %d명" % escaped)


## 해자 매립 명령: 더 많은 부대가 가담해 빨리 메움
func _check_fill() -> void:
	var ticks := []
	for fill in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var b := SiegeBattle.create_siege(world, 0, 2000, 2)
		if fill:
			for u in b.units:
				if u.side == 0:
					BattleOrders.apply(u, O.FILL)
		while not b.moat_filled and not b.finished:
			b.step()
		ticks.append(b.tick)
	_expect("해자 매립 명령 → 빨리 메움", ticks[1] < ticks[0], "매립까지 %d틱 → %d틱" % ticks)


## 성 밖 방화: 성 밖 건물이 영구히 사라지고, 근처 공격측이 불길에 피해
func _check_burn() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var farms_before: int = world.cities[2].map.count_structures().get(S.FARMLAND, 0)
	var b := SiegeBattle.create_siege(world, 0, 2000, 2)
	for t in 5:
		b.step()
	var killed_before: int = b.killed[0]
	var morale_before := b.units[0].morale
	b.burn_outside()
	for t in GameConfig.FIRE_TICKS:
		b.step()
	var farms_after: int = world.cities[2].map.count_structures().get(S.FARMLAND, 0)
	_expect("성 밖 방화 → 건물 불탐", b.burned_tiles > 0 and farms_after < farms_before,
			"불탄 칸 %d, 평원 농지 %d → %d칸" % [b.burned_tiles, farms_before, farms_after])
	_expect("불길에 공격측 피해", b.killed[0] > killed_before or b.units[0].morale < morale_before,
			"공격측 전사 %d → %d, 첫 부대 사기 %.0f → %.0f" % [killed_before, b.killed[0], morale_before, b.units[0].morale])


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
