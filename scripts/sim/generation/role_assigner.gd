class_name RoleAssigner
extends RefCounted
## 초기 인구에게 직업과 계급을 나눠 줍니다. (설계서 3-A 인구 배분, 2-C 계급)
##
## 직업 배정 순서 (먼저 뽑힌 사람은 다음 단계에서 제외):
##   1. 병사: 16~45세 남성 중에서
##   2. 문관: 20~65세 남성 중에서 (START_OFFICIAL_SHARE, 계급 = 문관)
##   3. 유민: 성인 누구나 (평원처럼 유민이 몰린 도시)
##   4. 나머지 성인은 모두 백성 (60세 이상 노인도 농사를 지음. 노역·장사도 백성이 함)
## 병사·유민 비율은 data/cities.json 의 role_ratio 에서 정합니다. (사용자 결정 2026-12-12: 역부·상인 직종 없음)

const Role := PopulationStore.Role
const Stat := PopulationStore.Stat
const Rank := PopulationStore.Rank

## 직업별로 경력이 쌓이는 능력치 [능력치, 배율]. 배율 0.5면 절반 속도로 오름.
const ROLE_EXPERIENCE := {
	Role.FARMER: [[Stat.FARMING, 1.0], [Stat.LABOR, 0.3]],
	Role.OFFICIAL: [[Stat.ADMIN, 0.6], [Stat.POLITICS, 0.4]],
	Role.SOLDIER: [[Stat.MIGHT, 1.0], [Stat.LEADERSHIP, 0.5]],
	Role.REFUGEE: [[Stat.FARMING, 0.5]],
}
## 경력은 최대 몇 년까지만 인정할지 (초기 생성 때 고참이 너무 강해지지 않도록)
const MAX_EXPERIENCE_YEARS := 20


## 도시 사람들(ids) 중 성인에게 직업을 배정하고, 경력만큼 능력치를 올립니다.
static func assign_roles(world: World, city: CityData, ids: PackedInt32Array) -> void:
	var store := world.store
	var adults := PackedInt32Array()
	for id in ids:
		if store.get_age(id, world.today) >= GameConfig.ADULT_AGE:
			adults.append(id)
	adults = _shuffled(world.rng, adults)

	var n := adults.size()
	var ratio := city.start_role_ratio
	# 주인 없는 현은 상비병이 없음 (민병이 지킴, 2026-12-23). 주인 없는 군의 치소만 한 줌 지킴
	var soldier_share := float(ratio.get("soldier", 0))
	if city.seat >= 0 and city.realm == RealmData.NONE:
		soldier_share = minf(soldier_share, GameConfig.OWNERLESS_SEAT_SOLDIERS) if city.seat == city.id else 0.0
	_fill_role(world, adults, Role.SOLDIER, int(n * soldier_share), true, 16, 45)
	_fill_role(world, adults, Role.OFFICIAL, int(n * GameConfig.START_OFFICIAL_SHARE), true, 20, 65)
	_fill_role(world, adults, Role.REFUGEE, int(n * float(ratio.get("refugee", 0))), false, 14, 999)
	# 아직 직업이 없는(= 아동 상태로 남은) 성인은 모두 백성. 문관은 계급도 문관
	for id in adults:
		if store.role[id] == Role.CHILD:
			store.set_role(id, Role.FARMER)
		elif store.role[id] == Role.OFFICIAL:
			store.set_rank(id, Rank.OFFICIAL)

	for id in adults:
		_apply_role_experience(world, id)


## 조건에 맞는 사람을 target 명이 될 때까지 해당 직업으로 배정합니다.
static func _fill_role(world: World, adults: PackedInt32Array, new_role: int, target: int,
		male_only: bool, min_age: int, max_age: int) -> void:
	var store := world.store
	var count := 0
	for id in adults:
		if count >= target:
			return
		if store.role[id] != Role.CHILD:
			continue  # 이미 다른 직업
		if male_only and store.gender[id] != PopulationStore.Gender.MALE:
			continue
		var age := store.get_age(id, world.today)
		if age < min_age or age > max_age:
			continue
		store.set_role(id, new_role)
		count += 1


## (나이 - 14)년 동안 지금 직업에 종사했다고 보고 경력만큼 능력치를 올립니다.
static func _apply_role_experience(world: World, id: int) -> void:
	var store := world.store
	var years := mini(store.get_age(id, world.today) - GameConfig.ADULT_AGE, MAX_EXPERIENCE_YEARS)
	if years <= 0:
		return
	for pair in ROLE_EXPERIENCE.get(int(store.role[id]), []):
		var amount: float = years * GameConfig.YEARLY_ROLE_EXPERIENCE * pair[1]
		store.add_stat_experience(id, pair[0], amount)


## 병사들 중 (통솔 + 무력) 합계가 높은 순으로 지휘관 계급을 줍니다.
## 병사 1000명당 천인장 1명, 100명당 백부장 1명, 10명당 십인장 1명.
static func assign_soldier_ranks(world: World, ids: PackedInt32Array) -> void:
	var store := world.store
	# Vector2i(점수, ID)로 묶어서 정렬하면 빠릅니다. 점수가 높은 순으로 뒤집습니다.
	var soldiers: Array[Vector2i] = []
	for id in ids:
		if store.role[id] == Role.SOLDIER and store.rank[id] == Rank.COMMONER:
			var score := int((store.leadership[id] + store.might[id]) * 10.0)
			soldiers.append(Vector2i(score, id))
	soldiers.sort()
	soldiers.reverse()

	var n := soldiers.size()
	var chiliarchs := n / GameConfig.SOLDIERS_PER_CHILIARCH
	var centurions := n / GameConfig.SOLDIERS_PER_CENTURION
	var squad_leaders := n / GameConfig.SOLDIERS_PER_SQUAD_LEADER
	for i in n:
		var id := soldiers[i].y
		if i < chiliarchs:
			store.set_rank(id, Rank.CHILIARCH)
		elif i < chiliarchs + centurions:
			store.set_rank(id, Rank.CENTURION)
		elif i < chiliarchs + centurions + squad_leaders:
			store.set_rank(id, Rank.SQUAD_LEADER)
		else:
			return


## 배열 순서를 무작위로 섞은 새 배열을 돌려줍니다. (피셔-예이츠 셔플, 같은 seed 면 같은 결과)
static func _shuffled(rng: RandomNumberGenerator, source: PackedInt32Array) -> PackedInt32Array:
	var arr := source.duplicate()
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	return arr
