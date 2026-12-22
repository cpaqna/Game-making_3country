class_name Realms
extends RefCounted
## 세력과 전국 지도에 관한 계산 도우미입니다. (Phase 4-①)
##
## - 군주 연결: realms.json 의 군주 이름과 같은 역사 인물을 찾아 RealmData.ruler_id 에 적음
## - 세력의 도시 목록, 세력별 합계(인구·병사·식량·금)
## - 길: 두 도시가 이어져 있는지, 길 거리와 행군 일수
## 값을 읽기만 하는 함수가 대부분이라 화면 코드에서도 안심하고 불러도 됩니다.


## 각 세력의 군주(같은 이름의 사람)를 찾아 연결합니다. 세계를 만들 때 한 번 부릅니다.
static func link_rulers(world: World) -> void:
	var store := world.store
	var by_name := {}
	for r in world.realms:
		r.ruler_id = PopulationStore.NO_ID
		if r.ruler_name != "":
			by_name[r.ruler_name] = r
	# 역사 인물은 생성 맨 마지막에 추가되므로 뒤에서부터 찾으면 금방 끝남
	var remaining := by_name.size()
	var id := store.size() - 1
	while id >= 0 and remaining > 0:
		var r: RealmData = by_name.get(store.names[id])
		if r != null and r.ruler_id == PopulationStore.NO_ID and store.alive[id] == 1:
			r.ruler_id = id
			remaining -= 1
		id -= 1


## 이 세력이 가진 도시 ID 목록 (ID 순)
static func cities_of(world: World, realm_id: int) -> Array[int]:
	var result: Array[int] = []
	for c in world.cities:
		if c.realm == realm_id:
			result.append(c.id)
	return result


## 세력 이름. 주인 없는 도시는 "공백지"
static func realm_name(world: World, realm_id: int) -> String:
	if realm_id < 0 or realm_id >= world.realms.size():
		return "공백지"
	return world.realms[realm_id].name


## 세력 색. 주인 없는 도시는 회색
static func realm_color(world: World, realm_id: int) -> Color:
	if realm_id < 0 or realm_id >= world.realms.size():
		return GameConfig.NO_REALM_COLOR
	return world.realms[realm_id].color


## 세력 하나의 합계. 키: cities(도시 수), population, soldiers, food, gold, goods
## 인구·병사는 매달 1일 인구 조사(census) 값이라 가볍습니다.
static func totals(world: World, realm_id: int) -> Dictionary:
	var t := {"cities": 0, "population": 0, "soldiers": 0, "food": 0.0, "gold": 0.0, "goods": 0.0}
	for c in world.cities:
		if c.realm != realm_id:
			continue
		t.cities += 1
		t.population += int(c.census.population)
		t.soldiers += int(c.census.soldiers)
		t.food += c.food
		t.gold += c.gold
		t.goods += c.goods
	return t


## 군주 소개 글자. 예) "조조 (35세, 통솔 70)" / 군주가 없거나 죽었으면 "군주 없음"
static func ruler_text(world: World, realm_id: int) -> String:
	if realm_id < 0 or realm_id >= world.realms.size():
		return "군주 없음"
	var id := world.realms[realm_id].ruler_id
	if id == PopulationStore.NO_ID or world.store.alive[id] == 0:
		return "군주 없음"
	var store := world.store
	return "%s (%d세, 통솔 %d·무력 %d·모사 %d·용인 %d)" % [store.names[id], store.get_age(id, world.today),
			int(store.leadership[id]), int(store.might[id]), int(store.politics[id]), int(store.judgment[id])]


## 두 도시가 길로 바로 이어져 있는지
static func has_road(world: World, a: int, b: int) -> bool:
	return world.cities[a].neighbors.has(b)


## 두 도시 사이 지도 거리를 행군 일수로 바꿉니다 (길 하나 기준, 최소 1일)
## 길이 지나는 지형(산·늪·숲·구릉·강)만큼 더 걸림 (WorldTerrain.road_factor, 사용자 결정 2026-12-13)
static func travel_days(world: World, a: int, b: int) -> int:
	var pa := world.cities[a].world_pos
	var pb := world.cities[b].world_pos
	var dist := pa.distance_to(pb) * WorldTerrain.road_factor(pa, pb)
	return maxi(1, ceili(dist / GameConfig.MAP_UNITS_PER_MARCH_DAY))


## 플레이어가 맡을 세력을 바꿉니다. (전국 지도의 [내 세력] 고르기)
static func set_player_realm(world: World, realm_id: int) -> void:
	if realm_id >= 0 and realm_id < world.realms.size():
		world.player_realm = realm_id


## 길을 따라 a → b 로 가는 가장 짧은(행군 일수 합이 가장 적은) 도시 순서. 갈 수 없으면 빈 배열
## (다익스트라 방식: 가까운 도시부터 하나씩 확정해 나감. 도시가 15곳뿐이라 단순하게 씀)
## through_realm 을 주면 중간에 지나는 도시는 그 세력 도시만 씀 (수송대가 적 도시를 지나지 않게)
## avoid 에 도시 ID 를 키로 넣으면 그 도시는 지나가지 않음 (상단이 전쟁 중인 세력 도시를 피함)
const ANY_REALM := -99
static func find_path(world: World, a: int, b: int, through_realm: int = ANY_REALM, avoid: Dictionary = {}) -> Array[int]:
	var n := world.cities.size()
	var dist: Array[int] = []
	var prev: Array[int] = []
	var done: Array[bool] = []
	for i in n:
		dist.append(1 << 30)
		prev.append(-1)
		done.append(false)
	dist[a] = 0
	for _step in n:
		var best := -1
		for i in n:
			if not done[i] and (best < 0 or dist[i] < dist[best]):
				best = i
		if best < 0 or dist[best] >= 1 << 30:
			break
		done[best] = true
		if best == b:
			break
		for nb in world.cities[best].neighbors:
			if through_realm != ANY_REALM and nb != b and world.cities[nb].realm != through_realm:
				continue
			if nb != b and avoid.has(nb):
				continue
			var d := dist[best] + travel_days(world, best, nb)
			if d < dist[nb]:
				dist[nb] = d
				prev[nb] = best
	var path: Array[int] = []
	if dist[b] >= 1 << 30:
		return path
	var c := b
	while c != -1:
		path.push_front(c)
		c = prev[c]
	return path


## 길 순서대로 갈 때 걸리는 행군 일수 합
static func path_days(world: World, path: Array[int]) -> int:
	var total := 0
	for i in path.size() - 1:
		total += travel_days(world, path[i], path[i + 1])
	return total
