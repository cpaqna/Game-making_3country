class_name RefugeeRelief
extends RefCounted
## 이 파일이 하는 일: 구휼 = 군주가 쌓아 둔 곡식을 풀어 떠도는 유민을 불러 모으고 정착시킴 (사용자 결정 2026-12-24:
## "곡식은 금과 같은 개념" → 썩히지 않고 쓸 곳을 만듦. 역사: 유주목 유우가 청주·서주 유민을 거두고, 유언은 남양·삼보 유민을 거둬 동주병으로 삼음)
##
## [켜기] 성마다 CityData.policy["relief"] (내정 창 "구휼" 체크, AI 는 PopulationPolicy.plan_ai).
##   비축이 RELIEF_MIN_RESERVE_DAYS 일분보다 적거나 성이 둘러싸이면 저절로 쉼 (is_active)
## [소문] 구휼하는 성에서 길로 RELIEF_CALL_DAYS 일 안의 성에 소문이 퍼짐(가까울수록 강함, pull). 매달 1일에 다시 셈 (refresh).
##   소문을 들은 유민 가구는 한 달에 pull × RELIEF_ANSWER_SHARE 확률로 그쪽 길을 따라 RELIEF_WALK_DAYS 일만큼 걸어옴
##   (다른 세력 땅에서도 옴. 단번에 닿지 않고 달마다 조금씩 옴, MigrationSystem._move).
##   살기 어려워 떠나는 백성도 소문이 들리면 조금 더 잘 떠남 (RELIEF_FLIGHT_BONUS)
## [쓰는 곡식] 군주 비축에서 백성 곡식으로 실제로 옮겨 감: 유민이 한 달 먹을 양(feed) + 정착하는 사람마다 밑천 RELIEF_SEED_FOOD
## 정착은 RELIEF_SETTLE_MULT 배 빠름. 땅이 꽉 찬 성에는 정착하지 못하지만, 모병(Recruitment)을 하면 병사가 될 수 있음.


## 지금 실제로 구휼하고 있는지 (켜 두었고, 비축이 있고, 둘러싸이지 않음)
static func is_active(city: CityData) -> bool:
	return city.realm != RealmData.NONE and PopulationPolicy.is_on(city, "relief") and PopulationPolicy.accepts_refugees(city) \
			and not city.blockaded and city.food > Taxation.lord_spending(city) * GameConfig.RELIEF_MIN_RESERVE_DAYS


## 매달 1일: 소문이 어디까지 퍼졌는지 다시 셈 (구휼하는 성들에서 한꺼번에 퍼져 나감)
static func refresh(world: World) -> void:
	var sources: Array[int] = []
	for c in world.cities:
		if is_active(c):
			sources.append(c.id)
	world.relief_call = world.routes.nearest_of(world, sources, GameConfig.RELIEF_CALL_DAYS) if not sources.is_empty() else {}


## 이 성에 들리는 구휼 소문의 세기 (0~1). 구휼하는 성 자신은 0 (이미 와 있음)
static func pull(world: World, city_id: int) -> float:
	if world.relief_call.is_empty():
		return 0.0
	var days: int = world.relief_call.days[city_id]
	return 0.0 if days <= 0 else maxf(1.0 - float(days) / GameConfig.RELIEF_CALL_DAYS, 0.0)


## 소문을 따라 한 달에 걸어갈 수 있는 곳. 쉬어 갈 수 없는 성(둘러싸였거나 유민을 막는 성)은 지나침. 갈 곳이 없으면 -1
static func walk_to(world: World, from: int) -> int:
	var days: PackedInt32Array = world.relief_call.days
	var next: PackedInt32Array = world.relief_call.next
	var best := -1
	var at := next[from]
	while at >= 0:
		var walked := days[from] - days[at]
		if walked > GameConfig.RELIEF_WALK_DAYS and best >= 0:
			break
		if world.cities[at].blockaded:
			break  # 싸움터를 뚫고 가지는 않음
		if PopulationPolicy.accepts_refugees(world.cities[at]):
			best = at
		if walked > GameConfig.RELIEF_WALK_DAYS:
			break
		at = next[at]
	return best


## 결산일: 이 성의 유민이 한 달 먹을 곡식을 군주 비축에서 백성 곡식으로 (백성 몫을 축내지 않게)
static func feed(city: CityData) -> void:
	if is_active(city):
		var amount: float = int(city.census.refugees) * GameConfig.FOOD_PER_PERSON_PER_DAY * GameConfig.DAYS_PER_MONTH
		city.count("relief_food", int(CivilGranary.release(city, amount)))


## 유민 한 사람이 정착함: 씨앗과 첫 수확까지 먹을 밑천
static func give_seed(city: CityData) -> void:
	city.count("relief_food", int(CivilGranary.release(city, GameConfig.RELIEF_SEED_FOOD)))
