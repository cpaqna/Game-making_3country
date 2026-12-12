class_name Intel
extends RefCounted
## 정보망: 다른 성을 얼마나 자세히 아는지 (Phase 4-⑥)
##
## [누구나 아는 것] 성의 주인 세력, 군주, 대략의 인구(몇 만 명), 세력의 도시 수.
##   큰 나라 사정(국제 정세)은 소문으로 다 퍼지므로 숨기지 않습니다.
## [정보망 안에서만 아는 것] 병사 수, 식량·군수·금, 병장기, 치안·교화도, 인재 명단 같은 자세한 숫자.
##   내 도시마다 정보망 거리가 있고(교화도와 상업이 높을수록 멀리 앎), 그 거리 안의 성은 자세히 압니다.
##   또 내 척후·군대의 시야(Vision) 안에 성이 들어와도 자세히 압니다.
## 계산만 하는 곳입니다. 화면(CityReport·WorldView)이 무엇을 보여 줄지 정할 때 씁니다.
## AI 군주는 지금은 이 제한 없이 판단합니다(나중에 바꿀 수 있음).


## 상업 점수 0~100: 성인 중 상인·장인 비율 (COMMERCE_FULL_SHARE 이면 100)
static func commerce(city: CityData) -> float:
	var adults: int = city.census.adults
	if adults <= 0:
		return 0.0
	return clampf(float(city.census.artisans) / adults / GameConfig.COMMERCE_FULL_SHARE * 100.0, 0.0, 100.0)


## 이 도시의 정보망 거리 (지도 좌표)
static func intel_range(city: CityData) -> float:
	return GameConfig.INTEL_RANGE_BASE + (city.education + commerce(city)) * GameConfig.INTEL_RANGE_PER_POINT


## realm 세력이 이 도시를 자세히 아는지
static func knows_city(world: World, realm: int, city_id: int) -> bool:
	var target := world.cities[city_id]
	if target.realm == realm:
		return true
	for c in world.cities:
		if c.realm == realm and c.world_pos.distance_to(target.world_pos) <= intel_range(c):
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
