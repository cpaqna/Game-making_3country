class_name RoleAllocator
extends RefCounted
## 플레이어가 정한 직업 비율에 맞춰 실제 사람들의 직업을 바꿔 줍니다. (설계서 3-A 인구 배분)
##
## 플레이어는 도시마다 "성인 중 병사 몇 %, 문관 몇 %"만 정하고 (CityData.role_targets),
## 나머지 성인은 모두 백성입니다 (사용자 결정 2026-12-12: 역부·상인 직종 없음). 누가 바뀔지는 능력치를 보고 고릅니다.
##
##   - 인원이 넘치면: 그 직업에 가장 안 맞는 사람부터 백성으로 돌려보냄
##   - 인원이 모자라면: 백성 중 그 직업에 가장 잘 맞는 사람부터 데려옴
##       병사: 16~45세 남성 (무력·통솔), 호구 장부에 오른 만큼만 (draft_target) / 문관: 빈자리는 과거·특채로만 채움 (Talent, 사용자 결정 2026-12-12)
##   - 직업을 바꾼 사람은 적응 기간(GameConfig.ROLE_ADAPT_DAYS) 동안 효율이 떨어짐
##   - 능력치·가족은 그대로 유지 (설계서 영속성 원칙)
##
## 내정 창에서 비율을 바꾸면 바로 실행되고, 매달 결산일에도 실행되어 사망·성인 발현으로 생긴 빈자리를 채웁니다.

const Role := PopulationStore.Role
const Gender := PopulationStore.Gender

## 목표 키 → 직업, 뽑는 조건(남성만?, 최소 나이, 최대 나이)
const RULES := {
	"soldier": {"role": Role.SOLDIER, "male_only": true, "min_age": 16, "max_age": 45},
	"official": {"role": Role.OFFICIAL, "male_only": true, "min_age": 20, "max_age": 65, "exam_only": true},
}
## 매달 자동 조정은 목표와 이만큼(비율) 이상 차이 날 때만 실행 (작은 차이는 무시해서 계산 절약)
const REBALANCE_TOLERANCE := 0.02
## census 의 인원 키
const CENSUS_KEYS := {"soldier": "soldiers", "official": "officials"}
## 한 직업이 성인 중 가질 수 있는 최대 비율 (합계도 이 값을 넘지 않게 내정 창에서 막음)
const MAX_TOTAL_RATIO := 0.6


static func rebalance_all(world: World) -> void:
	var groups := _group_workers(world, -1)
	for city in world.cities:
		_rebalance(world, city, groups[city.id])


## 내정 창에서 목표 비율을 바꿀 때 부릅니다. 범위를 넘지 않게 자른 뒤 바로 인원을 맞춥니다.
static func set_target(world: World, city_id: int, key: String, ratio: float) -> void:
	var city := world.cities[city_id]
	var others := 0.0
	for k in city.role_targets:
		if k != key:
			others += city.role_targets[k]
	var value := clampf(snappedf(ratio, 0.001), 0.0, maxf(MAX_TOTAL_RATIO - others, 0.0))
	# 군을 현으로 나눈 곳은 함께 병사를 모으는 현들이 같은 비율을 씀 (Commandery, 2026-12-23)
	var ids := Commandery.group(world, city_id)
	for c in ids:
		world.cities[c].role_targets[key] = value
		var groups := _group_workers(world, c)
		_rebalance(world, world.cities[c], groups[c], true)
	EconomySystem.take_census(world, ids)  # 생산량 표시가 바로 바뀌도록


## 지난 인구 조사 기준으로 어떤 직업이든 목표 인원과 2% 이상 차이 나면 true
static func needs_rebalance(world: World, city: CityData) -> bool:
	var adults: int = city.census.adults
	for key in RULES:
		var target := _target(world, city, key, adults)
		var current: int = city.census.get(CENSUS_KEYS[key], 0)
		var margin := maxf(target * REBALANCE_TOLERANCE, 3.0)
		if (current - target > margin and not _keeps_soldiers(world, city, key)) or (current < draft_target(city, key, target) - margin):
			return true
	return false


## 플레이어의 현에서는 병사가 목표보다 많아도 저절로 백성으로 돌려보내지 않음 (2026-12-23): 현은 작아서, 점령하고 들어간 군대가
## 다음 달에 모두 백성이 되어 버리기 때문. 내정 창에서 비율을 바꾸면 그때 맞춤. (AI 는 AiDomestic 이 목표 비율로 정함)
static func _keeps_soldiers(world: World, city: CityData, key: String) -> bool:
	return key == "soldier" and city.seat >= 0 and city.realm == world.player_realm


