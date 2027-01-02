class_name Muster
extends RefCounted
## 이 파일이 하는 일: 집결. 현에 흩어져 있던 병사를 끌어모아 출정하기까지 (2026-12-23 사용자 결정)
##
## "평소에는 현에 흩어져 있고, 출정할 때는 끌어모아서 출정해야 할 거 같아"
##
## 1. 출정을 명하면(Expedition.dispatch) 묶음(Commandery.group)의 현마다 가진 병사 수에 비례해 뽑음 (shares, 국경 현과 요충지 나루의 수비대는 마지막에)
##    → 그날로 현 수비가 줄어듦. 출정 비용·군량·짐꾼·말도 현마다 제 몫을 냄
## (AI 는 묶음의 현 모두에서 치소로 모음. 플레이어는 묶음의 아무 현에서나 떠나고, 기본은 그 성 병사만이며
## [집결] 창(GatherWindow)에서 징발할 현성을 더 고름, 사용자 요청 2027-01-02)
## 2. 현마다 집결지까지 내 땅 길로 걸어옴. 가장 먼 현의 병사가 닿을 때까지 군대는 집결지에서 기다림 (Army.State.MUSTER)
## 3. 다 모이면 떠남 (daily)
## 4. 모이는 동안 집결지에 적이 닿거나 집결지를 잃으면 흩어짐 (disband): 이미 닿은 병사는 그 성을 지키고, 오던 병사는 제 현으로 돌아감
## 고향으로 돌아온 군대는 다시 제 현으로 흩어짐 (WarOutcome.enter_city). 플레이어와 AI 가 똑같은 규칙을 씀.


## 병사 count 명을 현마다 몇 명씩 뽑을지: 가진 병사 수에 비례. 결과: 성 번호 → 인원
## 국경 현(BorderGuard)과 요충지 나루(KeyPorts)의 수비대는 다른 병사로 모자랄 때만 뽑음 (2026-12-26, 국경은 2027-01-02)
static func shares(world: World, members: PackedInt32Array, count: int) -> Dictionary:
	var free := {}  # 성 번호 → 뽑아도 되는 병사
	var held := {}  # 성 번호 → 수비대로 남길 병사
	for c in members:
		held[c] = kept(world, c)
		free[c] = int(world.cities[c].census.soldiers) - held[c]
	var out := _split(members, free, count)
	var n := 0
	for c in out:
		n += out[c]
	if n < count:
		var more := _split(members, held, count - n)
		for c in more:
			out[c] = int(out.get(c, 0)) + more[c]
	return out


## 출정할 때 이 현에 남기는 수비대: 요충지 나루의 수비대와 국경 수비대 중 많은 쪽 (있는 병사까지만)
static func kept(world: World, city_id: int) -> int:
	return mini(maxi(KeyPorts.garrison(world, city_id), BorderGuard.hold(world, city_id)), int(world.cities[city_id].census.soldiers))


## 여러 성에 남길 수비대를 모두 더한 수
static func kept_in(world: World, members: PackedInt32Array) -> int:
	var n := 0
	for c in members:
		n += kept(world, c)
	return n


## 여러 성에 있는 병사를 모두 더한 수
static func soldiers(world: World, members: PackedInt32Array) -> int:
	var n := 0
	for c in members:
		n += int(world.cities[c].census.soldiers)
	return n


## 집결지에서 가까운 순서 (걷는 날이 같으면 번호 순)
static func by_distance(world: World, members: PackedInt32Array, rally: int) -> PackedInt32Array:
	var days := world.routes.days_within(world, rally, world.cities[rally].realm)
	var list := Array(members)
	list.sort_custom(func(a: int, b: int) -> bool: return days[a] < days[b] if days[a] != days[b] else a < b)
	return PackedInt32Array(list)


## count 명을 have(성 번호 → 병사 수)에 비례해 나눔
static func _split(members: PackedInt32Array, have: Dictionary, count: int) -> Dictionary:
	var total := 0
	for c in members:
		total += int(have[c])
	var out := {}
	if total <= 0:
		return out
	count = mini(count, total)
	var given := 0
	for c in members:
		var n := int(float(count) * int(have[c]) / total)
		out[c] = n
		given += n
	# 나눗셈에서 버린 몫은 앞쪽 현부터 한 명씩
	while given < count:
		var before := given
		for c in members:
			if given < count and int(out[c]) < int(have[c]):
				out[c] += 1
				given += 1
		if given == before:
			break
	return out


