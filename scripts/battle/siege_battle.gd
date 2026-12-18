class_name SiegeBattle
extends Battle
## 공성전: 수비측 도시 지도 위에서 싸웁니다. (설계서 4-A, 4-C 해자 매립)
##
## 공격측 순서 (목표 성문 하나를 정해 집중 공격)
##   1. 해자 매립: 앞쪽 백인단 SIEGE_WORK_UNITS 개가 성문 앞 해자에 토낭·목재를 부어 메움
##      매립 속도 = 부대원 실제 역부 능력 합 × MOAT_FILL_PER_LABOR (군수물자가 없으면 느려짐)
##   2. 성문 부수기: 메운 해자를 건너 성문을 침 (전열 무력 합 × GATE_DAMAGE_PER_MIGHT)
##   3. 돌입: 성문이 부서지면 모두 길을 찾아 성안으로 들어가 백병전
##   궁병 백인단은 매립하지 않고 해자 바깥에 늘어서 성벽 위 수비병을 쏨 (성가퀴 뒤라 SIEGE_WALL_COVER 배만 맞음)
##   나머지 백인단은 그동안 뒤에서 대기
## 수비측
##   - 성문이 부서지기 전: 목표 성문 안쪽에 모이고, 성문 양옆 성벽 칸에 백인단이 실제로 올라가 사격 (SiegeWallPosts)
##     (성 밖 적과 칼은 못 맞대고 공격측 궁병만 맞받아침. 그래서 오래 걸릴수록 공격측 사기가 떨어짐)
##   - 수비 병사의 GARRISON_ARCHER_SHARE 는 궁병: 성벽 위 사격에 먼저 오르고 WALL_ARCHER_MULT 배로 셈
##   - 성문이 부서진 뒤: 가장 가까운 적에게 길을 찾아 달려가 백병전
## 끝: 수비측이 모두 무너지면 함락(약탈·치안 하락), 공격측이 무너지거나 시간이 다 되면 수비 성공

var siege: SiegeMap
var target_gate := 0
var gate_tile := Vector2i.ZERO
var moat_tile := Vector2i.ZERO
var out_dir := Vector2i.ZERO
var breached := false
var moat_filled := false
## 결과: 매립한 해자 칸 수, 쓴 군수물자, 약탈한 양
var goods_used := 0.0
## 성 밖 방화(청야): 했는지, 불탄 건물 칸 수, 불이 남은 틱, 불 난 칸
var burned := false
var burned_tiles := 0
var fire_left := 0
var fire_tiles := {}
var plunder := {"gold": 0.0, "goods": 0.0, "food": 0.0}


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
		b.siege.gate_hp[gi] = GameConfig.GATE_HP * Walls.gate_hp_share(p_world.cities[defender])
	b.width = map.width
	b.height = map.height
	b._choose_gate()
	for u in a_units:
		Battle.prepare_unit(u, 0)
	var d_units := ArmyBuilder.build(p_world, defender, p_world.cities[defender].census.soldiers, 1)
	# 수비 병사 중 GARRISON_ARCHER_SHARE 는 궁병 (뒤쪽 백인단부터, 성벽 위 사격을 더 세게)
	var n_soldiers := 0
	for u in d_units:
		n_soldiers += u.alive_count
	Expedition.arm_archers(d_units, roundi(n_soldiers * GameConfig.GARRISON_ARCHER_SHARE / GameConfig.UNIT_SIZE) * GameConfig.UNIT_SIZE)
	b._deploy_attackers(a_units)
	b._deploy_defenders(d_units)
	b.compute_hq()
	return b


## 목표 성문: 바깥으로 강·막힘 없이 가장 길게 트인 성문
func _choose_gate() -> void:
	var best := -1
	for g in siege.gates.size():
		var dir := siege.gate_dirs[g]
		var moat := siege.gates[g] + dir * (GameConfig.MOAT_GAP + 1)
		var open := 0
		for k in range(1, 12):
			var p := moat + dir * k
			if siege.is_solid(p):
				break
			open += 1
		if open > best:
			best = open
			target_gate = g
	gate_tile = siege.gates[target_gate]
	out_dir = siege.gate_dirs[target_gate]
	moat_tile = gate_tile + out_dir * (GameConfig.MOAT_GAP + 1)


static func center_of(t: Vector2i) -> Vector2:
	return Vector2(t) + Vector2(0.5, 0.5)


static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


