class_name ArmyBuilder
extends RefCounted
## 도시의 병사로 백인단들을 편성합니다. (설계서 4-B, 2-C 계급 체계)
##
## 1. 그 도시의 살아 있는 병사를 모음 (count 명까지, 지휘관 계급이 높은 사람부터)
## 2. 100명씩 끊어서 백인단을 만듦. 기병·궁병 인원을 정하면 병종마다 따로 끊음 → 10명 단위로 섞을 수 있음 (사용자 요청 2027-01-02)
##    예) 70명 중 기병 20·궁병 20 → 기병 20명, 창병 30명, 궁병 20명 세 부대
## 3. 백인단 안에서 무력이 높은 30명을 앞쪽(전열)에 세움
## 4. 지휘관 = 백인단 안에서 계급이 가장 높고, 같으면 통솔이 높은 사람

const Rank := PopulationStore.Rank


## takes: 여러 현에서 뽑을 때 성 번호 → 인원 (Muster.shares). 비우면 city_id 에서만 count 명
## cavalry·archers: 기병(맨 앞 부대들)과 궁병(맨 뒤 부대들)으로 쓸 인원. 병종 표시는 Expedition.mount·arm_archers 가 함
## general: 장군으로 정한 사람 (맨 앞 백인단을 이끎, BattleCommand). -1 이면 전투 때 계급·통솔로 정해짐
static func build(world: World, city_id: int, count: int, side: int, takes: Dictionary = {}, general: int = -1,
		cavalry: int = 0, archers: int = 0) -> Array[BattleUnit]:
	var store := world.store
	var ids: Array[int] = []
	if takes.is_empty():
		ids = _soldiers_of(store, city_id)
	else:
		for c in takes:
			var here := _soldiers_of(store, c)
			here.sort_custom(func(a: int, b: int) -> bool: return _key(store, a, general) > _key(store, b, general))
			ids.append_array(here.slice(0, takes[c]))
	# 계급 높은 사람(지휘관)이 각 백인단에 고루 들어가도록, 백부장을 먼저 골라 각 부대에 하나씩 배정
	ids.sort_custom(func(a: int, b: int) -> bool: return _key(store, a, general) > _key(store, b, general))
	ids = ids.slice(0, mini(count, ids.size()))
	var sizes := _sizes(ids.size(), cavalry, archers)
	var n_units := sizes.size()
	var groups: Array = []
	for u in n_units:
		groups.append([])
	# 차례로 나눠 담기(카드 돌리듯) → 각 부대에 지휘관급이 하나씩, 실력도 고르게. 다 찬 부대는 건너뜀
	var at := 0
	for id in ids:
		while groups[at].size() >= sizes[at]:
			at = (at + 1) % n_units
		groups[at].append(id)
		at = (at + 1) % n_units
	var units: Array[BattleUnit] = []
	for u in n_units:
		units.append(_make_unit(world, groups[u], city_id, side, u))
	if not units.is_empty() and general >= 0:
		units[0].chief = units[0].commander_id() == general
	return units


## 부대마다 인원: 기병 → 창병 → 궁병 순으로, 병종마다 100명까지 고르게 끊음
static func _sizes(total: int, cavalry: int, archers: int) -> PackedInt32Array:
	var cav := clampi(cavalry, 0, total)
	var arc := clampi(archers, 0, total - cav)
	var out := PackedInt32Array()
	for men: int in [cav, total - cav - arc, arc]:
		var n := ceili(float(men) / GameConfig.UNIT_SIZE)
		for i in n:
			out.append(men / n + (1 if i < men % n else 0))
	return out


## 그 성에 있는 (출정하지 않은) 병사
static func _soldiers_of(store: PopulationStore, city_id: int) -> Array[int]:
	var ids: Array[int] = []
	for id in store.resident_ids(city_id):
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.role[id] == PopulationStore.Role.SOLDIER \
				and store.army_id[id] < 0:  # 이미 출정한 군대의 병사는 빼고
			ids.append(id)
	return ids


## 정렬 기준: 장군으로 정한 사람 → 계급 → 통솔 + 무력
static func _key(store: PopulationStore, id: int, general: int = -1) -> float:
	return 1.0e6 if id == general else store.rank[id] * 1000.0 + store.leadership[id] + store.might[id]


static func _make_unit(world: World, group: Array, city_id: int, side: int, index: int) -> BattleUnit:
	var store := world.store
	var unit := BattleUnit.new()
	unit.side = side
	unit.city_id = city_id
	unit.label = "%s %d대" % [world.cities[city_id].name, index + 1]
	# 지휘관: 정렬된 목록의 첫 사람(계급·통솔 최고). 전열 = 지휘관 + 무력 상위 29명
	var commander: int = group[0]
	var rest: Array = group.slice(1)
	rest.sort_custom(func(a: int, b: int) -> bool: return store.might[a] > store.might[b])
	var ordered: Array = [commander] + rest
	var morale_sum := 0.0
	for id in ordered:
		unit.members.append(id)
		unit.hp.append(float(store.stamina[id]))
		unit.alive.append(1)
		unit.hits.append(0)
		morale_sum += store.morale[id]
	unit.alive_count = ordered.size()
	unit.start_count = ordered.size()
	unit.morale = morale_sum / maxi(ordered.size(), 1)
	unit.commander = 0
	return unit
