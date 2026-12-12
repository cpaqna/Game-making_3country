class_name Intel
extends RefCounted
## 정보망: 다른 성을 얼마나 자세히 아는지 (Phase 4-⑥)
##
## [누구나 아는 것] 성의 주인 세력, 군주, 대략의 인구(몇 만 명), 세력의 도시 수.
##   큰 나라 사정(국제 정세)은 소문으로 다 퍼지므로 숨기지 않습니다.
## [정보망 안에서만 아는 것] 병사 수, 식량·군수·금, 말, 치안·교화도, 인재 명단 같은 자세한 숫자.
##   내 도시마다 정보망 거리가 있고(교화도와 상업이 높을수록 멀리 앎), 그 거리 안의 성은 자세히 압니다.
##   또 내 척후·군대의 시야(Vision) 안에 성이 들어와도 자세히 압니다.
## 계산만 하는 곳입니다. 화면(CityReport·WorldView)이 무엇을 보여 줄지 정할 때 씁니다.
## AI 군주도 같은 제한을 받습니다: 지금 아는 성은 실제 숫자, 모르는 성은 기억해 둔 옛 숫자나 어림값으로 판단하고(believed_soldiers),
## 다가오는 적군은 시야 안이거나 들판의 백성이 볼 거리(FARMER_WATCH_RANGE)에 들어와야 압니다(sees_threat).


## 상업 점수 0~100: 성인 1명당 백성 상업력 (COMMERCE_FULL_SHARE 이면 100)
static func commerce(city: CityData) -> float:
	var adults: int = city.census.adults
	if adults <= 0:
		return 0.0
	return clampf(float(city.census.get("commerce_power", 0.0)) / adults / GameConfig.COMMERCE_FULL_SHARE * 100.0, 0.0, 100.0)


## 이 도시의 정보망 거리 (지도 좌표)
static func intel_range(city: CityData) -> float:
	return GameConfig.INTEL_RANGE_BASE + (city.education + commerce(city)) * GameConfig.INTEL_RANGE_PER_POINT


## realm 세력이 이 도시를 자세히 아는지
static func knows_city(world: World, realm: int, city_id: int) -> bool:
	var target := world.cities[city_id]
	if world.diplomacy.friendly(target.realm, realm):
		return true  # 내 도시와 동맹의 도시
	for c in world.cities:
		if world.diplomacy.friendly(c.realm, realm) and c.world_pos.distance_to(target.world_pos) <= intel_range(c):
			return true
	# 척후·군대·영채의 시야 안 (도시 시야는 성루 거리라 위에서 이미 셈)
	return Vision.sees(world, realm, target.world_pos)


## 세력 전체를 자세히 아는지: 그 세력의 모든 도시를 알 때만 (내 세력은 언제나)
static func knows_realm(world: World, realm: int, other: int) -> bool:
	if other == realm:
		return true
	for id in Realms.cities_of(world, other):
		if not knows_city(world, realm, id):
			return false
	return true


## 대략의 인구 글자 (누구나 아는 정도). 예) "약 2만", "약 3천"
static func rough_count(n: int) -> String:
	if n >= 10000:
		return "약 %s만" % String.num(snappedf(n / 10000.0, 0.5))
	if n >= 1000:
		return "약 %d천" % int(round(n / 1000.0))
	if n >= 100:
		return "약 %d백" % int(round(n / 100.0))
	return "수십"


## AI 가 지금 아는 성의 병사 수를 기억해 둠 (매달 생각하기 전에 AiLordSystem 이 부름)
static func remember(world: World, realm: RealmData) -> void:
	for c in world.cities:
		if c.realm != realm.id and knows_city(world, realm.id, c.id):
			realm.known_soldiers[c.id] = [c.census.soldiers, world.today]


## realm 이 믿는 그 성의 병사 수: 지금 알면 실제, 아니면 기억, 그것도 없으면 인구로 어림
static func believed_soldiers(world: World, realm: int, city_id: int) -> float:
	var c := world.cities[city_id]
	if knows_city(world, realm, city_id):
		return float(c.census.soldiers)
	if realm >= 0 and world.realms[realm].known_soldiers.has(city_id):
		return float(world.realms[realm].known_soldiers[city_id][0])
	return c.census.population * GameConfig.AI_GUESS_SOLDIER_SHARE


## realm 이 이 적군을 알아챘는지: 시야 안이거나, 자기 도시 들판(백성이 볼 거리) 안
static func sees_threat(world: World, realm: int, army: Army) -> bool:
	if Vision.sees_army(world, realm, army):
		return true
	var pos := army.world_pos(world)
	for c in world.cities:
		if c.realm == realm and c.world_pos.distance_to(pos) <= GameConfig.FARMER_WATCH_RANGE:
			return true
	return false
