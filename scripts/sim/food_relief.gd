class_name FoodRelief
extends RefCounted
## 식량 자동 이송과 징조 알림 (사용자 결정 2026-12-12)
##
## [이송] 매달 1일, 같은 세력 안에서 식량이 바닥나 가는 성에 넉넉한 성이 식량을 보냅니다.
##   - 목표는 비축 정책(StockPolicy)이 정함: 성마다 며칠분. 나라 식량이 모자라면 모두 같은 몫으로 줄어듦 (2027-01-01)
##   - 받는 성: 목표 × STOCK_REFILL 아래로 떨어진 성 → 목표까지. 국경 현부터, 그다음은 가장 빈 성부터
##   - 보내는 성: 목표 × STOCK_KEEP 을 넘게 가진 성 (목표를 넘는 몫만 보냄). 가까운 성부터
##   - 보내는 성의 수레(물길이면 배)와 수송인이 실제로 걸어가 닿아야 창고에 들어감 (ReliefConvoys, 2026-12-22).
##     수송인이 오가며 먹는 만큼 덜 닿고, 수레가 모자라면 덜 보냄. 포위된 성은 주지도 받지도 못함
##   - 주인 없는 성(공백지)은 보내 줄 곳이 없음
##   - 성을 빼앗으면 그날 새 주인의 성들이 수송대를 떠나보냄 (닿을 때까지는 걸림) (after_capture, WarOutcome.capture 가 부름)
## [군량 모으기] 정책 "stockpile" 을 켠 묶음(Commandery)에는, 그곳 병사가 모두 출정해 STOCK_CAMPAIGN_DAYS 일을 싸울 만큼과
##   살림 STOCK_RESERVE_DAYS 일분이 쌓일 때까지 다른 군의 남는 식량을 가까운 성부터 날라 옴 (stock_up, 2026-12-24:
##   앞쪽 성에 병사만 모이고 창고가 비어 뒤쪽 곡식이 수십 년치여도 나서지 못하던 문제. AI 는 AiWar 가 준비 성에 켬)
## [알림] 플레이어 성에 일이 생기기 전에 미리 알려 줍니다 (같은 알림은 ALERT_COOLDOWN_DAYS 일에 한 번):
##   - 식량이 줄고 있음: 날마다 먹는 양이 거두는 양보다 많고, 남은 식량이 FOOD_ALERT_DAYS 일분 아래
##   - 땅이 빠듯함: 인구가 인구 한계의 LAND_ALERT_SHARE 이상 → 곧 기근이 올 수 있음
##   - 백성 굶주림: 세후 식량이 모자람 → 치안·생산 하락, 백성이 떠남 (세율을 낮추라고)
##   - 병사 불안: 비축이 모자라 사기 하락·탈영 증가
##   - 이송: 어느 성에서 어느 성으로 식량을 얼마나 보냈는지
## 알림은 백성의 보고와 같은 팝업(ReportToast)과 전황 기록에 뜹니다.


## 매달 1일 (경제 결산·자연 발생 뒤): 이송한 뒤 알림
static func monthly(world: World) -> void:
	StockPolicy.record(world)
	StockSteward.monthly(world)
	var sent := _relieve(world)
	_alerts(world, sent)


# ─────────────────────────────────────────────
# 이송
# ─────────────────────────────────────────────

## 같은 세력 안에서 식량을 나눔. 돌려주는 값: 이송 기록 [{from, to, amount}]
static func _relieve(world: World) -> Array[Dictionary]:
	var sent: Array[Dictionary] = []
	for realm in world.realms:
		var ids := Realms.cities_of(world, realm.id)
		if ids.size() < 2:
			continue
		for to_id in _needy(world, ids):
			sent.append_array(send_to(world, to_id, StockPolicy.goal(world, world.cities[to_id]) - maxf(world.cities[to_id].food, 0.0)))
		for b in Commandery.bases_of(world, realm.id):
			if PopulationPolicy.is_on(world.cities[b], "stockpile") and not _besieged(world, world.cities[b]):
				sent.append_array(stock_up(world, b))
	return sent


## 받아야 할 성: 오고 있는 짐까지 쳐도 목표 × STOCK_REFILL 아래. 국경 현부터, 가장 빈 성부터
static func _needy(world: World, ids: Array[int]) -> Array[int]:
	var order := {}
	for c in ids:
		var goal := StockPolicy.goal(world, world.cities[c])
		if goal < GameConfig.RELIEF_MIN_AMOUNT or world.cities[c].food >= goal * GameConfig.STOCK_REFILL or _besieged(world, world.cities[c]):
			continue
		order[c] = world.cities[c].food / goal - BorderGuard.level(world, c)
	var out: Array[int] = []
	out.assign(order.keys())
	out.sort_custom(func(a: int, b: int) -> bool: return order[a] < order[b] or (order[a] == order[b] and a < b))
	return out


## 이 성이 내어 줄 수 있는 식량: 목표를 넘는 몫
static func spare(world: World, city: CityData) -> float:
	var goal := StockPolicy.goal(world, city)
	return city.food - goal if city.food > goal * GameConfig.STOCK_KEEP else 0.0


