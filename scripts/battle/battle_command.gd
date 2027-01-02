class_name BattleCommand
extends RefCounted
## 이 파일이 하는 일: 십인장·백부장·천인장·장군의 지휘력이 부대에 미치게 합니다. (사용자 결정 2027-01-01)
##
## [편성] 한 편의 백인단을 최대 COMMAND_CORPS_COMPANIES 개(5천 명)씩 군(장군)으로, 그 안을 최대
##   COMMAND_REGIMENT_COMPANIES 개(1천 명)씩 천인대(천인장)로 묶음. 지휘관 계급이 높은 백인단부터 카드 돌리듯 나눠
##   묶음마다 높은 사람이 하나씩 있게 함. 장군·천인장은 제 백인단도 그대로 이끔
## [지휘력] 십인장(무력과 통솔의 평균) 5% + 백부장 통솔 50% + 천인장 30% + 장군 15% (COMMAND_SHARES)
##   → 병사 개인의 전투력(power_mult)과 사기 유지·판단력(BattleTactics)에 네 사람 모두 미침
##   → 대열 유지(line_skill, BattleLine)는 네 사람의 통솔과 전투 경험으로만 정해짐
## [자격] 계급이 모자라면 그 직을 못 맡음 → 빈자리는 통솔 COMMAND_VACANT 로 셈. 단 군대가 작아 그 직이 필요 없으면
##   (백인단 COMMAND_CORPS_NEEDS·COMMAND_REGIMENT_NEEDS 개 이하) 그 몫은 남은 사람들이 비율대로 나눔
##   전투 중에 자격 있는 사람이 모두 전사했을 때만 계급이 모자란 사람이 대신 맡음 (달아나 살아 있으면 빈자리)
##   천인장이 없는 천인대에 장군이 있으면 장군이 겸함
## [자리] 장군·천인장은 제 백인단의 맨 뒤 십에서 지휘하고, 십인장은 십마다 맨 앞에 하나씩 (seat_order)
## [잃으면] 장군·천인장이 쓰러지거나 그 백인단이 무너져 달아나면 거느린 백인단이 모두 흔들리고 다음 사람이 이어받음
##   (무너지지 않고 물러났으면 흔들림 없이 이어받기만)

const State := BattleUnit.State
const Rank := PopulationStore.Rank


## 천인대 또는 군
class Group:
	extends RefCounted
	var corps := false                    # true = 군(장군), false = 천인대(천인장)
	var companies: Array[BattleUnit] = []
	var leader := -1                      # 사람 ID
	var company: BattleUnit = null        # 그 사람이 이끄는 백인단
	var real := false                     # 계급을 갖춤 (아니면 모두 전사해 대신 맡은 사람)
	var manned := false                   # 자격 있는 사람이 맡은 적이 있음
	var needed := false                   # 이만한 군대면 있어야 하는 자리 (비면 지휘력이 깎임)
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
		corps.needed = corps.companies.size() > GameConfig.COMMAND_CORPS_NEEDS
		_appoint(store, corps, null)
		out.append(corps)
		for r in _deal(corps.companies, GameConfig.COMMAND_REGIMENT_COMPANIES):
			r.above = corps
			r.needed = r.companies.size() > GameConfig.COMMAND_REGIMENT_NEEDS
			_appoint(store, r, corps.company)
			regiments.append(r)
	return out + regiments


## 이 사람의 백인단이 먼저인지: 출정 때 고른 사람(_chosen) → 계급 → 통솔 (같으면 사람 번호로 늘 같은 순서)
## need: 이 직을 맡길 사람을 고를 때 그 계급. 0 이면 묶음마다 나눠 담는 순서
static func _before(store: PopulationStore, a: BattleUnit, b: BattleUnit, need: int = 0) -> bool:
	if _chosen(a, need) != _chosen(b, need):
		return _chosen(a, need) > _chosen(b, need)
	var x := a.commander_id()
	var y := b.commander_id()
	if store.rank[x] != store.rank[y]:
		return store.rank[x] > store.rank[y]
	if store.leadership[x] != store.leadership[y]:
		return store.leadership[x] > store.leadership[y]
	return x < y


## 출정 때 고른 사람의 우선순위 (OfficerPlan, 사용자 요청 2027-01-02). 천인장 자리는 천인장으로 고른 사람부터,
## 장군 자리는 총지휘부터이고 천인장으로 고른 사람은 맨 나중. 나눠 담을 때는 총지휘 → 천인장 순이라 천인대마다 하나씩 들어감
static func _chosen(u: BattleUnit, need: int) -> int:
	if u.regent:
		return 3 if need == Rank.CHILIARCH else (-1 if need == Rank.GENERAL else 1)
	return 2 if u.chief else 0


