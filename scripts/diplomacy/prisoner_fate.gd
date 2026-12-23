class_name PrisonerFate
extends RefCounted
## 포로 처분 (2026-12-15, 사용자: "다 해줘" — 풀어 주기·편입·처형)
##
## 내가 붙잡고 있는 한 세력의 포로를 한꺼번에 처분합니다. (교환·몸값은 Prisoners)
## [그냥 풀어 주기] release: 몸값 없이 원래 세력의 가장 가까운 도시로 돌려보냄 → 내 신의 +PRISONER_RELEASE_TRUST
##     (너그럽다는 평판. 상대는 병사를 되찾음)
## [편입] enlist: 붙잡혀 일하던 그 도시의 내 병사(평병사)가 됨. 사기는 PRISONER_ENLIST_MORALE 로 낮게 시작
##     (청주병처럼 항복한 병사를 거두어 씀. 장교였어도 평병사부터)
## [처형] execute: 모두 죽임 → 내 신의 -PRISONER_EXECUTE_TRUST, 그 세력은 원한을 품어 다시는 나와 동맹하지 않음
## AI 는 포로를 PRISONER_AI_ENLIST_DAYS 넘게 데리고 있으면 편입함 (monthly_ai, DiplomacySystem 이 매달 부름)

const Role := PopulationStore.Role


## 몸값 없이 풀어 줌
static func release(world: World, me: int, other: int) -> String:
	var list := Prisoners.held(world, me, other)
	if list.is_empty():
		return "풀어 줄 포로가 없습니다."
	Prisoners._release_all(world, list)
	_gain_trust(world, me, GameConfig.PRISONER_RELEASE_TRUST)
	var t := "%s 포로 %d명을 몸값 없이 풀어 줌 (신의 +%d)" % [Realms.realm_name(world, other), list.size(), int(GameConfig.PRISONER_RELEASE_TRUST)]
	world.war.add_log(world, t)
	return t


## 내 병사로 거둠
static func enlist(world: World, me: int, other: int) -> String:
	var list := Prisoners.held(world, me, other)
	if list.is_empty():
		return "거둘 포로가 없습니다."
	var n := enlist_list(world, list)
	var t := "%s 포로 %d명을 우리 병사로 거둠 (사기 %d에서 시작)" % [Realms.realm_name(world, other), n, int(GameConfig.PRISONER_ENLIST_MORALE)]
	world.war.add_log(world, t)
	return t


static func enlist_list(world: World, list: Array[Dictionary]) -> int:
	var store := world.store
	var n := 0
	var touched := {}  # 사람 수가 바뀐 성
	for p in list:
		var pid := int(p.pid)
		store.set_role(pid, Role.SOLDIER, world.today)
		touched[store.city_id[pid]] = true
		store.set_rank(pid, PopulationStore.Rank.COMMONER)
		store.set_morale(pid, int(GameConfig.PRISONER_ENLIST_MORALE))
		world.diplomacy.prisoners.erase(p)
		n += 1
	EconomySystem.take_census(world, touched.keys())
	return n


## 모두 처형
static func execute(world: World, me: int, other: int) -> String:
	var list := Prisoners.held(world, me, other)
	if list.is_empty():
		return "처형할 포로가 없습니다."
	var touched := {}  # 사람 수가 바뀐 성
	for p in list:
		touched[world.store.city_id[int(p.pid)]] = true
		LifecycleSystem.die(world, int(p.pid))
		world.diplomacy.prisoners.erase(p)
	EconomySystem.take_census(world, touched.keys())
	world.realms[me].trust = maxf(world.realms[me].trust - GameConfig.PRISONER_EXECUTE_TRUST, 0.0)
	world.diplomacy.grudges["%d:%d" % [other, me]] = world.today  # 다시는 나와 동맹하지 않음
	Alliances._remove(world, me, other)
	var t := "%s 포로 %d명을 처형함 (신의 -%d, %s의 원한)" % [Realms.realm_name(world, other), list.size(),
		int(GameConfig.PRISONER_EXECUTE_TRUST), Realms.realm_name(world, other)]
	world.war.add_log(world, t)
	return t


## 매달: AI 세력은 오래 데리고 있던 포로를 편입 (플레이어 포로는 손대지 않음)
static func monthly_ai(world: World) -> void:
	var old: Array[Dictionary] = []
	for p in world.diplomacy.prisoners:
		if int(p.captor) == world.player_realm:
			continue
		if world.today - int(p.day) >= GameConfig.PRISONER_AI_ENLIST_DAYS and world.store.alive[int(p.pid)] == 1:
			old.append(p)
	if not old.is_empty():
		enlist_list(world, old)


static func _gain_trust(world: World, realm: int, amount: float) -> void:
	world.realms[realm].trust = minf(world.realms[realm].trust + amount, 100.0)
