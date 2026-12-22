class_name Trade
extends RefCounted
## 물자 교환 (Phase 4-⑥ 2부): 내 도시의 식량과 다른 세력의 말을 바꿈 (2026-12-22: 금·군수물자 없앰).
## 값어치는 TRADE_VALUE (식량 1 기준), 상대는 이윤 배율(AiDiplomacy.margin)만큼 덜 줍니다. 동맹이면 이윤 없음.
## 상대는 자기 비축의 TRADE_MAX_SHARE 까지만 내줍니다. 배신당한 원한이 있으면 거래하지 않습니다.
## 말은 바로 넘어가고, 식량은 수송대가 길을 걸어가 닿아야 들어갑니다 (Treasury.send_food: 내가 낸 식량은 상대의 가장 큰 도시로,
## 받는 식량은 내가 고른 도시로). 수송인이 먹는 몫은 내는 쪽이 더 냄.

const KIND_NAMES := {"food": "식량", "horses": "말"}
const KINDS := ["food", "horses"]


## 견적: {ok, amount(받을 양), text}
static func quote(world: World, me: int, partner: int, give_kind: String, give_amount: float, get_kind: String) -> Dictionary:
	var them := Realms.realm_name(world, partner)
	if partner < 0 or partner == me or Realms.cities_of(world, partner).is_empty():
		return {"ok": false, "amount": 0.0, "text": "거래할 상대를 고르세요."}
	if give_kind == get_kind:
		return {"ok": false, "amount": 0.0, "text": "서로 다른 물자를 골라야 합니다."}
	if give_amount <= 0.0:
		return {"ok": false, "amount": 0.0, "text": "내줄 양을 정하세요."}
	if world.diplomacy.has_grudge(partner, me):
		return {"ok": false, "amount": 0.0, "text": "%s: \"배신자와는 거래하지 않는다.\"" % them}
	var values: Dictionary = GameConfig.TRADE_VALUE
	var amount := give_amount * float(values[give_kind]) / float(values[get_kind]) / AiDiplomacy.margin(world, me, partner)
	if get_kind == "horses":
		amount = floorf(amount)  # 말은 한 필 단위
		if amount < 1.0:
			return {"ok": false, "amount": 0.0, "text": "그만큼으로는 말 한 필도 받을 수 없습니다."}
	var cap := Treasury.total(world, partner, get_kind) * GameConfig.TRADE_MAX_SHARE
	if amount > cap:
		return {"ok": false, "amount": amount, "text": "%s: \"%s은 %d까지만 내줄 수 있다.\"" % [them, KIND_NAMES[get_kind], int(cap)]}
	return {"ok": true, "amount": amount, "text": "%s %d → %s %d" % [KIND_NAMES[give_kind], int(give_amount), KIND_NAMES[get_kind], int(amount)]}


## 거래 실행: from_city(내 도시)가 내고 받음. 결과 글자
static func execute(world: World, me: int, partner: int, from_city: int, give_kind: String, give_amount: float, get_kind: String) -> String:
	var city := world.cities[from_city]
	if city.realm != me:
		return "내 도시에서만 거래할 수 있습니다."
	var q := quote(world, me, partner, give_kind, give_amount, get_kind)
	if not q.ok:
		return str(q.text)
	if Treasury.get_amount(city, give_kind) < give_amount:
		return "%s에 %s이 모자랍니다." % [city.name, KIND_NAMES[give_kind]]
	var amount: float = q.amount
	if give_kind == "food" and not Treasury.can_send_food(world, me, partner, give_amount):
		return "%s까지 식량을 보낼 길이 없습니다." % Realms.realm_name(world, partner)
	if get_kind == "food" and not Treasury.can_send_food(world, partner, me, amount):
		return "%s이 식량을 보낼 길이 없습니다." % Realms.realm_name(world, partner)
	var got := 0.0
	if give_kind == "food":
		Treasury.send_food(world, me, partner, give_amount, from_city)
	else:
		Treasury.set_amount(city, give_kind, Treasury.get_amount(city, give_kind) - give_amount)
		Treasury.receive(world, partner, give_kind, give_amount)
	if get_kind == "food":
		got = Treasury.send_food(world, partner, me, amount, -1, from_city)
	else:
		got = Treasury.pay(world, partner, get_kind, amount)
		Treasury.set_amount(city, get_kind, Treasury.get_amount(city, get_kind) + got)
	var t := "%s과 거래: %s %s %d을 주고 %s %d을 받음" % [Realms.realm_name(world, partner), city.name,
			KIND_NAMES[give_kind], int(give_amount), KIND_NAMES[get_kind], int(got)]
	world.war.add_log(world, t)
	return t
