class_name Merchants
extends RefCounted
## 상인 행렬(상단)의 규칙 (사용자 결정 2026-12-12)
##
## [왜] 큰 상업 도시는 주변 땅만으로는 못 먹고 살았음. 상인이 곡식을 사다 팔아 땅의 한계보다 많은 사람을 먹임.
##      그래서 길이 막히거나 곡식을 팔 곳이 흉년이면 바로 기근이 옴.
## [보내기] 매달 1일, 백성 몫이 모자라거나(백성 살림 < IMPORT_CIVIL_RATIO), 땅이 빠듯하거나(인구 ÷ 땅 한계 ≥ IMPORT_PRESSURE),
##   비축 식량이 IMPORT_RESERVE_DAYS 일분 아래인 성이
##   금을 들려 상단을 보냄. 동시에 다닐 수 있는 상단 수 = 상업력 ÷ COMMERCE_PER_CARAVAN (상업이 높을수록 많음).
##   곡식을 파는 성 = SELL_RESERVE_DAYS 일분을 넘게 가진 성 중 길로 가장 가까운 곳 (CARAVAN_MAX_DAYS 일 안).
## [외교] 전쟁 중이거나 TRADE_WAR_MEMORY_DAYS 일 안에 싸운 세력과는 거래하지 않고, 그 세력 도시를 지나가지도 않음.
##   동맹·같은 세력은 이윤 없이 싸게(GRAIN_PRICE), 그 밖의 세력은 이윤(TRADE_MARGIN)을 붙여 팜.
##   파는 성은 금을 벌고, 세력 사이 교역액은 TradeState 에 쌓여 AI 가 동맹을 고를 때 따짐(AiDiplomacy).
## [길 위] 상단은 군대처럼 길을 따라 걸음(CARAVAN_SPEED_FACTOR). 거래가 끊긴 세력의 군대와 마주치면 약탈당하고
##   (곡식은 그 군대 군량으로), 가는 길의 도시가 거래가 끊긴 세력 손에 넘어가 있으면 되돌아옴.
## [효과] 집에 들여온 곡식은 시장(market_grain, 백성의 세후 식량이 모자랄 때 풀림)으로, 비축이 모자라면 군창으로. 최근 하루 평균 수입량(import_rate)만큼 인구 한계가 늘어남(NaturalGrowth).


## 매달 1일: 지난달 수입량을 평균에 넣고, 곡식이 필요한 성마다 상단을 보냄
static func monthly(world: World) -> void:
	for city in world.cities:
		city.import_rate = lerpf(city.import_rate, city.imported_month / GameConfig.DAYS_PER_MONTH, GameConfig.IMPORT_RATE_FOLLOW)
		city.imported_month = 0.0
	var reserved := {}  # 파는 성별로 이번 달 이미 약속된 곡식 (여러 상단이 한 성에 몰려 바닥내지 않게)
	for city in world.cities:
		_send_from(world, city, reserved)


## 매일: 상단이 걷고, 약탈을 확인하고, 끝난 상단을 지움
static func daily(world: World) -> void:
	var trade := world.trade
	for c in trade.caravans:
		if c.leg_state != Caravan.Leg.DONE:
			_walk(world, c)
	for c in trade.caravans:
		if c.leg_state != Caravan.Leg.DONE and c.is_on_road():
			_check_robbers(world, c)
	trade.caravans = trade.caravans.filter(func(c: Caravan) -> bool: return c.leg_state != Caravan.Leg.DONE)


# ─────────────────────────────────────────────
# 거래할 수 있는지, 값
# ─────────────────────────────────────────────

