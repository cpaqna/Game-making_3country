class_name BattleSquads
extends RefCounted
## 이 파일이 하는 일: 전장의 십(什, 10명)을 만들고 거두고, 십의 사기를 셉니다.
## (2026-12-18 사용자 결정 "모든 전투를 10인단으로". 그 전에는 십이 사기 계산에만 쓰였음)
##
## 군대·출정·편성은 백인단(BattleUnit, 100명) 단위로 하고, 전투가 시작될 때 split 이 백인단마다
## 살아 있는 부대원을 앞에서부터 SQUAD_SIZE 명씩 끊어 십(BattleUnit, parent = 백인단)을 만듭니다.
## (ArmyBuilder 가 지휘관과 무력 높은 사람을 앞에 세우므로 앞쪽 십이 강함 → 앞줄에 섬)
## 전장에서 움직이고 싸우는 것은 십(Battle.units)이고, 백인단(Battle.companies)은
##   - 지휘관: 백인단 지휘관의 통솔(천인장·장군의 통솔을 섞은 값, BattleCommand)이 모든 십의 명령 속도·사기·지능에 쓰임 (십.commander_id())
##   - 전령: 전령은 백인단(그 십들의 가운데)을 찾아가고, 닿으면 그 백인단의 모든 십이 명령을 받음
##   - 사기 연대: 백인단 안에서 누가 죽으면 모든 십이 백인단 기준 비율(MORALE_LOSS_PER_PCT_DEAD)만큼 잃고,
##     지휘관이 죽으면 모든 십이 MORALE_LOSS_COMMANDER 를 잃음. 십 하나가 무너지면 형제 십이 SQUAD_FLEE_MORALE 잃음
## 십만의 사기:
##   - 같은 십 동료가 쓰러질 때마다 SQUAD_LOSS_PER_DEATH (살아 있는 용사가 있으면 HERO_SQUAD_CUT 만큼 덜)
##   - 용사(무력 HERO_MIGHT 이상)가 쓰러지면 그 십만 HERO_SQUAD_DEATH 더 (사용자 결정: 용사는 가장 작은 단위 사기에만)
##   - 옆·뒤를 맞으면 그 십은 MORALE_LOSS_FLANKED, 형제 십은 SQUAD_FLANK_SPREAD 배
## 무너진 십(사기 ROUT_MORALE 이하)은 패주하고, 형제 십이 아직 싸우는데 전장 밖까지 달아나면
## 대열을 버린 패잔병(fled)이 됨 → 전투가 끝나면 쫓기거나 다시 대열로 오거나 흩어짐 (BattlePursuit.settle_fled).
## 백인단 전체가 무너져 함께 달아난 십은 살아서 돌아간 병사(escaped)로 셈.
## 전투가 끝나면 merge 가 십의 결과를 백인단에 돌려씀 (군대는 다음 전투에도 백인단으로 다님).

const State := BattleUnit.State


## 백인단 목록을 십으로 나눔. 십 목록을 돌려줌 (백인단.squads 에도 넣음)
static func split(companies: Array[BattleUnit]) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for c in companies:
		c.squads = []
		c.fled = PackedByteArray()
		var idx := c.alive_indices()
		if BattleCommand.leads_group(c) and idx.has(c.commander):
			# 장군·천인장은 제 백인단의 맨 뒤 십에서 지휘함 (백부장은 첫 십)
			idx.remove_at(idx.find(c.commander))
			idx.append(c.commander)
		c.start_count = idx.size()
		c.state = State.ADVANCE if not idx.is_empty() else State.GONE
		var n_sq := ceili(idx.size() / float(GameConfig.SQUAD_SIZE))
		var horses_left := c.horses
		for s in n_sq:
			var sq := BattleUnit.new()
			sq.parent = c
			sq.side = c.side
			sq.city_id = c.city_id
			sq.label = "%s %d십" % [c.label, s + 1]
			sq.state = c.state
			sq.pos = c.pos
			sq.facing = c.facing
			sq.cavalry = c.cavalry
			sq.archer = c.archer
			sq.militia = c.militia
			sq.volleys = c.volleys
			sq.formation = c.formation
			sq.morale = c.morale
			for k in range(s * GameConfig.SQUAD_SIZE, mini((s + 1) * GameConfig.SQUAD_SIZE, idx.size())):
				var i := idx[k]
				if i == c.commander:
					sq.commander = sq.members.size()
				sq.members.append(c.members[i])
				sq.hp.append(c.hp[i])
				sq.alive.append(1)
				sq.hits.append(0)
				sq.parent_idx.append(i)
			sq.alive_count = sq.members.size()
			sq.start_count = sq.members.size()
			sq.fled.resize(sq.members.size())
			sq.fled.fill(0)
			if c.cavalry:
				# 말은 사람 수에 맞춰 나눔 (끝 십이 나머지)
				var share := horses_left if s == n_sq - 1 else mini(roundi(float(c.horses) * sq.members.size() / idx.size()), horses_left)
				sq.horses = share
				horses_left -= share
			c.squads.append(sq)
			out.append(sq)
	return out


