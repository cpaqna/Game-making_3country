class_name Facilities
extends RefCounted
## 도시 지도 위 건물이 내정에 주는 효과를 계산합니다. (설계서 4-A, Phase 2-③)
##
## 건물 칸 수를 세서 CityData.facilities 에 "수용량"과 "가동률"을 적어 둡니다.
##   - 농경지: 칸마다 농민 FARMERS_PER_FARM_TILE 명이 농사지을 땅. 땅이 모자라면 남는 농민은 30%만 생산
##   - 공방:   칸마다 상인·장인 ARTISANS_PER_WORKSHOP_TILE 명의 작업장. 모자라면 남는 인원은 군수물자 50%만
##   - 학당:   칸마다 교화도 목표치 +EDUCATION_PER_SCHOOL_TILE. 교화도가 목표치를 향해 매달 조금씩 움직임
##   - 이방:   칸마다 PEOPLE_PER_HOUSING_TILE 명이 삶. 넘치면 결혼·출산이 줄고, 유민이 정착하지 못하고, 덜 몰려옴
##
## 언제 다시 세나: 매달 인구 조사 직후(EconomySystem.take_census 끝)와 공사가 끝났을 때.
## 계산만 하는 곳이라 화면 코드는 city.facilities 를 읽기만 하면 됩니다.

const S := CityMap.Structure


## 빈 결과 (지도가 없는 도시 = 제한 없음)
static func empty() -> Dictionary:
	return {"farm_tiles": 0, "workshop_tiles": 0, "school_tiles": 0, "housing_tiles": 0,
			"farm_capacity": 0, "workshop_capacity": 0, "housing_capacity": 0,
			"farm_cover": 1.0, "workshop_cover": 1.0, "crowding": 0.0, "education_target": -1.0}


## 건물 칸 수와 지금 인구 조사(census)로 효과를 다시 계산합니다.
static func refresh(city: CityData) -> void:
	var f := empty()
	if city.map == null:
		city.facilities = f
		return
	var counts := city.map.count_structures()
	var c := city.census
	f.farm_tiles = int(counts.get(S.FARMLAND, 0))
	f.workshop_tiles = int(counts.get(S.WORKSHOP, 0))
	f.school_tiles = int(counts.get(S.SCHOOL, 0))
	f.housing_tiles = int(counts.get(S.HOUSING, 0))
	f.farm_capacity = f.farm_tiles * GameConfig.FARMERS_PER_FARM_TILE
	f.workshop_capacity = f.workshop_tiles * GameConfig.ARTISANS_PER_WORKSHOP_TILE
	f.housing_capacity = f.housing_tiles * GameConfig.PEOPLE_PER_HOUSING_TILE
	f.farm_cover = _cover(f.farm_capacity, int(c.get("farmers", 0)))
	f.workshop_cover = _cover(f.workshop_capacity, int(c.get("artisans", 0)))
	f.crowding = settled_people(city) / maxf(f.housing_capacity, 1.0)
	f.education_target = minf(f.school_tiles * GameConfig.EDUCATION_PER_SCHOOL_TILE, 100.0)
	city.facilities = f


## 자리(capacity)가 일하는 사람(workers) 중 몇 %를 받아 주는지 (0~1)
static func _cover(capacity: int, workers: int) -> float:
	if workers <= 0:
		return 1.0
	return clampf(float(capacity) / workers, 0.0, 1.0)


## 집이 필요한 정착 인구 (유민 제외)
static func settled_people(city: CityData) -> float:
	return float(city.census.population - city.census.refugees)


# ─────────────────────────────────────────────
# 생산 효율 (EconomySystem 이 매일 곱함)
# ─────────────────────────────────────────────

## 농업 생산 배율: 땅이 있는 농민은 100%, 땅 없는 농민은 LANDLESS_FARMER_EFFICIENCY
static func farm_efficiency(city: CityData) -> float:
	var cover: float = city.facilities.farm_cover
	return cover + (1.0 - cover) * GameConfig.LANDLESS_FARMER_EFFICIENCY


## 군수물자 생산 배율: 공방 자리가 있는 인원은 100%, 나머지는 NO_WORKSHOP_EFFICIENCY
static func workshop_efficiency(city: CityData) -> float:
	var cover: float = city.facilities.workshop_cover
	return cover + (1.0 - cover) * GameConfig.NO_WORKSHOP_EFFICIENCY


# ─────────────────────────────────────────────
# 주거 (FamilySystem·MigrationSystem 이 씀)
# ─────────────────────────────────────────────

## 결혼·출산 배율: 집이 넉넉하면 1.0, 넘칠수록 줄어듦
static func crowding_factor(city: CityData) -> float:
	var over: float = city.facilities.crowding - 1.0
	if over <= 0.0:
		return 1.0
	return maxf(1.0 - over * GameConfig.CROWDING_BIRTH_SLOPE, GameConfig.CROWDING_BIRTH_MIN)


## 빈집이 있는지 (없으면 유민이 정착하지 못함)
static func has_free_housing(city: CityData) -> bool:
	return city.facilities.crowding < 1.0


## 빈집 수 (정착할 수 있는 유민 수)
static func free_housing(city: CityData) -> int:
	if city.map == null:
		return 1 << 30
	return maxi(int(city.facilities.housing_capacity - settled_people(city)), 0)


# ─────────────────────────────────────────────
# 학당 (매달)
# ─────────────────────────────────────────────

## 교화도를 학당 목표치 쪽으로 한 달 치만큼 움직입니다.
static func drift_education(city: CityData) -> void:
	var target: float = city.facilities.education_target
	if target < 0.0:
		return
	city.education = move_toward(city.education, target, GameConfig.EDUCATION_DRIFT_PER_MONTH)
