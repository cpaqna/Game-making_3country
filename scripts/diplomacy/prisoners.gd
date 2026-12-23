class_name Prisoners
extends RefCounted
## 포로 (Phase 4-⑥ 2부)
##
## 전투에서 붙잡힌 패주병(Battle.finish)과 잡힌 척후병(Scouts)은 붙잡은 쪽 도시로 끌려가 농민으로 일하며,
## 원래 세력·계급과 함께 포로 명단(World.diplomacy.prisoners)에 오릅니다.
## [교환] swap: 서로 가진 포로를 모두 돌려줌. 값어치(계급별)가 모자란 쪽이 식량으로 차액을 냄 (수송대)
## [몸값 받고 풀어 주기] ransom_out: 상대가 값어치 × RANSOM_SHARE 를 냄
## [몸값 내고 데려오기] ransom_in: 내가 값어치 × 상대 이윤 배율(AiDiplomacy.margin)을 냄
## 풀려난 포로는 원래 세력의 가장 가까운 도시로 돌아가 다시 병사(원래 계급)가 됩니다.
## [매달] monthly: 죽은 포로를 지우고, 포로가 있는 도시를 원래 세력이 되찾았으면 저절로 풀려남

const Role := PopulationStore.Role


## 포로 명단에 올림 (사람 데이터의 도시·직업은 부른 쪽이 이미 바꿈)
static func record(world: World, pid: int, origin: int, captor: int, rank: int) -> void:
	if origin < 0 or captor < 0 or origin == captor:
		return
	world.diplomacy.prisoners.append({"pid": pid, "origin": origin, "captor": captor, "rank": rank, "day": world.today})


## captor 가 붙잡고 있는 origin 세력 사람들 (살아 있는 사람만)
static func held(world: World, captor: int, origin: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in world.diplomacy.prisoners:
		if int(p.captor) == captor and int(p.origin) == origin and world.store.alive[int(p.pid)] == 1:
			out.append(p)
	return out


## 포로들의 값어치 (식량)
static func value(list: Array[Dictionary]) -> float:
	var v := 0.0
	for p in list:
		v += GameConfig.PRISONER_VALUE * float(GameConfig.PRISONER_RANK_MULT[clampi(int(p.rank), 0, GameConfig.PRISONER_RANK_MULT.size() - 1)])
	return v


## 서로 가진 포로를 모두 맞바꿈. 결과 글자
static func swap(world: World, me: int, other: int) -> String:
	var mine := held(world, other, me)     # 상대가 붙잡은 내 사람
	var theirs := held(world, me, other)   # 내가 붙잡은 상대 사람
	if mine.is_empty() or theirs.is_empty():
		return "서로 가진 포로가 있어야 맞바꿀 수 있습니다."
	var diff := value(mine) * AiDiplomacy.margin(world, me, other) - value(theirs)
	var note := ""
	if diff > 0.0:  # 돌려받는 쪽이 더 값짐 → 내가 차액을 냄
		if not Treasury.can_send_food(world, me, other, diff):
			return "차액으로 식량 %d을 보내야 하지만 모자라거나 보낼 길이 없습니다." % int(diff)
		Treasury.send_food(world, me, other, diff)
		note = " (차액 식량 %d을 수송대로 보냄)" % int(diff)
	elif diff < 0.0:  # 내가 돌려주는 쪽이 더 값짐 → 상대가 낼 수 있는 만큼 차액을 냄
		var got := Treasury.send_food(world, other, me, minf(-diff, Treasury.total_food(world, other) / GameConfig.SEND_FOOD_RESERVE_MULT))
		if got >= 1.0:
			note = " (차액 식량 %d이 수송대로 옴)" % int(got)
	_release_all(world, mine)
	_release_all(world, theirs)
	var t := "%s과 포로 교환: 우리 %d명을 돌려받고 %d명을 돌려줌%s" % [Realms.realm_name(world, other), mine.size(), theirs.size(), note]
	world.war.add_log(world, t)
	return t


## 내가 붙잡은 other 사람을 몸값을 받고 풀어 줌
static func ransom_out(world: World, me: int, other: int) -> String:
	var theirs := held(world, me, other)
	if theirs.is_empty():
		return "풀어 줄 포로가 없습니다."
	var price := value(theirs) * GameConfig.RANSOM_SHARE
	if not Treasury.can_send_food(world, other, me, price):
		return "%s: \"몸값 식량 %d을 보낼 형편이 안 된다.\"" % [Realms.realm_name(world, other), int(price)]
	Treasury.send_food(world, other, me, price)
	_release_all(world, theirs)
	var t := "%s 포로 %d명을 몸값 식량 %d을 받기로 하고 풀어 줌 (수송대로 옴)" % [Realms.realm_name(world, other), theirs.size(), int(price)]
	world.war.add_log(world, t)
	return t


## other 가 붙잡은 내 사람을 몸값을 내고 데려옴
static func ransom_in(world: World, me: int, other: int) -> String:
	var mine := held(world, other, me)
	if mine.is_empty():
		return "데려올 포로가 없습니다."
	var price := ransom_in_price(world, me, other)
	if not Treasury.can_send_food(world, me, other, price):
		return "몸값으로 식량 %d을 보내야 하지만 모자라거나 보낼 길이 없습니다." % int(price)
	Treasury.send_food(world, me, other, price)
	_release_all(world, mine)
	var t := "%s에 몸값 식량 %d을 수송대로 보내고 포로 %d명을 데려옴" % [Realms.realm_name(world, other), int(price), mine.size()]
	world.war.add_log(world, t)
	return t


static func ransom_in_price(world: World, me: int, other: int) -> float:
	return value(held(world, other, me)) * AiDiplomacy.margin(world, me, other)


## 매달 1일 (DiplomacySystem): 죽은 포로 지우기, 원래 세력이 그 도시를 되찾았으면 풀어 주기
static func monthly(world: World) -> void:
	var keep: Array[Dictionary] = []
	for p in world.diplomacy.prisoners:
		var pid := int(p.pid)
		if world.store.alive[pid] == 0:
			continue
		var here := world.cities[world.store.city_id[pid]].realm
		if here == int(p.origin):
			_restore(world, p)  # 우리 편이 도시를 되찾음 → 다시 병사로
			continue
		if here != int(p.captor):
			continue  # 다른 세력이 그 도시를 차지함 → 그냥 그 도시 백성이 됨
		keep.append(p)
	world.diplomacy.prisoners = keep


## 포로들을 원래 세력의 가장 가까운 도시로 돌려보냄
static func _release_all(world: World, list: Array[Dictionary]) -> void:
	var touched := {}  # 사람 수가 바뀐 성
	for p in list:
		var pid := int(p.pid)
		touched[world.store.city_id[pid]] = true
		var home := _nearest_city(world, int(p.origin), world.cities[world.store.city_id[pid]].world_pos)
		if home >= 0:
			world.store.set_city(pid, home)
			touched[home] = true
			_restore(world, p)
		world.diplomacy.prisoners.erase(p)
	EconomySystem.take_census(world, touched.keys())


## 다시 병사(원래 계급)로
static func _restore(world: World, p: Dictionary) -> void:
	var pid := int(p.pid)
	world.store.set_role(pid, Role.SOLDIER, world.today)
	world.store.set_rank(pid, int(p.rank))


static func _nearest_city(world: World, realm: int, pos: Vector2) -> int:
	var best := -1
	var best_d := INF
	for c in world.cities:
		if c.realm == realm and c.world_pos.distance_to(pos) < best_d:
			best_d = c.world_pos.distance_to(pos)
			best = c.id
	return best