## 묶음(집결지 base_id)에 출정할 군량을 쌓음: 다른 군의 넉넉한 성이 가까운 순서로 수송대를 보냄. 이송 기록을 돌려줌
static func stock_up(world: World, base_id: int) -> Array[Dictionary]:
	var sent: Array[Dictionary] = []
	var mine := Commandery.group(world, base_id)
	var need := Commandery.soldiers(world, base_id) * campaign_food(GameConfig.STOCK_CAMPAIGN_DAYS)
	for c in mine:
		need += daily_need(world.cities[c]) * GameConfig.STOCK_RESERVE_DAYS - maxf(world.cities[c].food, 0.0) - ReliefConvoys.incoming(world, c)
	if need < GameConfig.RELIEF_MIN_AMOUNT:
		return sent
	var realm := world.cities[base_id].realm
	var route := SupplyRoute.plan(world, base_id, realm)  # 배와 수레를 섞어 가장 빨리 닿는 길 (2026-12-24)
	var reach := {}
	var donors: Array[int] = []
	for id in _donors(world, Realms.cities_of(world, realm), base_id):
		reach[id] = route.best_days(id)
		if not mine.has(id) and reach[id] < INF:
			donors.append(id)
	donors.sort_custom(func(a: int, b: int) -> bool: return reach[a] < reach[b] or (reach[a] == reach[b] and a < b))
	for id in donors:
		if need < GameConfig.RELIEF_MIN_AMOUNT:
			break
		var give := minf(spare(world, world.cities[id]), need)
		if give < GameConfig.RELIEF_MIN_AMOUNT:
			continue
		var r := ReliefConvoys.send(world, id, base_id, give, -1, route)
		if r.cargo > 0.0:
			need -= r.cargo
			sent.append({"from": id, "to": base_id, "amount": r.cargo, "days": r.days})
	return sent


## 병사 한 사람이 출정해 days 일을 싸우는 데 드는 군주 식량 (출정 비용 + 군량)
static func campaign_food(days: float) -> float:
	return AiWar._food_per_soldier() + days * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY


## 같은 세력의 넉넉한 성들이 to_id 성에 need 만큼(닿는 양 기준) 수레·배 수송대로 보냄 (2026-12-22: 예전엔 바로 옮김).
## 이미 그 성으로 가는 수송대의 짐은 뺌. 이송 기록 [{from, to, amount, days}]을 돌려줌
static func send_to(world: World, to_id: int, need: float) -> Array[Dictionary]:
	var sent: Array[Dictionary] = []
	var needy := world.cities[to_id]
	if needy.realm == RealmData.NONE:
		return sent
	need -= ReliefConvoys.incoming(world, to_id)
	if need < GameConfig.RELIEF_MIN_AMOUNT:
		return sent
	var donors := _donors(world, Realms.cities_of(world, needy.realm), to_id)
	if donors.is_empty():
		return sent
	# 가까운 성부터 (2027-01-01: 전에는 가장 넉넉한 성부터라 먼 길을 오는 수송대가 많았음)
	var route := SupplyRoute.plan(world, to_id, needy.realm)
	var reach := {}
	for id in donors:
		reach[id] = route.best_days(id)
	donors = donors.filter(func(id: int) -> bool: return reach[id] < INF)
	donors.sort_custom(func(a: int, b: int) -> bool: return reach[a] < reach[b] or (reach[a] == reach[b] and a < b))
	for from_id in donors:
		if need <= 0.0:
			break
		var give := minf(spare(world, world.cities[from_id]), need)
		if give < GameConfig.RELIEF_MIN_AMOUNT:
			continue
		var r := ReliefConvoys.send(world, from_id, to_id, give, -1, route)
		if r.cargo <= 0.0:
			continue
		need -= r.cargo
		sent.append({"from": from_id, "to": to_id, "amount": r.cargo, "days": r.days})
	return sent


## 갓 빼앗은 성: 포위로 창고가 비었으면 새 주인의 넉넉한 성들이 곧바로 곡식 수송대를 떠나보냄 (2026-12-20,
## 빈 창고 때문에 다음 포위에 며칠 만에 다시 항복하던 문제). 비축을 먹는 병사·문관·말이 CAPTURE_RELIEF_DAYS 일 먹을 만큼까지
static func after_capture(world: World, city_id: int) -> void:
	var city := world.cities[city_id]
	# 군주 비축을 먹는 사람(병사·문관)과 말 기준 (2026-12-22: 예전엔 온 성 인구 기준. 백성은 제 집 곡식으로 먹음)
	var need := daily_need(city) * GameConfig.CAPTURE_RELIEF_DAYS - city.food
	if need <= 0.0:
		return
	var total := 0.0
	for s in send_to(world, city_id, need):
		total += s.amount
	if total > 0.0:
		world.war.add_log(world, "%s, 새로 얻은 %s(으)로 곡식 %d을 실은 수송대를 보냄" % [Realms.realm_name(world, city.realm), city.name, int(total)])


