extends SceneTree
## 말과 기병, 출정 비용(식량), 말 값(산지에서 멀수록 비쌈)을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/horse_check.gd   (실패 시 종료코드 1)

const JINLIU := 0
const CHANGAN := 4
const BEIPING := 7

var failures := 0


func _init() -> void:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)  # 전국 지도 (말 산지·세력이 있는 도시)
	EconomySystem.take_census(world)
	_check_start(world)
	_check_monthly(world)
	_check_buy(world)
	_check_expedition(world)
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


## 매달: 군주 말은 새끼를 치지 않고 늙어서만 줆, 식량이 바닥나면 더 줆 (2026-12-22)
func _check_monthly(world: World) -> void:
	var jl := world.cities[JINLIU]
	var ca := world.cities[CHANGAN]
	var saved := [ca.horses, jl.horses, ca.food, jl.food]
	for c in [ca, jl]:
		c.food = c.census.population * 400.0
	ca.horses = 1000
	jl.horses = 1000
	for m in 12:
		Horses.monthly(world)
	_expect("말 산지(장안)도 새끼를 치지 않고 늙어서만 줆 (한 해 약 7%)", ca.horses < 1000 and ca.horses > 900, "1000 → %d" % ca.horses)
	_expect("중원(진류)도 같음", jl.horses < 1000 and jl.horses > 900, "1000 → %d" % jl.horses)
	ca.horses = saved[0]
	ca.food = saved[2]
	jl.horses = saved[1]
	var j0 := jl.horses
	jl.food = 0.0
	Horses.monthly(world)
	_expect("굶으면 말을 잃음", jl.horses < j0, "진류 %d → %d" % [j0, jl.horses])
	jl.food = saved[3]


func _city_id(world: World, name: String) -> int:
	for c in world.cities:
		if c.name == name:
			return c.id
	return -1


## 시장에서 군주 식량으로 사기: 산지에서 멀수록 비쌈, 한 달 한도, AI 는 기병 몫까지 (2026-12-22)
func _check_buy(world: World) -> void:
	var jl := world.cities[JINLIU]
	var ca := world.cities[CHANGAN]
	var bp := world.cities[BEIPING]
	var ye := world.cities[_city_id(world, "업")]
	var cs := world.cities[_city_id(world, "장사")]
	_expect("말 산지(장안·북평)가 가장 쌈", is_equal_approx(Horses.price(ca), GameConfig.HORSE_FOOD_COST) and is_equal_approx(Horses.price(bp), GameConfig.HORSE_FOOD_COST),
			"장안 %d · 북평 %d" % [int(Horses.price(ca)), int(Horses.price(bp))])
	_expect("산지에서 멀수록 비쌈: 장안 < 업·진류 < 장사", Horses.price(ca) < Horses.price(ye) and Horses.price(ye) < Horses.price(cs) \
			and Horses.price(jl) < Horses.price(cs) and cs.horse_price_mult <= GameConfig.HORSE_PRICE_MAX_MULT,
			"업 %d · 진류 %d · 장사 %d" % [int(Horses.price(ye)), int(Horses.price(jl)), int(Horses.price(cs))])
	jl.food = 1000000.0
	var h0 := jl.horses
	var got := Horses.buy(jl, 30)
	_expect("말을 사면 바로 그 성으로", got == 30 and jl.horses == h0 + 30 and is_equal_approx(jl.food, 1000000.0 - 30 * Horses.price(jl)),
			"%d필, 식량 %d" % [got, int(jl.food)])
	got = Horses.buy(jl, 1000)
	_expect("한 달 한도", jl.horses_bought == GameConfig.HORSE_BUY_PER_MONTH, "이번 달 %d필" % jl.horses_bought)
	Horses.monthly(world)
	_expect("다음 달엔 다시 살 수 있음", Horses.can_buy(jl) == GameConfig.HORSE_BUY_PER_MONTH)
	# AI: 비축이 넉넉하면 기병 몫까지, 값이 싼 산지는 더 많이 삼
	ca.horses = 0
	jl.horses = 0
	ca.food = ca.census.population * 400.0
	Horses.ai_buy(ca)
	Horses.ai_buy(jl)
	_expect("AI: 비축이 넉넉하면 말을 삼", ca.horses > 0 and jl.horses > 0, "장안 %d필 · 진류 %d필" % [ca.horses, jl.horses])
	var want_ca: float = ca.census.soldiers * GameConfig.AI_HORSE_PER_SOLDIER
	var want_jl: float = jl.census.soldiers * GameConfig.AI_HORSE_PER_SOLDIER / jl.horse_price_mult
	_expect("AI: 값이 비싼 곳은 병사 대비 덜 삼", want_jl / maxf(jl.census.soldiers, 1.0) < want_ca / maxf(ca.census.soldiers, 1.0))
	ca.horses_bought = 0
	ca.horses = 0
	ca.food = 10.0
	_expect("AI: 비축이 빠듯하면 안 삼", Horses.ai_buy(ca) == 0)
	ca.food = ca.census.population * 400.0
	ca.horses = 300
	ca.horses_bought = 0
	jl.horses_bought = 0


## 출정: 말을 태운 백인단이 기병이 되고, 모두 기병이면 빨리 걷고, 돌아오면 말이 마구간으로
func _check_expedition(world: World) -> void:
	var jl := world.cities[JINLIU]
	jl.horses = 500
	jl.food = 10.0
	_expect("식량이 모자라면 출정 못 함", Expedition.dispatch(world, JINLIU, 300, 3, false, -1, 300) == null and jl.horses == 500,
		Expedition.problem(world, JINLIU, 300, 3, 300))
	jl.food = 100000.0
	var expect_cost := 300 * (GameConfig.DISPATCH_FOOD_PER_SOLDIER + GameConfig.CAVALRY_FOOD_EXTRA)
	var army := Expedition.dispatch(world, JINLIU, 300, 3, false, -1, 300)
	_expect("기병 출정", army != null and army.cavalry_count() == 300 and army.horses() == 300 and jl.horses == 200,
		"기병 %d · 말 %d · 남은 말 %d" % [army.cavalry_count() if army else 0, army.horses() if army else 0, jl.horses])
	if army == null:
		return
	var paid := 100000.0 - jl.food - army.food  # 군량은 따로 싣고 감
	_expect("출정 비용 (기병은 더 비쌈)", is_equal_approx(paid, expect_cost), "식량 %d 씀" % int(paid))
	_expect("모두 기병이면 빠름", is_equal_approx(army.speed_factor(), GameConfig.CAVALRY_MARCH_FACTOR), "%.1f배" % army.speed_factor())
	_expect("말도 군량을 먹음", army.daily_food() > 300 * GameConfig.FOOD_PER_PERSON_PER_DAY * GameConfig.MARCH_FOOD_MULTIPLIER,
		"하루 %.0f" % army.daily_food())
	var mixed := Expedition.dispatch(world, JINLIU, 300, 3, false, -1, 150)
	_expect("백 명으로 나누어떨어지지 않아도 고른 만큼 기병 (2027-01-02)", mixed != null and mixed.cavalry_count() == 150 and mixed.speed_factor() == 1.0,
		"기병 %d (말 %d 중 150명 요청)" % [mixed.cavalry_count() if mixed else 0, 200])
	WarOutcome.enter_city(world, army, JINLIU)
	_expect("돌아오면 말이 마구간으로", jl.horses == 200 - 150 + 300, "진류 말 %d필" % jl.horses)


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
