class_name StockPolicy
extends RefCounted
## 이 파일이 하는 일: 성마다 군주 식량을 며칠분 쌓아 둘지 정하는 비축 정책과 나라 식량 셈 (사용자 결정 2027-01-01)
##
## "국경선의 현성은 몇일분으로 할지, 국경선이 아닌 현성은 몇일분으로 할지, 중성과 대성은 몇일분으로 할지 ... 개별적으로 예외성을 지정할 수 있게 하자"
##   - 세력마다 네 가지 일수(RealmData.stock_days): 국경 현성·안쪽 현성(소성)·중성·대성 (크기는 CastleClass, 국경은 BorderGuard).
##     중성·대성이 국경에 있으면 제 일수와 국경 일수 중 많은 쪽
##   - 성 하나만 따로 정하면(CityData.stock_days ≥ 0) 그것이 먼저
##   - 창고 한도(군창)를 넘는 몫은 썩으므로 목표에 넣지 않음
## [나라 식량이 모자라면] 모두 채울 수 있는 몫(fill = 가진 것 ÷ 목표 합, 최대 1)만큼 모든 성의 목표를 똑같이 줄임
##   → 어느 성은 가득, 어느 성은 텅 비는 일 없이 고르게 나눔. 플레이어 창(StockWindow)은 이 셈을 그대로 보여 줌
## [나르기] FoodRelief 가 매달 이 목표를 보고 수송대를 보냄: 목표 × STOCK_REFILL 아래면 받고, 목표 × STOCK_KEEP 을 넘으면 넘는 몫을 보냄
## [AI] plan_ai: 같은 셈으로, 가진 식량의 AI_STOCK_SHARE 만큼이 목표가 되도록 매달 일수를 정함
## [알림] 목표를 채우다가 못 채우게 되면(또는 곧 그리되면) 대사농(StockSteward)이 알림

const KEYS := ["border", "small", "medium", "large"]
const NAMES := {"border": "국경 현성", "small": "안쪽 현성", "medium": "중성", "large": "대성"}


static func default_days() -> Dictionary:
	return GameConfig.STOCK_DAYS_START.duplicate()


## 이 성이 따르는 정책 이름 (국경의 중성·대성은 많은 쪽)
static func key_of(world: World, city: CityData, days: Dictionary = {}) -> String:
	if days.is_empty():
		days = world.realms[city.realm].stock_days
	var c: int = city.map.castle if city.map != null else CastleClass.LARGE
	var key := "small" if c == CastleClass.SMALL else ("medium" if c == CastleClass.MEDIUM else "large")
	if BorderGuard.level(world, city.id) != BorderGuard.INNER and (key == "small" or float(days["border"]) > float(days[key])):
		return "border"
	return key


## 이 성이 쌓아 둘 일수 (나라 식량이 모자라 줄이기 전)
static func days_of(world: World, city: CityData, days: Dictionary = {}) -> float:
	if city.stock_days >= 0:
		return city.stock_days
	if days.is_empty():
		days = world.realms[city.realm].stock_days
	return days[key_of(world, city, days)]


## 이 성의 목표 식량 (줄이기 전, 창고 한도까지)
static func want(world: World, city: CityData, days: Dictionary = {}) -> float:
	var n := days_of(world, city, days) * FoodRelief.daily_need(city)
	return minf(n, float(city.facilities.get("food_capacity", INF)))


## 지금 채울 수 있는 몫까지 줄인 목표 식량. 식량 이송이 쓰는 값
static func goal(world: World, city: CityData) -> float:
	return want(world, city) * fill(world, city.realm)


## 나라 식량으로 목표를 채울 수 있는 몫 (0~1). 하루 동안 기억
static func fill(world: World, realm: int) -> float:
	var g := world.groups
	if g.stock_day != world.today:
		g.stock_day = world.today
		g.stock_fill = {}
	if not g.stock_fill.has(realm):
		g.stock_fill[realm] = outlook(world, realm).fill
	return g.stock_fill[realm]


## 정책이나 예외를 바꾼 뒤 (그날의 셈을 다시 하도록)
static func changed(world: World, realm: int) -> void:
	world.groups.stock_day = -1
	StockSteward.reset(world, realm)


## 나라 식량 셈. days 를 주면 그 일수로 바꿨을 때를 미리 셈함 (창에서 막대를 움직이는 동안)
## have: 성에 쌓인 것 + 오가는 이송 식량 / need: 목표 합 / income·spend: 어제 하루 / month: 지난 한 달 실제 변동 / known: 한 달 기록이 있는지
static func outlook(world: World, realm: int, days: Dictionary = {}) -> Dictionary:
	var out := {"have": on_road(world, realm), "need": 0.0, "income": 0.0, "spend": 0.0, "fill": 1.0, "month": 0.0, "known": false, "count": {}, "sum": {}}
	for key in KEYS:
		out.count[key] = 0
		out.sum[key] = 0.0
	for c in Realms.cities_of(world, realm):
		var city := world.cities[c]
		var n := want(world, city, days)
		out.have += maxf(city.food, 0.0)
		out.need += n
		out.income += float(city.daily.get("food_in", 0.0))
		out.spend += FoodRelief.daily_need(city)
		if city.stock_days < 0:
			var key := key_of(world, city, days)
			out.count[key] += 1
			out.sum[key] += n
	if out.need > 0.0:
		out.fill = clampf(out.have / out.need, 0.0, 1.0)
	var log: Array = world.realms[realm].food_log
	if log.size() >= 2:
		out.month = float(log[-1]) - float(log[-2])
		out.known = true
	return out


## 길 위의 이송 식량 (우리 성으로 가는 것만)
static func on_road(world: World, realm: int) -> float:
	var n := 0.0
	for a in world.war.armies:
		if a.realm == realm and a.is_convoy() and a.supply_city >= 0 and a.deliver_realm < 0:
			n += a.cargo
	return n


## 이대로 식량이 줄면 몇 달 뒤 목표를 못 채우는지. 줄지 않으면 INF, 이미 못 채우면 0
static func months_left(o: Dictionary) -> float:
	if o.have < o.need:
		return 0.0
	return (o.have - o.need) / -o.month if o.known and o.month < 0.0 else INF


## 매달 1일: 나라 식량 합계를 적어 둠 (변동량을 재려고 최근 STOCK_LOG_MONTHS 달만)
static func record(world: World) -> void:
	var sums := PackedFloat64Array()
	sums.resize(world.realms.size())
	for city in world.cities:
		if city.realm >= 0:
			sums[city.realm] += maxf(city.food, 0.0)
	for r in world.realms:
		r.food_log.append(sums[r.id] + on_road(world, r.id))
		if r.food_log.size() > GameConfig.STOCK_LOG_MONTHS:
			r.food_log.pop_front()


## AI: 가진 식량에 맞춰 일수를 정함. 몫의 모양(국경이 가장 많음)은 처음 정책과 같고 크기만 바꿈
static func plan_ai(world: World, realm: RealmData) -> void:
	var start := default_days()
	var o := outlook(world, realm.id, start)
	if o.need <= 0.0:
		return
	var spare: float = o.have + minf(o.month, 0.0) * GameConfig.STOCK_WARN_MONTHS  # 줄고 있으면 줄어들 몫까지 미리 뺌
	var mult := clampf(spare * GameConfig.AI_STOCK_SHARE / o.need, GameConfig.AI_STOCK_MIN_MULT, GameConfig.AI_STOCK_MAX_MULT)
	for key in KEYS:
		realm.stock_days[key] = snappedf(float(start[key]) * mult, GameConfig.STOCK_DAYS_STEP)
	world.groups.stock_day = -1
