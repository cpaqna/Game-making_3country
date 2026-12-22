class_name AiRelief
extends RefCounted
## AI 군주의 구원군 판단 (2026-12-19 포위전 2단계, 사용자 요청: 공성전보다 구원군과의 야전이 핵심).
##
## 매달 AI_THINK_DAY 에(AiLordSystem), 내 성이 적에게 포위당해 있고 아직 구원군이 가고 있지 않으면:
##   1. 필요한 힘 = 포위군 × AI_RELIEF_RATIO - 성안 병사 × AI_RELIEF_GARRISON_SHARE (성안 군대가 출격해 거들 몫)
##   2. 포위되지 않은 내 도시 중 가까운 곳부터 (최대 AI_RELIEF_MAX_CITIES 곳) AI_GARRISON_KEEP 만 남기고 보낼 수 있는 병사를 셈
##      (치중대·수송대로 먹일 수 있는 만큼: Supply.reach_count, 출정 비용 금도 낼 수 있는 만큼)
##   3. 모두 모아도 모자라면 보내지 않음 (질 싸움에 조금씩 보내 잃지 않게). 넉넉하면 그 도시들에서 한꺼번에 출정
## 구원군은 성 앞에 닿으면 포위군과 야전을 벌임 (BlockadeBattles.relief_arrive).
## 구원군이 오는 중이라는 것만으로도 성안이 버틸 희망을 얻어 함락 압력이 줄어듦 (Blockades.pressure).


static func plan(world: World, realm: RealmData) -> void:
	for b in world.war.blockades.duplicate():
		var city := world.cities[b.city]
		if city.realm != realm.id or Blockades.relief_coming(world, b.city):
			continue
		_send(world, realm, b)


## 포위 하나에 구원군을 보냄 (보냈으면 true)
static func _send(world: World, realm: RealmData, b: Blockade) -> bool:
	var city := world.cities[b.city]
	var need: float = b.soldiers() * GameConfig.AI_RELIEF_RATIO - city.census.soldiers * GameConfig.AI_RELIEF_GARRISON_SHARE
	if need <= 0.0:
		return false  # 성안 병사만으로 충분: 출격에 맡김 (BlockadeBattles.ai_sally)
	# 가까운 내 도시부터
	var sources: Array = []
	for c in Realms.cities_of(world, realm.id):
		if c == b.city or world.war.besieged(c) or _army_out_from(world, c):
			continue
		var p := Realms.find_path(world, c, b.city)
		if not p.is_empty():
			sources.append([Realms.path_days(world, p), c])
	sources.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var plan_list: Array = []
	var total := 0
	for s in sources:
		if plan_list.size() >= GameConfig.AI_RELIEF_MAX_CITIES or total >= need:
			break
		var c: int = s[1]
		var src := world.cities[c]
		# 포위당한 성을 구하는 일은 급하니, 이웃의 위협이 있어도 평소 남길 비율(AI_GARRISON_KEEP)만 남김
		var count := Supply.reach_count(world, c, b.city, int(src.census.soldiers * (1.0 - GameConfig.AI_GARRISON_KEEP)))
		count = mini(count, int(src.food * GameConfig.AI_DISPATCH_FOOD_SHARE / _food_per_soldier()))
		count = count / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
		if count < GameConfig.EXPEDITION_STEP:
			continue
		plan_list.append([c, count])
		total += count
	if total < need:
		return false  # 모아도 모자람: 보내지 않음
	for item in plan_list:
		var count: int = item[1]
		var cavalry := int(count * GameConfig.AI_CAVALRY_SHARE)
		var archers := roundi(count * GameConfig.AI_ARCHER_SHARE / GameConfig.UNIT_SIZE) * GameConfig.UNIT_SIZE
		var army := Expedition.dispatch(world, item[0], count, b.city, true, -1, cavalry, archers)
		if army != null:
			army.label = "%s %s 구원군" % [Realms.realm_name(world, realm.id), world.cities[item[0]].name]
	world.war.add_log(world, "%s, 포위된 %s에 구원군 %d명을 보냄 (포위군 %d명)" % [realm.name, city.name, total, b.soldiers()])
	return true


## AI 출정 병사 1명당 드는 출정 식량 (기병·궁병 섞는 비율로 어림)
static func _food_per_soldier() -> float:
	return GameConfig.DISPATCH_FOOD_PER_SOLDIER + GameConfig.CAVALRY_FOOD_EXTRA * GameConfig.AI_CAVALRY_SHARE \
			+ GameConfig.ARCHER_FOOD_EXTRA * GameConfig.AI_ARCHER_SHARE


static func _army_out_from(world: World, city_id: int) -> bool:
	for a in world.war.armies:
		if a.home_city == city_id and a.mission == Army.Mission.ATTACK and not a.is_convoy():
			return true
	return false
