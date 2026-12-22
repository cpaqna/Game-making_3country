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
	var ca_food := ca.food
	# 지역별 번식 + 늙어 빠짐 (사용자 결정 2026-12-20): 1년 동안 서북 목장(장안)은 늘고, 중원(진류)·강남(장사)은 줆
	var cs := world.cities[_city_id(world, "장사")]
	var saved := [ca.horses, jl.horses, cs.horses, jl.food, cs.food]
	for c in [ca, jl, cs]:
		c.food = c.census.population * 400.0  # 비축 넉넉 (새끼는 비축이 HORSE_BREED_MIN_FOOD_DAYS 넘을 때만)
	ca.horses = 300
	jl.horses = 1000
	cs.horses = 1000
	for m in 12:
		Horses.monthly(world)
	_expect("서북 목장(장안)은 1년에 크게 늚", ca.horses > 330, "300 → %d (번식 %.3f)" % [ca.horses, ca.horse_breed])
	_expect("중원(진류)은 새끼가 늙는 수보다 적어 조금 줆", jl.horses < 1000 and jl.horses > 900, "1000 → %d (번식 %.3f)" % [jl.horses, jl.horse_breed])
	_expect("강남(장사)은 새끼를 안 치고 늙어서만 줆 (한 해 약 7%)", cs.horse_breed == 0.0 and cs.horses < jl.horses and cs.horses > 900,
			"1000 → %d" % cs.horses)
	_expect("번식률은 북방이 높고 강남이 0", ca.horse_breed > world.cities[_city_id(world, "업")].horse_breed \
			and world.cities[_city_id(world, "업")].horse_breed > jl.horse_breed and jl.horse_breed > cs.horse_breed)
	ca.horses = saved[0]
	jl.horses = saved[1]
	cs.horses = saved[2]
	jl.food = saved[3]
	cs.food = saved[4]
	# 목장 한도 (2026-12-20): 인구 × HORSE_PASTURE_PER_PERSON 이상이면 더 늘지 않음
	var c1 := ca.horses
	ca.horses = int(ca.census.population * GameConfig.HORSE_PASTURE_PER_PERSON)
	var full := ca.horses
	Horses.monthly(world)
	_expect("목장이 차면 새끼를 안 침", ca.horses <= full, "한도 %d → %d" % [full, ca.horses])
	ca.horses = c1
	# 비축이 빠듯하면 새끼를 안 침 (말이 성 창고를 다 먹지 않게)
	ca.food = FoodRelief.daily_need(ca) * 30.0  # 비축을 먹는 사람(병사·문관·말) 30일분 (2026-12-22)
	Horses.monthly(world)
	_expect("비축이 빠듯하면 새끼를 안 침", ca.horses <= c1, "%d → %d (비축 %d일분)" % [c1, ca.horses, int(ca.food_reserve_days())])
	ca.food = ca_food
	var food := jl.food
	jl.food = 0.0
	Horses.monthly(world)
	_expect("굶으면 말을 잃음", jl.horses < j0, "진류 %d → %d" % [j0, jl.horses])
	jl.food = food


func _city_id(world: World, name: String) -> int:
	for c in world.cities:
		if c.name == name:
			return c.id
	return -1


## 시장에서 군주 식량으로 사기: 산지가 쌈, 한 달 한도가 있음
func _check_buy(world: World) -> void:
	var jl := world.cities[JINLIU]
	var ca := world.cities[CHANGAN]
	_expect("산지가 아니면 비쌈", Horses.price(jl) > Horses.price(ca), "진류 %d · 장안 %d" % [int(Horses.price(jl)), int(Horses.price(ca))])
	jl.food = 1000000.0
	var h0 := jl.horses
	var got := Horses.buy(jl, 30)
	_expect("말을 삼", got == 30 and jl.horses == h0 + 30 and jl.food < 1000000.0, "%d필, 식량 %d" % [got, int(jl.food)])
	got = Horses.buy(jl, 1000)
	_expect("한 달 한도", jl.horses_bought == GameConfig.HORSE_BUY_PER_MONTH, "이번 달 %d필" % jl.horses_bought)
	Horses.monthly(world)
	_expect("다음 달엔 다시 살 수 있음", Horses.can_buy(jl) == GameConfig.HORSE_BUY_PER_MONTH)
	# 말 팔기 (2026-12-20): 사는 값보다 싸게, 한 달 한도까지
	var g0 := ca.food
	var c0 := ca.horses
	var sold := Horses.sell(ca, 20)
	_expect("말을 팖", sold == 20 and ca.horses == c0 - 20 and is_equal_approx(ca.food, g0 + 20 * Horses.sell_price(ca)),
			"%d필, 식량 +%d" % [sold, int(ca.food - g0)])
	_expect("파는 값은 사는 값보다 쌈", Horses.sell_price(ca) < Horses.price(ca))
	ca.horses = 5000
	Horses.sell(ca, 5000)
	_expect("한 달에 팔 수 있는 한도", ca.horses_sold == GameConfig.HORSE_SELL_PER_MONTH, "이번 달 %d필" % ca.horses_sold)
	# AI: 목장이 넘치면 한도까지 팔고, 비축이 빠듯하면 기병 몫만 남김
	ca.horses_sold = 0
	var pasture := int(ca.census.population * GameConfig.HORSE_PASTURE_PER_PERSON)
	ca.horses = pasture + 50
	ca.food = ca.census.population * 400.0
	Horses.ai_sell(ca)
	_expect("AI: 목장이 넘치면 넘친 만큼 팖", ca.horses == maxi(pasture, int(ca.census.soldiers * GameConfig.AI_HORSE_KEEP_PER_SOLDIER)),
			"%d필 (한도 %d)" % [ca.horses, pasture])
	ca.horses_sold = 0
	ca.horses = 300
	ca.food = 0.0
	var keep := int(ca.census.soldiers * GameConfig.AI_HORSE_KEEP_PER_SOLDIER)
	Horses.ai_sell(ca)
	_expect("AI: 곡식이 빠듯하면 기병 몫만 남김", ca.horses == maxi(keep, 300 - GameConfig.HORSE_SELL_PER_MONTH), "%d필 (기병 몫 %d)" % [ca.horses, keep])
	ca.food = ca.census.population * 400.0
	ca.horses = c0
	ca.horses_sold = 0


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
	_expect("말이 백인단 하나를 다 태울 만큼만 기병", mixed != null and mixed.cavalry_count() == 100 and mixed.speed_factor() == 1.0,
		"기병 %d (말 %d 중 150명 요청)" % [mixed.cavalry_count() if mixed else 0, 200])
	WarOutcome.enter_city(world, army, JINLIU)
	_expect("돌아오면 말이 마구간으로", jl.horses == 200 - 100 + 300, "진류 말 %d필" % jl.horses)


## 물자 교환으로 말을 받음 (한 필 단위)
func _check_trade(world: World) -> void:
	var me := world.player_realm
	var q := Trade.quote(world, me, 1, "food", 5000.0, "horses")
	_expect("식량 → 말 견적은 한 필 단위", q.ok and is_equal_approx(q.amount, floorf(q.amount)) and q.amount >= 1.0, str(q.text))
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