## 백인단의 십들을 center 에 face 쪽을 보고 줄지어 세움 (한 줄 SQUAD_ROW 개, 앞쪽 십이 앞줄)
static func place(c: BattleUnit, center: Vector2, face: Vector2) -> void:
	var across := Vector2(-face.y, face.x)
	if across.y < 0.0 or (across.y == 0.0 and across.x < 0.0):
		across = -across  # 양쪽 모두 같은 쪽(y가 작은 쪽)부터 첫 십을 세움 → 마주 선 두 편이 거울처럼 같음
	var rows := ceili(c.squads.size() / float(GameConfig.SQUAD_ROW))
	for s in c.squads.size():
		var row := s / GameConfig.SQUAD_ROW
		var col := s % GameConfig.SQUAD_ROW
		var in_row := mini(GameConfig.SQUAD_ROW, c.squads.size() - row * GameConfig.SQUAD_ROW)
		var sq: BattleUnit = c.squads[s]
		sq.pos = center + across * (col - (in_row - 1) / 2.0) * GameConfig.SQUAD_GAP \
				- face * (row - (rows - 1) / 2.0) * GameConfig.SQUAD_GAP
		sq.facing = face
	c.pos = center
	c.facing = face


## 매 틱 처음: 백인단 위치(전령이 찾아갈 곳)·상태와 대열이 바라보는 방향을 십들로 맞춤
## 대열 방향 = 가장 가까운 싸우는 적 백인단 쪽 (십의 측면·후방 판정 기준. 난전에서 이리저리 도는 십 하나하나가 아니라
## 백인단 대열 전체의 앞을 기준으로 해야 이웃 십이 서로 옆을 막아 주는 모습이 됨)
static func sync_companies(battle: Battle) -> void:
	for c in battle.companies:
		var total := Vector2.ZERO
		var n := 0
		var fighting := false
		for sq: BattleUnit in c.squads:
			if sq.is_on_field():
				total += sq.pos
				n += 1
				fighting = fighting or sq.is_fighting()
		if n == 0:
			c.state = State.GONE
			continue
		c.pos = total / n
		c.state = State.ADVANCE if fighting else State.ROUT
	for c in battle.companies:
		if c.state != State.ADVANCE:
			continue
		var best := INF
		var dir := Vector2.ZERO
		for e in battle.companies:
			if e.side != c.side and e.state == State.ADVANCE:
				var d := c.pos.distance_squared_to(e.pos)
				if d < best and d > 0.0001:
					best = d
					dir = e.pos - c.pos
		if dir != Vector2.ZERO:
			c.facing = dir.normalized()
	BattleCommand.update(battle)  # 장군·천인장을 잃었으면 갈아 세움


## 십 u 의 i 번째 사람이 쓰러졌을 때: 그 십의 사기 손실 (Battle.kill_member)
static func on_killed(battle: Battle, u: BattleUnit, i: int) -> void:
	var store := battle.world.store
	var loss := GameConfig.SQUAD_LOSS_PER_DEATH
	if has_hero(store, u):
		loss *= 1.0 - GameConfig.HERO_SQUAD_CUT
	if store.might[u.members[i]] >= GameConfig.HERO_MIGHT:
		loss += GameConfig.HERO_SQUAD_DEATH  # 용사가 쓰러짐 → 그 십만 크게 흔들림
	u.morale -= loss


## 그 십에 살아 있는 용사가 있는지
static func has_hero(store: PopulationStore, u: BattleUnit) -> bool:
	for i in u.members.size():
		if u.alive[i] == 1 and store.might[u.members[i]] >= GameConfig.HERO_MIGHT:
			return true
	return false


## 형제 십들 (같은 백인단의 다른 십, 전장에 있는 것만)
static func siblings(u: BattleUnit) -> Array:
	var out: Array = []
	if u.parent == null:
		return out
	for sq: BattleUnit in u.parent.squads:
		if sq != u and sq.is_on_field():
			out.append(sq)
	return out


