class_name Gear
extends RefCounted
## 군수품 (병장기 한 벌) 규칙 (사용자 결정 2026-12-12: 무기·갑옷·등급을 나누지 않고 하나로, 쓰면 닳는 소모품)
##
## 병사마다 군수품을 한 벌씩 지니고(PopulationStore.gear_until = 닳아 못 쓰게 되는 날), 갖춘 병사는 전투에서
## 무력 +GEAR_MIGHT_BONUS, 받는 피해 -GEAR_DAMAGE_CUT. 도시 창고에 따로 쌓아 두지 않고, 사람이 지니고 다닙니다.
##   - 주둔 중에는 GEAR_LIFE_DAYS(약 1년) 쓰면 닳고, 출정 중에는 GEAR_MARCH_WEAR 배 빨리 닳음
##   - 매달 1일(GearSystem) 도시 공방이 군수물자로 새 군수품을 만들어, 한 달 안에 닳을 병사부터 갖춰 줌
##     (공방 1칸이 한 달 GEAR_PER_WORKSHOP_TILE 벌, 군수물자는 그달 가진 것의 GEAR_GOODS_SHARE 까지)
##   - 군수물자·공방이 모자라면 맨몸인 병사가 생김. 새로 뽑은 병사도 다음 보급 때까지 맨몸
##   - 전사하면 잃고, 포로가 되면 빼앗김


## 이 사람이 지금 군수품을 갖췄는지
static func has_gear(store: PopulationStore, id: int, today: int) -> bool:
	return store.gear_until[id] >= today


## 게임 시작: 병사에게 군수품을 나눠 줌. 닳는 날은 사람마다 고르게 흩어 둠 (한꺼번에 닳지 않게, 무작위 대신 ID 로)
static func give_start(world: World) -> void:
	var store := world.store
	var share := int(GameConfig.START_GEAR_RATIO * 100.0)
	for id in store.size():
		if store.alive[id] == 1 and store.role[id] == PopulationStore.Role.SOLDIER and id % 100 < share:
			store.set_gear(id, world.today + 1 + (id * 7919) % GameConfig.GEAR_LIFE_DAYS)


## 매달 1일: 출정 중인 군수품을 더 닳게 하고, 도시마다 곧 닳을 병사에게 새 군수품을 갖춰 줌
## [속도] 30만 명을 한 번 훑으므로 배열을 지역 변수로 꺼내 쓰고 마지막에 돌려놓음
static func monthly(world: World) -> void:
	var store := world.store
	var today := world.today
	var month := GameConfig.DAYS_PER_MONTH
	var extra_wear := int(month * (GameConfig.GEAR_MARCH_WEAR - 1.0))
	var alive := store.alive
	var role := store.role
	var army := store.army_id
	var city_of := store.city_id
	var gear := store.gear_until
	var need: Array = []  # 도시별 곧 닳을(또는 없는) 병사 ID
	for c in world.cities:
		need.append(PackedInt32Array())
	for id in store.size():
		if alive[id] == 0 or role[id] != PopulationStore.Role.SOLDIER:
			continue
		if army[id] >= 0:
			if gear[id] >= today:
				gear[id] -= extra_wear  # 행군·야영으로 더 빨리 닳음
			continue
		if gear[id] < today + month:
			need[city_of[id]].append(id)
	for city in world.cities:
		var ids: PackedInt32Array = need[city.id]
		var n := 0
		if city.make_arms and not ids.is_empty():
			var capacity: int = city.facilities.workshop_tiles * GameConfig.GEAR_PER_WORKSHOP_TILE
			var affordable := int(city.goods * GameConfig.GEAR_GOODS_SHARE / GameConfig.GEAR_GOODS_COST)
			n = mini(ids.size(), mini(capacity, affordable))
			for k in n:
				gear[ids[k]] = today + GameConfig.GEAR_LIFE_DAYS
			city.goods -= n * GameConfig.GEAR_GOODS_COST
		city.last_gear_made = n
		city.gear_short = ids.size() - n
	store.gear_until = gear

