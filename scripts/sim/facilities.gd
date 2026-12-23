class_name Facilities
extends RefCounted
## 도시 지도 위 건물이 내정에 주는 효과를 계산합니다. (설계서 4-A, Phase 2-③)
##
## 건물 칸 수를 세서 CityData.facilities 에 "수용량"과 "가동률"을 적어 둡니다.
##   - 농경지: 칸마다 농민 FARMERS_PER_FARM_TILE 명이 농사지을 땅. 땅이 모자라면 남는 농민은 30%만 생산
##   - 학당:   칸마다 교화도 목표치 +EDUCATION_PER_SCHOOL_TILE. 교화도가 목표치를 향해 매달 조금씩 움직임
##   - 이방:   칸마다 PEOPLE_PER_HOUSING_TILE 명이 삶. 넘치면 결혼·출산이 줄고, 유민이 정착하지 못하고, 덜 몰려옴
##   - 병영:   칸마다 병사 SOLDIERS_PER_BARRACKS_TILE 명이 훈련. 못 들어간 병사는 훈련 경험치 30%
##   - 군창:   식량 저장 한도를 늘림. 한도를 넘는 식량은 매일 조금씩 썩음
##   - 관시:   예전 지도에 남은 그림일 뿐 효과 없음 (2026-12-22: 상업 없앰)
##   - 목축지: 농지를 못 얻은 백성이 칸마다 HERDERS_PER_PASTURE_TILE 명씩 가축을 침 (목축지 한계까지, 소출은 백성 곡식)
##   - 나루터: 배를 만드는 곳. 칸마다 한 달에 BOATS_PER_DOCK_PER_MONTH 척까지 (Boats)
##
## 언제 다시 세나: 매달 인구 조사 직후(EconomySystem.take_census 끝)와 공사가 끝났을 때.
## 계산만 하는 곳이라 화면 코드는 city.facilities 를 읽기만 하면 됩니다.

const S := CityMap.Structure


## 빈 결과 (지도가 없는 도시 = 제한 없음)
static func empty() -> Dictionary:
	return {"farm_tiles": 0, "school_tiles": 0, "housing_tiles": 0,
			"barracks_tiles": 0, "granary_tiles": 0, "market_tiles": 0, "dock_tiles": 0, "pasture_tiles": 0,
			"farm_capacity": 0, "housing_capacity": 0, "herders": 0, "herder_share": 0.0,
			"farm_cover": 1.0, "crowding": 0.0, "education_target": -1.0,
			"barracks_cover": 1.0, "food_capacity": INF, "home_food_capacity": INF}


## 건물 칸 수와 지금 인구 조사(census)로 효과를 다시 계산합니다.
static func refresh(city: CityData) -> void:
	var f := empty()
	if city.map == null:
		city.facilities = f
		return
	var counts := city.map.count_structures()
	var c := city.census
	f.farm_tiles = int(counts.get(S.FARMLAND, 0))
	f.school_tiles = int(counts.get(S.SCHOOL, 0))
	f.housing_tiles = int(counts.get(S.HOUSING, 0))
	# 농업 한계(farm_limit)를 넘는 농경지는 놀림 (땅의 생산력 한계, 2026-12-21)
	var worked: int = mini(f.farm_tiles, city.farm_limit) if city.farm_limit > 0 else f.farm_tiles
	f.farm_capacity = worked * GameConfig.FARMERS_PER_FARM_TILE
	f.housing_capacity = f.housing_tiles * GameConfig.PEOPLE_PER_HOUSING_TILE
	f.farm_cover = _cover(f.farm_capacity, int(c.get("farmers", 0)))
	# 목축지: 농지를 못 얻은 백성이 목축지 한계 안의 칸에서 가축을 침 (2026-12-22)
	f.pasture_tiles = int(counts.get(S.PASTURE, 0))
	var landless := maxi(int(c.get("farmers", 0)) - f.farm_capacity, 0)
	f.herders = mini(landless, mini(f.pasture_tiles, city.pasture_limit) * GameConfig.HERDERS_PER_PASTURE_TILE)
	f.herder_share = float(f.herders) / int(c.get("farmers", 0)) if int(c.get("farmers", 0)) > 0 else 0.0
	f.crowding = settled_people(city) / maxf(f.housing_capacity, 1.0)
	f.education_target = minf(f.school_tiles * GameConfig.EDUCATION_PER_SCHOOL_TILE, 100.0)
	f.barracks_tiles = int(counts.get(S.BARRACKS, 0))
	f.granary_tiles = int(counts.get(S.GRANARY, 0))
	f.market_tiles = int(counts.get(S.MARKET, 0))
	f.dock_tiles = int(counts.get(S.DOCK, 0))
	f.barracks_cover = _cover(f.barracks_tiles * GameConfig.SOLDIERS_PER_BARRACKS_TILE, int(c.get("soldiers", 0)))
	# 군주 비축(군창)과 백성 집 저장은 따로 (2026-12-22: 예전엔 집 저장 공간이 군주 비축 한도에 들어감)
	f.food_capacity = f.granary_tiles * GameConfig.FOOD_PER_GRANARY_TILE + GameConfig.LORD_FOOD_BASE_CAPACITY
	f.home_food_capacity = settled_people(city) * GameConfig.HOME_FOOD_STORAGE_DAYS * GameConfig.FOOD_PER_PERSON_PER_DAY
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


## 목축 소출 배율 (농업력 합에 곱함): 목자 비율 × PASTURE_FOOD_EFFICIENCY. 세금 없이 백성 곡식으로 (Taxation)
static func pasture_efficiency(city: CityData) -> float:
	return float(city.facilities.get("herder_share", 0.0)) * GameConfig.PASTURE_FOOD_EFFICIENCY


## 병사 훈련 경험치 배율: 병영에 든 병사 100%, 못 든 병사 NO_BARRACKS_XP_EFFICIENCY
static func barracks_efficiency(city: CityData) -> float:
	var cover: float = city.facilities.barracks_cover
	return cover + (1.0 - cover) * GameConfig.NO_BARRACKS_XP_EFFICIENCY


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