## 정렬된 백인단을 최대 cap 개씩의 묶음에 카드 돌리듯 나눔
static func _deal(list: Array[BattleUnit], cap: int) -> Array[Group]:
	var out: Array[Group] = []
	for k in ceili(float(list.size()) / cap):
		out.append(Group.new())
	for i in list.size():
		out[i % out.size()].companies.append(list[i])
	return out


## 묶음을 이끌 사람을 고름 (skip = 장군의 백인단: 장군은 천인장이 없을 때만 겸함). 맡을 사람이 없으면 leader = -1
static func _appoint(store: PopulationStore, g: Group, skip: BattleUnit) -> void:
	var need: int = Rank.GENERAL if g.corps else Rank.CHILIARCH
	var able: BattleUnit = null
	var other: BattleUnit = null  # 계급이 모자란 사람 중 으뜸
	var survivors := false        # 자격 있는 사람이 살아는 있음 (달아나거나 물러났어도)
	for c in g.companies:
		var id := c.commander_id()
		if id < 0:
			continue
		var fit := can_lead(store, id, need)
		survivors = survivors or fit
		if c.state != State.ADVANCE:
			continue
		if not fit:
			if other == null or _before(store, c, other, need):
				other = c
		elif able == null or able == skip or (c != skip and _before(store, c, able, need)):
			able = c
	g.manned = g.manned or able != null
	g.real = able != null
	g.company = able if able != null else (other if g.manned and not survivors else null)
	g.leader = g.company.commander_id() if g.company != null else -1


## 이 사람이 그 계급의 직을 맡을 수 있는지
static func can_lead(store: PopulationStore, id: int, need: int) -> bool:
	return id >= 0 and store.rank[id] >= need and store.rank[id] <= Rank.GENERAL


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
			if g.manned:  # 달아났던 사람마저 쓰러지면 그때 대신 맡음
				_appoint(store, g, null if g.corps else g.above.company)
			continue
		var fell := g.company.commander_id() != g.leader
		if not fell and g.company.state == State.ADVANCE:
			continue
		if fell or _broken(g.company):
			var loss := GameConfig.MORALE_LOSS_GENERAL if g.corps else GameConfig.MORALE_LOSS_CHILIARCH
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


## 십(또는 백인단)에 실제로 미치는 지휘력 0~100
static func lead(store: PopulationStore, u: BattleUnit) -> float:
	var c := u.parent if u.parent != null else u
	return blend(store, c, c.regiment, c.corps, u if u.parent != null else null)


## 지휘력: 십인장·백부장·천인장·장군 몫의 가중 평균. squad 가 없으면(백인단 전체를 볼 때) 십인장 몫은 뺌
static func blend(store: PopulationStore, c: BattleUnit, regiment: Group, corps: Group, squad: BattleUnit = null) -> float:
	var id := squad.members[squad.sergeant] if squad != null and squad.sergeant >= 0 else -1
	var first := -1.0  # 음수 = 십인장 몫 없음
	if squad != null:
		first = (store.might[id] + store.leadership[id]) * 0.5 if id >= 0 else GameConfig.COMMAND_VACANT
	return _mix(store.leadership, store, c, regiment, corps, first)


## 네 자리의 값(통솔이나 전투 경험 열)을 몫대로 섞음. 군대가 작아 필요 없는 자리는 빼고 나머지가 나눔
static func _mix(values: PackedFloat32Array, store: PopulationStore, c: BattleUnit, regiment: Group, corps: Group, first: float) -> float:
	var shares := GameConfig.COMMAND_SHARES
	var id := captain(store, c)
	var total: float = shares[1]
	var sum: float = shares[1] * (values[id] if id >= 0 else GameConfig.COMMAND_VACANT)
	if first >= 0.0:
		total += shares[0]
		sum += shares[0] * first
	if regiment != null and (regiment.leader >= 0 or regiment.needed):
		total += shares[2]
		sum += shares[2] * (values[regiment.leader] if regiment.leader >= 0 else GameConfig.COMMAND_VACANT)
	if corps != null and (corps.leader >= 0 or corps.needed):
		total += shares[3]
		sum += shares[3] * (values[corps.leader] if corps.leader >= 0 else GameConfig.COMMAND_VACANT)
	return sum / total


## 대열 유지에 쓰는 값: (통솔, 전투 경험). 십인장은 그 백인단 십인장들의 평균 (전투 밖이면 뺌)
static func line_skill(store: PopulationStore, c: BattleUnit, regiment: Group, corps: Group) -> Vector2:
	var first := Vector2.ZERO
	for sq: BattleUnit in c.squads:
		if sq.sergeant >= 0:
			var id := sq.members[sq.sergeant]
			first += Vector2(store.leadership[id], store.experience[id])
	first = first / c.squads.size() if not c.squads.is_empty() else Vector2(-1, -1)
	return Vector2(_mix(store.leadership, store, c, regiment, corps, first.x), _mix(store.experience, store, c, regiment, corps, first.y))


