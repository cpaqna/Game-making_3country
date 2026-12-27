class_name SiegeWallPosts
extends RefCounted
## 이 파일이 하는 일: 공성전 수비측 십들이 성벽 위에 올라가 싸우고, 성안에서 막아서게 합니다.
## (2026-12-18 사용자: "성벽 위에도 군사들이 올라갈 수 있어야 해", 그 뒤 4면 공격·사다리·10인단)
##
## - 성벽 자리(post): 면(SiegeFront)마다 성문 양옆 성벽 칸 WALL_POSTS_PER_FRONT 개, 한 칸에 WALL_SQUADS_PER_TILE 십
## - 자리 맡기: 매 틱, 그 면을 맡은 싸울 수 있는 수비 십 중 이미 자리가 있는 십 → 궁병 → 성문에 가까운 순 (빈자리는 대기 십이 채움)
## - 오르기: 성벽 바로 안쪽 칸(계단 자리)까지 걸어간 뒤 성벽 칸 위로 올라섬 (BattleUnit.on_wall)
## - 성벽 위 싸움: 사다리로 올라온 적이 WALL_FIGHT_RANGE 안에 있으면 성벽을 따라 달려가 칼을 맞댐 (성벽 위끼리만 닿음)
##   오르는 중인 적은 칼로 못 치고 사다리를 밀어 넘어뜨림 (SiegeAssault._ladders)
## - 성벽 위 십만 성 밖 적을 쏨 (SiegeBattle._wall_shooting). 성가퀴 뒤라 성 밖 화살에 SIEGE_WALL_COVER 배만 맞음
## - 내려오기: 그 면의 성문이 뚫리거나, 무너지거나(패주)·지치거나(후퇴)·물러나라는 명령을 받으면
## - 성안 대기 십: 성문이 뚫리기 전에도 DEFENDER_REACT_RANGE 안에 성안으로 내려온 적이 있으면 달려가 막음
## - 한 칸 통로 (2026-12-18 전투 시뮬레이션에서 찾은 문제): 뚫린 성문·메운 해자 칸 앞뒤의 부대를 통로 한가운데 줄에 세움
## 판정만 하고 그림은 화면(BattlePainter·IsoBattleLayer)이 on_wall 로 그립니다.

## 계단 자리에 이만큼(칸) 가까워지면 올라섬
const CLIMB_REACH := 0.6
const NO_POST := BattleUnit.NO_POST
const State := BattleUnit.State


## 성벽 위 자리 (칸 + 칸 안 순번)의 실제 위치
static func post_pos(u: BattleUnit) -> Vector2:
	return SiegeBattle.center_of(u.wall_post) + SiegeBattle.slot_offset(u.wall_slot)


## 매 틱: 면마다 자리를 다시 나눔. 자리를 잃은 십은 성벽에서 내려옴
static func assign(b: SiegeBattle) -> void:
	for f in b.fronts:
		var free: Array = []  # [칸, 순번]
		if not f.breached:
			for p in f.posts:
				for s in GameConfig.WALL_SQUADS_PER_TILE:
					free.append([p, s])
		var cands: Array[BattleUnit] = []
		for u in b.units:
			if u.side != 1 or u.front != f.index:
				continue
			var keep := not f.breached and u.is_on_field() and (u.state == State.ADVANCE or u.state == State.HOLD or u.state == State.ENGAGED) \
					and u.order != BattleOrders.Order.WITHDRAW
			if keep:
				cands.append(u)
			elif u.wall_post != NO_POST:
				_step_down(b, f, u)
		var gate := SiegeBattle.center_of(f.gate)
		cands.sort_custom(func(x: BattleUnit, y: BattleUnit) -> bool:
			var px := x.wall_post != NO_POST
			var py := y.wall_post != NO_POST
			if px != py:
				return px
			if x.archer != y.archer:
				return x.archer
			return x.pos.distance_squared_to(gate) < y.pos.distance_squared_to(gate))
		for u in cands:
			var mine := [u.wall_post, u.wall_slot]
			if u.wall_post != NO_POST and mine in free:
				free.erase(mine)
			elif not free.is_empty() and u.state != State.ENGAGED:
				if u.on_wall:
					_step_down(b, f, u)
				var p: Array = free.pop_front()
				u.wall_post = p[0]
				u.wall_slot = p[1]
			elif u.wall_post != NO_POST:
				_step_down(b, f, u)


## 성벽에서 내려와 계단 자리(성벽 바로 안쪽 칸)에 섬
static func _step_down(b: SiegeBattle, f: SiegeFront, u: BattleUnit) -> void:
	if u.on_wall:
		u.pos = SiegeBattle.center_of(u.wall_post - f.out)
	u.on_wall = false
	u.wall_post = NO_POST


