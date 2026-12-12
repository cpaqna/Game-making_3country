class_name SiegeBattle
extends Battle
## 공성전: 수비측 도시 지도 위에서 싸웁니다. (설계서 4-A, 4-C 해자 매립)
##
## 공격측 순서 (목표 성문 하나를 정해 집중 공격)
##   1. 해자 매립: 앞쪽 백인단 SIEGE_WORK_UNITS 개가 성문 앞 해자에 토낭·목재를 부어 메움
##      매립 속도 = 부대원 실제 역부 능력 합 × MOAT_FILL_PER_LABOR (군수물자가 없으면 느려짐)
##   2. 성문 부수기: 메운 해자를 건너 성문을 침 (전열 무력 합 × GATE_DAMAGE_PER_MIGHT)
##   3. 돌입: 성문이 부서지면 모두 길을 찾아 성안으로 들어가 백병전
##   나머지 백인단은 그동안 뒤에서 대기
## 수비측
##   - 성문이 부서지기 전: 목표 성문 안쪽에 모여, 가까운 SIEGE 사수 부대가 성벽 위에서 사격
##     (공격측은 맞받아칠 수 없음. 그래서 오래 걸릴수록 공격측 사기가 떨어짐)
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
	var b := SiegeBattle.new()
	b.world = p_world
	b.side_city = [attacker, defender]
	var map := p_world.cities[defender].map
	b.siege = SiegeMap.new(map)
	b.width = map.width
	b.height = map.height
	b._choose_gate()
	var a_units := ArmyBuilder.build(p_world, attacker, a_count, 0)
	var d_units := ArmyBuilder.build(p_world, defender, p_world.cities[defender].census.soldiers, 1)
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


## 공격측: 목표 성문 바깥 6칸 뒤부터 성문을 바라보며 줄지어 섬
func _deploy_attackers(list: Array[BattleUnit]) -> void:
	var perp := Vector2i(out_dir.y, out_dir.x)
	var spots := _free_spots(moat_tile + out_dir * 4, out_dir, perp, list.size(), false)
	for i in list.size():
		list[i].pos = center_of(spots[i])
		list[i].facing = -Vector2(out_dir)
		units.append(list[i])


## 수비측: 목표 성문 안쪽부터 성안 빈칸에 섬
func _deploy_defenders(list: Array[BattleUnit]) -> void:
	var perp := Vector2i(out_dir.y, out_dir.x)
	var spots := _free_spots(gate_tile - out_dir, -out_dir, perp, list.size(), true)
	for i in list.size():
		list[i].pos = center_of(spots[i])
		list[i].facing = Vector2(out_dir)
		units.append(list[i])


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
	BattleOrders.update(self)
	for u in units:
		u.flanked_this_tick = false
		_decide_state(u)
	var workers := _work_units()
	for u in units:
		_siege_move(u, workers)
	_separate()
	var before := _alive_counts()
	_siege_work(workers)
	_wall_shooting()
	_burn_damage()
	BattleCombat.resolve(self)
	_update_morale(before)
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
		else:
			spot = tile_of(u.pos)  # 대기
		_walk(u, spot, speed)
		u.facing = -Vector2(out_dir)
	else:
		u.facing = Vector2(out_dir)  # 수비측은 성문 쪽을 바라보고 대기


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


## 성벽 위 사격: 성문에 가까운 수비 백인단이 사거리 안의 성 밖 적을 쏨 (돌파 전까지)
func _wall_shooting() -> void:
	if breached:
		return
	var shooters: Array[BattleUnit] = []
	for u in units:
		if u.side == 1 and u.is_fighting() and u.pos.distance_to(center_of(gate_tile)) <= 3.5:
			shooters.append(u)
	shooters.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
		return a.pos.distance_squared_to(center_of(gate_tile)) < b.pos.distance_squared_to(center_of(gate_tile)))
	var rng := world.rng
	for s in shooters.slice(0, GameConfig.WALL_DEFENDERS_PER_GATE):
		var target: BattleUnit = null
		var best := GameConfig.WALL_SHOOT_RANGE
		for e in units:
			if e.side == 0 and e.is_fighting() and not siege.is_inside(tile_of(e.pos)):  # 달아나는 적은 쏘지 않음
				var d: float = s.pos.distance_to(e.pos)
				if d <= best:
					best = d
					target = e
		if target == null:
			continue
		var pool := target.alive_indices()
		for si in s.front_indices(GameConfig.FRONT_LINE_SIZE):
			if target.alive_count == 0:
				break
			var di := pool[rng.randi() % pool.size()]
			if target.alive[di] == 0:
				continue
			target.hp[di] -= GameConfig.HIT_DAMAGE * GameConfig.WALL_SHOT_FACTOR * s.morale / 100.0 * rng.randf_range(0.5, 1.5) \
					* (1.0 - GameConfig.ARMOR_DAMAGE_CUT[target.armor[di]])
			s.hits[si] += 1
			if target.hp[di] <= 0.0:
				kill_member(target, di)


# ─────────────────────────────────────────────
# 성 밖 방화 (청야)
# ─────────────────────────────────────────────

const BURNABLE := [CityMap.Structure.MARKET, CityMap.Structure.FARMLAND, CityMap.Structure.DOCK,
		CityMap.Structure.MANOR, CityMap.Structure.HOUSING, CityMap.Structure.WORKSHOP,
		CityMap.Structure.BARRACKS, CityMap.Structure.GRANARY, CityMap.Structure.SCHOOL]


## 성 밖 건물을 불태움. 건물은 도시 지도에서 영구히 사라지고, 불길이 FIRE_TICKS 동안 근처 적을 태움
func burn_outside() -> void:
	if burned:
		return
	burned = true
	var m := siege.map
	var r := m.wall_radius + GameConfig.MOAT_GAP + 1 + GameConfig.BURN_RADIUS_EXTRA
	for y in m.height:
		for x in m.width:
			if maxi(absi(x - m.center.x), absi(y - m.center.y)) > r or m.is_inside_wall(x, y):
				continue
			var i := m.index(x, y)
			if m.structure[i] in BURNABLE:
				m.structure[i] = CityMap.Structure.NONE
				fire_tiles[i] = true
				burned_tiles += 1
	fire_left = GameConfig.FIRE_TICKS
	Facilities.refresh(world.cities[side_city[1]])


## 불 난 칸이나 그 옆에 있는 공격측 부대는 불길에 휩싸임
func _burn_damage() -> void:
	if fire_left <= 0:
		return
	fire_left -= 1
	var m := siege.map
	for u in units:
		if u.side != 0 or not u.is_on_field():
			continue
		var t := tile_of(u.pos)
		var hot := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q := t + Vector2i(dx, dy)
				if m.in_bounds(q.x, q.y) and fire_tiles.has(m.index(q.x, q.y)):
					hot = true
		if not hot:
			continue
		u.morale = maxf(u.morale - GameConfig.FIRE_MORALE_LOSS, 0.0)
		for i in u.alive_indices():
			u.hp[i] -= GameConfig.FIRE_DAMAGE * world.rng.randf_range(0.5, 1.5)
			if u.hp[i] <= 0.0:
				kill_member(u, i)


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
