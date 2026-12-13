extends SceneTree
## 상인 행렬(상단)을 화면 없이 점검하는 도구입니다. 전국 지도를 씁니다.
## 실행: godot --headless --path . --script res://tools/merchant_check.gd  (실패 시 종료코드 1)

var failures := 0


func _init() -> void:
	_check_round_trip()
	_check_war_cuts_trade()
	_check_price()
	_check_robbery()
	_check_blocked_road()
	_check_ai_trade_reason()
	_check_year()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])


## 식량이 모자란 진류를 만든 세계 (상단을 보낼 금은 넉넉히)
func _hungry_world() -> World:
	var world := World.create_new(190)
	EconomySystem.take_census(world)
	var home := world.cities[0]
	home.food = FoodRelief.daily_need(home) * 60.0
	home.gold = 50000.0
	return world


## 상단이 사러 가서 곡식을 싣고 돌아오고, 들여온 만큼 인구 한계가 늘어남
func _check_round_trip() -> void:
	var world := _hungry_world()
	var home := world.cities[0]
	var gold0 := home.gold
	Merchants.monthly(world)
	var n := world.trade.count_from(0)
	_expect("곡식이 모자란 상업 도시가 상단을 보냄", n >= 1 and n <= Merchants.max_caravans(home) and home.gold < gold0,
		"상단 %d개 (최대 %d), 금 %d → %d" % [n, Merchants.max_caravans(home), int(gold0), int(home.gold)])
	if n == 0:
		return
	var c: Caravan = world.trade.caravans[0]
	var seller := world.cities[c.seller_city]
	var s_food := seller.food
	var s_gold := seller.gold
	var food0 := home.food
	var days := 0
	while not world.trade.caravans.is_empty() and days < 200:
		world.today += 1
		Merchants.daily(world)
		days += 1
	_expect("곡식을 싣고 돌아옴", home.food > food0 and home.imported_month > 0.0,
		"%s → %s, %d일 걸림, 들여온 곡식 %d" % [home.name, seller.name, days, int(home.imported_month)])
	_expect("파는 성은 곡식을 내주고 금을 벎", seller.food < s_food and seller.gold > s_gold,
		"%s 곡식 %d → %d, 금 %d → %d" % [seller.name, int(s_food), int(seller.food), int(s_gold), int(seller.gold)])
	var land := home.land_cap
	Merchants.monthly(world)
	NaturalGrowth.update_pop_cap(home)
	_expect("사 오는 곡식만큼 인구 한계가 늘어남", home.pop_cap > land and home.import_rate > 0.0,
		"땅 한계 %d → 인구 한계 %d (하루 %d)" % [land, home.pop_cap, int(home.import_rate)])


## 싸우는(최근에 싸운) 세력과는 거래하지 않음 → 그 세력 성에서는 사지 않음
func _check_war_cuts_trade() -> void:
	var world := _hungry_world()
	var home := world.cities[0]
	Merchants.monthly(world)
	var first: Caravan = world.trade.caravans[0] if not world.trade.caravans.is_empty() else null
	if first == null:
		_expect("첫 상단", false, "없음")
		return
	var seller_realm := world.cities[first.seller_city].realm
	if seller_realm == home.realm or seller_realm < 0:
		# 같은 세력·공백지에서 사면, 다른 세력 성 하나를 골라 그 세력과 전쟁을 적고 확인
		for c in world.cities:
			if c.realm >= 0 and c.realm != home.realm:
				seller_realm = c.realm
				break
	var world2 := _hungry_world()
	world2.diplomacy.mark_war(world2.cities[0].realm, seller_realm, world2.today)
	Merchants.monthly(world2)
	var bad := 0
	for c in world2.trade.caravans:
		if c.realm != home.realm:
			continue  # 다른 세력 상단은 그 세력과 거래할 수 있음
		if world2.cities[c.seller_city].realm == seller_realm:
			bad += 1
		for node in c.path:
			if world2.cities[node].realm == seller_realm:
				bad += 1
	_expect("싸운 세력 성에서는 사지도, 지나가지도 않음", bad == 0 and not Merchants.can_trade(world2, home.realm, seller_realm),
		"%s와 전쟁 → 상단 %d개, 그 세력 성 거치는 일 %d" % [Realms.realm_name(world2, seller_realm), world2.trade.caravans.size(), bad])
	world2.today += GameConfig.TRADE_WAR_MEMORY_DAYS + 1
	_expect("한동안 싸우지 않으면 다시 거래", Merchants.can_trade(world2, home.realm, seller_realm), "")


## 동맹은 이윤 없이 싸게
func _check_price() -> void:
	var world := World.create_new(190)
	var a := world.cities[0].realm
	var b := -1
	for c in world.cities:
		if c.realm >= 0 and c.realm != a:
			b = c.realm
	var stranger := Merchants.price(world, a, b)
	world.diplomacy.alliances.append({"a": mini(a, b), "b": maxi(a, b), "until": world.today + 999, "since": world.today})
	var ally := Merchants.price(world, a, b)
	_expect("동맹은 곡식을 싸게 삼", ally < stranger, "동맹 %.3f vs 남 %.3f 금" % [ally, stranger])