## 두 세력이 거래할 수 있는지: 같은 세력·동맹·주인 없는 도시는 늘 됨. 싸우는 중이거나 최근에 싸웠으면 안 됨
static func can_trade(world: World, a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0 or world.diplomacy.allied(a, b):
		return true
	if world.today - world.diplomacy.last_war_day(a, b) < GameConfig.TRADE_WAR_MEMORY_DAYS:
		return false
	return not AiDiplomacy.at_war(world, a, b)


## 곡식 1 의 값 (금): 같은 세력·동맹이면 GRAIN_PRICE, 아니면 이윤을 붙임
static func price(world: World, buyer_realm: int, seller_realm: int) -> float:
	if world.diplomacy.friendly(buyer_realm, seller_realm) or seller_realm < 0:
		return GameConfig.GRAIN_PRICE
	return GameConfig.GRAIN_PRICE * (1.0 + GameConfig.TRADE_MARGIN)


## 곡식이 필요한지: 백성 몫이 모자라거나(시장에 곡식이 넉넉히 쌓였으면 제외), 땅이 빠듯하거나, 비축이 모자람
static func needs_grain(city: CityData) -> bool:
	if city.food_reserve_days() < GameConfig.IMPORT_RESERVE_DAYS:
		return true
	if city.market_grain >= _civil_need(city) * GameConfig.MARKET_GRAIN_FULL_DAYS:
		return false
	if city.civil_food_ratio < GameConfig.IMPORT_CIVIL_RATIO:
		return true
	return city.land_cap > 0 and float(city.census.population) / city.land_cap >= GameConfig.IMPORT_PRESSURE


## 백성이 하루 먹을 양 (병사·문관 빼고)
static func _civil_need(city: CityData) -> float:
	var c := city.census
	return maxf(c.get("population", 0) - c.get("soldiers", 0) - c.get("officials", 0), 0) * GameConfig.FOOD_PER_PERSON_PER_DAY


## 동시에 다닐 수 있는 상단 수 (상업력에 비례)
static func max_caravans(city: CityData) -> int:
	return int(city.census.get("commerce_power", 0.0) / GameConfig.COMMERCE_PER_CARAVAN)


## 팔 수 있는 곡식: SELL_RESERVE_DAYS 일분을 남기고 넘는 몫. 땅이 빠듯하거나 포위된 성은 안 팖
static func spare(world: World, city: CityData) -> float:
	if world.war.siege_at(city.id) != null:
		return 0.0
	if city.land_cap > 0 and float(city.census.population) / city.land_cap >= GameConfig.IMPORT_PRESSURE:
		return 0.0
	return maxf(city.food - FoodRelief.daily_need(city) * GameConfig.SELL_RESERVE_DAYS, 0.0)


## realm 이 지나갈 수 없는 도시 (거래가 끊긴 세력의 도시)
static func blocked_cities(world: World, realm: int) -> Dictionary:
	var avoid := {}
	for c in world.cities:
		if not can_trade(world, realm, c.realm):
			avoid[c.id] = true
	return avoid


# ─────────────────────────────────────────────
# 보내기
# ─────────────────────────────────────────────

static func _send_from(world: World, home: CityData, reserved: Dictionary) -> void:
	if world.war.siege_at(home.id) != null or not needs_grain(home):
		return
	var room := max_caravans(home) - world.trade.count_from(home.id)
	if room <= 0:
		return
	var avoid := blocked_cities(world, home.realm)
	for _i in room:
		var best := _best_seller(world, home, avoid, reserved)
		if best.is_empty():
			return
		var seller: CityData = world.cities[int(best.seller)]
		var p := price(world, home.realm, seller.realm)
		var cost := GameConfig.CARAVAN_CARGO * p
		if home.gold - cost < GameConfig.IMPORT_GOLD_RESERVE:
			return  # 금이 모자라 더 못 보냄
		home.gold -= cost
		reserved[seller.id] = float(reserved.get(seller.id, 0.0)) + GameConfig.CARAVAN_CARGO
		var c := Caravan.new()
		c.id = world.trade.next_id
		world.trade.next_id += 1
		c.realm = home.realm
		c.home_city = home.id
		c.seller_city = seller.id
		c.path = best.path
		c.gold = cost
		c.price = p
		c.prev_road_t = c.road_t()
		world.trade.caravans.append(c)


## 곡식을 살 가장 가까운 성. {seller, path} (없으면 빈 사전)
static func _best_seller(world: World, home: CityData, avoid: Dictionary, reserved: Dictionary) -> Dictionary:
	var best := {}
	var best_days := GameConfig.CARAVAN_MAX_DAYS + 1
	for s in world.cities:
		if s.id == home.id or avoid.has(s.id):
			continue
		if spare(world, s) - float(reserved.get(s.id, 0.0)) < GameConfig.CARAVAN_CARGO:
			continue
		var path := Realms.find_path(world, home.id, s.id, Realms.ANY_REALM, avoid)
		if path.is_empty():
			continue
		var days := Realms.path_days(world, path)
		if days < best_days:
			best_days = days
			best = {"seller": s.id, "path": path}
	return best


# ─────────────────────────────────────────────
# 걷기와 도착
# ─────────────────────────────────────────────

static func _walk(world: World, c: Caravan) -> void:
	c.prev_road_t = c.road_t()
	if not c.is_on_road():
		_arrive(world, c, c.from_city())
		return
	c.progress += GameConfig.CARAVAN_SPEED_FACTOR / Realms.travel_days(world, c.from_city(), c.to_city())
	if c.progress < 1.0:
		return
	c.leg += 1
	c.progress = 0.0
	c.prev_road_t = c.road_t()
	_arrive(world, c, c.from_city())


## 도시에 닿음: 거래가 끊긴 세력 도시면 되돌아감. 끝 도시면 사거나(가는 길) 내려놓음(오는 길)
static func _arrive(world: World, c: Caravan, node: int) -> void:
	var city := world.cities[node]
	if node != c.home_city and not can_trade(world, c.realm, city.realm):
		_turn_back(world, c, "%s 길이 막혀" % city.name)
		return
	if c.is_on_road():
		return  # 지나가는 도시
	if c.leg_state == Caravan.Leg.GOING:
		_buy(world, c, city)
	else:
		_unload(world, c)


## 파는 성에서 곡식을 삼. 팔 곡식이 없으면 금을 들고 돌아감
static func _buy(world: World, c: Caravan, seller: CityData) -> void:
	var amount := minf(minf(c.gold / maxf(c.price, 0.0001), spare(world, seller)), GameConfig.CARAVAN_CARGO)
	if amount <= 0.0:
		_turn_back(world, c, "%s에 팔 곡식이 없어" % seller.name)
		return
	var pay := amount * c.price
	seller.food -= amount
	seller.gold += pay
	c.gold -= pay
	c.food = amount
	world.trade.add_volume(c.realm, seller.realm, pay)
	var back := Realms.find_path(world, seller.id, c.home_city, Realms.ANY_REALM, blocked_cities(world, c.realm))
	if back.is_empty():
		back = c.path.duplicate()
		back.reverse()
	c.path = back
	c.leg = 0
	c.progress = 0.0
	c.prev_road_t = c.road_t()
	c.leg_state = Caravan.Leg.RETURNING


## 집에 닿음: 곡식은 비축이 모자라면 군창으로, 아니면 시장으로(백성 몫이 모자랄 때 풀림). 남은 금은 금고로
static func _unload(world: World, c: Caravan) -> void:
	var home := world.cities[c.home_city]
	if home.food_reserve_days() < GameConfig.IMPORT_RESERVE_DAYS:
		home.food += c.food
	else:
		home.market_grain += c.food
	home.gold += c.gold
	home.imported_month += c.food
	home.count("imported", int(c.food))
	c.leg_state = Caravan.Leg.DONE


## 지금 있는 도시에서 왔던 길로 되돌아감 (들고 있던 금·곡식은 그대로)
static func _turn_back(world: World, c: Caravan, why: String) -> void:
	var back: Array[int] = c.path.slice(0, c.leg + 1)
	back.reverse()
	c.path = back
	c.leg = 0
	c.progress = 0.0
	c.prev_road_t = c.road_t()
	c.leg_state = Caravan.Leg.RETURNING
	if not c.is_on_road():
		_unload(world, c)  # 이미 집
	_tell(world, c, "caravan_blocked", "%s 상단이 %s 되돌아옵니다" % [world.cities[c.home_city].name, why])


# ─────────────────────────────────────────────
# 약탈
# ─────────────────────────────────────────────

## 같은 길에서 거래가 끊긴 세력의 군대(싸우는 군대)와 가까워지거나 지나치면 약탈당함
static func _check_robbers(world: World, c: Caravan) -> void:
	for army in world.war.armies:
		if army.is_convoy() or not army.is_on_road() or army.road_key() != c.road_key():
			continue
		if army.state != Army.State.MARCH and army.state != Army.State.CAMP:
			continue
		if can_trade(world, army.realm, c.realm):
			continue
		var now := c.road_t() - army.road_t()
		var before := c.prev_road_t - army.prev_road_t
		if absf(now) <= GameConfig.ENCOUNTER_RANGE or now * before < 0.0:
			_rob(world, c, army)
			return


static func _rob(world: World, c: Caravan, army: Army) -> void:
	army.food += c.food  # 빼앗은 곡식은 그 군대 군량으로 (금은 흩어짐)
	c.leg_state = Caravan.Leg.DONE
	var home := world.cities[c.home_city]
	home.count("robbed")
	var text := "%s 상단이 %s 군대에게 약탈당했습니다 (곡식 %d, 금 %d)" % [home.name,
			Realms.realm_name(world, army.realm), int(c.food), int(c.gold)]
	_tell(world, c, "caravan_robbed", text)
	if army.realm == world.player_realm and c.realm != world.player_realm:
		world.war.add_log(world, text)


## 플레이어 상단이면 알림(팝업), 아니면 전황 기록에도 남기지 않음
static func _tell(world: World, c: Caravan, kind: String, text: String) -> void:
	if c.realm != world.player_realm or c.realm == RealmData.NONE:
		return
	FoodRelief.alert(world, world.cities[c.home_city], kind, text, GameConfig.CARAVAN_ALERT_COOLDOWN_DAYS)
