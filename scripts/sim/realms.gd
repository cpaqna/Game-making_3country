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


## 이 세력이 가진 도시 수
static func count_of(world: World, realm_id: int) -> int:
	var n := 0
	for c in world.cities:
		if c.realm == realm_id:
			n += 1
	return n


## 세력의 수도: 군주가 사는 성. 군주가 없거나 성 밖에 나가 있으면 사람이 가장 많은 성 (성이 없으면 -1)
static func capital(world: World, realm_id: int) -> int:
	var ruler := world.realms[realm_id].ruler_id if realm_id >= 0 and realm_id < world.realms.size() else PopulationStore.NO_ID
	if ruler != PopulationStore.NO_ID and world.store.alive[ruler] == 1:
		var home := world.store.city_id[ruler]
		if home >= 0 and world.cities[home].realm == realm_id:
			return home
	var best := -1
	for c in cities_of(world, realm_id):
		if best < 0 or world.cities[c].census.population > world.cities[best].census.population:
			best = c
	return best


## 세력 이름. 군웅이 차지하지 않은 도시는 아직 망하지 않은 "한나라" 땅 (사용자 결정 2027-01-02)
static func realm_name(world: World, realm_id: int) -> String:
	if realm_id < 0 or realm_id >= world.realms.size():
		return "한나라"
	return world.realms[realm_id].name


## 깃발에 쓰는 성씨 한자. 주인 없는 성은 빈 글자
static func realm_mark(world: World, realm_id: int) -> String:
	return "" if realm_id < 0 or realm_id >= world.realms.size() else world.realms[realm_id].mark


## 세력 색. 주인 없는 도시는 회색
static func realm_color(world: World, realm_id: int) -> Color:
	if realm_id < 0 or realm_id >= world.realms.size():
		return GameConfig.NO_REALM_COLOR
	return world.realms[realm_id].color


## 세력 하나의 합계. 키: cities(도시 수), population, soldiers, food (2026-12-22: 금·군수물자 없앰)
## 인구·병사는 매달 1일 인구 조사(census) 값이라 가볍습니다.
static func totals(world: World, realm_id: int) -> Dictionary:
	var t := {"cities": 0, "population": 0, "soldiers": 0, "food": 0.0}
	for c in world.cities:
		if c.realm != realm_id:
			continue
		t.cities += 1
		t.population += int(c.census.population)
		t.soldiers += int(c.census.soldiers)
		t.food += c.food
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


## 두 도시 사이 길을 수레 없는 보병이 가는 데 걸리는 날 (길 하나 기준, 소수점까지. 2027-01-02 사용자 결정: 실제 거리만큼)
## 길이 지나는 지형(산·늪·숲·구릉·강)만큼 더 걸림 (WorldTerrain.road_factor, 사용자 결정 2026-12-13)
static func travel_days(world: World, a: int, b: int) -> float:
	var pa := world.cities[a].world_pos
	var pb := world.cities[b].world_pos
	var dist := pa.distance_to(pb) * WorldTerrain.road_factor(pa, pb)
	if is_track(world, a, b):
		dist /= GameConfig.TRACK_SPEED
	return maxf(dist / GameConfig.MAP_UNITS_PER_MARCH_DAY, 0.05)


## 두 성을 잇는 것이 도로가 아니라 벌판의 들길인지
static func is_track(world: World, a: int, b: int) -> bool:
	return world.tracks.has(Vector2i(mini(a, b), maxi(a, b)))


## 플레이어가 맡을 세력을 바꿉니다. (전국 지도의 [내 세력] 고르기)
static func set_player_realm(world: World, realm_id: int) -> void:
	if realm_id >= 0 and realm_id < world.realms.size():
		world.player_realm = realm_id


## 길을 따라 a → b 로 가는 가장 짧은(행군 일수 합이 가장 적은) 도시 순서. 갈 수 없으면 빈 배열 (계산은 RouteFinder)
## through_realm 을 주면 중간에 지나는 도시는 그 세력 도시만 씀 (수송대가 적 도시를 지나지 않게)
const ANY_REALM := -99
static func find_path(world: World, a: int, b: int, through_realm: int = ANY_REALM) -> Array[int]:
	return world.routes.find(world, a, b, through_realm)


## a → b 로 가는 가장 짧은 길의 행군 일수 합 (find_path + path_days 와 같은 값을 바로 꺼냄). 갈 수 없으면 -1
static func route_days(world: World, a: int, b: int) -> float:
	return world.routes.days_to(world, a, b)


## 길 순서대로 갈 때 걸리는 행군 일수 합
static func path_days(world: World, path: Array[int]) -> float:
	var total := 0.0
	for i in path.size() - 1:
		total += travel_days(world, path[i], path[i + 1])
	return total


## 세력마다 인구 합 (세력 ID → 사람 수, 성마다 지난 인구 조사 기준)
static func populations(world: World) -> Dictionary:
	var pops := {}
	for c in world.cities:
		if c.realm != RealmData.NONE:
			pops[c.realm] = int(pops.get(c.realm, 0)) + int(c.census.get("population", 0))
	return pops
