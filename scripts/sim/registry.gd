class_name Registry
extends RefCounted
## 이 파일이 하는 일: 문관이 하는 일 = 호구 조사와 세금 (사용자 결정 2026-12-23: 문관에게 실제 역할을 줌)
##
## [장부율] 백성 중 호구 장부에 오른 비율(CityData.registered). 장부에 오른 백성에게서만
##   세금을 걷고(Taxation.daily) 병사를 새로 뽑음(RoleAllocator.draft_target). 매달 목표 쪽으로 천천히 움직임(drift).
## [자리] 백성 REGISTRY_PEOPLE_PER_POST 명마다 문관 자리 하나. 문관이 모자라면 빈자리의 일은 안 됨 → 문관의 "수"
## [일솜씨] 앉은 사람의 행정. 요직(자리의 REGISTRY_KEY_POST_SHARE)이 일의 REGISTRY_KEY_WORK_SHARE 를 맡음 → 문관의 "질"
##   누가 요직에 앉는지는 태수와 군주를 합친 용인술(Patronage.city_judgment)이 정함: 높으면 행정 순, 낮으면 아첨·운 순.
##   태수 본인의 행정이 REGISTRY_GOVERNOR_SHARE 를 맡음 (태수가 없으면 그 몫은 비어 있음).
##   막 문관이 된 사람(적응 기간)은 절반, 마음을 열지 않은 사람(충성 LOYALTY_COUNCIL_MIN 미만)은 충성만큼만 일함.
## [빼돌림] 일을 맡은 사람들의 아첨 평균만큼 걷은 세금이 샘 (graft). 아첨꾼을 요직에 앉히면 많이 샘.
## 목표 장부율 = REGISTRY_MIN + (1 - REGISTRY_MIN) × 일솜씨 ÷ REGISTRY_FULL_WORK (최대 1)


static func empty() -> Dictionary:
	return {"target": 1.0, "graft": 0.0, "posts": 0, "filled": 0, "work": 0.0}


## 그 성 문관들의 일솜씨로 목표 장부율과 빼돌림을 다시 셈 (인구 조사 끝과 태수가 바뀔 때). 사람을 훑지 않고 문관 명단만 봄
static func refresh(world: World, city: CityData) -> void:
	var store := world.store
	var j := Patronage.city_judgment(world, city)
	var head := Governors.head(world, city)
	# 태수를 뺀 문관을 태수의 눈에 든 순서로
	var seats: Array[Vector2i] = []  # (기용 점수 × 100, 사람)
	for id in city.census.get("official_ids", PackedInt32Array()):
		if id == head or store.alive[id] == 0 or store.city_id[id] != city.id or store.role[id] != PopulationStore.Role.OFFICIAL:
			continue
		seats.append(Vector2i(int(Patronage.blend(j, store.admin[id], Patronage.steady_favor(store, id)) * 100.0), id))
	seats.sort()
	seats.reverse()
	var posts := maxi(ceili(float(city.census.get("population", 0)) / GameConfig.REGISTRY_PEOPLE_PER_POST), 1)
	var key_posts := maxi(roundi(posts * GameConfig.REGISTRY_KEY_POST_SHARE), 1)
	var filled := mini(seats.size(), posts)
	# 자리 하나가 맡는 몫 (요직만 있는 작은 성은 요직이 다 맡음)
	var staff := 1.0 - GameConfig.REGISTRY_GOVERNOR_SHARE
	var key_share := GameConfig.REGISTRY_KEY_WORK_SHARE if posts > key_posts else 1.0
	var key_weight := staff * key_share / key_posts
	var other_weight := staff * (1.0 - key_share) / maxi(posts - key_posts, 1)
	var work := 0.0
	var flattery := 0.0
	var weight_sum := 0.0
	if head >= 0:
		work += store.admin[head] * GameConfig.REGISTRY_GOVERNOR_SHARE
		flattery += store.flattery[head] * GameConfig.REGISTRY_GOVERNOR_SHARE
		weight_sum += GameConfig.REGISTRY_GOVERNOR_SHARE
	for i in filled:
		var id := seats[i].y
		var w := key_weight if i < key_posts else other_weight
		work += store.admin[id] * effort(world, id) * w
		flattery += store.flattery[id] * w
		weight_sum += w
	var r := city.registry
	r.posts = posts
	r.filled = filled
	r.work = work
	r.target = minf(GameConfig.REGISTRY_MIN + (1.0 - GameConfig.REGISTRY_MIN) * work / GameConfig.REGISTRY_FULL_WORK, 1.0)
	r.graft = flattery / weight_sum / 100.0 * GameConfig.REGISTRY_GRAFT_PER_FLATTERY if weight_sum > 0.0 else 0.0


## 얼마나 힘껏 일하는지 (0~1): 적응 기간이면 절반, 충성이 낮으면 충성만큼만
static func effort(world: World, id: int) -> float:
	var store := world.store
	var e := clampf(float(store.loyalty[id]) / GameConfig.LOYALTY_COUNCIL_MIN, 0.0, 1.0)
	if world.today - store.role_since[id] < GameConfig.ROLE_ADAPT_DAYS:
		e *= GameConfig.ADAPTING_EFFICIENCY
	return e


## 한 달 치만큼 장부율이 목표 쪽으로 (오를 땐 천천히, 내릴 땐 빨리)
static func drift(city: CityData) -> void:
	var target: float = city.registry.target
	var step := GameConfig.REGISTRY_UP_PER_MONTH if target > city.registered else GameConfig.REGISTRY_DOWN_PER_MONTH
	city.registered = move_toward(city.registered, target, step)


## 새 게임: 장부율을 목표에 바로 맞춤
static func init(world: World) -> void:
	for city in world.cities:
		refresh(world, city)
		city.registered = city.registry.target


## 성이 함락됨 (인구 조사를 다시 한 뒤): 장부를 볼 문관이 떠나거나 마음을 안 연 만큼 바로 떨어짐. 오르지는 않음
static func on_capture(city: CityData) -> void:
	city.registered = minf(city.registered, city.registry.target)


## 낸 세금 중 실제로 군주 비축에 들어온 비율 (화면용)
static func collected_share(city: CityData) -> float:
	return city.registered * (1.0 - float(city.registry.graft))