## 새로 채울 수 있는 인원: 병사는 호구 장부에 오른 백성에게서만 뽑으므로 목표 × 장부율까지 (Registry, 2026-12-23). 녹봉이 후하면 장부 밖 백성도 지원 (Recruitment).
## 이미 있는 병사는 장부율이 낮아도 돌려보내지 않음. 문관은 과거로만 채우므로 목표 그대로
static func draft_target(city: CityData, key: String, target: float) -> float:
	return target * Recruitment.draft_share(city) if key == "soldier" else target


## 목표 인원 = 비율 × 일하는 성인. 요충지 나루나 국경 현이 있는 묶음은 병사를 그곳에 더 두므로 현마다 몫이 다름 (Commandery.want, 2026-12-26)
static func _target(world: World, city: CityData, key: String, workers: int) -> float:
	var ratio: float = city.role_targets.get(key, 0.0)
	var adults := int(city.census.get("adults", 0))
	if key != "soldier" or adults <= 0 or city.seat < 0 or city.realm == RealmData.NONE \
			or (KeyPorts.group_garrison(world, city.id) <= 0 and not BorderGuard.active(world, city.id)):
		return ratio * workers
	return minf(Commandery.want(world, city.id, ratio * Commandery.adults(world, city.id)) / adults, MAX_TOTAL_RATIO) * workers


## 도시 하나의 직업 인원을 목표에 맞춥니다.
static func rebalance_city(world: World, city_id: int) -> void:
	var groups := _group_workers(world, city_id)
	_rebalance(world, world.cities[city_id], groups[city_id])


## 일하는 성인(아동·유민 제외)을 도시별·직업별로 모읍니다. only_city 가 -1 이면 모든 도시.
## 돌려주는 값: groups[도시ID] = {"workers": 인원, 직업번호: [ID, ...], ...}
static func _group_workers(world: World, only_city: int) -> Array:
	var groups := []
	for c in world.cities:
		if only_city >= 0 and c.id != only_city:
			groups.append(null)  # 볼 필요 없는 성 (성이 천 곳이 넘어도 빠르게)
			continue
		var g := {"workers": 0}
		for r in Role.values():
			g[r] = []
		groups.append(g)
	var store := world.store
	var alive := store.alive
	var city_of := store.city_id
	var roles := store.role
	var army := store.army_id
	for id in (store.resident_ids(only_city) if only_city >= 0 else store.living_ids()):
		if alive[id] == 0 or army[id] >= 0:
			continue  # 출정 중인 군대의 병사는 직업을 바꾸지 않음
		var c := city_of[id]
		if only_city >= 0 and c != only_city:
			continue
		var r := roles[id]
		if r == Role.CHILD or r == Role.REFUGEE or r == Role.BANDIT:
			continue
		groups[c][r].append(id)
		groups[c].workers += 1
	return groups


## by_command: 내정 창에서 비율을 바꾼 것이면 true (플레이어 현의 넘치는 병사도 돌려보냄)
static func _rebalance(world: World, city: CityData, by_role: Dictionary, by_command: bool = false) -> void:
	var store := world.store
	var workers: int = by_role.workers

	# 1단계: 넘치는 직업은 백성으로 돌려보냄
	for key in RULES:
		if not by_command and _keeps_soldiers(world, city, key):
			continue
		var role: int = RULES[key].role
		var target := int(round(_target(world, city, key, workers)))
		var pool: Array = by_role[role]
		if key == "official" and not world.posted.is_empty():  # 옮겨 온 문관은 정원과 따로 셈 (TalentMoves, 2027-01-02)
			pool = pool.filter(func(id: int) -> bool: return not TalentMoves.is_posted(world, id, city.id))
		var excess: int = pool.size() - target
		if excess > 0:
			var ranked := _rank_by_fit(world, pool, key)  # 잘 맞는 순
			for i in excess:
				var id: int = ranked[ranked.size() - 1 - i]  # 가장 안 맞는 사람부터
				_change_role(world, id, Role.FARMER)
				by_role[Role.FARMER].append(id)

	# 2단계: 모자라는 직업은 백성 중에서 데려옴
	for key in RULES:
		var rule: Dictionary = RULES[key]
		if rule.get("exam_only", false):
			continue  # 문관 빈자리는 과거·특채로만 채움 (Talent)
		var target := int(round(draft_target(city, key, _target(world, city, key, workers))))
		var lack: int = target - by_role[rule.role].size()
		if rule.role == Role.SOLDIER:
			lack -= just_left(world, city.id)
		if lack <= 0:
			continue
		# [속도] 백성이 수만 명이라 함수 호출 없이 배열을 직접 읽어 후보를 거릅니다.
		var roles := store.role
		var gender := store.gender
		var birth := store.birth_day
		var youngest_birth: int = world.today - int(rule.min_age) * GameConfig.DAYS_PER_YEAR
		var oldest_birth: int = world.today - (int(rule.max_age) + 1) * GameConfig.DAYS_PER_YEAR
		var male_only: bool = rule.male_only
		var candidates := []
		for id in by_role[Role.FARMER]:
			if roles[id] != Role.FARMER:
				continue
			if male_only and gender[id] != Gender.MALE:
				continue
			var b := birth[id]
			if b <= youngest_birth and b > oldest_birth:  # 나이가 min_age~max_age 사이
				candidates.append(id)
		var ranked := _rank_by_fit(world, candidates, key)
		for i in mini(lack, ranked.size()):
			_change_role(world, ranked[i], rule.role)


