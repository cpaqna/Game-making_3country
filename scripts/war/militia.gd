class_name Militia
extends RefCounted
## 이 파일이 하는 일: 민병 (사용자 결정 2026-12-23)
##
## 난세에는 지역 유력자가 백성을 모아 스스로 성을 지켰습니다(허저 등). 그래서
## - 주인 없는 성(한나라 땅)은 언제나(한나라 수비병을 거듦, 2027-01-02), 주인 있는 성은 지키는 병사가 하나도 없을 때, 성인 남자 백성 일부가 민병으로 성벽을 지킵니다.
##   민병 수 = 백성(농민) × MILITIA_SHARE. 인구가 MILITIA_MIN_POPULATION 보다 적은 "거의 빈 성"에는 민병이 없어
##   그냥 들어갈 수 있지만, 그런 성은 낡은 성벽을 고치고 백성 곡식을 풀어 유민을 모아야 쓸모가 생깁니다(이미 있는 규칙).
## - 민병은 실제 사람(그 성 백성)입니다. 공성전에서 죽으면 그 성 인구가 줄고(힘으로 빼앗을수록 얻는 것이 줄어듦),
##   살아남으면 그대로 백성입니다. 쫓기거나 붙잡히거나 도적이 되지 않습니다(성안이 집이니까).
## - 병사 없이 민병만 지키는 성은 공격군이 민병의 MILITIA_SURRENDER_RATIO 배 이상이거나 백성이 굶고 있으면
##   (civil_hunger ≥ MILITIA_SURRENDER_HUNGER) 싸우지 않고 항복합니다.
## - 포위전 압력·AI 출정 판단에서는 민병 한 명을 병사 MILITIA_STRENGTH 명으로 셉니다(defense_power).
##
## 민병 수는 인구 조사(census)로 계산하니 달마다 바뀌고, 전투 중에 죽은 사람은 다음 인구 조사에 반영됩니다.

const Role := PopulationStore.Role


## 이 성을 지키러 나설 민병 수 (병사가 있는 주인 있는 성, 거의 빈 성은 0).
## 현(CityData.seat ≥ 0)은 상비병이 몇십 명뿐이라, 병사가 민병 수보다 적으면 모자란 만큼 백성이 거듦 (2026-12-23)
static func count(city: CityData) -> int:
	return _count(city, float(city.census.get("soldiers", 0)))


## 병사가 soldiers 명이라고 볼 때의 민병 수
static func _count(city: CityData, soldiers: float) -> int:
	if int(city.census.get("population", 0)) < GameConfig.MILITIA_MIN_POPULATION:
		return 0
	var full := int(int(city.census.get("farmers", 0)) * GameConfig.MILITIA_SHARE)
	if city.realm == RealmData.NONE or soldiers <= 0.0:
		return full
	return maxi(full - ceili(soldiers), 0) if city.seat >= 0 else 0


## 성을 지키는 사람 수 (병사 + 민병)
static func defenders(city: CityData) -> int:
	return int(city.census.get("soldiers", 0)) + count(city)


## 수비 힘: 병사 + 민병 × MILITIA_STRENGTH (포위 압력·AI 판단용)
static func defense_power(city: CityData) -> float:
	return float(city.census.get("soldiers", 0)) + count(city) * GameConfig.MILITIA_STRENGTH


## AI 가 어림하는 수비 힘에 더할 민병 몫: 병사가 있다고 믿는 주인 있는 성은 0.
## 민병은 인구(누구나 아는 정도)로 정해지니 정보망 밖이라도 셈
static func believed_extra(city: CityData, believed_soldiers: float) -> float:
	return _count(city, believed_soldiers) * GameConfig.MILITIA_STRENGTH


## 병사 없이 민병만 지키는 성이 이 군대(army_count 명) 앞에서 싸우지 않고 항복하는지
static func surrenders(city: CityData, army_count: int) -> bool:
	if int(city.census.get("soldiers", 0)) > 0:
		return false
	var m := count(city)
	if m <= 0:
		return false
	return army_count >= m * GameConfig.MILITIA_SURRENDER_RATIO or city.civil_hunger >= GameConfig.MILITIA_SURRENDER_HUNGER


## 공성전 수비측 민병 백인단: 그 성의 출정하지 않은 성인 남자 백성(MILITIA_MIN_AGE~MAX_AGE) 중 n 명
static func build(world: World, city_id: int, n: int, side: int) -> Array[BattleUnit]:
	var units: Array[BattleUnit] = []
	if n <= 0:
		return units
	var store := world.store
	var young := world.today - GameConfig.MILITIA_MIN_AGE * GameConfig.DAYS_PER_YEAR
	var old := world.today - (GameConfig.MILITIA_MAX_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var ids: Array[int] = []
	for id in store.resident_ids(city_id):  # 그 성 명단만 훑음 (2026-12-23 속도)
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.role[id] == Role.FARMER \
				and store.army_id[id] < 0 and store.gender[id] == PopulationStore.Gender.MALE \
				and store.birth_day[id] <= young and store.birth_day[id] > old:
			ids.append(id)
			if ids.size() >= n:
				break
	var n_units := ceili(float(ids.size()) / GameConfig.UNIT_SIZE)
	for u in n_units:
		var group: Array = ids.slice(u * GameConfig.UNIT_SIZE, mini((u + 1) * GameConfig.UNIT_SIZE, ids.size()))
		var unit := ArmyBuilder._make_unit(world, group, city_id, side, u)
		unit.label = "%s 민병 %d대" % [world.cities[city_id].name, u + 1]
		unit.militia = true
		unit.morale = GameConfig.MILITIA_MORALE
		units.append(unit)
	return units
