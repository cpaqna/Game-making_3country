class_name OfficerRanks
extends RefCounted
## 이 파일이 하는 일: 병사 수에 맞게 십인장·백부장 자리를 채웁니다. (사용자 결정 2027-01-01: 계급이 모자라면 직을 못 맡음)
##
## 자리는 함께 병사를 모으는 현들(Commandery 묶음)을 합쳐 셈. 현마다 따로 세면 병사 100명이 안 되는 현이 많아
## 백부장이 거의 없었음. 백부장 이상은 병사가 줄어도 계급을 거두지 않음
##   십인장: 병사 10명당 1. 매달 평병사 중 실력(통솔 + 무력 + 전투 경험) 높은 순으로
##   백부장: 병사 100명당 1. 매달 십인장 중 공적·실력 높은 순으로 자리의 CENTURION_FROM_RANKS 까지. 나머지는 무과·특채 몫
##   천인장: 세력 병사 1000명당 1, 장군: 5천 명당 1. 공적 승진(Talent.promote_by_merit)과 따로, 자리가 비면 매달
##     세력마다 한 명씩 아래 계급에서 눈에 든 사람을 올림 (사용자 결정 2027-01-01: 천인장과 장군은 태수와 군주를 합친
##     용인술을 따름. 용인술이 높으면 공적·실력 으뜸, 낮으면 아첨하는 사람이나 운 좋은 사람. Patronage.blend)
##   십인장·백부장은 용인술과 상관없이 공적·실력 순

const Role := PopulationStore.Role
const Rank := PopulationStore.Rank


## 게임 시작: 병사마다 전투 경험을 무작위로 주고 (사용자 결정 2027-01-01) 십인장부터 장군까지 채워 둠
## 오래 복무했을 나이일수록 많고, 대부분은 적지만 싸움터를 여러 번 겪은 고참이 조금씩 섞임 (지수 분포)
static func init(world: World) -> void:
	var store := world.store
	var rng := world.rng
	for id in store.special_ids():
		if store.alive[id] == 1 and store.role[id] == Role.SOLDIER:
			var years := maxi(store.get_age(id, world.today) - GameConfig.ADULT_AGE, 0)
			var mean := GameConfig.START_XP_MEAN * clampf(years / GameConfig.START_XP_FULL_YEARS, GameConfig.START_XP_ROOKIE, 1.0)
			store.set_experience(id, minf(-log(maxf(rng.randf(), 0.0001)) * mean, GameConfig.START_XP_MAX))
	fill(world, true)
	_seniors(world, 1000, true)
	# 장교는 계급에 어울리는 경험을 갖춤 (조금씩 다르게)
	for id in store.special_ids():
		var r := store.rank[id]
		if store.alive[id] == 1 and store.role[id] == Role.SOLDIER and r >= Rank.SQUAD_LEADER and r <= Rank.GENERAL:
			var spread := rng.randf_range(1.0 - GameConfig.START_OFFICER_XP_SPREAD, 1.0 + GameConfig.START_OFFICER_XP_SPREAD)
			store.set_experience(id, maxf(store.experience[id], GameConfig.START_OFFICER_XP[r - 1] * spread))


## 세력마다 천인장(병사 1000명당 1)과 장군(5천 명당 1, 1천 명이 넘으면 적어도 1) 빈자리를 아래 계급에서 눈에 든 순서(favored)로 채움
## 한 세력에서 계급마다 한 번에 limit 명까지 (매달은 SENIOR_PROMOTE_PER_MONTH: 큰 장수를 잃으면 메우는 데 시간이 걸림)
static func _seniors(world: World, limit: int, at_start: bool = false) -> void:
	var store := world.store
	var groups := {}  # 세력 → [병사 수, 계급마다 사람 목록]
	for id in store.special_ids():
		if store.alive[id] == 0 or store.role[id] != Role.SOLDIER or store.rank[id] > Rank.GENERAL:
			continue
		var realm := world.cities[store.city_id[id]].realm
		if realm == RealmData.NONE:
			continue
		if not groups.has(realm):
			groups[realm] = [0, [[], [], [], [], []]]
		groups[realm][0] += 1
		if store.rank[id] >= Rank.CENTURION:
			groups[realm][1][store.rank[id]].append(id)
	for realm in groups:
		var men: int = groups[realm][0]
		var g: Array = groups[realm][1]
		if men > GameConfig.SOLDIERS_PER_CHILIARCH:
			var corps := maxi(roundi(float(men) / (GameConfig.COMMAND_CORPS_COMPANIES * GameConfig.UNIT_SIZE)), 1)
			_raise(store, g, Rank.GENERAL, mini(corps - g[Rank.GENERAL].size(), limit), Rank.CHILIARCH, world, at_start)
		_raise(store, g, Rank.CHILIARCH, mini(men / GameConfig.SOLDIERS_PER_CHILIARCH - g[Rank.CHILIARCH].size(), limit), Rank.CENTURION, world, at_start)


