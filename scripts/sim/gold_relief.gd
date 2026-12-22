class_name GoldRelief
extends RefCounted
## 금 자동 이송 (2026-12-22)
##
## 성마다 금을 따로 가지므로, 병력을 한 성에 모으면 그 성 금만 봉록으로 바닥나고 다른 성에는 금이 쌓였습니다.
## (원술군이 양양에 5천 명을 모았는데 양양 금이 0이라 출정비가 없어 20년 넘게 아무도 못 치던 문제)
## 그래서 식량 이송(FoodRelief)처럼 매달 1일 같은 세력 안에서 금이 모자란 성에 넉넉한 성이 금을 보냅니다.
##   - 성마다 필요한 금 = 병사 전원 출정비 + (병사·문관 봉록) × GOLD_RELIEF_TARGET_DAYS 일분
##   - 받는 성: 금이 필요한 금의 GOLD_RELIEF_LOW_SHARE 아래 → 필요한 금까지 채움
##   - 보내는 성: 필요한 금의 GOLD_RELIEF_DONOR_SHARE 배를 넘는 몫만, 많이 남는 성부터
##   - 가는 길에 GOLD_RELIEF_LOSS 만큼 줄어듦. 포위된 성은 주지도 받지도 못함
## 플레이어 세력도 같은 규칙을 따릅니다 (식량 이송과 같음).


## 매달 1일: 세력마다 금을 나눔. 돌려주는 값: 이송 기록 [{from, to, amount}]
static func monthly(world: World) -> Array[Dictionary]:
	var sent: Array[Dictionary] = []
	for realm in world.realms:
		var ids := Realms.cities_of(world, realm.id)
		if ids.size() < 2:
			continue
		for to_id in ids:
			var needy := world.cities[to_id]
			var want := need_of(needy)
			if needy.gold >= want * GameConfig.GOLD_RELIEF_LOW_SHARE or world.war.besieged(to_id):
				continue
			sent.append_array(_send_to(world, ids, to_id, want - needy.gold))
	return sent


## 성 하나가 갖고 있어야 할 금: 병사 전원 출정비 + 봉록 GOLD_RELIEF_TARGET_DAYS 일분
static func need_of(city: CityData) -> float:
	var soldiers: float = city.census.soldiers
	var officials: float = city.census.officials
	var dispatch := soldiers * (GameConfig.DISPATCH_GOLD_PER_SOLDIER + GameConfig.CAVALRY_GOLD_EXTRA)
	var pay := (soldiers * GameConfig.SOLDIER_PAY_PER_DAY + officials * GameConfig.OFFICIAL_PAY_PER_DAY) \
			* GameConfig.GOLD_RELIEF_TARGET_DAYS
	return dispatch + pay


## 같은 세력의 넉넉한 성들이 to_id 성에 amount 만큼(닿는 양 기준) 보냄
static func _send_to(world: World, ids: Array[int], to_id: int, amount: float) -> Array[Dictionary]:
	var sent: Array[Dictionary] = []
	var needy := world.cities[to_id]
	# 넉넉한 성: 남는 금이 많은 순
	var donors: Array = []
	for id in ids:
		if id == to_id or world.war.besieged(id):
			continue
		var c := world.cities[id]
		var spare := c.gold - need_of(c) * GameConfig.GOLD_RELIEF_DONOR_SHARE
		if spare > 0.0:
			donors.append([id, spare])
	donors.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for item in donors:
		if amount <= 0.0:
			break
		var give := minf(item[1], amount / (1.0 - GameConfig.GOLD_RELIEF_LOSS))
		if give < GameConfig.GOLD_RELIEF_MIN_AMOUNT:
			continue
		world.cities[item[0]].gold -= give
		var arrive := give * (1.0 - GameConfig.GOLD_RELIEF_LOSS)
		needy.gold += arrive
		amount -= arrive
		sent.append({"from": item[0], "to": to_id, "amount": arrive})
	return sent
