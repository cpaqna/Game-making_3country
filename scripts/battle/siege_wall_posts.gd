class_name SiegeWallPosts
extends RefCounted
## 이 파일이 하는 일: 공성전에서 수비 백인단이 실제로 성벽 위에 올라가 싸우게 합니다.
## (2026-12-18 사용자: "성벽 위에도 군사들이 올라갈 수 있어야 해")
##
## - 성벽 자리(post): 목표 성문 양옆 성벽 칸 WALL_DEFENDERS_PER_GATE 개 (성문에 가까운 칸부터)
## - 자리 맡기: 매 틱, 싸울 수 있는 수비 백인단 중 궁병 먼저, 그다음 성문에 가까운 순으로 자리를 줌
## - 오르기: 성벽 바로 안쪽 칸(계단 자리)까지 걸어간 뒤 성벽 칸 위로 올라섬 (BattleUnit.on_wall)
## - 성벽 위 부대만 성 밖 적을 쏨 (SiegeBattle._wall_shooting). 성 밖 적과는 칼을 맞대지 않음 (nearest_enemy 에서 서로 제외)
## - 성가퀴 뒤라 성 밖 화살에 SIEGE_WALL_COVER 배만 맞음 (SiegeArchers.cover_mult)
## - 내려오기: 성문이 뚫리거나, 무너지거나(패주)·지치거나(후퇴)·물러나라는 명령을 받으면 계단 자리로 내려와 성안 싸움에 낌
## - 한 칸 통로 (2026-12-18 전투 시뮬레이션에서 찾은 문제): 뚫린 성문·메운 해자 칸 앞뒤의 부대를 통로 한가운데 줄에 세움.
##   전에는 두 부대가 동시에 한 칸 통로로 들어가려다 서로 옆으로 밀어내 성벽·해자에 막혀, 3000틱 동안 아무도 못 지나가는 일이 있었음
## 판정만 하고 그림은 화면(BattlePainter·IsoBattleLayer)이 on_wall 로 그립니다.

## 성문에서 옆으로 몇 칸째 성벽부터 자리로 쓸지 (가까운 칸부터)
const OFFSETS := [1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6]
## 계단 자리에 이만큼(칸) 가까워지면 올라섬. 옆 계단 자리 부대끼리 밀어내기(UNIT_SPACING)로 조금 밀려도 오를 수 있게 넉넉히
const CLIMB_REACH := 0.6


## 목표 성문 양옆의 성벽 자리 목록
static func posts(b: SiegeBattle) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var perp := Vector2i(b.out_dir.y, b.out_dir.x)
	var m := b.siege.map
	for k in OFFSETS:
		var p: Vector2i = b.gate_tile + perp * k
		var foot := p - b.out_dir
		if m.in_bounds(p.x, p.y) and m.get_structure(p.x, p.y) == CityMap.Structure.WALL \
				and not b.siege.is_solid(foot) and b.siege.is_inside(foot):
			out.append(p)
		if out.size() >= GameConfig.WALL_DEFENDERS_PER_GATE:
			break
	return out


## 매 틱: 자리를 다시 나눔. 자리를 잃은 부대는 성벽에서 내려옴
static func assign(b: SiegeBattle) -> void:
	var free := posts(b) if not b.breached else ([] as Array[Vector2i])
	var cands: Array[BattleUnit] = []
	for u in b.units:
		if u.side != 1:
			continue
		var keep := not b.breached and u.is_on_field() and (u.state == BattleUnit.State.ADVANCE or u.state == BattleUnit.State.HOLD) \
				and u.order != BattleOrders.Order.WITHDRAW
		if keep:
			cands.append(u)
		elif u.wall_post != BattleUnit.NO_POST:
			_step_down(b, u)
	# 이미 자리를 맡은 부대가 먼저 (자리를 자꾸 바꾸지 않게), 그다음 궁병, 그다음 성문에 가까운 순
	var gate := SiegeBattle.center_of(b.gate_tile)
	cands.sort_custom(func(x: BattleUnit, y: BattleUnit) -> bool:
		var px := x.wall_post != BattleUnit.NO_POST
		var py := y.wall_post != BattleUnit.NO_POST
		if px != py:
			return px
		if x.archer != y.archer:
			return x.archer
		return x.pos.distance_squared_to(gate) < y.pos.distance_squared_to(gate))
	for u in cands:
		if u.wall_post != BattleUnit.NO_POST and u.wall_post in free:
			free.erase(u.wall_post)
		elif not free.is_empty():
			if u.on_wall:
				_step_down(b, u)
			u.wall_post = free.pop_front()
		elif u.wall_post != BattleUnit.NO_POST:
			_step_down(b, u)


