class_name TalentMoves
extends RefCounted
## 이 파일이 하는 일: 문관과 장수(와 군주)를 같은 세력의 다른 성으로 옮깁니다. (사용자 요청 2027-01-02: "인재 이동도 할 수 있게 만들어줘")
##
## [떠남] send: 길을 걷는 날만큼 뒤에 닿음. 그동안은 어느 성에도 없는 사람으로 침 (출정한 병사처럼 army_id 를 적어 둠):
##   장부 일·싸움·승진·직업 배분에서 빠지고, 태수였으면 그 자리는 빔. 둘러싸인 성은 드나들지 못함.
## [닿음] daily: 새 성에서 바로 일함. 그사이 그 성을 잃었거나 둘러싸였으면 가장 가까운 내 성으로 발길을 돌림.
## [자리] 옮겨 온 문관은 그 성의 문관 정원과 따로 셈 (posted, RoleAllocator): 보낸 사람도, 원래 있던 사람도 정원이 넘친다고 물러나지 않음.
## [군주] 군주가 사는 성이 수도이므로(Realms.capital) 군주를 옮기면 수도도 옮겨짐.
## 플레이어가 인재 창에서 씀. AI 는 태수를 다른 성에서 데려오는 것(Governors)으로 사람을 옮김.
##
## 이동 하나 = World.talent_moves 의 사전 {"id": army_id 에 적은 번호, "people": [사람 ID], "realm", "from", "to", "arrive": 닿는 날}

const NO_ID := PopulationStore.NO_ID


## 이 사람이 이 성에서 떠날 수 없는 이유 (할 수 있으면 빈 글자)
static func problem(world: World, realm: int, id: int) -> String:
	var store := world.store
	if realm < 0 or id < 0 or store.alive[id] == 0 or world.cities[store.city_id[id]].realm != realm:
		return "내 세력 사람이 아닙니다"
	if not find(world, id).is_empty():
		return "이미 옮겨 가는 중입니다"
	if store.army_id[id] >= 0:
		return "출정 중입니다"
	if not Loyalty.is_officer(store, id) and world.realms[realm].ruler_id != id:
		return "문관이나 백부장 이상 장수만 옮깁니다"
	if world.war.besieged(store.city_id[id]):
		return "성이 적에게 둘러싸여 나갈 수 없습니다"
	return ""


## 이 성에서 저 성으로 보낼 수 없는 이유
static func road_problem(world: World, from: int, to: int) -> String:
	if from == to:
		return "이미 그 성에 있습니다"
	if world.cities[to].realm != world.cities[from].realm:
		return "내 성으로만 옮깁니다"
	if world.war.besieged(to):
		return "적에게 둘러싸여 들어갈 수 없습니다"
	if Governors.travel_days(world, from, to) < 0:
		return "갈 수 있는 길이 없습니다"
	return ""


## 한 성에 있는 사람들을 함께 보냄. 못 보내면 이유를, 보냈으면 빈 글자를 돌려줌
static func send(world: World, people: PackedInt32Array, to: int) -> String:
	if people.is_empty():
		return "보낼 사람을 고르세요"
	var store := world.store
	var from := store.city_id[people[0]]
	var realm := world.cities[from].realm
	var why := road_problem(world, from, to)
	for id in people:
		if why == "":
			why = problem(world, realm, id)
		if why == "" and store.city_id[id] != from:
			why = "한 성에 있는 사람만 함께 보냅니다"
	if why != "":
		return why
	var key := world.war.next_army_id  # 군대와 같은 번호 줄을 써서 army_id 가 겹치지 않게 함 (척후와 같음)
	world.war.next_army_id += 1
	for id in people:
		if world.cities[from].governor == id:
			world.cities[from].governor = NO_ID
		world.posted.erase(id)
		Governors.count_in_census(world, id, from, -1)
		store.set_army(id, key)
	Registry.refresh(world, world.cities[from])
	world.talent_moves.append({"id": key, "people": Array(people), "realm": realm, "from": from, "to": to,
			"arrive": world.today + Governors.travel_days(world, from, to)})
	return ""


## 이 사람이 옮겨 가는 중이면 그 이동, 아니면 빈 사전
static func find(world: World, id: int) -> Dictionary:
	var key := world.store.army_id[id]
	if key >= 0:
		for m in world.talent_moves:
			if m.id == key:
				return m
	return {}


## 매일 (GovernorSystem): 닿은 사람들을 새 성에 들임
static func daily(world: World) -> void:
	if world.talent_moves.is_empty():
		return
	var left: Array[Dictionary] = []
	for m in world.talent_moves:
		if world.today < int(m.arrive) or not _arrive(world, m):
			left.append(m)
	world.talent_moves = left


## 새 성에 닿음. 들어갈 수 없어 다른 성으로 발길을 돌렸으면 false
static func _arrive(world: World, m: Dictionary) -> bool:
	var store := world.store
	var people: Array = m.people.filter(func(id: int) -> bool: return store.alive[id] == 1 and store.army_id[id] == m.id)
	if people.is_empty():
		return true  # 길에서 모두 세상을 떠남
	var city := world.cities[m.to]
	if city.realm != m.realm or world.war.besieged(m.to):
		if _turn(world, m):
			return false
		# 돌아갈 성이 하나도 없음: 적을 두었던 성에 그대로 남아 새 주인 아래 사람이 됨
		city = world.cities[m.from]
	for id: int in people:
		store.set_army(id, NO_ID)
		store.set_city(id, city.id)
		Governors.count_in_census(world, id, city.id, 1)
		if city.realm == m.realm:
			world.posted[id] = city.id
		else:
			store.set_loyalty(id, GameConfig.CAPTURED_LOYALTY)
	Registry.refresh(world, city)
	if m.realm == world.player_realm and city.realm == m.realm:
		FoodRelief.alert(world, city, "talent", "%s, %s에 도착했습니다" % [names(world, people), city.name], 0)
	return true


## 가장 가까운, 들어갈 수 있는 내 성으로 목적지를 바꿈. 그런 성이 없으면 false
static func _turn(world: World, m: Dictionary) -> bool:
	var best := -1
	var best_days := 0
	for c in Realms.cities_of(world, m.realm):
		if c == m.to or world.war.besieged(c):
			continue
		var d := Governors.travel_days(world, m.to, c)
		if d >= 0 and (best < 0 or d < best_days):
			best = c
			best_days = d
	if best < 0:
		return false
	if m.realm == world.player_realm:
		FoodRelief.alert(world, world.cities[best], "talent", "%s, %s에 들어가지 못해 발길을 돌렸습니다. 새로 갈 성은 %s" % [
				names(world, m.people), world.cities[m.to].name, world.cities[best].name], 0)
	m.to = best
	m.arrive = world.today + maxi(best_days, 1)
	return true


## "순욱", "순욱 등 3명"
static func names(world: World, people: Array) -> String:
	var first := world.store.names[people[0]]
	return first if people.size() == 1 else "%s 등 %d명" % [first, people.size()]


## 이 성에 옮겨 와 아직 머무는 문관인지 (정원과 따로 셈)
static func is_posted(world: World, id: int, city_id: int) -> bool:
	return world.posted.get(id, -1) == city_id and world.store.role[id] == PopulationStore.Role.OFFICIAL
