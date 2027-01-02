class_name Walls
extends RefCounted
## 성벽·성문 내구도와 군역 관리 (사용자 결정 2026-12-12)
##
## 도시마다 성벽 내구도(wall_condition)와 성문 내구도(gate_condition)가 0~100% 입니다.
## 매일 ConstructionSystem 이 백성의 노역 작업력을 먼저 방어건물 공사에 쓰고, 남은 것을 여기서 성벽 관리에 씁니다.
##   - 필요한 관리량 = 성벽·성문 칸 수 × WALL_UPKEEP_WORK_PER_TILE
##   - 방어건물을 짓는 중이면 노역이 모두 공사판에 가므로 관리할 손이 없음 → 성벽이 서서히 낡음
##   - "식량으로 관리"(city.wall_upkeep_food)를 켜면 모자란 만큼 일꾼을 사서 군주 식량으로 품삯을 줌 (WALL_UPKEEP_FOOD_PER_WORK, 2026-12-22: 금 없앰)
##   - 관리가 모자란 비율만큼 성벽이 WALL_DECAY_PER_DAY 씩 낡음. 성문은 최우선 관리라 GATE_DECAY_SHARE 배만
##   - 다 관리되면 WALL_REPAIR_PER_DAY 씩 회복
## 공성전에서 낡은 성문은 빨리 부서지고, 낡은 성벽 위에서는 사격이 약해집니다 (SiegeBattle).

const S := CityMap.Structure


## 성벽·성문 칸 수 (지도가 없으면 0)
static func wall_tiles(city: CityData) -> int:
	if city.map == null:
		return 0
	var counts := city.map.count_structures()
	return int(counts.get(S.WALL, 0)) + int(counts.get(S.GATE, 0))


## 하루 필요한 관리 작업량
static func upkeep_need(city: CityData) -> float:
	return city.wall_tiles_cached * GameConfig.WALL_UPKEEP_WORK_PER_TILE


## 하루 관리: free_work = 공사에 쓰고 남은 노역 작업력. 결과는 city.daily.upkeep(관리한 비율 0~1)
static func daily(city: CityData, free_work: float) -> void:
	var need := upkeep_need(city)
	if need <= 0.0:
		return
	var done := minf(free_work, need)
	var food_used := 0.0
	if done < need and city.wall_upkeep_food:
		var food_need := (need - done) * GameConfig.WALL_UPKEEP_FOOD_PER_WORK
		food_used = minf(food_need, city.food)
		city.move_food(-food_used, FoodBook.Why.WALLS)
		done += food_used / GameConfig.WALL_UPKEEP_FOOD_PER_WORK
	var ratio := clampf(done / need, 0.0, 1.0)
	city.daily["upkeep"] = ratio
	city.daily["upkeep_food"] = food_used
	if ratio >= 0.999:
		city.wall_condition = minf(city.wall_condition + GameConfig.WALL_REPAIR_PER_DAY, 100.0)
		city.gate_condition = minf(city.gate_condition + GameConfig.WALL_REPAIR_PER_DAY, 100.0)
	else:
		var short := 1.0 - ratio
		city.wall_condition = maxf(city.wall_condition - GameConfig.WALL_DECAY_PER_DAY * short, 0.0)
		city.gate_condition = maxf(city.gate_condition - GameConfig.WALL_DECAY_PER_DAY * GameConfig.GATE_DECAY_SHARE * short, 0.0)


## 매달 성벽 칸 수를 다시 셈 (매일 지도를 세면 느림)
static func recount(city: CityData) -> void:
	city.wall_tiles_cached = wall_tiles(city)


## 공성전: 성문 내구도 배율, 성벽 위 사격 배율
static func gate_hp_share(city: CityData) -> float:
	return maxf(city.gate_condition / 100.0, GameConfig.GATE_HP_MIN_SHARE)


static func shot_share(city: CityData) -> float:
	return GameConfig.WALL_SHOT_MIN_SHARE + (1.0 - GameConfig.WALL_SHOT_MIN_SHARE) * city.wall_condition / 100.0
