class_name SiegeBattle
extends Battle
## 공성전: 수비측 도시 지도 위에서 싸웁니다. (설계서 4-A, 4-C 해자 매립)
##
## 2026-12-18 사용자: "공성전은 4개 문을 다 두들겨야", "사다리로 성벽을 올라야", "10인단 보내고 죽으면 또 달라 붙고"
## 공격측은 바깥이 트인 성문마다 면(SiegeFront)을 열어 백인단을 고루 나누고, 면마다 십들이 할 일을 맡아 차례로 덤빔 (SiegeAssault)
##   1. 해자 매립: 성문 앞 해자에 토낭·목재를 부어 메움 (매립 속도 = 실제 역부 능력 합 × MOAT_FILL_PER_LABOR, 군수가 없으면 느림)
##   2. 메운 해자를 건너 성문을 치고, 성문 양옆 성벽에 사다리를 걸어 한 십씩 오름 (밀려 떨어지면 줄의 다음 십이 오름)
##   3. 성벽 위에 올라선 십은 성벽 위 수비와 싸우고, 둘레가 비면 성안으로 내려가 성문 빗장을 엶
##   4. 성문이 부서지거나 열리면 그 면은 돌파: 길을 찾아 성안으로 들어가 백병전
##   궁병 십은 해자 바깥에서 성벽 위를 쏨 (성가퀴 뒤라 SIEGE_WALL_COVER 배만 맞음). 나머지는 뒤에서 기다렸다가 빈자리를 메움
## 수비측 (SiegeWallPosts): 면마다 나뉘어 성문 안쪽에 서고, 성벽 위 자리에 올라 쏘고 사다리를 밀고 올라온 적과 싸움.
##   수비 병사의 GARRISON_ARCHER_SHARE 는 궁병 (성벽 위 사격에 먼저 오르고 WALL_ARCHER_MULT 배)
##   성안으로 내려온 적이 있으면 대기 십이 달려가 막고, 성문이 뚫리면 가장 가까운 적에게 달려감
## 끝: 수비측이 모두 무너지면 함락(약탈·치안 하락), 공격측이 무너지거나 시간이 다 되면 수비 성공

const Task := SiegeAssault.Task

var siege: SiegeMap
var fronts: Array[SiegeFront] = []
## 가장 트인 면(fronts[0])의 성문·해자·바깥 방향 (방화 전령·옛 화면·점검 도구용)
var target_gate := 0
var gate_tile := Vector2i.ZERO
var moat_tile := Vector2i.ZERO
var out_dir := Vector2i.ZERO
## 어느 면이든 성문이 뚫렸는지 / 해자를 메웠는지
var breached := false
var moat_filled := false
var ladder_falls := 0  # 사다리가 밀려 넘어진 횟수
## 성 밖 방화(청야): 했는지, 불탄 건물 칸 수, 불이 남은 틱, 불 난 칸
var burned := false
var burned_tiles := 0
var fire_left := 0
var fire_tiles := {}
var plunder := {"food": 0.0}
var intruders: Array[BattleUnit] = []  # 이번 틱 성안에 들어온 공격측 십 (SiegeWallPosts.find_intruders)
var ground_clear := false  # 싸울 수비가 성벽 위에만 남았는지 (거점을 잡던 십도 계단으로 올라감)


static func create_siege(p_world: World, attacker: int, a_count: int, defender: int) -> SiegeBattle:
	var a_units := ArmyBuilder.build(p_world, attacker, a_count, 0)
	return create_siege_from_units(p_world, attacker, a_units, defender)


