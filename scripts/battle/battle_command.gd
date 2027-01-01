class_name BattleCommand
extends RefCounted
## 이 파일이 하는 일: 백부장 위의 천인장과 장군. 그들의 통솔이 거느린 백인단 모두에 미치게 합니다.
## (사용자 결정 2027-01-01: 천인장은 천인대에 백부장보다 적게, 장군은 최대 5천 명에 명령 속도·사기·판단력·대열 유지)
##
## [편성] 한 편의 백인단을 최대 COMMAND_CORPS_COMPANIES 개(5천 명)씩 군(장군)으로, 그 안을 최대
##   COMMAND_REGIMENT_COMPANIES 개(1천 명)씩 천인대(천인장)로 묶음. 지휘관 계급이 높은 백인단부터 카드 돌리듯 나눠
##   묶음마다 높은 사람이 하나씩 있게 함. 장군·천인장은 제 백인단도 그대로 이끔
## [누가] 출정 때 정한 사람(BattleUnit.chief) → 계급 → 통솔 순. 계급이 모자란 사람이 맡으면 대리(real = false)
## [통솔] 백인단의 실제 통솔 = 백부장 몫 + 천인장 몫(COMMAND_REGIMENT_SHARE) + 장군 몫(COMMAND_CORPS_SHARE)의 가중 평균.
##   대리는 몫이 COMMAND_ACTING_SHARE 배 (나머지는 백부장 몫으로). 이 값이 명령 속도·사기·판단력(BattleTactics),
##   진 유지력(BattleLine)에 모두 쓰임. 무능한 장군은 좋은 백부장도 깎아 내림
##   1천 명 이하 군대는 장군 계급이 있을 때만 장군을 두고, 없으면 천인장까지만
## [자리] 장군·천인장은 제 백인단의 맨 뒤 십에서 지휘함 (BattleSquads.split)
## [잃으면] 장군·천인장이 쓰러지거나 그 백인단이 무너져 달아나면 거느린 백인단이 모두 흔들리고,
##   남은 백부장 중에서 다음 사람이 이어받음. 대리는 흔들림도 COMMAND_ACTING_SHARE 배 (무너지지 않고 물러났으면 흔들림 없이 이어받기만)

const State := BattleUnit.State
const Rank := PopulationStore.Rank


## 천인대 또는 군
class Group:
	extends RefCounted
	var corps := false                    # true = 군(장군), false = 천인대(천인장)
	var companies: Array[BattleUnit] = []
	var leader := -1                      # 사람 ID
	var company: BattleUnit = null        # 그 사람이 이끄는 백인단
	var real := false                     # 계급을 갖춤 (아니면 대리)
	var above: Group = null               # 천인대가 속한 군


## 한 편의 백인단들을 군과 천인대로 묶음. 천인대와 군을 모두 담은 목록 (군이 먼저)
static func organize(store: PopulationStore, companies: Array[BattleUnit]) -> Array[Group]:
	var list: Array[BattleUnit] = []
	for c in companies:
		if c.commander_id() >= 0:
			list.append(c)
	list.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _before(store, a, b))
	var out: Array[Group] = []
	var regiments: Array[Group] = []
	for corps in _deal(list, GameConfig.COMMAND_CORPS_COMPANIES):
		corps.corps = true
		if corps.companies.size() > GameConfig.COMMAND_REGIMENT_COMPANIES \
				or store.rank[corps.companies[0].commander_id()] == Rank.GENERAL:
			_appoint(store, corps, null)  # 1천 명 이하에 장군이 없으면 천인장만 둠
		out.append(corps)
		for r in _deal(corps.companies, GameConfig.COMMAND_REGIMENT_COMPANIES):
			r.above = corps
			_appoint(store, r, corps.company)
			regiments.append(r)
	return out + regiments


## 이 사람의 백인단이 먼저인지: 출정 때 정한 장군 → 계급 → 통솔 (같으면 사람 번호로 늘 같은 순서)
static func _before(store: PopulationStore, a: BattleUnit, b: BattleUnit) -> bool:
	if a.chief != b.chief:
		return a.chief
	var x := a.commander_id()
	var y := b.commander_id()
	if store.rank[x] != store.rank[y]:
		return store.rank[x] > store.rank[y]
	if store.leadership[x] != store.leadership[y]:
		return store.leadership[x] > store.leadership[y]
	return x < y


## 정렬된 백인단을 최대 cap 개씩의 묶음에 카드 돌리듯 나눔
static func _deal(list: Array[BattleUnit], cap: int) -> Array[Group]:
	var out: Array[Group] = []
	for k in ceili(float(list.size()) / cap):
		out.append(Group.new())
	for i in list.size():
		out[i % out.size()].companies.append(list[i])
	return out


