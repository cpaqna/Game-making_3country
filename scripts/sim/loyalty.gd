class_name Loyalty
extends RefCounted
## 이 파일이 하는 일: 문관·장교의 충성과 역사 상성 (사용자 결정 2026-12-22)
## 빼앗은 성의 문관·장교가 곧바로 새 주인을 돕지 않게 함.
## - 충성(PopulationStore.loyalty 0~100)은 "지금 사는 성의 군주"에 대한 마음. 문관(Role.OFFICIAL)과 백부장 이상 병사에게만 뜻이 있음.
## - 성이 함락되면 (on_capture) 그 성의 문관·장교가 셋 중 하나를 고름:
##   ① 옛 주인에게 감 (옛 세력에 성이 남아 있을 때, 충성이 높을수록, 주군이면 거의 반드시)
##   ② 등용을 거절하고 은거 (백성이 됨, World.recluses 에 적어 둠, 몇 해 뒤 다시 나올 수 있음)
##   ③ 남아서 새 주인을 섬김 (충성 CAPTURED_LOYALTY 부터 매달 천천히 오름)
## - 매달 (monthly): 충성이 조금씩 오르고(좋게 본 군주면 빨리, 꺼린 군주면 느리게), 녹봉·군량이 밀리면 떨어짐.
##   주군이 다른 세력의 군주로 살아 있으면 가끔 주군에게 떠남. 은거한 사람은 가끔 다시 나옴.
## - 세력 지력(AiStrategy)은 충성이 LOYALTY_COUNCIL_MIN 이상인 문관만 셈 → 빼앗은 성의 모사가 몇 해 동안 계책을 내지 않음.
## - 역사 상성은 data/famous_people.json 의 master(주군)·likes(좋게 본 군주)·dislikes(꺼린 군주), 군주 이름으로 적음 → World.bonds.
##   군주 집안(RealmData.lineage)으로 맞춰 보므로 아들이 이으면 상성도 그대로 이어짐 (Succession).

const Role := PopulationStore.Role
const Rank := PopulationStore.Rank


## 새 게임: 역사 인물이 지금 주군을 섬기고 있으면 충성 가득
static func init(world: World) -> void:
	for id in world.bonds:
		var r := _realm_of(world, id)
		if r >= 0 and in_line(world, r, str(world.bonds[id].master)):
			world.store.set_loyalty(id, GameConfig.MASTER_LOYALTY)


## 충성이 뜻이 있는 사람인지: 문관이거나 백부장 이상 병사
static func is_officer(store: PopulationStore, id: int) -> bool:
	var r := store.role[id]
	return r == Role.OFFICIAL or (r == Role.SOLDIER and store.rank[id] >= Rank.CENTURION)


## 계책을 낼 만큼 마음을 연 사람인지 (세력 지력에 셈)
static func counsels(store: PopulationStore, id: int) -> bool:
	return store.loyalty[id] >= GameConfig.LOYALTY_COUNCIL_MIN