## 공격측: 목표 성문 바깥 6칸 뒤부터 성문을 바라보며 줄지어 섬 (백인단을 십으로 나눠 한 칸에 SQUADS_PER_TILE 개씩)
func _deploy_attackers(list: Array[BattleUnit]) -> void:
	var perp := Vector2i(out_dir.y, out_dir.x)
	var sqs := _split(list)
	var spots := _free_spots(moat_tile + out_dir * 4, out_dir, perp, ceili(sqs.size() / float(GameConfig.SQUADS_PER_TILE)), false)
	_place(sqs, spots, -Vector2(out_dir))


## 수비측: 목표 성문 안쪽부터 성안 빈칸에 섬
func _deploy_defenders(list: Array[BattleUnit]) -> void:
	var perp := Vector2i(out_dir.y, out_dir.x)
	var sqs := _split(list)
	var spots := _free_spots(gate_tile - out_dir, -out_dir, perp, ceili(sqs.size() / float(GameConfig.SQUADS_PER_TILE)), true)
	_place(sqs, spots, Vector2(out_dir))


## 백인단들을 십으로 나눔
func _split(list: Array[BattleUnit]) -> Array[BattleUnit]:
	companies.append_array(list)
	var sqs := BattleSquads.split(list)
	units.append_array(sqs)
	return sqs


## 십들을 칸마다 SQUADS_PER_TILE 개씩 (칸 안 네 귀퉁이) 세움
func _place(sqs: Array[BattleUnit], spots: Array[Vector2i], face: Vector2) -> void:
	for k in sqs.size():
		sqs[k].pos = center_of(spots[k / GameConfig.SQUADS_PER_TILE]) + slot_offset(k)
		sqs[k].facing = face
	for c in companies:
		if not c.squads.is_empty():
			c.pos = c.squads[0].pos


## 한 칸 안 k 번째 자리 (칸 가운데에서 조금씩 비켜 섬)
static func slot_offset(k: int) -> Vector2:
	var offs := [Vector2(-0.22, -0.22), Vector2(0.22, 0.22), Vector2(0.22, -0.22), Vector2(-0.22, 0.22)]
	return offs[k % GameConfig.SQUADS_PER_TILE % offs.size()]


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
	for u in units:
		u.flanked_this_tick = false
		_decide_state(u)
	SiegeWallPosts.assign(self)  # 성벽 위 자리 나누기 (오르내리기)
	var workers := _work_units()
	for u in units:
		_siege_move(u, workers)
	_separate()
	grid.rebuild(units)
	_siege_work(workers)
	if breached:
		SiegeWallPosts.assign(self)  # 방금 성문이 뚫렸으면 바로 성벽에서 내려옴
	_wall_shooting()
	BattleArchery.shoot(self, 0)  # 공격측 궁병이 성 밖에서 쏨 (성벽 뒤는 가려짐)
	SiegeFire.burn_damage(self)
	BattleCombat.resolve(self)
	BattleSquads.update_morale(self)
	_check_end()


## 매립·성문 공격을 맡는 공격측 백인단: 앞 번호 SIEGE_WORK_UNITS 개 + 해자 매립 명령을 받은 부대
## (진형 사수·후퇴 명령을 받은 부대는 빠짐)
func _work_units() -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	if breached:
		return out
	for u in units:
		if u.side != 0 or u.state != State.ADVANCE:
			continue
		if u.archer and u.can_shoot() and u.order != BattleOrders.Order.FILL:
			continue  # 궁병은 매립하지 않고 뒤에서 쏨 (해자 매립 명령을 받으면 가담)
		if out.size() < GameConfig.SIEGE_WORK_UNITS or (u.order == BattleOrders.Order.FILL and not moat_filled):
			out.append(u)
	return out


## 공성 수비측의 후퇴 명령은 전장 이탈이 아니라 성안 깊이 물러나 지키기
func _withdraw_retreats(u: BattleUnit) -> bool:
	return u.side == 0