## 묶음을 이끌 사람을 고름 (skip = 장군의 백인단: 장군은 되도록 천인장을 겸하지 않음). 아무도 없으면 leader = -1
static func _appoint(store: PopulationStore, g: Group, skip: BattleUnit) -> void:
	var best: BattleUnit = null
	for c in g.companies:
		if c == skip or c.commander_id() < 0 or c.state != State.ADVANCE:
			continue
		if best == null or _before(store, c, best):
			best = c
	if best == null and skip != null and g.companies.has(skip) and skip.commander_id() >= 0:
		best = skip
	g.company = best
	g.leader = best.commander_id() if best != null else -1
	g.real = best != null and store.rank[g.leader] >= (Rank.GENERAL if g.corps else Rank.CHILIARCH) and store.rank[g.leader] <= Rank.GENERAL


## 전투 시작: 한 편의 백인단을 묶음 (십으로 나누기 전에)
static func form(b: Battle, list: Array[BattleUnit]) -> void:
	for g in organize(b.world.store, list):
		b.command.append(g)
		for c in g.companies:
			if g.corps:
				c.corps = g
			else:
				c.regiment = g


## 이 백인단의 지휘관이 장군이나 천인장인지 (제 묶음은 늘 자기가 속한 묶음)
static func leads_group(c: BattleUnit) -> bool:
	return (c.corps != null and c.corps.company == c) or (c.regiment != null and c.regiment.company == c)


## 매 틱 (BattleSquads.sync_companies 끝): 잃은 장군·천인장을 갈아 세움
static func update(b: Battle) -> void:
	var store := b.world.store
	for g in b.command:
		if g.leader < 0:
			continue
		var fell := g.company.commander_id() != g.leader
		if not fell and g.company.state == State.ADVANCE:
			continue
		if fell or _broken(g.company):
			var loss := (GameConfig.MORALE_LOSS_GENERAL if g.corps else GameConfig.MORALE_LOSS_CHILIARCH) \
					* (1.0 if g.real else GameConfig.COMMAND_ACTING_SHARE)
			for c in g.companies:
				for sq: BattleUnit in c.squads:
					if sq.is_on_field():
						sq.morale -= loss
		if fell:
			(b.generals_lost if g.corps else b.chiliarchs_lost)[g.company.side] += 1
		_appoint(store, g, null if g.corps else g.above.company)


## 그 백인단이 무너져 달아나는지 (전장에 남은 십이 모두 패주). 명령·체력 때문에 물러나는 것은 아님
static func _broken(c: BattleUnit) -> bool:
	var routed := false
	for sq: BattleUnit in c.squads:
		if sq.state == State.ROUT:
			routed = true
		elif sq.is_on_field():
			return false
	return routed


## 백인단(또는 그 십)에 실제로 미치는 통솔: 백부장·천인장·장군의 가중 평균 (전투 밖이면 백부장 것만)
static func lead(store: PopulationStore, u: BattleUnit) -> float:
	var c := u.parent if u.parent != null else u
	return blend(store, c, c.regiment, c.corps)


static func blend(store: PopulationStore, c: BattleUnit, regiment: Group, corps: Group) -> float:
	var id := c.commander_id()
	var own: float = store.leadership[id] if id >= 0 else 0.0
	var out := own
	if regiment != null and regiment.leader >= 0:
		out += (store.leadership[regiment.leader] - own) * share(regiment)
	if corps != null and corps.leader >= 0:
		out += (store.leadership[corps.leader] - own) * share(corps)
	return out


## 그 묶음의 지휘관이 맡는 몫
static func share(g: Group) -> float:
	return (GameConfig.COMMAND_CORPS_SHARE if g.corps else GameConfig.COMMAND_REGIMENT_SHARE) * (1.0 if g.real else GameConfig.COMMAND_ACTING_SHARE)


## 지휘관 직함 (화면용). 계급이 모자라면 "(대리)"
static func title(g: Group) -> String:
	return ("장군" if g.corps else "천인장") + ("" if g.real else " (대리)")


## 전투 끝 (BattleSquads.merge): 묶음을 풂 (다음 전투에서 남은 사람으로 다시 편성)
static func release(b: Battle) -> void:
	for c in b.companies:
		c.regiment = null
		c.corps = null
	for g in b.command:
		g.companies = []
		g.company = null


## 출정 때 장군으로 고를 만한 사람: 그 묶음(Commandery)의 병사 중 백부장 이상. 장군 계급 먼저, 그다음 통솔 순
static func candidates(world: World, from_city: int, limit: int) -> PackedInt32Array:
	var store := world.store
	var ids: Array[int] = []
	for id in store.people_of(Commandery.group(world, from_city)):
		if store.alive[id] == 1 and store.role[id] == PopulationStore.Role.SOLDIER and store.army_id[id] < 0 \
				and store.rank[id] >= Rank.CENTURION and store.rank[id] <= Rank.GENERAL:
			ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool:
		var ga := store.rank[a] == Rank.GENERAL
		if ga != (store.rank[b] == Rank.GENERAL):
			return ga
		return store.leadership[a] > store.leadership[b] or (store.leadership[a] == store.leadership[b] and a < b))
	return PackedInt32Array(ids.slice(0, limit))