## 성벽 위 pos 에서 내려설 자리: 가장 가까운 성안(inside) 또는 성 밖 땅. 성벽을 따라 다른 면으로 달려간 십도 있어
## 맡은 면의 방향으로만 내리면 성벽 칸 속에 갇혔음 (2026-12-27 공성 시험에서 찾음)
static func foot_of(b: SiegeBattle, pos: Vector2, inside: bool) -> Vector2:
	var t := SiegeBattle.tile_of(pos)
	var best := SiegeBattle.center_of(t)
	var best_d := INF
	for dy in [0, -1, 1]:
		for dx in [0, -1, 1]:
			var p := t + Vector2i(dx, dy)
			if b.siege.is_solid(p) or b.siege.is_inside(p) != inside:
				continue
			var d := pos.distance_squared_to(SiegeBattle.center_of(p))
			if d < best_d:
				best_d = d
				best = SiegeBattle.center_of(p)
	return best


## 수비 십의 이동. 성벽 자리를 맡았으면 그리로 가서 올라서고(성벽 위 적과 싸우고) true
static func move(b: SiegeBattle, u: BattleUnit, speed: float) -> bool:
	if u.wall_post == NO_POST:
		return false
	var f: SiegeFront = b.fronts[u.front]
	if u.on_wall:
		var e := wall_enemy(b, u)
		if e == null:
			u.opponent = null
			u.state = State.ADVANCE if u.state == State.ENGAGED else u.state
			u.facing = Vector2(f.out)
			u.pos = post_pos(u)
		elif u.pos.distance_to(e.pos) <= GameConfig.ENGAGE_RANGE:
			u.state = State.ENGAGED
			u.opponent = e
			u.facing = (e.pos - u.pos).normalized()
		else:
			u.facing = (e.pos - u.pos).normalized()
			u.pos = u.pos.move_toward(e.pos, speed)  # 성벽을 따라 달려감
		return true
	u.opponent = null
	var foot := u.wall_post - f.out
	if u.pos.distance_to(SiegeBattle.center_of(foot)) <= CLIMB_REACH:
		u.on_wall = true  # 계단으로 올라섬
		u.pos = post_pos(u)
	else:
		b._walk(u, foot, speed)
	return true


## 땅에는 칼을 맞댈 적이 없고 성벽 위 수비만 남았을 때: 뚫린 성문으로 들어온 공격측 십이 안쪽 계단으로 올라가 침
## (2026-12-27 공성 시험에서 찾은 문제: 남은 수비가 안 뚫린 면의 성벽 위에만 있으면 서로 닿지 않아 무승부가 났음)
static func storm_stairs(b: SiegeBattle, u: BattleUnit, speed: float) -> void:
	var e := b.find_enemy(u, func(x: BattleUnit) -> bool: return x.on_wall and x.is_fighting() and x.wall_post != NO_POST)
	if e == null:
		return
	var foot := e.wall_post - b.fronts[e.front].out
	if u.pos.distance_to(SiegeBattle.center_of(foot)) > CLIMB_REACH:
		b._walk(u, foot, speed)
		return
	u.on_wall = true  # 계단으로 올라섬 (다음 틱부터 _wall_attacker 가 싸움)
	u.pos = SiegeBattle.center_of(e.wall_post)


## 성벽 위에서 WALL_FIGHT_RANGE 안의 적 십 (성벽 위에 올라선 것만)
static func wall_enemy(b: Battle, u: BattleUnit) -> BattleUnit:
	return b.grid.nearest(u.pos, u.side, GameConfig.WALL_FIGHT_RANGE, func(e: BattleUnit) -> bool: return e.on_wall)


## 밀어내기 뒤: 성벽 위 싸움이 없는 수비 십은 자기 자리로 되돌림
static func snap(b: SiegeBattle) -> void:
	for u in b.units:
		if u.on_wall and u.side == 1 and u.wall_post != NO_POST and u.state != State.ENGAGED:
			u.pos = post_pos(u)


## 성벽 위에서 쏘는 십 (궁병 먼저)
static func shooters(b: SiegeBattle) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in b.units:
		if u.side == 1 and u.on_wall and u.is_fighting() and u.state != State.ENGAGED:
			out.append(u)
	return out


## 칼을 맞댈 수 있는지: 성벽 위와 아래는 닿지 않고, 사다리를 오르는 중인 십도 칼이 안 닿음
static func can_reach(u: BattleUnit, e: BattleUnit) -> bool:
	return u.on_wall == e.on_wall and u.climb <= 0 and e.climb <= 0


## 상대가 성벽에서 내려가거나 올라가 칼이 안 닿게 되면 맞붙음을 풂
static func drop_unreachable(b: SiegeBattle) -> void:
	for u in b.units:
		if u.state == State.ENGAGED and u.opponent != null and not can_reach(u, u.opponent):
			u.state = State.ADVANCE
			u.opponent = null


## 성문이 뚫리기 전 성안 대기 수비 십이 막으러 갈, 성안에 들어온 적 (없으면 null)
static func intruder(b: SiegeBattle, u: BattleUnit) -> BattleUnit:
	var best: BattleUnit = null
	var best_d := GameConfig.DEFENDER_REACT_RANGE * GameConfig.DEFENDER_REACT_RANGE
	for e in b.intruders:  # 성안의 공격측은 몇 안 되니 그 명단만 훑음 (칸 묶음 찾기보다 훨씬 빠름)
		var d := u.pos.distance_squared_to(e.pos)
		if d <= best_d:
			best_d = d
			best = e
	return best