## 성이 함락된 순간 (WarOutcome.capture 가 군대를 들이기 전에 부름). 결과 {"followed", "refused", "stayed"}
static func on_capture(world: World, city_id: int, old_realm: int, new_realm: int) -> Dictionary:
	var store := world.store
	var result := {"followed": 0, "refused": 0, "stayed": 0, "dismissed": 0}
	if new_realm < 0:
		return result
	var rulers := _ruler_ids(world)
	var old_cities: Array[int] = Realms.cities_of(world, old_realm) if old_realm >= 0 else ([] as Array[int])
	var ids := PackedInt32Array()
	for id in store.resident_ids(city_id):
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.army_id[id] < 0 \
				and is_officer(store, id) and not rulers.has(id):
			ids.append(id)
	for id in ids:
		var bond: Dictionary = world.bonds.get(id, {})
		var master := str(bond.get("master", ""))
		var likes: Array = bond.get("likes", [])
		var dislikes: Array = bond.get("dislikes", [])
		# 새 주인이 바로 주군이면 기꺼이 섬김
		if in_line(world, new_realm, master):
			store.set_loyalty(id, GameConfig.MASTER_LOYALTY)
			result.stayed += 1
			continue
		# ① 옛 주인에게 감
		if not old_cities.is_empty():
			var follow := store.loyalty[id] / 100.0 * GameConfig.CAPTURE_FOLLOW_BASE
			if in_line(world, old_realm, master):
				follow = GameConfig.CAPTURE_FOLLOW_MASTER
			elif any_in_line(world, old_realm, dislikes):
				follow = 0.0
			if world.rng.randf() < follow:
				store.set_city(id, _nearest(world, city_id, old_cities))
				result.followed += 1
				continue
		# ② 등용 거절
		var refuse := GameConfig.CAPTURE_REFUSE_BASE
		if _master_realm(world, master) >= 0:
			refuse = GameConfig.CAPTURE_REFUSE_MASTER  # 주군이 따로 살아 있음 (관우처럼)
		elif any_in_line(world, new_realm, dislikes):
			refuse = GameConfig.CAPTURE_REFUSE_DISLIKE
		elif any_in_line(world, new_realm, likes):
			refuse = GameConfig.CAPTURE_REFUSE_LIKE
		if world.rng.randf() < refuse:
			_retire(world, id, new_realm)
			result.refused += 1
			continue
		# ③ 남겠다는 사람을 새 군주가 계속 쓰는지: 좋게 본 군주는 우선 기용, 나머지는 용인술대로 (Patronage, 2026-12-22)
		if not any_in_line(world, new_realm, likes) and not Patronage.keeps(world, new_realm, id):
			_retire(world, id, RealmData.NONE)  # 내쳐짐: 백성이 됨 (어느 세력이든 나중에 다시 쓸 수 있음)
			result.dismissed += 1
			continue
		store.set_loyalty(id, GameConfig.LIKED_LORD_LOYALTY if any_in_line(world, new_realm, likes) else GameConfig.CAPTURED_LOYALTY)
		result.stayed += 1
	if result.followed + result.refused + result.stayed + result.dismissed > 0:
		var city := world.cities[city_id]
		world.war.add_log(world, "%s의 문관·장교: %d명은 옛 주인에게 가고 %d명은 등용을 거절, %d명은 내쳐지고 %d명이 남음" % [
				city.name, result.followed, result.refused, result.dismissed, result.stayed])
	return result


## 매달 1일 (TalentSystem): 충성이 오르내리고, 주군에게 떠나고, 은거한 사람이 다시 나옴
static func monthly(world: World) -> void:
	var store := world.store
	var role := store.role
	var rank := store.rank
	var alive := store.alive
	var army := store.army_id
	var city_of := store.city_id
	var loyal := store.loyalty
	var bonds := world.bonds
	var leaving := PackedInt32Array()  # 주군에게 떠날 사람 (반복문 뒤에 옮김)
	for id in store.special_ids():
		if alive[id] == 0 or army[id] >= 0:
			continue
		var r := role[id]
		if not (r == Role.OFFICIAL or (r == Role.SOLDIER and rank[id] >= Rank.CENTURION)):
			continue
		var city := world.cities[city_of[id]]
		if city.realm < 0:
			continue
		var gain := GameConfig.LOYALTY_GAIN_PER_MONTH
		if bonds.has(id):
			var bond: Dictionary = bonds[id]
			if in_line(world, city.realm, str(bond.master)):
				loyal[id] = GameConfig.MASTER_LOYALTY
				continue
			if _master_realm(world, str(bond.master)) >= 0:
				leaving.append(id)
			if any_in_line(world, city.realm, bond.likes):
				gain *= GameConfig.LOYALTY_LIKE_MULT
			elif any_in_line(world, city.realm, bond.dislikes):
				gain *= GameConfig.LOYALTY_DISLIKE_MULT
		var value := loyal[id] + gain - city.military_hardship * GameConfig.LOYALTY_HARDSHIP_LOSS
		loyal[id] = clampi(roundi(value), 0, 100)
	store.loyalty = loyal  # 지역 배열로 고친 값을 돌려놓음
	for id in leaving:
		if world.rng.randf() < GameConfig.MASTER_CALL_PER_MONTH:
			_go_to_master(world, id)
	_recluses_return(world)


