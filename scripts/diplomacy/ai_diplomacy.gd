class_name AiDiplomacy
extends RefCounted
## AI 군주가 외교 제안에 어떻게 답하는지 (Phase 4-⑥ 2부). 호감이 아니라 이해관계로 판단합니다.
##
## [동맹] ally_offer: 이런 까닭이 있으면 받아들임
##   - 다른 세력의 위협(이웃 적 병력)이 자기 병력의 ALLY_THREAT_SHARE 를 넘음 → 등 뒤를 지켜 줄 편이 필요
##   - 제안한 쪽이 자기보다 ALLY_FEAR_RATIO 배 이상 강함 → 싸우기보다 손잡는 편이 나음
##   - 국경이 맞닿아 있음 → 그 국경 병력을 다른 곳에 쓸 수 있음
##   - 최근 1년 교역액이 ALLY_TRADE_VOLUME 이상 → 동맹이면 싸게 거래하고 전쟁으로 거래가 끊길 걱정이 없음
##   반대로 자기가 ALLY_GREED_RATIO 배 이상 강하고 호전적이면 동맹 대신 치려 함.
##   예물(금) = ALLY_BASE_PRICE × (1 + 모자란 신의 / ALLY_PRICE_TRUST_STEP). 까닭이 둘 이상이면 절반
##   배신당한 원한이 있거나, 신의가 ALLY_MIN_TRUST 보다 낮거나, 서로 싸우는 중이면 거절
## [값 매기기] margin: 상대가 붙이는 이윤 배율 (동맹이면 1, 아니면 1 + TRADE_MARGIN, 신의가 낮으면 더)


## from 의 동맹 제안에 to 가 어떻게 답할지. {ok: bool, text: String, price: float}
static func ally_offer(world: World, from: int, to: int) -> Dictionary:
	var d := world.diplomacy
	var them := Realms.realm_name(world, to)
	if from == to or to < 0 or from < 0:
		return {"ok": false, "text": "동맹을 맺을 상대를 고르세요.", "price": 0.0}
	if Realms.cities_of(world, to).is_empty():
		return {"ok": false, "text": "%s은 이미 멸망했습니다." % them, "price": 0.0}
	if d.allied(from, to):
		return {"ok": false, "text": "이미 동맹입니다 (%d일 남음)." % Alliances.days_left(world, from, to), "price": 0.0}
	if d.has_grudge(to, from):
		return {"ok": false, "text": "%s: \"배신자와는 다시 손잡지 않는다.\"" % them, "price": 0.0}
	if world.realms[from].trust < GameConfig.ALLY_MIN_TRUST:
		return {"ok": false, "text": "%s: \"신의 없는 자의 약속은 믿을 수 없다.\" (신의 %d)" % [them, int(world.realms[from].trust)], "price": 0.0}
	if at_war(world, from, to):
		return {"ok": false, "text": "%s: \"서로 칼을 겨누는 중에 무슨 동맹인가.\" (군대를 먼저 물리세요)" % them, "price": 0.0}
	var mine := float(Realms.totals(world, to).soldiers)
	var yours := float(Realms.totals(world, from).soldiers)
	var reasons := PackedStringArray()
	if outside_threat(world, to, from) > mine * GameConfig.ALLY_THREAT_SHARE:
		reasons.append("다른 적의 위협")
	if yours > mine * GameConfig.ALLY_FEAR_RATIO:
		reasons.append("당신의 힘")
	if shares_border(world, from, to):
		reasons.append("맞닿은 국경")
	if world.trade.volume(from, to) >= GameConfig.ALLY_TRADE_VOLUME:
		reasons.append("교역의 이익")  # 상단이 오가며 곡식을 사고팔면 손잡을 까닭 (동맹이면 이윤 없이 거래)
	var greedy := mine > yours * GameConfig.ALLY_GREED_RATIO and world.realms[to].aggression >= GameConfig.ALLY_GREED_AGGRESSION
	if greedy or reasons.is_empty():
		var why := "칠 수 있는 상대와 손잡을 까닭이 없다." if greedy else "우리에게 득 될 것이 없다."
		return {"ok": false, "text": "%s: \"%s\"" % [them, why], "price": 0.0}
	var short := maxf(GameConfig.TRUST_START - world.realms[from].trust, 0.0)
	var price := GameConfig.ALLY_BASE_PRICE * (1.0 + short / GameConfig.ALLY_PRICE_TRUST_STEP)
	if reasons.size() >= 2:
		price *= 0.5
	return {"ok": true, "text": "%s이 동맹을 받아들일 뜻이 있음 (까닭: %s). 예물 금 %d" % [them, ", ".join(reasons), int(price)], "price": price}


## realm 을 노리는 다른 세력(except 와 동맹 제외)의 힘: 국경 너머 적 도시 병사 × AI_NEIGHBOR_THREAT_SHARE
static func outside_threat(world: World, realm: int, except: int) -> float:
	var t := 0.0
	var counted := {}
	for id in Realms.cities_of(world, realm):
		for n in world.cities[id].neighbors:
			var other := world.cities[n]
			if other.realm == realm or other.realm == except or other.realm == RealmData.NONE or counted.has(n) \
					or world.diplomacy.allied(realm, other.realm):
				continue
			counted[n] = true
			t += other.census.soldiers * GameConfig.AI_NEIGHBOR_THREAT_SHARE
	return t


## 두 세력 중 한쪽 군대가 다른 쪽 도시를 치러 가는 중이거나 싸우는 중인지
static func at_war(world: World, a: int, b: int) -> bool:
	for army in world.war.armies:
		if army.state == Army.State.DONE or army.mission != Army.Mission.ATTACK:
			continue
		var target := world.cities[army.target_city].realm
		if (army.realm == a and target == b) or (army.realm == b and target == a):
			return true
	for wb in world.war.battles:
		if wb.involves_realm(world, a) and wb.involves_realm(world, b):
			return true
	return false


## 두 세력의 도시가 길로 바로 이어져 있는지
static func shares_border(world: World, a: int, b: int) -> bool:
	for id in Realms.cities_of(world, a):
		for n in world.cities[id].neighbors:
			if world.cities[n].realm == b:
				return true
	return false


## to 가 from 과 거래할 때 붙이는 값 배율 (1 이상)
static func margin(world: World, from: int, to: int) -> float:
	var m := 1.0 if world.diplomacy.allied(from, to) else 1.0 + GameConfig.TRADE_MARGIN
	m += maxf(GameConfig.TRUST_START - world.realms[from].trust, 0.0) / 100.0
	return m