## 이번 틱 성안에 들어온 공격측 십 (성벽 위·사다리 위 제외) → b.intruders
static func find_intruders(b: SiegeBattle) -> void:
	b.intruders.clear()
	b.ground_clear = true
	for e in b.units:
		if e.side == 1 and e.is_fighting() and not e.on_wall:
			b.ground_clear = false
		if e.side == 0 and not e.on_wall and e.climb <= 0 and e.is_on_field() and b.siege.is_inside(SiegeBattle.tile_of(e.pos)):
			b.intruders.append(e)


## 한 칸짜리 통로(뚫린 성문, 메운 해자 칸) 가까이 있는 십을 통로 가운데 줄(그 면의 바깥 방향)에 세움
## → 밀어내기가 옆(성벽·해자 쪽)이 아니라 앞뒤로 일어나 줄지어 지나감
static func funnel_gate(b: SiegeBattle) -> void:
	for f in b.fronts:
		var necks: Array[Vector2i] = []
		if f.breached:
			necks.append(f.gate)
		if f.moat_filled:
			necks.append(f.moat)
		var along := Vector2(f.out)
		for neck in necks:
			var c := SiegeBattle.center_of(neck)
			for u: BattleUnit in b.grid.query(c, GameConfig.GATE_FUNNEL_RADIUS):
				if not u.is_on_field() or u.on_wall or u.climb > 0 or u.pos.distance_to(c) > GameConfig.GATE_FUNNEL_RADIUS:
					continue
				if absf((u.pos - c).dot(Vector2(f.perp()))) > 0.9:
					continue  # 옆으로 비켜 선 십(성벽 밑 땅의 사다리 줄)은 그대로
				if (u.pos - c).dot(along) < -GameConfig.FUNNEL_INSIDE:
					continue  # 통로를 빠져나온 십(성안 쪽)은 묶지 않음 → 바로 좌우로 펼침
				if neck == f.moat and u.task == SiegeAssault.Task.LADDER and (u.pos - c).dot(along) < -0.4:
					continue  # 해자를 건너 성벽 밑에 닿은 사다리 십은 옆으로 걸어가야 함
				var lined := c + along * (u.pos - c).dot(along)
				if not b.siege.is_solid(SiegeBattle.tile_of(lined)):
					u.pos = lined


## 성벽 위 사격: 성벽에 올라선 수비 십이 사거리 안의 성 밖 적(사다리에 매달린 적은 더 아프게)을 쏨
static func shoot(b: SiegeBattle) -> void:
	var rng := b.world.rng
	for s in shooters(b):
		var f: SiegeFront = b.fronts[s.front]
		if f.breached:
			continue
		# 성 밖에서 싸우는 적 중 가장 가까운 것 (달아나는 적·성벽 위에 올라온 적은 쏘지 않음)
		var target := b.grid.nearest(s.pos, 1, GameConfig.WALL_SHOOT_RANGE, func(e: BattleUnit) -> bool:
			return e.is_fighting() and not e.on_wall and not b.siege.is_inside(SiegeBattle.tile_of(e.pos)))
		if target == null:
			continue
		var pool := target.alive_indices()
		var exposed := GameConfig.LADDER_EXPOSED_MULT if target.climb > 0 else 1.0
		var bow := GameConfig.WALL_ARCHER_MULT if s.archer else 1.0  # 궁병이면 더 세게
		for si in s.alive_indices():
			if target.alive_count == 0:
				break
			if rng.randf() >= GameConfig.WALL_SHOT_PER_MAN:
				continue  # 한 틱에 쏘는 사람은 몇 안 됨 (활을 당기고 겨누는 시간)
			var di := pool[rng.randi() % pool.size()]
			if target.alive[di] == 0:
				continue
			target.hp[di] -= GameConfig.HIT_DAMAGE * GameConfig.WALL_SHOT_FACTOR * bow * exposed * Walls.shot_share(b.world.cities[b.side_city[1]]) * s.morale / 100.0 * rng.randf_range(0.5, 1.5)
			s.hits[si] += 1
			if target.hp[di] <= 0.0:
				b.kill_member(target, di)


## 성벽 위의 십을 target 쪽으로 speed 만큼 옮기되, 다음 자리가 성벽·성문 칸일 때만 (2026-12-23: 성벽 위 공격측 십이
## 모서리를 대각선으로 질러 성안 땅 위에 "성벽 위" 표시인 채로 서 있던 문제. 민병이 더해져 성벽 싸움이 길어지며 드러남)
static func walk_on_wall(b: SiegeBattle, u: BattleUnit, target: Vector2, speed: float) -> void:
	var next := u.pos.move_toward(target, speed)
	var t := SiegeBattle.tile_of(next)
	var st := b.siege.map.get_structure(t.x, t.y)
	if st == CityMap.Structure.WALL or st == CityMap.Structure.GATE:
		u.pos = next
