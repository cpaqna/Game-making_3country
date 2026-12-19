class_name SiegeAssault
extends RefCounted
## 이 파일이 하는 일: 공성전 공격측 십들의 할 일 — 면(SiegeFront)마다 해자 메우기·성문 부수기·사다리 오르기·성벽 위 싸움·
## 성안으로 내려가 성문 열기. (2026-12-18 사용자: 4개 문을 다 두들기고, 사다리로 오르고, 10인단을 "보내고 죽으면 또 달라붙고")
##
## 면마다 매 틱 plan 이 할 일을 나눔. 한번 맡은 일은 그대로 두고, 죽거나 무너져 빈 자리만 뒤에서 기다리던 십(RESERVE)이 채움
##   FILL    해자가 메워지기 전: 성문 앞 해자에 토낭을 부음 (SIEGE_FILL_SQUADS 개)
##   RAM     해자가 메워진 뒤: 성문 앞에서 성문을 침 (SIEGE_RAM_SQUADS 개)
##   LADDER  성문 양옆 성벽에 사다리를 걸고 차례로 오름 (사다리 하나에 한 십씩, 밑에서 LADDER_QUEUE 개가 기다림)
##           오르는 LADDER_CLIMB_TICKS 동안은 칼을 못 쓰고, 성벽 위 사격을 LADDER_EXPOSED_MULT 배로 맞고,
##           성벽 위 수비 십마다 LADDER_PUSH_CHANCE 로 사다리가 밀려 넘어짐 (떨어진 십은 다치고 잠시 뒤 다시 오름)
##   WALL    성벽 위에 오름: 성벽 위 수비와 칼을 맞대고, 둘레에 수비가 없으면 성안으로 내려감
##   INSIDE  성안: 막아서는 수비와 싸우며 성문 안쪽으로 가 빗장을 엶 (밖에서 부수는 것의 GATE_INSIDE_MULT 배)
##   SHOOT   화살이 남은 궁병: 해자 바깥에서 성벽 위를 쏨 (SiegeArchers)
##   RESERVE 뒤에서 기다림
## 성문이 부서지거나 열리면 그 면은 돌파 (2026-12-19 사용자: 하나씩 밀려 들어가 문 안에서 둘러싸이지 않게):
##   MASS    성문 앞(메운 해자 바깥)에 모임. STORM_MIN_SQUADS 개가 모이거나 STORM_WAIT_TICKS 가 지나면 한꺼번에 돌입
##   GATEHOLD 돌입한 첫 BRIDGEHEAD_SQUADS 개 십: 성문 안쪽 양옆을 잡고 버팀 (뒤따르는 십이 들어와 펼칠 자리를 지킴)
##   NONE    나머지는 들어가서 성안의 가장 가까운 적에게

enum Task { NONE, FILL, RAM, LADDER, WALL, INSIDE, RESERVE, SHOOT, MASS, GATEHOLD }
const TASK_NAMES := ["", "해자 매립", "성문 치기", "사다리", "성벽 위", "빗장 열기", "예비", "사격", "돌입 대기", "성문 안 거점"]
const State := BattleUnit.State
const NO_POST := BattleUnit.NO_POST


## 매 틱 (움직이기 전): 면마다 할 일 나누기
static func plan(b: SiegeBattle) -> void:
	var by_front: Array = []
	for f in b.fronts:
		by_front.append([])
	for u in b.units:
		if u.side == 0 and u.is_on_field():
			by_front[u.front].append(u)
	for f in b.fronts:
		_plan_front(b, f, by_front[f.index])


static func _plan_front(b: SiegeBattle, f: SiegeFront, list: Array) -> void:
	var able: Array[BattleUnit] = []
	var shooters: Array[BattleUnit] = []
	for u: BattleUnit in list:
		if u.on_wall:
			u.task = Task.WALL
			continue
		if u.task == Task.INSIDE:
			continue  # 이미 성안: 끝까지 성문 쪽으로
		if not (u.state == State.ADVANCE or u.state == State.ENGAGED) or u.order == BattleOrders.Order.HOLD \
				or u.order == BattleOrders.Order.WITHDRAW:
			release(f, u)
			u.task = Task.NONE
			continue
		if u.can_shoot() and u.order != BattleOrders.Order.FILL:
			release(f, u)
			u.task = Task.SHOOT
			shooters.append(u)
			continue
		able.append(u)
	_number(shooters)
	if f.breached:
		_plan_storm(b, f, able)
		return
	if not f.moat_filled:
		var n := 0
		for u in able:
			if u.task == Task.FILL or u.order == BattleOrders.Order.FILL:
				u.task = Task.FILL
				n += 1
		for u in able:
			if u.task != Task.FILL:
				u.task = Task.FILL if n < GameConfig.SIEGE_FILL_SQUADS else Task.RESERVE
				n += 1 if u.task == Task.FILL else 0
		_number(able)
		return
	# 해자를 메운 뒤: 성문 치기 + 사다리. 맡은 일은 그대로, 빈자리를 채움
	var rams := 0
	var queue := {}
	for l in f.ladders:
		queue[l] = 0
	var free: Array[BattleUnit] = []
	for u in able:
		if u.task == Task.RAM and rams < GameConfig.SIEGE_RAM_SQUADS:
			rams += 1
		elif u.task == Task.LADDER and queue.has(u.ladder) and (u.climb != 0 or queue[u.ladder] <= GameConfig.LADDER_QUEUE):
			if u.climb <= 0:
				queue[u.ladder] += 1
		else:
			free.append(u)
	for u in free:
		release(f, u)
		if rams < GameConfig.SIEGE_RAM_SQUADS:
			u.task = Task.RAM
			rams += 1
			continue
		var best := NO_POST
		for l in f.ladders:
			if queue[l] <= GameConfig.LADDER_QUEUE and (best == NO_POST or queue[l] < queue[best]):
				best = l
		if best != NO_POST:
			u.task = Task.LADDER
			u.ladder = best
			queue[best] += 1
		else:
			u.task = Task.RESERVE
	_number(able)