## 이미 편성된 공격군 백인단으로 공성전 (행군한 군대가 적 도시에 닿았을 때, Phase 4-③)
## 수비측은 그 도시에 남아 있는 병사 전원
static func create_siege_from_units(p_world: World, attacker_home: int, a_units: Array[BattleUnit], defender: int) -> SiegeBattle:
	var b := SiegeBattle.new()
	b.world = p_world
	b.side_city = [attacker_home, defender]
	var map := p_world.cities[defender].map
	b.siege = SiegeMap.new(map)
	# 낡은 성문은 빨리 부서짐 (Walls: 평시 군역 관리)
	for gi in b.siege.gate_hp:
		b.siege.gate_hp[gi] = b.siege.gate_full * Walls.gate_hp_share(p_world.cities[defender])
	b.width = map.width
	b.height = map.height
	for u in a_units:
		Battle.prepare_unit(u, 0)
	var d_units := ArmyBuilder.build(p_world, defender, p_world.cities[defender].census.soldiers, 1)
	# 수비 병사 중 GARRISON_ARCHER_SHARE 는 궁병 (뒤쪽 백인단부터, 성벽 위 사격을 더 세게)
	var n_soldiers := 0
	for u in d_units:
		n_soldiers += u.alive_count
	Expedition.arm_archers(d_units, roundi(n_soldiers * GameConfig.GARRISON_ARCHER_SHARE / GameConfig.UNIT_SIZE) * GameConfig.UNIT_SIZE)
	d_units.append_array(Militia.build(p_world, defender, Militia.count(p_world.cities[defender]), 1))  # 민병 (2026-12-23)
	var a_sq := b._split(a_units)
	var d_sq := b._split(d_units)
	b.fronts = SiegeFront.choose(b, a_sq.size())
	var main := b.fronts[0]
	b.target_gate = main.gate_index
	b.gate_tile = main.gate
	b.moat_tile = main.moat
	b.out_dir = main.out
	SiegeFront.assign(a_units, b.fronts)
	SiegeFront.assign(d_units, b.fronts)
	for f in b.fronts:
		# 공격측: 그 면 해자 바깥 4칸 뒤부터 성문을 바라보며 / 수비측: 성문 안쪽부터 성안 빈칸에
		b._deploy_side(a_sq, f, f.moat + f.out * 4, f.out, false)
		b._deploy_side(d_sq, f, f.gate - f.out, -f.out, true)
	b.compute_hq()
	return b


static func center_of(t: Vector2i) -> Vector2:
	return Vector2(t) + Vector2(0.5, 0.5)

static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


func _split(list: Array[BattleUnit]) -> Array[BattleUnit]:  # 백인단들을 군·천인대로 묶고 십으로 나눔
	BattleCommand.form(self, list)
	companies.append_array(list)
	var sqs := BattleSquads.split(world.store, list)
	units.append_array(sqs)
	return sqs


## 면 f 를 맡은 십들을 start 에서 back 방향으로 칸마다 SQUADS_PER_TILE 개씩 세움 (inside 면 성안 칸만)
func _deploy_side(all: Array[BattleUnit], f: SiegeFront, start: Vector2i, back: Vector2i, inside: bool) -> void:
	var sqs: Array[BattleUnit] = []
	for u in all:
		if u.front == f.index:
			sqs.append(u)
	var spots := _free_spots(start, back, f.perp(), ceili(sqs.size() / float(GameConfig.SQUADS_PER_TILE)), inside)
	for k in sqs.size():
		sqs[k].pos = center_of(spots[k / GameConfig.SQUADS_PER_TILE]) + slot_offset(k)
		sqs[k].facing = -Vector2(back)
	for c in companies:
		if not c.squads.is_empty():
			c.pos = c.squads[0].pos


## 한 칸 안 k 번째 자리 (칸 가운데에서 조금씩 비켜 섬)
static func slot_offset(k: int) -> Vector2:
	var offs := [Vector2(-0.22, -0.22), Vector2(0.22, 0.22), Vector2(0.22, -0.22), Vector2(-0.22, 0.22)]
	return offs[k % offs.size()]