## 거래가 끊긴 세력의 군대와 길에서 마주치면 약탈당함 (곡식은 그 군대 군량으로)
func _check_robbery() -> void:
	var world := _hungry_world()
	Merchants.monthly(world)
	if world.trade.caravans.is_empty():
		_expect("약탈 시험용 상단", false, "없음")
		return
	var c: Caravan = world.trade.caravans[0]
	# 돌아오는 중으로 만들어 곡식을 실음
	c.leg_state = Caravan.Leg.RETURNING
	c.food = 15000.0
	var enemy := -1
	for city in world.cities:
		if city.realm >= 0 and city.realm != c.realm:
			enemy = city.realm
	world.diplomacy.mark_war(c.realm, enemy, world.today)
	var army := Army.new()
	army.realm = enemy
	army.path = [c.to_city(), c.from_city()] as Array[int]
	army.progress = 0.9
	army.prev_road_t = army.road_t()
	army.state = Army.State.MARCH
	world.war.armies.append(army)
	var serial := world.war.report_serial
	for d in 30:
		world.today += 1
		army.prev_road_t = army.road_t()
		army.progress = maxf(army.progress - 0.05, 0.0)
		Merchants.daily(world)
		if c.leg_state == Caravan.Leg.DONE:
			break
	var robbed: int = world.cities[c.home_city].this_year.robbed
	_expect("적군과 마주친 상단은 약탈당함", robbed >= 1 and army.food >= 15000.0,
		"약탈 %d건, 적군 군량 %d" % [robbed, int(army.food)])
	if c.realm == world.player_realm:
		_expect("내 상단이 약탈당하면 알림", world.war.report_serial > serial, "")


## 가는 길의 도시가 거래가 끊긴 세력 손에 넘어가 있으면 되돌아옴 (금은 그대로 가져옴)
func _check_blocked_road() -> void:
	var world := _hungry_world()
	var home := world.cities[0]
	# 두 도시 이상을 거치는 먼 길을 골라 상단을 직접 만듦
	var path: Array[int] = []
	for s in world.cities:
		var p := Realms.find_path(world, 0, s.id)
		if p.size() >= 3:
			path = p
			break
	var c := Caravan.new()
	c.realm = home.realm
	c.home_city = 0
	c.seller_city = path[-1]
	c.path = path
	c.gold = 1000.0
	c.price = GameConfig.GRAIN_PRICE
	world.trade.caravans.append(c)
	var middle := world.cities[path[1]]
	var enemy := -1
	for city in world.cities:
		if city.realm >= 0 and city.realm != c.realm and not world.diplomacy.friendly(city.realm, c.realm):
			enemy = city.realm
	middle.realm = enemy
	world.diplomacy.mark_war(c.realm, enemy, world.today)
	var gold_before := home.gold
	for d in 100:
		world.today += 1
		Merchants.daily(world)
		if c.leg_state == Caravan.Leg.DONE:
			break
	_expect("길이 막히면 금을 들고 되돌아옴", c.leg_state == Caravan.Leg.DONE and home.gold >= gold_before + 999.0,
		"%s 이 적 손에 → 금 %d → %d" % [middle.name, int(gold_before), int(home.gold)])


## AI 는 교역이 많은 상대와 동맹할 까닭이 생김
func _check_ai_trade_reason() -> void:
	var world := World.create_new(190)
	EconomySystem.take_census(world)
	for a in world.realms.size():
		for b in world.realms.size():
			if a == b:
				continue
			var before := AiDiplomacy.ally_offer(world, a, b)
			if before.ok or not str(before.text).contains("득 될 것이 없다"):
				continue
			world.trade.add_volume(a, b, GameConfig.ALLY_TRADE_VOLUME * 2.0)
			var after := AiDiplomacy.ally_offer(world, a, b)
			_expect("교역이 많으면 AI 가 동맹할 까닭이 생김", after.ok and str(after.text).contains("교역"),
				"%s → %s: %s" % [Realms.realm_name(world, a), Realms.realm_name(world, b), after.text])
			return
	print("    (까닭 없이 거절하는 세력 쌍이 없어 교역 까닭 시험은 건너뜀)")


## 전국 지도 1년: 시스템을 모두 돌려도 문제없이 돌아가고, 상단이 오감
func _check_year() -> void:
	var world := World.create_new(190)
	var game := GameLoop.new()
	game.world = world
	game.simulation = Simulation.new(world)
	game._register_systems()
	var trips := 0
	var max_out := 0
	for m in 12:
		game.simulation.step_days(GameConfig.DAYS_PER_MONTH)
		max_out = maxi(max_out, world.trade.caravans.size())
	var imported := 0
	var robbed := 0
	for c in world.cities:
		imported += c.last_year.imported + c.this_year.imported
		robbed += c.last_year.robbed + c.this_year.robbed
	_expect("1년 동안 상단이 오가며 곡식을 사 옴", imported > 0,
		"들여온 곡식 %d, 한때 길 위 상단 최대 %d개, 약탈 %d건" % [imported, max_out, robbed])
	game.free()