## 뚫린 면: 성문 앞에 모였다가(MASS) 한꺼번에 돌입, 첫 십들은 성문 안쪽 거점(GATEHOLD)
static func _plan_storm(b: SiegeBattle, f: SiegeFront, able: Array[BattleUnit]) -> void:
	for u in able:
		release(f, u)
	if not f.storming:
		var rally := SiegeBattle.center_of(f.moat + f.out * 2)
		var near := 0
		for u in able:
			if u.pos.distance_to(rally) <= GameConfig.STORM_GATHER_RANGE:
				near += 1
		if near >= mini(GameConfig.STORM_MIN_SQUADS, able.size()) or b.tick - f.breach_tick >= GameConfig.STORM_WAIT_TICKS:
			f.storming = true  # 다 모였거나 오래 기다림: 돌입
	if not f.storming:
		for u in able:
			u.task = Task.MASS
		_number(able)
		return
	var holders := 0
	for u in able:  # 이미 거점을 맡은 십은 그대로
		if u.task == Task.GATEHOLD:
			holders += 1
	for u in able:
		if u.task == Task.GATEHOLD:
			continue
		if holders < GameConfig.BRIDGEHEAD_SQUADS and u.task == Task.MASS:
			u.task = Task.GATEHOLD
			holders += 1
		else:
			u.task = Task.NONE
	_number(able)


## 같은 일을 맡은 십들에게 차례 번호(task_slot)를 매김 (설 자리를 나눌 때 씀)
static func _number(list: Array[BattleUnit]) -> void:
	var count := {}
	for u in list:
		u.task_slot = count.get(u.task, 0)
		count[u.task] = u.task_slot + 1


## 사다리를 놓음 (오르던 중이면 사다리에서 내려옴)
static func release(f: SiegeFront, u: BattleUnit) -> void:
	if u.ladder != NO_POST and f.climbers.get(u.ladder) == u:
		f.climbers.erase(u.ladder)
	if u.climb > 0:
		u.climb = 0
	if not u.on_wall:
		u.ladder = NO_POST


## 공격측 십이 설 칸 (할 일별). 움직이지 않으면 Vector2i(-1, -1)
static func spot(b: SiegeBattle, f: SiegeFront, u: BattleUnit) -> Vector2i:
	var perp := f.perp()
	var offs := [0, 1, -1, 2, -2, 3, -3, 4, -4]
	var k := u.task_slot / GameConfig.SQUADS_PER_TILE
	match u.task:
		Task.FILL:
			return f.moat + f.out + perp * offs[k % offs.size()] + f.out * (k / offs.size())
		Task.RAM:
			return f.gate + f.out if k == 0 else f.moat
		Task.LADDER:
			return SiegeFront.ladder_base(f, u.ladder)
		Task.SHOOT:
			return SiegeArchers.spot(b, u)
		Task.RESERVE:
			return f.moat + f.out * (3 + k / offs.size()) + perp * offs[k % offs.size()]
		Task.MASS:  # 메운 해자 바로 바깥에 모임
			return f.moat + f.out * (1 + k / 5) + perp * offs[k % 5]
		Task.GATEHOLD:  # 성문 안쪽 양옆 (가운데 길은 비워 둠)
			var spots := [f.gate_inner() + perp, f.gate_inner() - perp, f.gate_inner() - f.out + perp * 2, f.gate_inner() - f.out - perp * 2]
			var p: Vector2i = spots[u.task_slot % spots.size()]
			return p if not b.siege.is_solid(p) else f.gate_inner() - f.out
	return NO_POST