## 십 하나가 방금 무너짐 (패주 시작): 형제 십들이 흔들림.
## 형제 십이 아직 싸우는데 혼자 무너졌으면 표시해 둠 (전투가 끝날 때 대열을 버린 패잔병으로: scatter_broken)
static func on_rout(_battle: Battle, u: BattleUnit) -> void:
	u.broke_alone = false
	for sq in siblings(u):
		sq.morale -= GameConfig.SQUAD_FLEE_MORALE
		u.broke_alone = u.broke_alone or sq.is_fighting()


## 전투 끝 (BattlePursuit.settle_fled 앞): 혼자 무너져 달아나던 십은 대열을 버린 패잔병(fled)
## (백인단이 통째로 무너져 함께 달아난 십은 패주병: 진 쪽이면 쫓기고 나머지는 군대와 함께 돌아감)
static func scatter_broken(battle: Battle) -> void:
	for u in battle.units:
		if u.state == State.ROUT and u.broke_alone and u.alive_count > 0:
			scatter(battle, u)


## 매 틱 사기: 백인단 안의 전사 비율(모든 십), 측면·후방 피습(그 십 + 형제 십 조금)
static func update_morale(battle: Battle) -> void:
	for c in battle.companies:
		var dead := c.tick_deaths
		c.tick_deaths = 0
		if dead <= 0:
			continue
		var pct := float(dead) / maxi(c.start_count, 1) * 100.0 * GameConfig.MORALE_LOSS_PER_PCT_DEAD
		for sq: BattleUnit in c.squads:
			if sq.is_on_field():
				sq.morale -= pct * BattleTactics.morale_loss_factor(battle, sq)
	for u in battle.units:
		if not u.is_on_field() or not u.flanked_this_tick:
			continue
		var keep := BattleTactics.morale_loss_factor(battle, u)  # 통솔이 사기를 받침
		u.morale -= GameConfig.MORALE_LOSS_FLANKED * keep
		for sq in siblings(u):
			sq.morale -= GameConfig.MORALE_LOSS_FLANKED * keep * GameConfig.SQUAD_FLANK_SPREAD
	for u in battle.units:
		u.morale = clampf(u.morale, 0.0, 150.0)


## 패주하던 십이 전장 밖으로 나감: 형제 십이 아직 싸우면 대열을 버린 패잔병(fled)
## (백인단이 통째로 무너져 함께 달아났으면 살아 돌아간 병사로 둠)
static func on_leave(battle: Battle, u: BattleUnit) -> void:
	var deserted := false
	for sq in siblings(u):
		if sq.is_fighting():
			deserted = true
	if not deserted:
		return
	for i in u.members.size():
		if u.alive[i] == 1:
			_drop(u, i)
			u.fled[i] = 1
			battle.fled[u.side] += 1


## 십 하나의 살아 있는 사람을 바로 흩어 보냄 (점검 도구용). 보낸 수
static func scatter(battle: Battle, u: BattleUnit) -> int:
	var n := 0
	for i in u.members.size():
		if u.alive[i] == 1:
			_drop(u, i)
			u.fled[i] = 1
			n += 1
	battle.fled[u.side] += n
	if u.alive_count == 0:
		u.state = State.GONE
	return n


## 십 u 의 i 번째 사람을 전장에서 뺌 (백인단 쪽 표시도 같이)
static func _drop(u: BattleUnit, i: int) -> void:
	u.alive[i] = 0
	u.alive_count -= 1
	if u.parent != null:
		u.parent.alive[u.parent_idx[i]] = 0
		u.parent.alive_count -= 1


## 전투 끝: 십의 결과를 백인단에 돌려씀 (Battle.finish 맨 끝)
static func merge(battle: Battle) -> void:
	BattleCommand.release(battle)
	for c in battle.companies:
		var alive_n := 0
		var morale_sum := 0.0
		var horses := 0
		var best_state := State.GONE
		for sq: BattleUnit in c.squads:
			for j in sq.members.size():
				var i := sq.parent_idx[j]
				c.alive[i] = sq.alive[j]
				c.hp[i] = sq.hp[j]
				c.hits[i] = sq.hits[j]
				if sq.alive[j] == 1:
					alive_n += 1
					morale_sum += sq.morale
			horses += sq.horses
			if sq.is_fighting():
				best_state = State.ADVANCE
			elif sq.is_on_field() and best_state == State.GONE:
				best_state = sq.state
		c.alive_count = alive_n
		c.morale = morale_sum / alive_n if alive_n > 0 else 0.0
		c.horses = horses
		c.state = best_state
		if c.commander >= 0 and c.alive[c.commander] == 0:
			c.commander = -1
		if c.commander < 0 and alive_n > 0:
			BattleCombat.choose_successor(battle.world, c)