## 주군이 군주로 살아 있는 세력 ID (없으면 -1)
static func _master_realm(world: World, master: String) -> int:
	if master == "":
		return -1
	for r in world.realms:
		if r.lineage.has(master) and r.ruler_id >= 0 and world.store.alive[r.ruler_id] == 1 \
				and not Realms.cities_of(world, r.id).is_empty():
			return r.id
	return -1


## 주군에게 떠남: 주군 세력의 가장 가까운 성으로, 직업은 그대로, 충성 가득
static func _go_to_master(world: World, id: int) -> void:
	var store := world.store
	var bond: Dictionary = world.bonds[id]
	var target := _master_realm(world, str(bond.master))
	if target < 0 or target == _realm_of(world, id):
		return
	var from := store.city_id[id]
	var to := _nearest(world, from, Realms.cities_of(world, target))
	store.set_city(id, to)
	store.set_loyalty(id, GameConfig.MASTER_LOYALTY)
	world.war.add_log(world, "%s(이)가 %s를 떠나 주군 %s에게 돌아감" % [
			store.names[id], world.cities[from].name, str(bond.master)])


## 등용을 거절하고 은거: 백성이 되고 명단에 적힘
static func _retire(world: World, id: int, refused_realm: int) -> void:
	var store := world.store
	world.recluses[id] = {"civil": store.role[id] == Role.OFFICIAL, "refused": refused_realm}
	store.set_role(id, Role.FARMER, world.today)
	store.set_rank(id, Rank.COMMONER)


## 은거한 사람이 다시 나옴: 거절한 세력·꺼린 군주가 아니고 주군이 따로 살아 있지 않을 때, 한 달 RECLUSE_RETURN_PER_MONTH
static func _recluses_return(world: World) -> void:
	var store := world.store
	for id in world.recluses.keys():
		if store.alive[id] == 0:
			world.recluses.erase(id)
			continue
		if store.army_id[id] >= 0 or store.role[id] != Role.FARMER:
			continue
		var r := _realm_of(world, id)
		var info: Dictionary = world.recluses[id]
		if r < 0 or r == int(info.refused):
			continue
		var bond: Dictionary = world.bonds.get(id, {})
		if any_in_line(world, r, bond.get("dislikes", [])) or _master_realm(world, str(bond.get("master", ""))) >= 0:
			continue
		if world.rng.randf() >= GameConfig.RECLUSE_RETURN_PER_MONTH:
			continue
		world.recluses.erase(id)
		if bool(info.civil):
			store.set_role(id, Role.OFFICIAL, world.today)
			store.set_rank(id, Rank.OFFICIAL)
		else:
			store.set_role(id, Role.SOLDIER, world.today)
			store.set_rank(id, Rank.CENTURION)
		store.set_loyalty(id, GameConfig.LIKED_LORD_LOYALTY if any_in_line(world, r, bond.get("likes", [])) else GameConfig.CAPTURED_LOYALTY)
		world.war.add_log(world, "은거하던 %s(이)가 %s에서 다시 벼슬에 나옴" % [store.names[id], world.cities[store.city_id[id]].name])


## 이 이름이 그 세력의 군주 집안(지금과 앞선 군주들, RealmData.lineage)에 있는지. 상성이 아들에게 이어짐 (2026-12-22)
static func in_line(world: World, realm_id: int, name: String) -> bool:
	if name == "" or realm_id < 0:
		return false
	return world.realms[realm_id].lineage.has(name)


## 이름 목록 중 하나라도 그 세력 군주 집안에 있는지
static func any_in_line(world: World, realm_id: int, names: Array) -> bool:
	for n in names:
		if in_line(world, realm_id, str(n)):
			return true
	return false


static func _realm_of(world: World, id: int) -> int:
	return world.cities[world.store.city_id[id]].realm


static func _ruler_ids(world: World) -> Dictionary:
	var out := {}
	for r in world.realms:
		if r.ruler_id >= 0:
			out[r.ruler_id] = true
	return out


## 목록 중 from 에서 가장 가까운 성 (지도 위 거리)
static func _nearest(world: World, from: int, candidates: Array[int]) -> int:
	var best := candidates[0]
	var best_d := INF
	var p: Vector2 = world.cities[from].world_pos
	for c in candidates:
		var d := p.distance_squared_to(world.cities[c].world_pos)
		if d < best_d:
			best_d = d
			best = c
	return best