## 성벽에서 내려와 계단 자리(성벽 바로 안쪽 칸)에 섬
static func _step_down(b: SiegeBattle, u: BattleUnit) -> void:
	if u.on_wall:
		u.pos = SiegeBattle.center_of(u.wall_post - b.out_dir)
	u.on_wall = false
	u.wall_post = BattleUnit.NO_POST


## 수비 부대의 이동. 성벽 자리를 맡았으면 그리로 가서 올라서고 true (다른 움직임은 건너뜀)
static func move(b: SiegeBattle, u: BattleUnit, speed: float) -> bool:
	if u.wall_post == BattleUnit.NO_POST:
		return false
	u.opponent = null
	u.facing = Vector2(b.out_dir)
	if u.on_wall:
		u.pos = SiegeBattle.center_of(u.wall_post)
		return true
	var foot := u.wall_post - b.out_dir
	if u.pos.distance_to(SiegeBattle.center_of(foot)) <= CLIMB_REACH:
		u.on_wall = true  # 계단으로 올라섬
		u.pos = SiegeBattle.center_of(u.wall_post)
	else:
		b._walk(u, foot, speed)
	return true


## 밀어내기 뒤: 성벽 위 부대는 자기 칸 가운데로 되돌림
static func snap(b: SiegeBattle) -> void:
	for u in b.units:
		if u.on_wall:
			u.pos = SiegeBattle.center_of(u.wall_post)


## 성벽 위에서 쏘는 부대 (궁병 먼저)
static func shooters(b: SiegeBattle) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in b.units:
		if u.side == 1 and u.on_wall and u.is_fighting():
			out.append(u)
	out.sort_custom(func(x: BattleUnit, y: BattleUnit) -> bool: return x.archer and not y.archer)
	return out


## 칼을 맞댈 수 있는지: 성벽 위와 성벽 밖·안은 서로 닿지 않음 (화살은 따로)
static func can_reach(u: BattleUnit, e: BattleUnit) -> bool:
	return u.on_wall == e.on_wall


## 가장 가까운 닿을 수 있는 적 (Battle.nearest_enemy 와 같되 성벽 위·아래를 가름)
static func nearest_enemy(b: SiegeBattle, u: BattleUnit, fighting_only: bool) -> BattleUnit:
	var best: BattleUnit = null
	var best_d := INF
	for e in b.units:
		if e.side == u.side or not e.is_on_field() or not can_reach(u, e):
			continue
		if fighting_only and not (e.is_fighting() or e.state == BattleUnit.State.RETREAT):
			continue
		var d := u.pos.distance_squared_to(e.pos)
		if d < best_d:
			best_d = d
			best = e
	return best


## 한 칸짜리 통로(뚫린 성문, 메운 해자 칸) 가까이 있는 부대를 통로 가운데 줄(out_dir 방향)에 세움
## → 밀어내기가 옆(성벽·해자 쪽)이 아니라 앞뒤로 일어나 한 부대씩 줄지어 지나감
static func funnel_gate(b: SiegeBattle) -> void:
	var necks: Array[Vector2i] = []
	if b.breached:
		necks.append(b.gate_tile)
	if b.moat_filled:
		necks.append(b.moat_tile)
	var along := Vector2(b.out_dir)
	for neck in necks:
		var c := SiegeBattle.center_of(neck)
		for u in b.units:
			if not u.is_on_field() or u.on_wall or u.pos.distance_to(c) > GameConfig.GATE_FUNNEL_RADIUS:
				continue
			var lined := c + along * (u.pos - c).dot(along)
			if not b.siege.is_solid(SiegeBattle.tile_of(lined)):
				u.pos = lined