## 모일 때까지 걸리는 날 (가장 먼 현 기준). 혼자인 성은 0
static func days(world: World, rally: int, members: PackedInt32Array) -> int:
	var key := ["집결", rally]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var most := 0
	for c in members:
		if int(world.cities[c].census.soldiers) > 0:
			most = maxi(most, walk_days(world, c, rally))
	return ThinkMemo.keep(key, most)


## takes(성 번호 → 인원)대로 뽑으면 모일 때까지 걸리는 날
static func days_of(world: World, rally: int, takes: Dictionary) -> int:
	var most := 0
	for c in takes:
		if int(takes[c]) > 0:
			most = maxi(most, walk_days(world, c, rally))
	return most


## 현 c 에서 집결지까지 걷는 날 (내 땅 길로)
static func walk_days(world: World, c: int, rally: int) -> int:
	if c == rally:
		return 0
	return ceili(Realms.path_days(world, Realms.find_path(world, c, rally, world.cities[rally].realm)))


## 출정한 군대에 "모이는 중"을 적음. from_counts: 성 번호 → 뽑힌 인원
static func begin(world: World, army: Army, from_counts: Dictionary) -> void:
	var rally: int = army.path[0]
	army.contingents = []
	var last := world.today
	for c in from_counts:
		if c == rally or int(from_counts[c]) <= 0:
			continue
		var arrive := world.today + walk_days(world, c, rally)
		army.contingents.append({"city": c, "count": int(from_counts[c]), "from": world.today, "arrive": arrive})
		last = maxi(last, arrive)
	if army.boats > 0:  # 배가 타는 나루에 모일 때에 맞춰 떠남 (RiverMarch)
		last = maxi(last, army.boats_ready - walk_days(world, rally, army.port))
	if last > world.today:
		army.muster_until = last
		army.state = Army.State.MUSTER


## 하루 (WarSystem): 다 모였으면 떠남. 집결지가 위험해졌으면 흩어짐
static func daily(world: World, army: Army) -> void:
	var rally: int = army.path[0]
	if world.cities[rally].realm != army.realm or world.war.besieged(rally):
		disband(world, army)
		return
	if world.today >= army.muster_until:
		army.contingents = []
		army.state = Army.State.MARCH
		world.war.add_log(world, "%s, %s에 %d명이 다 모여 %s(으)로 떠남" % [army.label, world.cities[rally].name,
				army.alive_count(), world.cities[army.target_city].name])


## 적군이 이 성에 닿음: 여기서 모이던 군대를 흩어, 이미 닿은 병사가 성을 지키게 함 (WarSystem._arrive_hostile)
static func on_threat(world: World, city_id: int) -> void:
	for a in world.war.armies:
		if a.state == Army.State.MUSTER and a.path[0] == city_id:
			disband(world, a)


## 집결을 그만둠: 닿은 병사는 집결지(내 땅일 때)에 남고, 오던 병사는 제 현으로. 제 현도 집결지도 잃었으면 백성으로 돌아감
static func disband(world: World, army: Army) -> void:
	var store := world.store
	var rally: int = army.path[0]
	var here := world.cities[rally]
	var rally_ok := here.realm == army.realm
	var on_way := {}
	for part in army.contingents:
		if int(part.arrive) > world.today:
			on_way[part.city] = true
	var touched := {rally: true}
	for u in army.units:
		for i in u.members.size():
			var pid := u.members[i]
			if u.alive[i] == 0 or store.alive[pid] == 0:
				continue
			store.set_army(pid, PopulationStore.NO_ID)
			store.set_stamina(pid, maxi(int(u.hp[i]), 1))
			if rally_ok and not on_way.has(store.city_id[pid]):
				store.set_city(pid, rally)
			var c := store.city_id[pid]
			if world.cities[c].realm != army.realm:
				store.set_role(pid, PopulationStore.Role.FARMER, world.today)
				store.set_rank(pid, PopulationStore.Rank.COMMONER)
			touched[c] = true
		here.horses += u.horses
		u.horses = 0
	RiverMarch.moor(world, army, rally)
	for c in Supply.release_train(world, army, rally):
		touched[c] = true
	here.move_food(army.food, FoodBook.Why.RETURNED)
	army.food = 0.0
	army.contingents = []
	army.state = Army.State.DONE
	EconomySystem.take_census(world, PackedInt32Array(touched.keys()))
	world.war.add_log(world, "%s, %s에서 모이다 흩어짐" % [army.label, here.name])
