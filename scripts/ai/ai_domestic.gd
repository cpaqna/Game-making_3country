class_name AiDomestic
extends RefCounted
## AI 군주의 내정: 직업 비율과 건설. (Phase 4-④)
##
## [직업 비율] 도시마다 다음 달 인구 조사 때 맞춰질 목표만 정합니다 (city.role_targets).
##   병사 = 처음 비율 + 호전성 보너스 (+ 이웃 적이 더 강하면 위협 보너스) (- 식량이 모자라면 감축)
##   역부 = 처음 비율 (+ 공사가 밀려 있으면 보너스), 상인·장인 = 처음 비율
##   합계는 RoleAllocator.MAX_TOTAL_RATIO 를 넘지 않음
## [건설] 시설 가동률(Facilities)을 보고 가장 급한 건물 하나를 빈 칸에 착공합니다.
##   식량 부족 + 농지 모자람 → 농경지, 과밀 → 이방, 농지 → 공방 → 병영(호전적이면) → 관시 순
##   성안 건물은 성 중심에서, 성 밖 건물은 해자 바깥에서부터 가까운 빈 칸을 찾음

const S := CityMap.Structure


static func plan_roles(world: World, realm: RealmData, city: CityData) -> void:
	var start := city.start_role_ratio
	var soldier := float(start.get("soldier", 0.07)) + realm.aggression * GameConfig.AI_SOLDIER_AGGRESSION_BONUS
	if AiWar.threat_to(world, city.id) > city.census.soldiers:
		soldier += GameConfig.AI_SOLDIER_THREAT_BONUS
	if city.food_reserve_days() < GameConfig.AI_FOOD_LOW_DAYS:
		soldier -= GameConfig.AI_SOLDIER_FAMINE_CUT
	soldier = clampf(soldier, GameConfig.AI_SOLDIER_MIN, GameConfig.AI_SOLDIER_MAX)
	var laborer := float(start.get("laborer", 0.06))
	if not city.map.site_queue.is_empty():
		laborer += GameConfig.AI_LABORER_BUILD_BONUS
	var artisan := float(start.get("artisan", 0.08))
	# 합계가 상한을 넘으면 역부·상인을 줄임 (병사는 지킴)
	var room := RoleAllocator.MAX_TOTAL_RATIO - soldier
	if laborer + artisan > room:
		var k := room / (laborer + artisan)
		laborer *= k
		artisan *= k
	city.role_targets["soldier"] = snappedf(soldier, 0.001)
	city.role_targets["laborer"] = snappedf(laborer, 0.001)
	city.role_targets["artisan"] = snappedf(artisan, 0.001)


## 가장 급한 건물을 고름 (지을 게 없으면 -1)
static func choose_building(realm: RealmData, city: CityData) -> int:
	var f := city.facilities
	var hungry := city.food_reserve_days() < GameConfig.AI_FOOD_LOW_DAYS
	if hungry and f.farm_cover < 1.0:
		return S.FARMLAND
	if f.crowding > 0.0:
		return S.HOUSING
	if f.farm_cover < 1.0:
		return S.FARMLAND
	if f.workshop_cover < 1.0:
		return S.WORKSHOP
	if f.barracks_cover < 1.0 and realm.aggression >= 0.5:
		return S.BARRACKS
	if f.market_cover < 1.0:
		return S.MARKET
	return -1


static func plan_building(world: World, realm: RealmData, city: CityData) -> void:
	if city.map == null or city.map.site_queue.size() >= GameConfig.AI_MAX_SITES:
		return
	var structure := choose_building(realm, city)
	if structure < 0:
		return
	var info := BuildingCatalog.info(structure)
	if city.gold - float(info.gold) < GameConfig.AI_GOLD_RESERVE or city.goods < float(info.goods):
		return
	var tile := find_tile(city.map, str(info.place))
	if tile.x < 0:
		return
	ConstructionSystem.order(world, city.id, tile.x, tile.y, structure)


## 지을 수 있는 가장 가까운 빈 칸 (없으면 (-1, -1)). 성 중심에서 네모 고리 모양으로 넓혀 가며 찾음
static func find_tile(m: CityMap, place: String) -> Vector2i:
	var first := 0
	if place == "outside" or place == "riverside":
		first = m.wall_radius + GameConfig.MOAT_GAP + 2  # 해자 바깥부터
	var last := maxi(m.width, m.height) / 2
	for r in range(first, last + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue  # 고리 테두리만
				var x := m.center.x + dx
				var y := m.center.y + dy
				if ConstructionSystem.placement_problem(m, x, y, place) == "":
					return Vector2i(x, y)
	return Vector2i(-1, -1)
