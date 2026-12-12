class_name Arms
extends RefCounted
## 병장기(무기·갑옷) 규칙 모음 (설계서 3-B: 군수물자로 1~3티어 병장기 제작, 3-B 옵션: 공방 등급 + 책임자 행정력으로 해금)
##
## 도시마다 창고(city.arms)에 티어별 무기·갑옷 수를 둡니다. 사람마다 따로 들고 있지 않고,
## 출정할 때 창고에서 꺼내 전열부터 좋은 것을 나눠 주고, 살아 돌아오면 반납합니다. 전사하면 잃습니다.
##
## 매달 1일 공방이 군수물자로 병장기를 만듭니다. (ArmsSystem)
##   - 만들 수 있는 최고 티어 = 공방 칸 수 + 공방 책임자 행정력으로 정해짐
##   - 병사 수만큼 갖출 때까지, 최고 티어부터 무기·갑옷을 번갈아 만듦

const WEAPON := "weapon"
const ARMOR := "armor"


## 빈 창고: {"weapon": [0, 1급, 2급, 3급], "armor": [...]}
static func empty_stock() -> Dictionary:
	return {WEAPON: [0, 0, 0, 0], ARMOR: [0, 0, 0, 0]}


## 게임 시작 때 병사 수에 맞춰 1급을 채워 둠
static func give_start_stock(world: World) -> void:
	var soldiers := PackedInt32Array()
	soldiers.resize(world.cities.size())
	for id in world.store.size():
		if world.store.alive[id] == 1 and world.store.role[id] == PopulationStore.Role.SOLDIER:
			soldiers[world.store.city_id[id]] += 1
	for city in world.cities:
		city.arms = empty_stock()
		city.arms[WEAPON][1] = int(soldiers[city.id] * GameConfig.START_WEAPON_RATIO)
		city.arms[ARMOR][1] = int(soldiers[city.id] * GameConfig.START_ARMOR_RATIO)


## 공방 책임자 = 그 도시 상인·장인 중 행정력 최고인 사람 (없으면 -1)
## 매달 인구 조사(EconomySystem.take_census)가 미리 찾아 둔 값을 씁니다.
## 그 사람이 그새 죽거나 떠났거나 직업을 바꿨다면 그때만 전체를 다시 훑습니다. (30만 명 반복을 피함)
static func workshop_manager(world: World, city_id: int) -> int:
	var store := world.store
	var cached: int = world.cities[city_id].census.get("workshop_manager", PopulationStore.NO_ID)
	if cached >= 0 and store.alive[cached] == 1 and store.city_id[cached] == city_id \
			and store.role[cached] == PopulationStore.Role.ARTISAN:
		return cached
	return _find_workshop_manager(world, city_id)


static func _find_workshop_manager(world: World, city_id: int) -> int:
	var store := world.store
	var best := -1
	var best_admin := -1.0
	for id in store.size():
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.role[id] == PopulationStore.Role.ARTISAN:
			if store.admin[id] > best_admin:
				best_admin = store.admin[id]
				best = id
	return best


## 만들 수 있는 최고 티어 (공방이 없으면 0)
static func max_tier(world: World, city: CityData) -> int:
	var tiles: int = city.facilities.workshop_tiles
	if tiles <= 0:
		return 0
	var manager := workshop_manager(world, city.id)
	var admin: float = world.store.admin[manager] if manager >= 0 else 0.0
	if tiles >= GameConfig.ARMS_TIER3_REQ[0] and admin >= GameConfig.ARMS_TIER3_REQ[1]:
		return 3
	if tiles >= GameConfig.ARMS_TIER2_REQ[0] and admin >= GameConfig.ARMS_TIER2_REQ[1]:
		return 2
	return 1


static func total(stock: Array) -> int:
	return stock[1] + stock[2] + stock[3]


## 한 달 제작: 최고 티어로 무기·갑옷을 번갈아, 병사 수(보다 모자란 만큼)까지. 만든 수를 돌려줌
static func produce_month(world: World, city: CityData) -> Dictionary:
	var made := {WEAPON: 0, ARMOR: 0}
	if not city.make_arms:
		return made
	var tier := max_tier(world, city)
	if tier == 0:
		return made
	var capacity: int = city.facilities.workshop_tiles * GameConfig.ARMS_PER_WORKSHOP_TILE
	var budget := city.goods * GameConfig.ARMS_GOODS_SHARE
	var cost: float = GameConfig.ARMS_GOODS_COST[tier]
	var soldiers: int = city.census.soldiers
	var kinds := [WEAPON, ARMOR]
	var k := 0
	var stalled := 0
	while capacity > 0 and budget >= cost and stalled < 2:
		var kind: String = kinds[k % 2]
		k += 1
		# 병사 수만큼 이미 있으면, 낮은 티어를 높은 티어로 바꿔 나감 (낮은 티어 하나를 녹여 다시 만듦)
		var stock: Array = city.arms[kind]
		if total(stock) >= soldiers:
			var low := -1
			for t in range(1, tier):
				if stock[t] > 0:
					low = t
					break
			if low < 0:
				stalled += 1
				continue
			stock[low] -= 1
		stalled = 0
		stock[tier] += 1
		made[kind] += 1
		capacity -= 1
		budget -= cost
		city.goods -= cost
	return made


## 출정할 때 창고에서 꺼내 백인단에 나눠 줌: 전열(앞쪽)부터 좋은 티어. 꺼낸 만큼 창고에서 빠짐
static func equip_units(city: CityData, units: Array[BattleUnit]) -> void:
	for kind in [WEAPON, ARMOR]:
		var stock: Array = city.arms[kind]
		# 모든 부대의 전열 → 나머지 순서로 줄 세움
		var order: Array = []
		for front in [true, false]:
			for u in units:
				for i in u.members.size():
					if (i < GameConfig.FRONT_LINE_SIZE) == front:
						order.append([u, i])
		for entry in order:
			var u: BattleUnit = entry[0]
			var tier := 0
			for t in [3, 2, 1]:
				if stock[t] > 0:
					tier = t
					break
			if tier == 0:
				break
			stock[tier] -= 1
			if kind == WEAPON:
				u.weapon[entry[1]] = tier
			else:
				u.armor[entry[1]] = tier


## 전투가 끝나고 살아 돌아온 사람의 병장기를 창고에 반납
static func return_item(city: CityData, u: BattleUnit, i: int) -> void:
	if u.weapon.size() > i and u.weapon[i] > 0:
		city.arms[WEAPON][u.weapon[i]] += 1
	if u.armor.size() > i and u.armor[i] > 0:
		city.arms[ARMOR][u.armor[i]] += 1


## 화면용: "1급 a · 2급 b · 3급 c"
static func stock_text(stock: Array) -> String:
	return "1급 %d · 2급 %d · 3급 %d" % [stock[1], stock[2], stock[3]]