## 백부장 자리에 있는 사람 (-1 = 빈자리). 계급이 모자라면 못 맡음 (전투 중에 백부장을 잃고 이어받은 사람은 맡음)
static func captain(store: PopulationStore, c: BattleUnit) -> int:
	var id := c.commander_id()
	return id if c.acting or can_lead(store, id, Rank.CENTURION) else -1


## 지휘력이 그 십 병사들의 전투력에 곱하는 배율
static func power_mult(store: PopulationStore, u: BattleUnit) -> float:
	return lerpf(GameConfig.LEAD_POWER[0], GameConfig.LEAD_POWER[1], clampf(lead(store, u) / 100.0, 0.0, 1.0))


## 십으로 나눌 차례: 십마다 맨 앞에 십인장 계급 이상인 사람을 하나씩. 백부장은 첫 십, 장군·천인장은 맨 뒤 십
static func seat_order(store: PopulationStore, c: BattleUnit, idx: PackedInt32Array) -> PackedInt32Array:
	var n_sq := ceili(idx.size() / float(GameConfig.SQUAD_SIZE))
	var ranked: Array[Vector2i] = []
	var rest: Array[int] = []
	for i in idx:
		var id := c.members[i]
		if i == c.commander:
			continue
		if can_lead(store, id, Rank.SQUAD_LEADER):
			ranked.append(Vector2i(-int((store.leadership[id] + store.might[id]) * 10.0), i))
		else:
			rest.append(i)
	ranked.sort()
	var chief_at := -1
	if c.commander >= 0 and idx.has(c.commander):
		chief_at = n_sq - 1 if leads_group(c) else 0
	var heads: Array[int] = []  # 십마다 맨 앞사람 (-1 = 십인장 없음)
	for s in n_sq:
		if s == chief_at:
			heads.append(c.commander)
		else:
			heads.append(ranked.pop_front().y if not ranked.is_empty() else -1)
	for v in ranked:  # 십보다 많은 십인장은 병사로
		rest.append(v.y)
	var out := PackedInt32Array()
	var k := 0
	for s in n_sq:
		var n := mini(GameConfig.SQUAD_SIZE, idx.size() - s * GameConfig.SQUAD_SIZE)
		if heads[s] >= 0:
			out.append(heads[s])
			n -= 1
		for m in n:
			out.append(rest[k])
			k += 1
	return out


## 십인장을 정함: 십인장 계급 이상 중 무력 + 통솔이 으뜸인 사람 (없으면 빈자리)
static func pick_sergeant(store: PopulationStore, sq: BattleUnit) -> void:
	sq.sergeant = _best_of(store, sq, Rank.SQUAD_LEADER)


## 십인장이 쓰러짐: 계급 있는 사람이, 없으면 평병사라도 이어받음
static func next_sergeant(store: PopulationStore, sq: BattleUnit) -> void:
	pick_sergeant(store, sq)
	if sq.sergeant < 0:
		sq.sergeant = _best_of(store, sq, Rank.COMMONER)


static func _best_of(store: PopulationStore, sq: BattleUnit, need: int) -> int:
	var best := -1
	var top := -1.0
	for i in sq.members.size():
		var id := sq.members[i]
		if sq.alive[i] == 1 and store.rank[id] >= need and store.might[id] + store.leadership[id] > top:
			top = store.might[id] + store.leadership[id]
			best = i
	return best


## 지휘관 직함 (화면용)
static func title(g: Group) -> String:
	return "장군" if g.corps else "천인장"


## 전투 끝 (BattleSquads.merge): 묶음을 풂 (다음 전투에서 남은 사람으로 다시 편성)
static func release(b: Battle) -> void:
	for c in b.companies:
		c.regiment = null
		c.corps = null
	for g in b.command:
		g.companies = []
		g.company = null


## 출정 때 지휘관으로 고를 수 있는 사람: 그 묶음(Commandery)의 병사 중 백부장 이상 (사용자 요청 2027-01-02:
## 작은 군대는 백부장도 이끌고 나감. 큰 군대의 장군·천인장 자리는 여전히 그 계급이라야 맡음). 계급 높은 순, 같으면 통솔 순
static func candidates(world: World, from_city: int, limit: int) -> PackedInt32Array:
	var store := world.store
	var ids: Array[int] = []
	for id in store.people_of(Commandery.group(world, from_city)):
		if store.alive[id] == 1 and store.role[id] == PopulationStore.Role.SOLDIER and store.army_id[id] < 0 \
				and can_lead(store, id, Rank.CENTURION):
			ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool:
		if store.rank[a] != store.rank[b]:
			return store.rank[a] > store.rank[b]
		return store.leadership[a] > store.leadership[b] or (store.leadership[a] == store.leadership[b] and a < b))
	return PackedInt32Array(ids.slice(0, limit))