func _siege_move(u: BattleUnit, workers: Array[BattleUnit]) -> void:
	if not u.is_on_field():
		return
	var speed := GameConfig.MOVE_SPEED
	if u.side == 1 and SiegeWallPosts.move(self, u, speed):
		return  # 성벽 자리로 가서 올라섬
	match u.state:
		State.ROUT, State.RETREAT:
			speed = GameConfig.ROUT_SPEED if u.state == State.ROUT else GameConfig.RETREAT_SPEED
			if u.side == 0:
				# 공격측은 성 밖 지도 끝으로 달아남 → 끝에 닿으면 전장 이탈
				var edge := tile_of(u.pos) + out_dir * 30
				edge = Vector2i(clampi(edge.x, 0, width - 1), clampi(edge.y, 0, height - 1))
				_walk(u, edge, speed)
				var t := tile_of(u.pos)
				if t.x <= 0 or t.y <= 0 or t.x >= width - 1 or t.y >= height - 1:
					if u.state == State.ROUT:
						BattleSquads.on_leave(self, u)
					u.state = State.GONE
			else:
				_walk(u, siege.map.center, speed)  # 수비측은 태수부 쪽으로 물러남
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
	# 전진(ADVANCE): 성문이 부서졌으면 가장 가까운 적에게, 아니면 공성 역할대로
	if breached:
		var e := nearest_enemy(u, true)
		if e == null:
			e = nearest_enemy(u, false)
		if e == null:
			return
		if u.pos.distance_to(e.pos) <= GameConfig.ENGAGE_RANGE:
			u.state = State.ENGAGED
			u.opponent = e
			u.facing = (e.pos - u.pos).normalized()
			return
		_walk(u, tile_of(e.pos), speed)
		return
	if u.side == 0:
		var perp := Vector2i(out_dir.y, out_dir.x)
		var k := workers.find(u)
		var spot: Vector2i
		if k >= 0:
			# 해자를 메우는 중이면 해자 바로 바깥, 메웠으면 성문 앞 (메운 해자와 성벽 사이)
			var base := moat_tile + out_dir if not moat_filled else gate_tile + out_dir
			var offs := [0, 1, -1, 2, -2, 3, -3, 4, -4]
			spot = base + perp * offs[k % offs.size()] + out_dir * (k / offs.size())
			if moat_filled and k == 2:
				spot = moat_tile
		elif u.can_shoot():
			spot = SiegeArchers.spot(self, u)  # 궁병: 해자 바깥에 늘어서 성벽 위를 쏨
		else:
			spot = tile_of(u.pos)  # 대기
		_walk(u, spot, speed)
		u.facing = -Vector2(out_dir)
	else:
		u.facing = Vector2(out_dir)  # 수비측은 성문 쪽을 바라보고 대기


## 칼을 맞댈 적: 성벽 위와 아래는 서로 닿지 않음 (SiegeWallPosts)
func reach_filter(u: BattleUnit) -> Callable:
	return func(e: BattleUnit) -> bool: return SiegeWallPosts.can_reach(u, e)


## 공성전 궁병 사거리와 성벽 뒤 가림 (규칙은 SiegeArchers)
func archer_range() -> float:
	return GameConfig.SIEGE_ARCHER_RANGE


func cover_mult(target: BattleUnit) -> float:
	return SiegeArchers.cover_mult(self, target)


## target 칸 쪽으로 길을 따라 한 틱만큼 움직임
func _walk(u: BattleUnit, target: Vector2i, speed: float) -> void:
	var from := tile_of(u.pos)
	if from == target:
		u.pos = u.pos.move_toward(center_of(target), speed)
		return
	var p := siege.path(from, target)
	if p.size() < 2:
		return
	var next := center_of(p[1])
	var d := next - u.pos
	if d.length() > 0.01 and u.state != State.ROUT:
		u.facing = d.normalized() if u.state != State.RETREAT else u.facing
	elif u.state == State.ROUT:
		u.facing = d.normalized()
	u.pos = u.pos.move_toward(next, speed)


## 밀어내기 후 막힌 칸에 들어간 부대는 제자리로
func _separate() -> void:
	var old: Array[Vector2] = []
	for u in units:
		old.append(u.pos)
	super._separate()
	for i in units.size():
		if siege.is_solid(tile_of(units[i].pos)):
			units[i].pos = old[i]
	SiegeWallPosts.snap(self)
	SiegeWallPosts.funnel_gate(self)  # 뚫린 성문은 한 줄로 지나감


