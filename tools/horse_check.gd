extends SceneTree
## 말과 기병, 출정 비용(금)을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/horse_check.gd   (실패 시 종료코드 1)

const JINLIU := 0
const CHANGAN := 4
const BEIPING := 7

var failures := 0


func _init() -> void:
	var world := World.create_new(190)  # 전국 지도 (말 산지·세력이 있는 도시)
	EconomySystem.take_census(world)
	_check_start(world)
	_check_monthly(world)
	_check_buy(world)
	_check_expedition(world)
	_check_trade(world)
	_check_battle()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 시작: 말 산지(장안·북평)는 병사에 비해 말이 훨씬 많음
func _check_start(world: World) -> void:
	var jl := world.cities[JINLIU]
	var ca := world.cities[CHANGAN]
	var bp := world.cities[BEIPING]
	var share_jl := float(jl.horses) / maxi(jl.census.soldiers, 1)
	var share_ca := float(ca.horses) / maxi(ca.census.soldiers, 1)
	_expect("말 산지 표시", ca.horse_land and bp.horse_land and not jl.horse_land)
	_expect("산지는 병사 대비 말이 많음", jl.horses > 0 and share_ca > share_jl * 5,
		"진류 %d필 (병사 %d) / 장안 %d필 (병사 %d) / 북평 %d필" % [jl.horses, jl.census.soldiers, ca.horses, ca.census.soldiers, bp.horses])


## 매달: 산지만 새끼를 치고, 식량이 바닥나면 줄어듦
func _check_monthly(world: World) -> void:
	var jl := world.cities[JINLIU]
	var ca := world.cities[CHANGAN]
	var j0 := jl.horses
	var c0 := ca.horses
	Horses.monthly(world)
	_expect("산지는 새끼를 침, 다른 곳은 그대로", ca.horses > c0 and jl.horses == j0, "장안 %d → %d, 진류 %d → %d" % [c0, ca.horses, j0, jl.horses])
	var food := jl.food
	jl.food = 0.0
	Horses.monthly(world)
	_expect("굶으면 말을 잃음", jl.horses < j0, "진류 %d → %d" % [j0, jl.horses])
	jl.food = food


## 시장에서 금으로 사기: 산지가 쌈, 한 달 한도가 있음
func _check_buy(world: World) -> void:
	var jl := world.cities[JINLIU]
	var ca := world.cities[CHANGAN]
	_expect("산지가 아니면 비쌈", Horses.price(jl) > Horses.price(ca), "진류 %d · 장안 %d" % [int(Horses.price(jl)), int(Horses.price(ca))])
	jl.gold = 1000000.0
	var h0 := jl.horses
	var got := Horses.buy(jl, 30)
	_expect("말을 삼", got == 30 and jl.horses == h0 + 30 and jl.gold < 1000000.0, "%d필, 금 %d" % [got, int(jl.gold)])
	got = Horses.buy(jl, 1000)
	_expect("한 달 한도", jl.horses_bought == GameConfig.HORSE_BUY_PER_MONTH, "이번 달 %d필" % jl.horses_bought)
	Horses.monthly(world)
	_expect("다음 달엔 다시 살 수 있음", Horses.can_buy(jl) == GameConfig.HORSE_BUY_PER_MONTH)


## 출정: 말을 태운 백인단이 기병이 되고, 모두 기병이면 빨리 걷고, 돌아오면 말이 마구간으로
func _check_expedition(world: World) -> void:
	var jl := world.cities[JINLIU]
	jl.horses = 500
	jl.gold = 10.0
	_expect("금이 모자라면 출정 못 함", Expedition.dispatch(world, JINLIU, 300, 3, false, -1, 300) == null and jl.horses == 500,
		Expedition.problem(world, JINLIU, 300, 3, 300))
	jl.gold = 10000.0
	var expect_cost := 300 * (GameConfig.DISPATCH_GOLD_PER_SOLDIER + GameConfig.CAVALRY_GOLD_EXTRA)
	var army := Expedition.dispatch(world, JINLIU, 300, 3, false, -1, 300)
	_expect("기병 출정", army != null and army.cavalry_count() == 300 and army.horses() == 300 and jl.horses == 200,
		"기병 %d · 말 %d · 남은 말 %d" % [army.cavalry_count() if army else 0, army.horses() if army else 0, jl.horses])
	if army == null:
		return
	_expect("출정 비용 (기병은 더 비쌈)", is_equal_approx(jl.gold, 10000.0 - expect_cost), "금 %d 씀" % int(10000.0 - jl.gold))
	_expect("모두 기병이면 빠름", is_equal_approx(army.speed_factor(), GameConfig.CAVALRY_MARCH_FACTOR), "%.1f배" % army.speed_factor())
	_expect("말도 군량을 먹음", army.daily_food() > 300 * GameConfig.FOOD_PER_PERSON_PER_DAY * GameConfig.MARCH_FOOD_MULTIPLIER,
		"하루 %.0f" % army.daily_food())
	var mixed := Expedition.dispatch(world, JINLIU, 300, 3, false, -1, 150)
	_expect("말이 백인단 하나를 다 태울 만큼만 기병", mixed != null and mixed.cavalry_count() == 100 and mixed.speed_factor() == 1.0,
		"기병 %d (말 %d 중 150명 요청)" % [mixed.cavalry_count() if mixed else 0, 200])
	WarOutcome.enter_city(world, army, JINLIU)
	_expect("돌아오면 말이 마구간으로", jl.horses == 200 - 100 + 300, "진류 말 %d필" % jl.horses)


## 물자 교환으로 말을 받음 (한 필 단위)
func _check_trade(world: World) -> void:
	var me := world.player_realm
	var q := Trade.quote(world, me, 1, "gold", 200.0, "horses")
	_expect("금 → 말 견적은 한 필 단위", q.ok and is_equal_approx(q.amount, floorf(q.amount)) and q.amount >= 1.0, str(q.text))
	var little := Trade.quote(world, me, 1, "food", 10.0, "horses")
	_expect("말 한 필도 안 되면 거절", not little.ok, str(little.text))


## 같은 병사라도 기병이면 궁병을 상대로 들판에서 유리 (돌격). 쓰러진 기병의 말 일부도 죽음
## (사용자 결정 2026-12-13 병종: 창병 정면에는 돌격이 안 먹히므로 상대는 궁병으로 둠. 상성 전체는 troop_check)
func _check_battle() -> void:
	var ratios := []
	var lost := 0
	for mounted in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		var b := Battle.create_field(world, 0, 600, 1, 600)
		for u in b.units:
			if u.side == 1:
				u.archer = true
				u.volleys = GameConfig.ARCHER_VOLLEYS
		if mounted:
			for u in b.units:
				if u.side == 0:
					u.cavalry = true
					u.horses = u.alive_count
		b.run_to_end()
		ratios.append(float(b.killed[1]) / maxi(b.killed[0], 1))
		if mounted:
			lost = b.horses_lost[0]
			_expect("쓰러진 기병의 말 일부가 죽음", lost > 0 and lost <= b.killed[0], "전사 %d · 말 %d" % [b.killed[0], lost])
		print("   ", "진류 기병 " if mounted else "모두 보병 ", b.summary())
	_expect("궁병을 상대로 기병이면 교환비가 좋아짐", ratios[1] > ratios[0] * 1.2, "제남 전사 ÷ 진류 전사 %.2f → %.2f" % ratios)


func _expect(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
