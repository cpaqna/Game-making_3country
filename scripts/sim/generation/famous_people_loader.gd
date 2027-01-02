class_name FamousPeopleLoader
extends RefCounted
## data/famous_people.json 의 역사 인물을 인구 풀에 추가합니다. (설계서 2-C 유명 인물 구현)
##
## 역사 인물도 특별한 유닛이 아니라 평범한 사람과 똑같은 한 줄 데이터입니다.
## 다만 잠재력(potential)이 매우 높아서, 실전 공적과 천거로 크게 성장할 수 있습니다.

const ROLE_BY_KEY := {
	"child": PopulationStore.Role.CHILD,  # 아직 14세가 안 된 인물 (2026-12-22): 능력치는 앞으로 자랄 방향만 작게 적음 (용인술은 경험으로 자라지 않으므로 어른 값)
	"farmer": PopulationStore.Role.FARMER,
	"official": PopulationStore.Role.OFFICIAL,
	# 옛 직업 이름 (사용자 결정 2026-12-12: 역부·상인 직종 없음) → 백성. 단 계급이 문관이면 문관 (아래 add_all)
	"artisan": PopulationStore.Role.FARMER,
	"laborer": PopulationStore.Role.FARMER,
	"soldier": PopulationStore.Role.SOLDIER,
	"refugee": PopulationStore.Role.REFUGEE,
}

const RANK_BY_KEY := {
	"commoner": PopulationStore.Rank.COMMONER,
	"squad_leader": PopulationStore.Rank.SQUAD_LEADER,
	"centurion": PopulationStore.Rank.CENTURION,
	"chiliarch": PopulationStore.Rank.CHILIARCH,
	"general": PopulationStore.Rank.GENERAL,
	"official": PopulationStore.Rank.OFFICIAL,
}

## JSON 의 능력치 이름 → 능력치 번호
const STAT_BY_KEY := {
	"leadership": PopulationStore.Stat.LEADERSHIP,
	"might": PopulationStore.Stat.MIGHT,
	"politics": PopulationStore.Stat.POLITICS,
	"admin": PopulationStore.Stat.ADMIN,
	"farming": PopulationStore.Stat.FARMING,
	"labor": PopulationStore.Stat.LABOR,
	"judgment": PopulationStore.Stat.JUDGMENT,
	"flattery": PopulationStore.Stat.FLATTERY,
}
## 자료에 없을 때의 용인술·아첨 (2026-12-22)
const DEFAULT_BY_KEY := {"judgment": 30, "flattery": 5}


## 역사 인물의 능력치 한계: 잠재력 총량을 지금 능력치 모양대로 나눔 (관우는 무력·통솔 쪽, 순욱은 모사·행정 쪽).
## 몫 = 지금 값 + FAMOUS_CAP_SHARE_FLOOR. 한계는 지금 값보다 낮지 않음 (2026-12-22)
static func _set_caps(store: PopulationStore, id: int) -> void:
	var n := PopulationStore.STAT_COUNT
	var stat_sum := 0.0
	for s in n:
		stat_sum += store.get_stat(id, s)
	# 바닥 몫은 능력치 합에 비례 (아이는 능력치가 작게 적혀 있어도 같은 모양으로 나뉨)
	var floor_share := GameConfig.FAMOUS_CAP_SHARE_FLOOR * stat_sum / GameConfig.FAMOUS_CAP_FLOOR_REF
	var total := stat_sum + floor_share * n
	var budget := float(store.potential[id]) * n
	for s in n:
		var v := store.get_stat(id, s)
		store.set_stat_cap(id, s, maxf(v, budget * (v + floor_share) / total))


## 모든 역사 인물을 추가하고, 추가된 ID 목록을 돌려줍니다.
static func add_all(world: World) -> PackedInt32Array:
	var added := PackedInt32Array()
	var by_name := {}
	var fathers := {}  # 사람 ID → 아버지 이름 (모두 넣은 뒤에 잇기)
	var places := _places(world)
	for d in DataLoader.load_famous_people():
		var home := int(places.get(str(d.get("at", "")), d.get("city", world.cities.size())))
		if home >= world.cities.size():
			continue  # 시험장(도시 일부만 만든 세계)에 없는 도시의 인물은 건너뜀
		var id := _add_one(world, d, home)
		added.append(id)
		by_name[str(d.get("name", ""))] = id
		if d.has("father"):
			fathers[id] = str(d.father)
	# 아버지 잇기 (군주가 죽으면 아들이 이음, Succession). 어머니는 적지 않음
	for id in fathers:
		if by_name.has(fathers[id]):
			world.store.set_parents(id, by_name[fathers[id]], PopulationStore.NO_ID)
	return added


## "at" 에 적는 곳 이름 → 성 번호: 군 이름이면 그 치소, 아니면 현 이름 (2027-01-02). 현이 없는 옛 지도에서는 비어 있음
static func _places(world: World) -> Dictionary:
	var out := {}
	if world.commanderies.is_empty():
		return out
	for c in world.cities:
		out[c.name] = c.id
	for seat in world.commanderies:
		out[world.cities[seat].commandery] = seat
	return out


static func _add_one(world: World, d: Dictionary, home: int) -> int:
	var store := world.store
	var g: int = PopulationStore.Gender.FEMALE if str(d.get("gender", "M")) == "F" else PopulationStore.Gender.MALE
	var age := int(d.get("age", 20))
	var birth := PopulationGenerator.make_birth_day(world.rng, age, world.today)
	var id := store.add_person(str(d.get("name", "무명")), g, birth, home)
	store.set_potential(id, int(d.get("potential", 50)))
	for key in STAT_BY_KEY:
		store.set_stat(id, STAT_BY_KEY[key], float(d.get(key, DEFAULT_BY_KEY.get(key, 0))))
	_set_caps(store, id)
	store.set_role(id, ROLE_BY_KEY.get(str(d.get("role", "farmer")), PopulationStore.Role.FARMER))
	store.set_rank(id, RANK_BY_KEY.get(str(d.get("rank", "commoner")), PopulationStore.Rank.COMMONER))
	if store.rank[id] == PopulationStore.Rank.OFFICIAL:
		store.set_role(id, PopulationStore.Role.OFFICIAL)  # 문관 계급이면 직업도 문관
	# 역사 상성 (2026-12-22): 주군·좋게 본 군주·꺼린 군주 (군주 이름)
	if d.has("master") or d.has("likes") or d.has("dislikes"):
		world.bonds[id] = {"master": str(d.get("master", "")), "likes": Array(d.get("likes", [])), "dislikes": Array(d.get("dislikes", []))}
	return id


## 잠재력이 기준 이상인 사람(=인재)의 ID 목록. 대시보드의 "인재 명단"에 씁니다.
static func find_talents(world: World, min_potential: int) -> PackedInt32Array:
	var store := world.store
	var result := PackedInt32Array()
	var alive := store.alive  # [속도] 30만 명 반복이라 배열을 지역 변수로 꺼내 읽음
	var potential := store.potential
	for id in store.size():
		if alive[id] == 1 and potential[id] >= min_potential:
			result.append(id)
	return result
