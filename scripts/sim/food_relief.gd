class_name FoodRelief
extends RefCounted
## 식량 자동 이송과 징조 알림 (사용자 결정 2026-12-12)
##
## [이송] 매달 1일, 같은 세력 안에서 식량이 바닥나 가는 성에 넉넉한 성이 식량을 보냅니다.
##   - 받는 성: 남은 식량이 RELIEF_LOW_DAYS 일분 아래로 떨어진 성 → RELIEF_TARGET_DAYS 일분까지 채움
##   - 보내는 성: RELIEF_DONOR_DAYS 일분을 넘게 가진 성 (넘는 몫만 보냄). 많이 가진 성부터
##   - 가는 길에 RELIEF_LOSS 만큼 줄어듦 (수레꾼이 먹고, 흘리고). 포위된 성은 주지도 받지도 못함
##   - 주인 없는 성(공백지)은 보내 줄 곳이 없음
## [알림] 플레이어 성에 일이 생기기 전에 미리 알려 줍니다 (같은 알림은 ALERT_COOLDOWN_DAYS 일에 한 번):
##   - 식량이 줄고 있음: 날마다 먹는 양이 거두는 양보다 많고, 남은 식량이 FOOD_ALERT_DAYS 일분 아래
##   - 땅이 빠듯함: 인구가 인구 한계의 LAND_ALERT_SHARE 이상 → 곧 기근이 올 수 있음
##   - 백성 굶주림: 세후 식량이 모자람 → 치안·생산 하락, 백성이 떠남 (세율을 낮추라고)
##   - 병사 불안: 비축이 모자라 사기 하락·탈영 증가
##   - 이송: 어느 성에서 어느 성으로 식량을 얼마나 보냈는지
## 알림은 백성의 보고와 같은 팝업(ReportToast)과 전황 기록에 뜹니다.


## 매달 1일 (경제 결산·자연 발생 뒤): 이송한 뒤 알림
static func monthly(world: World) -> void:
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
		for to_id in ids:
			var needy := world.cities[to_id]
			if needy.food_reserve_days() >= GameConfig.RELIEF_LOW_DAYS or _besieged(world, needy):
				continue
			var need := daily_need(needy) * GameConfig.RELIEF_TARGET_DAYS - needy.food
			for from_id in _donors(world, ids, to_id):
				if need <= 0.0:
					break
				var donor := world.cities[from_id]
				var spare := donor.food - daily_need(donor) * GameConfig.RELIEF_DONOR_DAYS
				var give := minf(spare, need / (1.0 - GameConfig.RELIEF_LOSS))
				if give < GameConfig.RELIEF_MIN_AMOUNT:
					continue
				donor.food -= give
				var arrive := give * (1.0 - GameConfig.RELIEF_LOSS)
				needy.food += arrive
				need -= arrive
				sent.append({"from": from_id, "to": to_id, "amount": arrive})
	return sent


## 보낼 수 있는 성 목록: 넉넉한 성부터 (포위된 성과 받는 성 자신은 뺌)
static func _donors(world: World, ids: Array[int], to_id: int) -> Array[int]:
	var result: Array[int] = []
	for id in ids:
		var c := world.cities[id]
		if id != to_id and not _besieged(world, c) and c.food_reserve_days() > GameConfig.RELIEF_DONOR_DAYS:
			result.append(id)
	result.sort_custom(func(a: int, b: int) -> bool:
		return world.cities[a].food_reserve_days() > world.cities[b].food_reserve_days())
	return result


## 하루 먹는 양 (어제 기록, 없으면 인구로 어림)
static func daily_need(city: CityData) -> float:
	var out: float = city.daily.food_out
	if out <= 0.0:
		out = maxf(city.census.population, 1) * GameConfig.FOOD_PER_PERSON_PER_DAY
	return out


static func _besieged(world: World, city: CityData) -> bool:
	return world.war.siege_at(city.id) != null


# ─────────────────────────────────────────────
# 알림 (플레이어 성만)
# ─────────────────────────────────────────────

static func _alerts(world: World, sent: Array[Dictionary]) -> void:
	for t in sent:
		var to := world.cities[int(t.to)]
		if to.realm == world.player_realm:
			alert(world, to, "relief", "%s에서 %s(으)로 식량을 %s 보냈습니다 (남은 식량 %d일분)" % [
					world.cities[int(t.from)].name, to.name, _num(t.amount), int(to.food_reserve_days())], 0)
	for city in world.cities:
		if city.realm != world.player_realm or city.realm == RealmData.NONE:
			continue
		var pressure := NaturalGrowth.land_pressure(city)
		if city.civil_hunger > 0.0:
			alert(world, city, "famine", "%s 백성이 먹을 것이 모자랍니다 (세후 식량이 먹을 양의 %d%%). 치안·생산이 떨어지고 백성이 떠납니다. 세율을 낮추세요" % [
					city.name, roundi(city.civil_food_ratio * 100)])
		elif pressure >= GameConfig.LAND_ALERT_SHARE:
			alert(world, city, "land", "%s 땅이 빠듯합니다 (인구 %s / 한계 %s). 더 늘면 기근이 옵니다" % [
					city.name, _num(city.census.population), _num(city.pop_cap)])
		if city.military_hardship > 0.0:
			alert(world, city, "military", "%s 비축이 모자라 병사 사기가 떨어지고 탈영이 늘어납니다 (비축 식량 %d일분, 금 %d)" % [
					city.name, int(city.food_reserve_days()), int(city.gold)])
		var d := city.daily
		if d.food_out > d.food_in and city.food_reserve_days() < GameConfig.FOOD_ALERT_DAYS:
			alert(world, city, "food", "%s 식량이 줄고 있습니다 (남은 식량 %d일분)" % [city.name, int(city.food_reserve_days())])


## 알림 하나를 띄움. 같은 종류는 cooldown 일 안에 다시 띄우지 않음 (0 이면 늘 띄움)
static func alert(world: World, city: CityData, kind: String, text: String,
		cooldown: int = GameConfig.ALERT_COOLDOWN_DAYS) -> void:
	if cooldown > 0 and world.today - int(city.alert_days.get(kind, -100000)) < cooldown:
		return
	city.alert_days[kind] = world.today
	var war := world.war
	war.reports.push_front({"day": world.today, "city": city.id, "realm": city.realm,
			"pos": city.world_pos, "seen_day": world.today, "text": text, "kind": "domestic"})
	war.report_serial += 1
	war.add_log(world, text)


static func _num(v: float) -> String:
	var n := int(v)
	if n >= 10000:
		return "%.1f만" % (n / 10000.0)
	return str(n)