## 보낼 수 있는 성 목록 (포위된 성과 받는 성 자신은 뺌)
static func _donors(world: World, ids: Array[int], to_id: int) -> Array[int]:
	var result: Array[int] = []
	for id in ids:
		var c := world.cities[id]
		if id != to_id and not _besieged(world, c) and spare(world, c) >= GameConfig.RELIEF_MIN_AMOUNT:
			result.append(id)
	return result


## 하루 먹는 양 (어제 기록, 없으면 인구로 어림)
static func daily_need(city: CityData) -> float:
	var out: float = city.daily.food_out
	if out <= 0.0:
		var c := city.census
		out = maxf(c.soldiers + c.officials, 1) * GameConfig.FOOD_PER_PERSON_PER_DAY + city.horses * GameConfig.HORSE_FOOD_PER_DAY
	return out


static func _besieged(world: World, city: CityData) -> bool:
	return world.war.besieged(city.id)


# ─────────────────────────────────────────────
# 알림 (플레이어 성만)
# ─────────────────────────────────────────────

static func _alerts(world: World, sent: Array[Dictionary]) -> void:
	for t in sent:
		var to := world.cities[int(t.to)]
		if to.realm == world.player_realm:
			alert(world, to, "relief", "%s에서 %s(으)로 식량 %s을 실은 수송대가 떠났습니다 (약 %d일 뒤 도착, 지금 %d일분)" % [
					world.cities[int(t.from)].name, to.name, _num(t.amount), int(t.get("days", 0.0)), int(to.food_reserve_days())], 0)
	# 함께 모이는 현들(Commandery.group)은 한 번에 묶어 알림: 가장 심한 현 하나를 들고 "외 n곳" (2026-12-23, 현마다 뜨면 너무 많음)
	for b in Commandery.bases_of(world, world.player_realm):
		var worst := {}  # 알림 종류 → [심한 정도, 글, 성, 해당하는 현 수]
		for c in Commandery.group(world, b):
			_find_trouble(world.cities[c], worst)
		for kind in worst:
			var w: Array = worst[kind]
			var more := " (같은 군의 현 %d곳도 비슷함)" % (int(w[3]) - 1) if int(w[3]) > 1 else ""
			alert(world, world.cities[b], kind, w[1] + more, GameConfig.ALERT_COOLDOWN_DAYS, w[2])


## 성 하나의 걱정거리를 찾아 종류마다 가장 심한 것을 worst 에 남김
static func _find_trouble(city: CityData, worst: Dictionary) -> void:
	var pressure := NaturalGrowth.land_pressure(city)
	if city.civil_hunger > 0.0:
		_note(worst, "famine", city.civil_hunger, city, "%s 백성이 먹을 것이 모자랍니다 (세후 식량이 먹을 양의 %d%%). 치안·생산이 떨어지고 백성이 떠납니다. 세율을 낮추세요" % [
				city.name, roundi(city.civil_food_ratio * 100)])
	elif pressure >= GameConfig.LAND_ALERT_SHARE:
		_note(worst, "land", pressure, city, "%s 땅이 빠듯합니다 (인구 %s / 한계 %s). 더 늘면 기근이 옵니다" % [
				city.name, _num(city.census.population), _num(city.pop_cap)])
	if city.military_hardship > 0.0:
		_note(worst, "military", city.military_hardship, city, "%s 비축이 모자라 병사 사기가 떨어지고 탈영이 늘어납니다 (비축 식량 %d일분)" % [
				city.name, int(city.food_reserve_days())])
	var d := city.daily
	if d.food_out > d.food_in and city.food_reserve_days() < GameConfig.FOOD_ALERT_DAYS:
		_note(worst, "food", -city.food_reserve_days(), city, "%s 식량이 줄고 있습니다 (남은 식량 %d일분)" % [city.name, int(city.food_reserve_days())])


static func _note(worst: Dictionary, kind: String, level: float, city: CityData, text: String) -> void:
	var old: Array = worst.get(kind, [])
	var n := int(old[3]) + 1 if not old.is_empty() else 1
	worst[kind] = [level, text, city, n] if old.is_empty() or level > float(old[0]) else [old[0], old[1], old[2], n]


## 알림 하나를 띄움 (at = 지도에서 가리킬 성, 없으면 city). 같은 종류는 cooldown 일 안에 다시 띄우지 않음 (0 이면 늘 띄움)
static func alert(world: World, city: CityData, kind: String, text: String,
		cooldown: int = GameConfig.ALERT_COOLDOWN_DAYS, at: CityData = null) -> void:
	if cooldown > 0 and world.today - int(city.alert_days.get(kind, -100000)) < cooldown:
		return
	city.alert_days[kind] = world.today
	var war := world.war
	var spot := at if at != null else city
	war.reports.push_front({"day": world.today, "city": spot.id, "realm": city.realm,
			"pos": spot.world_pos, "seen_day": world.today, "text": text, "kind": "domestic"})
	war.report_serial += 1
	war.add_log(world, text)


static func _num(v: float) -> String:
	var n := int(v)
	if n >= 10000:
		return "%.1f만" % (n / 10000.0)
	return str(n)
