class_name TalentRoll
extends RefCounted
## 이 파일이 하는 일: 한 세력의 인재 명부를 뽑습니다 (사용자 요청 2027-01-02). 인재 = 문관 + 백부장 이상 무관 + 군주.
## 인재 창(TalentWindow)이 씁니다. 읽기만 하고 아무것도 바꾸지 않습니다.
## 남의 세력은 내 정보망(Intel) 안의 성에 사는 사람만 나옵니다. 잠재력과 아첨은 게임에서 숨기는 값이라 쓰지 않습니다.

const R := PopulationStore.Rank
## 지위 순서: 군주 > 장군 > 태수 > 천인장 > 문관 > 백부장
const GRADE := {R.GENERAL: 5, R.CHILIARCH: 3, R.OFFICIAL: 2, R.CENTURION: 1}
const GRADE_RULER := 9
const GRADE_GOVERNOR := 4

enum Kind { ALL, CIVIL, MILITARY }
## 처음 누르면 작은 것부터(가나다순) 늘어놓는 정렬. 나머지는 큰 것부터
const SORT_UP := ["name", "city"]


## 이 세력의 인재 ID 전부
static func members(world: World, realm: int) -> PackedInt32Array:
	var store := world.store
	var open := {}
	for c in Realms.cities_of(world, realm):
		if Intel.knows_city(world, world.player_realm, c):
			open[c] = true
	var ruler := ruler_of(world, realm)
	var out := PackedInt32Array()
	for id in store.special_ids():
		if store.alive[id] == 1 and open.has(store.city_id[id]) and (id == ruler or is_civil(store, id) or is_military(store, id)):
			out.append(id)
	return out


static func is_civil(store: PopulationStore, id: int) -> bool:
	return store.role[id] == PopulationStore.Role.OFFICIAL


static func is_military(store: PopulationStore, id: int) -> bool:
	return store.role[id] == PopulationStore.Role.SOLDIER and store.rank[id] >= R.CENTURION


static func ruler_of(world: World, realm: int) -> int:
	return world.realms[realm].ruler_id if realm >= 0 else PopulationStore.NO_ID


## 명부에서 골라 정렬. find = 이름에 든 글자 (비우면 모두), up = 작은 것부터
## sort = "name"(이름)·"grade"(지위)·"city"(있는 성)·"age"(나이), 나머지는 PopulationStore 의 열 이름 그대로
static func pick(world: World, ids: PackedInt32Array, kind: Kind, sort: String, find := "", up := false) -> Array[int]:
	var store := world.store
	var governors := Governors.all_ids(world)
	var rulers := {}
	for r in world.realms:
		rulers[r.ruler_id] = true
	var scored: Array[Array] = []  # [정렬 값, 가장 높은 능력치, ID, 맨 뒤로 보낼지]
	for id in ids:
		if (kind == Kind.CIVIL and not is_civil(store, id)) or (kind == Kind.MILITARY and not is_military(store, id)):
			continue
		if find != "" and not store.names[id].contains(find):
			continue
		var best := maxf(maxf(store.leadership[id], store.might[id]), maxf(store.politics[id], store.admin[id]))
		var score: Variant
		match sort:
			"name":
				score = store.names[id]
			"city":
				score = world.cities[store.city_id[id]].name
			"age":
				score = float(-store.birth_day[id])
			"grade":
				score = _grade(world, id, rulers, governors)
			_:
				score = float(int(store.get(sort)[id]))  # 화면에 보이는 정수로 견줌
		scored.append([score, best, id, sort == "loyalty" and rulers.has(id)])  # 군주는 충성이 없어 늘 맨 뒤
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[3] != b[3]:
			return b[3]
		if a[0] != b[0]:
			return a[0] < b[0] if up else a[0] > b[0]
		return a[1] > b[1] if a[1] != b[1] else a[2] < b[2])
	var out: Array[int] = []
	for s in scored:
		out.append(s[2])
	return out


static func _grade(world: World, id: int, rulers: Dictionary, governors: Dictionary) -> float:
	if rulers.has(id):
		return GRADE_RULER
	var g: int = GRADE.get(world.store.rank[id], 0)
	if governors.has(id) and not Governors.is_county(world.cities[governors[id]]):
		g = maxi(g, GRADE_GOVERNOR)
	return g


## "장군", "진류 태수", "군주" 같은 자리 이름
static func post(world: World, id: int, governors: Dictionary) -> String:
	var store := world.store
	var city := world.cities[store.city_id[id]]
	if city.realm >= 0 and ruler_of(world, city.realm) == id:
		return "군주"
	if governors.has(id):
		var at := world.cities[governors[id]]
		return "%s %s" % [at.name, Governors.title(at)]
	return PopulationStore.RANK_NAMES[store.rank[id]]
