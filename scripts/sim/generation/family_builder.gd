class_name FamilyBuilder
extends RefCounted
## 초기 인구에 가족 관계를 만들어 줍니다. (설계서 2-B 결혼과 출산)
##
##   1. 부부 맺기: 16세 이상 성인 중 일부를 비슷한 나이끼리 짝지어 배우자 ID를 연결
##   2. 부모 연결: 아이(0~13세)마다, 같은 도시에서 아이를 16~42세에 낳았을
##      나이의 기혼 여성을 어머니로, 그 남편을 아버지로 연결
##
## 부모 정보는 나중에 아이가 14세가 될 때 "부모 평균 능력치"를 물려받는 데 쓰입니다.

const Gender := PopulationStore.Gender
const NO_ID := PopulationStore.NO_ID

## 16~19세 중 이미 결혼한 사람의 비율 (20세 이상은 GameConfig.START_MARRIAGE_RATE)
const TEEN_MARRIAGE_RATE := 0.3
## 어머니 후보를 찾을 때 몇 번까지 다시 뽑아볼지
const MOTHER_SEARCH_TRIES := 8


static func build_families(world: World, ids: PackedInt32Array) -> void:
	_marry_adults(world, ids)
	_link_children_to_parents(world, ids)


## 결혼할 남녀를 뽑아 나이순으로 정렬한 뒤, 같은 순번끼리 짝지어 줍니다.
## (나이순으로 줄 세운 뒤 짝지으니 자연스럽게 비슷한 나이끼리 부부가 됩니다)
static func _marry_adults(world: World, ids: PackedInt32Array) -> void:
	var store := world.store
	var rng := world.rng
	var men: Array[Vector2i] = []    # Vector2i(생일, ID). 생일순 정렬 = 나이순 정렬
	var women: Array[Vector2i] = []
	for id in ids:
		var age := store.get_age(id, world.today)
		if age < GameConfig.MARRIAGE_MIN_AGE:
			continue
		var rate := GameConfig.START_MARRIAGE_RATE if age >= 20 else TEEN_MARRIAGE_RATE
		if rng.randf() >= rate:
			continue
		var entry := Vector2i(store.birth_day[id], id)
		if store.gender[id] == Gender.MALE:
			men.append(entry)
		else:
			women.append(entry)
	men.sort()
	women.sort()
	var pairs := mini(men.size(), women.size())
	for i in pairs:
		store.marry(men[i].y, women[i].y)


## 아이마다 부모를 찾아 연결합니다.
static func _link_children_to_parents(world: World, ids: PackedInt32Array) -> void:
	var store := world.store
	var rng := world.rng
	# 기혼 여성을 나이별 바구니에 나눠 담습니다. mothers_by_age[나이] = [ID, ID, ...]
	var mothers_by_age := {}
	for id in ids:
		if store.gender[id] == Gender.FEMALE and store.spouse_id[id] != NO_ID:
			var age := store.get_age(id, world.today)
			if not mothers_by_age.has(age):
				mothers_by_age[age] = []  # 일반 Array (사전 안의 Packed 배열은 복사되어 추가가 안 됨)
			mothers_by_age[age].append(id)

	for id in ids:
		var child_age := store.get_age(id, world.today)
		if child_age >= GameConfig.ADULT_AGE:
			continue
		var mother := _pick_mother(rng, mothers_by_age, child_age)
		if mother != NO_ID:
			store.set_parents(id, store.spouse_id[mother], mother)


## 아이 나이 + (16~42) 살인 기혼 여성 중 한 명을 무작위로 고릅니다. 못 찾으면 -1.
static func _pick_mother(rng: RandomNumberGenerator, mothers_by_age: Dictionary, child_age: int) -> int:
	for t in MOTHER_SEARCH_TRIES:
		var mother_age := child_age + rng.randi_range(GameConfig.BIRTH_MIN_AGE, GameConfig.BIRTH_MAX_AGE)
		if mothers_by_age.has(mother_age):
			var bucket: Array = mothers_by_age[mother_age]
			return bucket[rng.randi() % bucket.size()]
	return NO_ID
