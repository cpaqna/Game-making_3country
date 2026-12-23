class_name Alliances
extends RefCounted
## 동맹과 신의 (Phase 4-⑥ 2부)
##
## [동맹 제안] propose: 상대(AI)가 AiDiplomacy.ally_offer 로 받아들일지와 예물(식량)을 정하고, 받아들이면 예물을 내고 맺음
## [동맹의 효과] 서로 공격하지 않음(AI 는 동맹 도시를 노리지 않고, 그 국경을 위협으로 보지 않아 병력을 다른 곳에 씀),
##   길에서 만나도 싸우지 않음, 상대 도시를 지나갈 수 있음, 시야·정보망을 나눔
## [기한] ALLY_DAYS 일. 끝까지 지키면 신의 +TRUST_KEPT_BONUS
## [파기] break_alliance: 미리 알리고 끊음. 신의 -TRUST_BREAK_LOSS
## [배신] betray: 동맹 중에 상대 도시로 출정. 신의 -TRUST_BETRAYAL_LOSS, 상대는 원한을 품어 다시는 동맹하지 않음
## [매달] monthly: 기한이 다한 동맹 정리, 신의가 TRUST_START 까지 조금씩 회복


## from 이 to 에게 동맹을 제안. 결과 글자를 돌려줌 (맺었으면 "동맹" 으로 시작)
static func propose(world: World, from: int, to: int) -> String:
	var offer := AiDiplomacy.ally_offer(world, from, to)
	if not offer.ok:
		return str(offer.text)
	var price: float = offer.price
	if not Treasury.can_send_food(world, from, to, price):
		return "예물로 식량 %d을 보내야 하지만 모자라거나 보낼 길이 없습니다." % int(price)
	var sent := Treasury.send_food(world, from, to, price)  # 예물은 수송대로 감 (2026-12-22: 금 없앰)
	make(world, from, to)
	return "동맹을 맺었습니다 (예물 식량 %d을 수송대로 보냄, %d일 동안)." % [int(sent), GameConfig.ALLY_DAYS]


## 동맹을 맺음 (예물 없이. 점검 도구·propose 가 부름)
static func make(world: World, a: int, b: int) -> void:
	var d := world.diplomacy
	if d.allied(a, b):
		return
	d.alliances.append({"a": mini(a, b), "b": maxi(a, b), "since": world.today, "until": world.today + GameConfig.ALLY_DAYS})
	world.war.add_log(world, "%s과 %s이 동맹을 맺음" % [Realms.realm_name(world, a), Realms.realm_name(world, b)])


## 미리 알리고 동맹을 끊음 (신의가 조금 깎임)
static func break_alliance(world: World, by: int, other: int) -> void:
	if not _remove(world, by, other):
		return
	_lose_trust(world, by, GameConfig.TRUST_BREAK_LOSS)
	world.war.add_log(world, "%s이 %s과의 동맹을 파기함 (신의 -%d)" % [Realms.realm_name(world, by),
			Realms.realm_name(world, other), int(GameConfig.TRUST_BREAK_LOSS)])


## 동맹 중인 상대를 침 (출정할 때 Expedition 이 부름): 신의가 크게 깎이고 상대는 원한을 품음
static func betray(world: World, traitor: int, victim: int) -> void:
	if not _remove(world, traitor, victim):
		return
	_lose_trust(world, traitor, GameConfig.TRUST_BETRAYAL_LOSS)
	world.diplomacy.grudges["%d:%d" % [victim, traitor]] = world.today
	world.war.add_log(world, "배신! %s이 동맹 %s을 침 (신의 -%d, %s은 다시는 동맹하지 않음)" % [Realms.realm_name(world, traitor),
			Realms.realm_name(world, victim), int(GameConfig.TRUST_BETRAYAL_LOSS), Realms.realm_name(world, victim)])


## 매달 1일 (DiplomacySystem): 기한이 다한 동맹 정리, 신의 회복
static func monthly(world: World) -> void:
	var d := world.diplomacy
	var keep: Array[Dictionary] = []
	for al in d.alliances:
		if world.today < int(al.until):
			keep.append(al)
			continue
		for r in [int(al.a), int(al.b)]:
			world.realms[r].trust = minf(world.realms[r].trust + GameConfig.TRUST_KEPT_BONUS, 100.0)
		world.war.add_log(world, "%s과 %s의 동맹 기한이 다함 (약속을 지켜 신의 +%d)" % [Realms.realm_name(world, int(al.a)),
				Realms.realm_name(world, int(al.b)), int(GameConfig.TRUST_KEPT_BONUS)])
	d.alliances = keep
	for r in world.realms:
		if r.trust < GameConfig.TRUST_START:
			r.trust = minf(r.trust + GameConfig.TRUST_RECOVERY_PER_MONTH, GameConfig.TRUST_START)


## 동맹이 남은 날 수 (동맹이 아니면 0)
static func days_left(world: World, a: int, b: int) -> int:
	var al: Variant = world.diplomacy.find_alliance(a, b)
	return 0 if al == null else maxi(int(al.until) - world.today, 0)


static func _remove(world: World, a: int, b: int) -> bool:
	var al: Variant = world.diplomacy.find_alliance(a, b)
	if al == null:
		return false
	world.diplomacy.alliances.erase(al)
	return true


static func _lose_trust(world: World, realm: int, amount: float) -> void:
	if realm >= 0:
		world.realms[realm].trust = maxf(world.realms[realm].trust - amount, 0.0)