## 이 성에서 떠난 지 한 달이 안 된 군대의 병사 수. 곧 돌아올 수 있으니 그 자리는 아직 비었다고 보지 않음
## (성마다 결산일이 달라서, 이 규칙이 없으면 출정한 며칠 뒤에 백성을 또 병사로 뽑게 됨. 2026-12-23)
## 여러 현에서 모인 군대는 그 현 몫을 성인 수 비율로 어림
static func just_left(world: World, city_id: int) -> int:
	var n := 0
	for a in world.war.armies:
		if world.today - a.left_on < GameConfig.DAYS_PER_MONTH and Commandery.same_group(world, a.home_city, city_id):
			n += a.alive_count()
	if n == 0 or world.cities[city_id].seat < 0:
		return n
	return roundi(float(n) * int(world.cities[city_id].census.adults) / maxi(Commandery.adults(world, city_id), 1))


## 직업에 잘 맞는 순서로 정렬한 ID 목록을 돌려줍니다.
## 지휘관 계급이 있는 사람은 병사에서 가장 늦게 빠지도록 점수를 크게 더합니다.
static func _rank_by_fit(world: World, ids: Array, key: String) -> Array:
	var store := world.store
	# 점수에 쓸 능력치 두 개와 계급 가중치 (배열을 지역 변수로 꺼내 빠르게 읽음)
	var a: PackedFloat32Array
	var b: PackedFloat32Array
	var rank_weight := 1000.0
	match key:
		"soldier":
			a = store.might
			b = store.leadership
		_:
			a = store.admin
			b = store.politics
	var ranks := store.rank
	var origins := store.origin
	var governors := Governors.all_ids(world) if key == "official" else {}
	var scored: Array[Vector2i] = []
	for id in ids:
		var score: float = a[id] + ranks[id] * rank_weight
		if origins[id] == PopulationStore.Origin.RECOMMENDED:
			score += GameConfig.RECOMMENDED_KEEP_WEIGHT  # 특채는 물러나지 않음
		elif origins[id] != PopulationStore.Origin.NONE:
			score += GameConfig.EXAM_KEEP_WEIGHT  # 과거 출신은 조금 우대
		if governors.has(id):
			score += rank_weight  # 태수는 물러나지 않음 (2026-12-23)
		if not b.is_empty():
			score += b[id]
		scored.append(Vector2i(int(score * 100.0), id))
	scored.sort()
	scored.reverse()
	var result := []
	for v in scored:
		result.append(v.y)
	return result


## 직업을 바꾸고 적응 기간을 시작합니다. 병사가 아니게 되면 군 계급을, 문관이 아니게 되면 문관 계급을 내려놓습니다.
static func _change_role(world: World, id: int, new_role: int) -> void:
	var store := world.store
	var rank := store.rank[id]
	if new_role == Role.OFFICIAL:
		store.set_rank(id, PopulationStore.Rank.OFFICIAL)
	elif new_role != Role.SOLDIER and rank != PopulationStore.Rank.COMMONER:
		store.set_rank(id, PopulationStore.Rank.COMMONER)
	elif new_role == Role.SOLDIER and rank == PopulationStore.Rank.OFFICIAL:
		store.set_rank(id, PopulationStore.Rank.COMMONER)
	store.set_role(id, new_role, world.today)