## 매 틱 (움직인 뒤): 해자 메우기·성문 치기·사다리 오르기·성문 열기
static func work(b: SiegeBattle) -> void:
	var store := b.world.store
	var today := b.world.today
	var city: CityData = b.world.cities[b.side_city[0]]
	for f in b.fronts:
		if f.breached:
			continue
		for u in b.units:
			if u.side != 0 or u.front != f.index or not u.is_fighting():
				continue
			if u.task == Task.FILL and not f.moat_filled and u.pos.distance_to(SiegeBattle.center_of(f.moat)) <= GameConfig.FILL_REACH:
				_fill(b, f, u, city)
			elif (u.task == Task.RAM and f.moat_filled) or u.task == Task.INSIDE:
				if u.state == State.ENGAGED or u.pos.distance_to(SiegeBattle.center_of(f.gate)) > GameConfig.ENGAGE_RANGE + 0.6:
					continue
				var might := 0.0
				for i in u.front_indices(GameConfig.FRONT_LINE_SIZE):
					might += StatModifiers.effective_might(store, u.members[i], today)
				var mult := GameConfig.GATE_INSIDE_MULT if u.task == Task.INSIDE else 1.0  # 안에서 빗장을 엶
				if b.siege.hit_gate(f.gate, might * GameConfig.GATE_DAMAGE_PER_MIGHT * mult * u.morale / 100.0):
					b.on_breach(f)
					break
		if f.moat_filled and not f.breached:
			_ladders(b, f)


static func _fill(b: SiegeBattle, f: SiegeFront, u: BattleUnit, city: CityData) -> void:
	var labor := 0.0
	for i in u.alive_indices():
		labor += StatModifiers.effective_labor(b.world.store, u.members[i], b.world.today)
	var work := labor * GameConfig.MOAT_FILL_PER_LABOR
	var goods_need := work * GameConfig.MOAT_FILL_GOODS / GameConfig.MOAT_FILL_WORK
	if city.goods >= goods_need:
		city.goods -= goods_need
		b.goods_used += goods_need
	else:
		work *= GameConfig.MOAT_FILL_NO_GOODS
	if b.siege.add_fill(f.moat, work):
		f.moat_filled = true
		b.moat_filled = true


## 사다리마다: 오를 십을 정하고, 오르게 하고, 밀려 넘어지는지
static func _ladders(b: SiegeBattle, f: SiegeFront) -> void:
	for l in f.ladders:
		var base := SiegeBattle.center_of(SiegeFront.ladder_base(f, l))
		var top := SiegeBattle.center_of(l)
		var c: BattleUnit = f.climbers.get(l)
		if c != null and (not c.is_fighting() or c.alive_count == 0 or c.ladder != l or c.task != Task.LADDER):
			f.climbers.erase(l)
			c = null
		if c == null:
			for u in b.units:
				if u.side == 0 and u.front == f.index and u.task == Task.LADDER and u.ladder == l and u.climb == 0 \
						and u.is_fighting() and u.pos.distance_to(base) <= 0.7:
					c = u
					break
			if c == null:
				continue
			f.climbers[l] = c
		c.climb += 1
		c.opponent = null
		c.state = State.ADVANCE
		c.pos = base.lerp(top, clampf(float(c.climb) / GameConfig.LADDER_CLIMB_TICKS, 0.0, 1.0) * 0.6)
		c.facing = -Vector2(f.out)
		var pushers := 0
		for d: BattleUnit in b.grid.query(top, 1.3):
			if d.side == 1 and d.on_wall and d.is_fighting() and d.state != State.ENGAGED:
				pushers += 1
		pushers = mini(pushers, GameConfig.LADDER_PUSHERS_MAX)  # 사다리 끝에 붙을 수 있는 십은 몇 안 됨
		if pushers > 0 and b.world.rng.randf() < 1.0 - pow(1.0 - GameConfig.LADDER_PUSH_CHANCE, pushers):
			_fall(b, f, c, base)
		elif c.climb >= GameConfig.LADDER_CLIMB_TICKS:
			f.climbers.erase(l)
			c.climb = 0
			c.on_wall = true  # 성벽 위로 올라섬
			c.task = Task.WALL
			c.pos = top + SiegeBattle.slot_offset(c.slot)


## 사다리가 밀려 넘어짐: 떨어진 십은 죽거나 다치고, 잠시(LADDER_CLIMB_TICKS) 뒤 다시 오를 수 있음
static func _fall(b: SiegeBattle, f: SiegeFront, c: BattleUnit, base: Vector2) -> void:
	f.climbers.erase(c.ladder)
	b.ladder_falls += 1
	var rng := b.world.rng
	for i in c.members.size():
		if c.alive[i] == 0:
			continue
		if rng.randf() < GameConfig.LADDER_FALL_DEATH:
			b.kill_member(c, i)
		else:
			c.hp[i] -= GameConfig.LADDER_FALL_HP
			if c.hp[i] <= 0.0:
				b.kill_member(c, i)
	c.morale -= GameConfig.LADDER_FALL_MORALE
	c.climb = -GameConfig.LADDER_CLIMB_TICKS  # 다시 오르기까지 기다림 (그동안 줄의 다음 십이 오름)
	c.pos = base + Vector2(f.out) * 0.3


## 오르는 중인 십인지 (칼이 안 닿음)
static func climbing(u: BattleUnit) -> bool:
	return u.climb > 0


## 매 틱: 떨어진 뒤 기다리는 시간을 셈
static func tick_cooldowns(b: SiegeBattle) -> void:
	for u in b.units:
		if u.climb < 0:
			u.climb += 1