## start 에서 back 방향으로 줄을 늘려가며 막히지 않은 칸 n개 (inside 면 성안 칸만)
func _free_spots(start: Vector2i, back: Vector2i, perp: Vector2i, n: int, inside: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var row := 0
	while out.size() < n and row < 60:
		for k in [0, 1, -1, 2, -2, 3, -3, 4, -4]:
			var p: Vector2i = start + back * row + perp * k
			if out.size() < n and not siege.is_solid(p) and siege.is_inside(p) == inside and not p in out:
				out.append(p)
		row += 1
	while out.size() < n:
		out.append(start)  # 자리가 모자라면 겹쳐 섬 (밀어내기로 퍼짐)
	return out


# ─────────────────────────────────────────────
# 한 틱
# ─────────────────────────────────────────────

func step() -> void:
	if finished:
		return
	tick += 1
	BattleSquads.sync_companies(self)
	grid.rebuild(units)
	BattleOrders.update(self)
	var order := turn_order()
	for u in order:
		u.flanked_this_tick = false
		_decide_state(u)
	SiegeAssault.tick_cooldowns(self)
	SiegeAssault.plan(self)        # 공격측 십마다 할 일 (면별)
	SiegeWallPosts.assign(self)    # 수비측 성벽 위 자리 (오르내리기)
	SiegeWallPosts.find_intruders(self)
	for u in order:
		_siege_move(u)
	SiegeWallPosts.drop_unreachable(self)
	_separate()
	grid.rebuild(units)
	SiegeAssault.work(self)        # 매립·성문·사다리·빗장
	SiegeWallPosts.drop_unreachable(self)  # 사다리를 다 오르거나 성문이 뚫려 내려온 십
	SiegeWallPosts.shoot(self)     # 성벽 위 사격
	BattleArchery.shoot(self, 0)   # 공격측 궁병이 성 밖에서 쏨 (성벽 뒤는 가려짐)
	SiegeFire.burn_damage(self)
	BattleCombat.resolve(self)
	BattleSquads.update_morale(self)
	_check_end()


## 면 f 의 성문이 뚫림 (SiegeAssault.work): 그 면 수비는 성벽에서 내려오고 모두 가장 가까운 적에게
func on_breach(f: SiegeFront) -> void:
	f.breached = true
	f.breach_tick = tick
	breached = true
	SiegeWallPosts.assign(self)
	for du in units:
		if du.side == 1 and du.is_fighting() and (du.order == 0 or du.order == BattleOrders.Order.CHARGE):
			du.state = State.ADVANCE


## 공성 수비측의 후퇴 명령은 전장 이탈이 아니라 성안 깊이 물러나 지키기
func _withdraw_retreats(u: BattleUnit) -> bool:
	return u.side == 0


func _siege_move(u: BattleUnit) -> void:
	if not u.is_on_field() or u.climb > 0:
		return  # 사다리를 오르는 중이면 SiegeAssault 가 움직임
	var speed := GameConfig.MOVE_SPEED
	var f: SiegeFront = fronts[u.front]
	if u.side == 1 and SiegeWallPosts.move(self, u, speed):
		return  # 성벽 자리로 가서 올라섬 / 성벽 위 싸움
	match u.state:
		State.ROUT, State.RETREAT:
			_leave(u, f)
			return
		State.ENGAGED:
			if u.opponent != null:
				u.facing = (u.opponent.pos - u.pos).normalized()
			return
		State.HOLD:
			if u.side == 1 and u.order == BattleOrders.Order.WITHDRAW:
				_walk(u, siege.map.center, speed)  # 성안 깊이 물러남
			_hold(u)
			return
	if u.side == 1 and u.order == BattleOrders.Order.WITHDRAW:
		u.state = State.HOLD
		return
	if u.order == BattleOrders.Order.HOLD:
		u.state = State.HOLD
		return
	if u.side == 0 and u.on_wall:
		_wall_attacker(u, speed)
		return
	# 전진: 공격측은 맡은 일대로(돌파한 면·성안이면 싸우러), 수비측은 성문 안쪽에서 대기(들어온 적은 막음)
	var e: BattleUnit = null
	if u.side == 0 and f.breached and (u.task == Task.MASS or (u.task == Task.GATEHOLD and not ground_clear)):
		e = grid.nearest(u.pos, 0, GameConfig.ENGAGE_RANGE + GameConfig.HOLD_REACH, reach_filter(u))
		if e == null:  # 막아서는 적이 없으면 모이는 자리·거점으로
			_walk(u, SiegeAssault.spot(self, f, u), speed)
			return
	elif u.side == 0 and not f.breached and u.task != Task.INSIDE and u.task != Task.NONE:
		var spot := SiegeAssault.spot(self, f, u)
		if spot != BattleUnit.NO_POST:
			_walk(u, spot, speed)
			u.facing = -Vector2(f.out)
			return
	elif u.side == 0 and u.task == Task.INSIDE and not f.breached:
		e = grid.nearest(u.pos, 0, 2.5, reach_filter(u))  # 막아서는 수비만 상대하고 성문 빗장으로
		if e == null:
			_walk(u, f.gate_inner(), speed)
			return
	elif u.side == 1 and not breached:
		e = SiegeWallPosts.intruder(self, u)
		if e == null:
			u.facing = Vector2(f.out)  # 성문 쪽을 바라보고 대기
			return
	if e == null:
		e = nearest_enemy(u, true)
		if e == null:
			e = nearest_enemy(u, false)
	if e == null:
		if u.side == 0 and breached:
			SiegeWallPosts.storm_stairs(self, u, speed)  # 성벽 위에만 남은 수비를 계단으로 올라가 침
		return
	if u.pos.distance_to(e.pos) <= GameConfig.ENGAGE_RANGE:
		u.state = State.ENGAGED
		u.opponent = e
		u.facing = (e.pos - u.pos).normalized()
		return
	_walk(u, tile_of(e.pos), speed)


## 패주·후퇴: 공격측은 성 밖 지도 끝으로(닿으면 전장 이탈), 수비측은 태수부 쪽으로
func _leave(u: BattleUnit, f: SiegeFront) -> void:
	var speed := GameConfig.ROUT_SPEED if u.state == State.ROUT else GameConfig.RETREAT_SPEED
	if u.on_wall:
		u.on_wall = false  # 성벽 위에서 무너지면 안쪽 계단으로 내려옴
		u.pos = SiegeWallPosts.foot_of(self, u.pos, u.side == 1)
	if u.side == 1:
		_walk(u, siege.map.center, speed)
		return
	var straight := u.pos + Vector2(f.out) * speed  # 성 밖으로 곧장 (막혔을 때만 길 찾기 — 매 틱 길 찾기는 느림)
	if not siege.is_solid(tile_of(straight)) and siege.map.in_bounds(tile_of(straight).x, tile_of(straight).y):
		u.pos = straight
		u.facing = Vector2(f.out)
	else:
		_walk(u, f.moat + f.out * 4, speed)  # 막혔으면(성벽 밑 땅) 메운 해자를 건너 바깥으로 먼저
	var t := tile_of(u.pos)
	if t.x <= 0 or t.y <= 0 or t.x >= width - 1 or t.y >= height - 1:
		if u.state == State.ROUT:
			BattleSquads.on_leave(self, u)
		u.state = State.GONE


## 성벽 위의 공격측 십: 둘레 성벽 위 수비와 싸우고, 없으면 성안으로 내려가 성문을 열러 감
func _wall_attacker(u: BattleUnit, speed: float) -> void:
	var e := SiegeWallPosts.wall_enemy(self, u)
	if e != null and u.pos.distance_to(e.pos) <= GameConfig.WALL_CLEAR_RANGE + GameConfig.ENGAGE_RANGE:
		u.facing = (e.pos - u.pos).normalized()
		if u.pos.distance_to(e.pos) <= GameConfig.ENGAGE_RANGE:
			u.state = State.ENGAGED
			u.opponent = e
		else:
			SiegeWallPosts.walk_on_wall(self, u, e.pos, speed)  # 성벽 칸 위로만 (모서리를 질러 성안 땅으로 가지 않게)
		return
	# 둘레가 비었음: 안쪽 계단으로 내려감
	u.on_wall = false
	u.task = Task.INSIDE
	u.pos = SiegeWallPosts.foot_of(self, u.pos, true)


## 칼을 맞댈 적: 성벽 위와 아래, 사다리를 오르는 중인 십은 서로 닿지 않음 (SiegeWallPosts)
func reach_filter(u: BattleUnit) -> Callable:
	return func(e: BattleUnit) -> bool: return SiegeWallPosts.can_reach(u, e)


## 공성전 궁병 사거리와 성벽 뒤 가림 (규칙은 SiegeArchers)
func archer_range() -> float:
	return GameConfig.SIEGE_ARCHER_RANGE


func cover_mult(target: BattleUnit) -> float:
	return SiegeArchers.cover_mult(self, target)


## target 칸 쪽으로 길을 따라 한 틱만큼 움직임. 길은 목표·지도 판이 같으면 기억해 두고 따라감 (십이 많아 매번 찾으면 느림)
func _walk(u: BattleUnit, target: Vector2i, speed: float) -> void:
	var from := tile_of(u.pos)
	if from == target:
		u.pos = u.pos.move_toward(center_of(target), speed)
		return
	var at := -1
	if u.path_goal == target and u.path_ver == siege.version:
		at = u.path_cells.find(from)
	if at < 0 or at >= u.path_cells.size() - 1:
		u.path_cells = siege.path(from, target)
		u.path_goal = target
		u.path_ver = siege.version
		at = 0
	if u.path_cells.size() < at + 2:
		return
	var next := center_of(u.path_cells[at + 1])
	var d := next - u.pos
	if d.length() > 0.01 and u.state != State.RETREAT:
		u.facing = d.normalized()
	u.pos = u.pos.move_toward(next, speed)


## 밀어내기 후 막힌 칸에 들어간 십은 제자리로 (성벽 위 십은 성벽·성문 칸 안에서만)
func _separate() -> void:
	var old: Array[Vector2] = []
	for u in units:
		old.append(u.pos)
	super._separate()
	var m := siege.map
	for i in units.size():
		var u := units[i]
		if u.pos == old[i]: continue  # 밀리지 않았으면 볼 것 없음
		var t := tile_of(u.pos)
		var ok := not siege.is_solid(t)
		if u.on_wall:
			ok = m.in_bounds(t.x, t.y) and m.get_structure(t.x, t.y) in [CityMap.Structure.WALL, CityMap.Structure.GATE]
		if not ok or u.climb > 0:
			u.pos = old[i]
	SiegeWallPosts.snap(self)
	SiegeWallPosts.funnel_gate(self)  # 뚫린 성문·메운 해자는 한 줄로 지나감


# ─────────────────────────────────────────────
# 성 밖 방화 (청야): 규칙은 SiegeFire
# ─────────────────────────────────────────────

## 성 밖 건물을 불태움 (전령 명령 "방화")
func burn_outside() -> void:
	SiegeFire.burn_outside(self)


# ─────────────────────────────────────────────
# 끝
# ─────────────────────────────────────────────

func finish() -> void:
	super.finish()
	siege.apply_to_city_map()
	if winner == 0:  # 함락: 이긴 쪽이 군주 식량 일부를 빼앗음
		var loser := world.cities[side_city[1]]
		var taker := world.cities[side_city[0]]
		for key in ["food"]:
			var amount: float = loser.get(key) * GameConfig.PLUNDER_RATIO
			loser.set(key, loser.get(key) - amount)
			taker.set(key, taker.get(key) + amount)
			plunder[key] = amount
		# 백성 집 곡식도 약탈당함 (2026-12-22: 함락 때 치안을 깎던 규칙 대신. 치안은 백성 곡식 일수로 정해짐)
		var civil_loot := loser.civil_food * GameConfig.PLUNDER_RATIO
		loser.civil_food -= civil_loot
		taker.food += civil_loot
		plunder["civil"] = civil_loot
	Facilities.refresh(world.cities[side_city[1]])


## 면마다 진행 (예: "남문 성문 40% · 사다리 2")
func fronts_text() -> String:
	var dirs := {Vector2i(0, -1): "북문", Vector2i(0, 1): "남문", Vector2i(-1, 0): "서문", Vector2i(1, 0): "동문"}
	var parts := PackedStringArray()
	for f in fronts:
		parts.append("%s %s" % [dirs.get(f.out, "성문"), f.status_text(siege)])
	return " · ".join(parts)


func summary() -> String:
	var names := [world.cities[side_city[0]].name, world.cities[side_city[1]].name]
	var head := "%s 함락!" % names[1] if winner == 0 else "%s 수비 성공" % names[1]
	var t := "%s (%d틱, %s) | %s: 전사 %d · 포로 %d · 귀환 %d | %s: 전사 %d · 포로 %d · 귀환 %d | 사다리 넘어짐 %d" % [
		head, tick, fronts_text(), names[0], killed[0], captured[0], escaped[0], names[1], killed[1], captured[1], escaped[1], ladder_falls]
	if burned:
		t += " | 성 밖 방화로 건물 %d칸 불탐" % burned_tiles
	if winner == 0:
		t += " | 약탈: 식량 %d, 백성 곡식 %d" % [int(plunder.food), int(plunder.get("civil", 0.0))]
	return t
