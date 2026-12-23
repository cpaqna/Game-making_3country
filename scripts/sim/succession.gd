class_name Succession
extends RefCounted
## 이 파일이 하는 일: 군주가 죽으면 뒤를 이을 사람을 정함 (사용자 결정 2026-12-22: 후계자는 아들)
## 1) 그 세력 성에 사는 살아 있는 아들 중 맏이 (아이라도 이음)
## 2) 아들이 없으면 형제(같은 아버지) 중 맏이
## 3) 둘 다 없으면 세력 안에서 계급이 가장 높고 충성이 높은 장수·문관 (능력 합이 높은 사람)
## 이은 군주 이름은 RealmData.lineage 에 쌓여, 역사 상성(주군·좋게 본 군주·꺼린 군주)이 그 집안에 그대로 이어짐 (Loyalty).
## 세력 이름(예: 조조군)은 그대로 둠. 매일 SuccessionSystem 이 살핌.

const Rank := PopulationStore.Rank
const Role := PopulationStore.Role


## 매일: 군주가 죽은 세력마다 후계자를 세움
static func daily(world: World) -> void:
	for realm in world.realms:
		var rid := realm.ruler_id
		if rid < 0 or world.store.alive[rid] == 1:
			continue
		if Realms.cities_of(world, realm.id).is_empty():
			continue  # 멸망한 세력은 잇지 않음
		var heir := find_heir(world, realm)
		if heir < 0:
			continue
		crown(world, realm, heir)


## 후계자 ID (없으면 -1)
static func find_heir(world: World, realm: RealmData) -> int:
	var store := world.store
	var dead := realm.ruler_id
	var rulers := {}
	for r in world.realms:
		if r.ruler_id >= 0 and store.alive[r.ruler_id] == 1:
			rulers[r.ruler_id] = true
	var grand := store.father_id[dead] if dead >= 0 else PopulationStore.NO_ID
	var son := -1
	var brother := -1
	var best := -1
	var best_score := -1.0
	# [속도] 이 세력 성에 사는 사람만, 배열을 지역 변수로 (2026-12-23). 대부분은 아버지와 직업만 보고 넘어감
	var fathers := store.father_id
	var birth := store.birth_day
	var roles := store.role
	var ranks := store.rank
	for id in store.people_of(PackedInt32Array(Realms.cities_of(world, realm.id))):
		var f := fathers[id]
		if f == dead and dead >= 0:
			if (son < 0 or birth[id] < birth[son]) and not rulers.has(id):
				son = id  # 맏아들 (생일이 가장 이름)
			continue
		if grand >= 0 and f == grand:
			if (brother < 0 or birth[id] < birth[brother]) and not rulers.has(id):
				brother = id
			continue
		var r := roles[id]
		if r != Role.OFFICIAL and (r != Role.SOLDIER or ranks[id] < Rank.CENTURION):
			continue
		if son < 0 and brother < 0 and store.gender[id] == PopulationStore.Gender.MALE and not rulers.has(id):
			var score := float(ranks[id] if r == Role.SOLDIER else Rank.CHILIARCH) * GameConfig.HEIR_RANK_WEIGHT \
					+ store.loyalty[id] + store.leadership[id] + store.politics[id]
			if score > best_score:
				best_score = score
				best = id
	if son >= 0:
		return son
	if brother >= 0:
		return brother
	return best


## 후계자를 군주로 세움
static func crown(world: World, realm: RealmData, heir: int) -> void:
	var store := world.store
	var old := realm.ruler_name
	realm.ruler_id = heir
	realm.ruler_name = store.names[heir]
	if not realm.lineage.has(realm.ruler_name):
		realm.lineage.append(realm.ruler_name)
	store.set_loyalty(heir, GameConfig.MASTER_LOYALTY)
	var kin := "아들" if store.father_id[heir] >= 0 and store.names[store.father_id[heir]] == old else "뒤"
	world.war.add_log(world, "%s의 군주 %s(이)가 죽고 %s %s(%d세)(이)가 이음" % [
			realm.name, old, kin, realm.ruler_name, store.get_age(heir, world.today)])