## 빈자리를 채움 (매달 1일, TalentSystem). at_start 면 백부장·천인장도 모두
static func fill(world: World, at_start: bool = false) -> void:
	var store := world.store
	if not at_start:
		_seniors(world, GameConfig.SENIOR_PROMOTE_PER_MONTH)
	var base_of := {}  # 성 → 집결지
	var groups := {}  # 집결지 → 계급마다 사람 목록 (일반 Array)
	for id in store.special_ids():
		if store.alive[id] == 0 or store.role[id] != Role.SOLDIER or store.rank[id] > Rank.GENERAL:
			continue
		var c := store.city_id[id]
		if not base_of.has(c):
			base_of[c] = Commandery.base(world, c)
		var b: int = base_of[c]
		if not groups.has(b):
			groups[b] = [[], [], [], [], []]
		groups[b][store.rank[id]].append(id)
	for b in groups:
		var g: Array = groups[b]
		var men := 0
		for list in g:
			men += list.size()
		var squads := men / GameConfig.SOLDIERS_PER_SQUAD_LEADER
		var chiefs := 0
		if at_start:  # 아직 평병사뿐 → 아래 계급부터 넉넉히 채운 뒤 그중에서 올림
			chiefs = maxi(roundi(men / float(GameConfig.SOLDIERS_PER_CHILIARCH)) - g[Rank.CHILIARCH].size() - g[Rank.GENERAL].size(), 0)
			_raise(store, g, Rank.SQUAD_LEADER, squads + ceili(men / float(GameConfig.SOLDIERS_PER_CENTURION)), Rank.COMMONER)
		var seats := ceili(men / float(GameConfig.SOLDIERS_PER_CENTURION))
		if not at_start:
			seats = floori(seats * GameConfig.CENTURION_FROM_RANKS)
		var leaders: int = g[Rank.CENTURION].size() + g[Rank.CHILIARCH].size() + g[Rank.GENERAL].size()  # 천인장도 제 백인단을 이끎
		_raise(store, g, Rank.CENTURION, seats - leaders, Rank.SQUAD_LEADER)
		_raise(store, g, Rank.CHILIARCH, chiefs, Rank.CENTURION, world, true)
		# 병사가 줄거나 옮겨 가 십인장이 너무 많아지면 실력 낮은 사람부터 평병사로
		_drop(store, g, g[Rank.SQUAD_LEADER].size() - ceili(squads * GameConfig.SQUAD_LEADER_SURPLUS))
		_raise(store, g, Rank.SQUAD_LEADER, squads - g[Rank.SQUAD_LEADER].size(), Rank.COMMONER)


## from 계급에서 count 명을 골라 to 계급으로. 공적 → 실력 순. world 를 주면 태수와 군주의 눈에 든 순서
static func _raise(store: PopulationStore, g: Array, to: int, count: int, from: int, world: World = null, at_start: bool = false) -> void:
	if count <= 0:
		return
	var order := _ranking(store, g[from]) if world == null else favored(world, g[from], at_start)
	for i in mini(count, order.size()):
		var id := order[i].y
		store.set_rank(id, to)
		g[from].erase(id)
		g[to].append(id)


static func _drop(store: PopulationStore, g: Array, count: int) -> void:
	if count <= 0:
		return
	var order := _ranking(store, g[Rank.SQUAD_LEADER])
	for i in count:
		var id := order[order.size() - 1 - i].y
		store.set_rank(id, Rank.COMMONER)
		g[Rank.SQUAD_LEADER].erase(id)


## 공적 → 실력 높은 순 (점수에 - 를 붙여 오름차순으로)
static func _ranking(store: PopulationStore, ids: Array) -> Array[Vector2i]:
	var order: Array[Vector2i] = []
	for id in ids:
		var score := int((store.leadership[id] + store.might[id] + store.experience[id]) * 10.0) + store.merits[id] * 10000
		order.append(Vector2i(-score, id))
	order.sort()
	return order


## 눈에 든 순서 (천인장·장군, 사용자 결정 2027-01-01): 용인 × (실력 평균 + 공적) + (1 - 용인) × 아첨·운
## 용인은 그 사람이 있는 성의 태수와 군주를 합친 것 (Patronage.city_judgment). 게임 시작 때는 아직 태수가 없어 군주만
## 운은 사람마다 늘 같음 (steady_favor: 매달 다시 봐도 순서가 뒤죽박죽되지 않게)
static func favored(world: World, ids: Array, at_start: bool = false) -> Array[Vector2i]:
	var store := world.store
	var judge := {}  # 성 → 용인
	var order: Array[Vector2i] = []
	for id in ids:
		var c := store.city_id[id]
		if not judge.has(c):
			judge[c] = Patronage.judgment(world, world.cities[c].realm) if at_start else Patronage.city_judgment(world, world.cities[c])
		var merit := (store.leadership[id] + store.might[id] + store.experience[id]) / 3.0 + store.merits[id] * GameConfig.PATRON_MERITS_WORTH
		order.append(Vector2i(-int(Patronage.blend(judge[c], merit, Patronage.steady_favor(store, id)) * 100.0), id))
	order.sort()
	return order