## 해자 매립과 성문 부수기
func _siege_work(workers: Array[BattleUnit]) -> void:
	var store := world.store
	var today := world.today
	var city: CityData = world.cities[side_city[0]]
	for u in workers:
		if not moat_filled and u.pos.distance_to(center_of(moat_tile)) <= GameConfig.FILL_REACH:
			var labor := 0.0
			for i in u.alive_indices():
				labor += StatModifiers.effective_labor(store, u.members[i], today)
			var work := labor * GameConfig.MOAT_FILL_PER_LABOR
			var goods_need := work * GameConfig.MOAT_FILL_GOODS / GameConfig.MOAT_FILL_WORK
			if city.goods >= goods_need:
				city.goods -= goods_need
				goods_used += goods_need
			else:
				work *= GameConfig.MOAT_FILL_NO_GOODS
			if siege.add_fill(moat_tile, work):
				moat_filled = true
		elif moat_filled and u.pos.distance_to(center_of(gate_tile)) <= GameConfig.ENGAGE_RANGE + 0.5:
			var might := 0.0
			for i in u.front_indices(GameConfig.FRONT_LINE_SIZE):
				might += StatModifiers.effective_might(store, u.members[i], today)
			if siege.hit_gate(gate_tile, might * GameConfig.GATE_DAMAGE_PER_MIGHT * u.morale / 100.0):
				breached = true
				for du in units:
					if du.side == 1 and du.is_fighting() and (du.order == 0 or du.order == BattleOrders.Order.CHARGE):
						du.state = State.ADVANCE


## 성벽 위 사격: 성벽에 올라선 수비 백인단이 사거리 안의 성 밖 적을 쏨 (돌파 전까지)
func _wall_shooting() -> void:
	if breached:
		return
	var shooters := SiegeWallPosts.shooters(self)  # 성벽 위에 올라선 부대만 (궁병 먼저)
	var rng := world.rng
	for s in shooters.slice(0, GameConfig.WALL_DEFENDERS_PER_GATE):
		# 성 밖에서 싸우는 적 중 가장 가까운 것 (달아나는 적은 쏘지 않음)
		var target := grid.nearest(s.pos, 1, GameConfig.WALL_SHOOT_RANGE, func(e: BattleUnit) -> bool:
			return e.is_fighting() and not siege.is_inside(tile_of(e.pos)))
		if target == null:
			continue
		var pool := target.alive_indices()
		for si in s.front_indices(GameConfig.FRONT_LINE_SIZE):
			if target.alive_count == 0:
				break
			var di := pool[rng.randi() % pool.size()]
			if target.alive[di] == 0:
				continue
			var bow := GameConfig.WALL_ARCHER_MULT if s.archer else 1.0  # 궁병이면 더 세게
			target.hp[di] -= GameConfig.HIT_DAMAGE * GameConfig.WALL_SHOT_FACTOR * bow * Walls.shot_share(world.cities[side_city[1]]) * s.morale / 100.0 * rng.randf_range(0.5, 1.5)
			s.hits[si] += 1
			if target.hp[di] <= 0.0:
				kill_member(target, di)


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
	if winner == 0:
		# 함락: 이긴 쪽이 금·군수물자·식량 일부를 빼앗고, 함락된 도시의 치안이 떨어짐
		var loser := world.cities[side_city[1]]
		var taker := world.cities[side_city[0]]
		for key in ["gold", "goods", "food"]:
			var amount: float = loser.get(key) * GameConfig.PLUNDER_RATIO
			loser.set(key, loser.get(key) - amount)
			taker.set(key, taker.get(key) + amount)
			plunder[key] = amount
		loser.security = maxf(loser.security - GameConfig.FALL_SECURITY_LOSS, 0.0)
	Facilities.refresh(world.cities[side_city[1]])


func summary() -> String:
	var names := [world.cities[side_city[0]].name, world.cities[side_city[1]].name]
	var head := "%s 함락!" % names[1] if winner == 0 else "%s 수비 성공" % names[1]
	var stage := "성문 돌파" if breached else ("해자 매립 완료, 성문 공격 중" if moat_filled else "해자 매립 중")
	var t := "%s (%d틱, %s) | %s: 전사 %d · 포로 %d · 귀환 %d | %s: 전사 %d · 포로 %d · 귀환 %d | 매립에 군수 %d" % [
		head, tick, stage, names[0], killed[0], captured[0], escaped[0], names[1], killed[1], captured[1], escaped[1], int(goods_used)]
	if burned:
		t += " | 성 밖 방화로 건물 %d칸 불탐" % burned_tiles
	if winner == 0:
		t += " | 약탈: 금 %d, 군수 %d, 식량 %d" % [int(plunder.gold), int(plunder.goods), int(plunder.food)]
	return t
