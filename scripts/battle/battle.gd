class_name Battle
extends RefCounted
## 전투 하나를 처음부터 끝까지 진행합니다. (설계서 4-B, 4-D 단일 전투 엔진)
##
## 화면이 있든 없든 똑같이 step() 을 한 틱씩 부르기만 하면 됩니다. (관찰자 효과 없음, 화면은 units 를 읽기만)
## 전장의 부대(units)는 십(10명)이고, 백인단(companies)은 지휘관·전령·사기 연대를 묶는 지휘 단위 (BattleSquads)
## 한 틱의 순서:
##   1. 전령 명령, 부대마다 상태 판단 (패주·질서 후퇴 여부)
##   2. 이동: 전진 부대는 노릴 적에게(BattleTactics), 후퇴·패주 부대는 자기 진영 쪽으로
##   3. 화살(BattleArchery), 교전: 붙어 있는 적끼리 서로 침 (BattleCombat)
##   4. 사기 갱신 (십마다, 백인단 연대: BattleSquads.update_morale)
##   5. 끝났는지 확인: 한쪽에 싸울 수 있는 부대가 없으면 끝
## 끝나면 finish() 가 체력·사기·경험치를 사람 데이터에 돌려쓰고, 패주병을 생포 처리합니다.

const State := BattleUnit.State

var world: World
var units: Array[BattleUnit] = []      # 전장의 십
var companies: Array[BattleUnit] = []  # 십을 거느린 백인단
var grid := BattleGrid.new()           # 가까운 부대 찾기 (매 틱 다시 담음)
## 양쪽 도시 번호 [공격측, 방어측]
var side_city := [0, 0]
var tick := 0
var finished := false
## 이긴 쪽 (0, 1), 무승부 -1
var winner := -1
## 결과 집계: 전사, 붙잡힌 수, 살아서 돌아간 수, 십이 무너져 먼저 달아난 수(BattleSquads), 기병과 함께 죽은 말 수
var killed := [0, 0]
var captured := [0, 0]
var escaped := [0, 0]
var fled := [0, 0]
var weather := Weather.Kind.CLEAR  # 그 자리 날씨 (WarSystem.battle_tick 이 매 틱 넣음): 활·이동·기병 돌격
var regrouped := [0, 0]       # 달아났다가 전투 뒤 다시 대열로 (BattlePursuit)
var pursuit_killed := [0, 0]  # killed 중 추격에 베인 수
var bandits := [0, 0]         # fled 중 도적이 된 수 / 유민이 된 수 (Bandits)
var refugees := [0, 0]
var horses_lost := [0, 0]
## 길 위의 전령들 (BattleOrders.Messenger), 양쪽 본진 위치
var messengers: Array = []
var hq: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var width := GameConfig.FIELD_WIDTH
var height := GameConfig.FIELD_HEIGHT
## 들판 전투 자리의 상세 지형 (전국 지도에서 마주친 야전만. 없으면 온통 평지, 공성전은 도시 지도를 씀)
var field_map: FieldMap = null


## 야전을 준비합니다. attacker 도시의 병사 a_count 명 vs defender 도시의 병사 d_count 명
static func create_field(p_world: World, attacker: int, a_count: int, defender: int, d_count: int) -> Battle:
	var b := Battle.new()
	b.world = p_world
	b.side_city = [attacker, defender]
	var a_units := ArmyBuilder.build(p_world, attacker, a_count, 0)
	var d_units := ArmyBuilder.build(p_world, defender, d_count, 1)
	b._deploy(a_units, 8.0, Vector2.RIGHT)
	b._deploy(d_units, b.width - 8.0, Vector2.LEFT)
	b.compute_hq()
	return b


## 이미 편성된 백인단끼리 야전 (전국 지도 위에서 행군 중인 군대가 마주쳤을 때, Phase 4-③)
## side_cities = [0쪽 고향 도시, 1쪽 고향 도시] (포로가 끌려갈 곳·이름표용)
static func create_from_units(p_world: World, side_cities: Array, a_units: Array[BattleUnit], d_units: Array[BattleUnit]) -> Battle:
	var b := Battle.new()
	b.world = p_world
	b.side_city = side_cities.duplicate()
	for u in a_units:
		prepare_unit(u, 0)
	for u in d_units:
		prepare_unit(u, 1)
	b._deploy(a_units, 8.0, Vector2.RIGHT)
	b._deploy(d_units, b.width - 8.0, Vector2.LEFT)
	b.compute_hq()
	return b


## 행군하던 부대를 새 전투에 세우기 전에: 편(side), 상태·명령·적·이번 전투 타격 수를 처음으로
static func prepare_unit(u: BattleUnit, side: int) -> void:
	u.side = side
	u.state = State.ADVANCE if u.alive_count > 0 else State.GONE
	u.opponent = null
	u.order = 0
	u.pending_order = 0
	u.order_wait = 0
	u.formation = BattleFormation.Kind.LINE
	u.flanked_this_tick = false
	u.engaged_ticks = 0
	u.hits.resize(u.members.size())
	u.hits.fill(0)
	# 궁병은 전투마다 화살을 새로 채움 (화살값은 출정 비용 ARCHER_FOOD_EXTRA 에 들어 있음)
	u.volleys = GameConfig.ARCHER_VOLLEYS if u.archer else 0
	u.reload = 0
	u.shot_target = null


## 본진 = 처음 진을 친 부대들의 가운데 (전령이 여기서 출발)
func compute_hq() -> void:
	BattleSquads.sync_companies(self)
	for side in 2:
		var total := Vector2.ZERO
		var n := 0
		for u in units:
			if u.side == side:
				total += u.pos
				n += 1
		hq[side] = total / maxi(n, 1)


## 백인단들을 x 위치에 세로 줄로 세움 (한 줄 최대 10부대, 2칸 간격, 줄 사이 2칸). 백인단마다 십으로 나눠 그 자리에 섬
## 창병·기병이 앞줄, 궁병은 그 뒤 줄에 섬
func _deploy(all: Array[BattleUnit], x: float, face: Vector2) -> void:
	var melee: Array[BattleUnit] = []
	var archers: Array[BattleUnit] = []
	for u in all:
		if u.archer:
			archers.append(u)
		else:
			melee.append(u)
	# 앞줄은 궁병 줄만큼 넓게 벌려 섬 (2026-12-18 십 단위: 좁은 앞줄은 넓은 적 대열에 양옆을 감싸임)
	var width := mini(maxi(melee.size(), archers.size()), 10)
	var lines := _deploy_lines(melee, x, face, 0, width)
	_deploy_lines(archers, x, face, lines, width)


## list 를 first_line 번째 줄부터 세움 (한 줄 width 자리 너비에 고루). 쓴 줄 수를 돌려줌
func _deploy_lines(list: Array[BattleUnit], x: float, face: Vector2, first_line: int, width: int) -> int:
	var per_line := 10
	for i in list.size():
		var line := i / per_line
		var slot := i % per_line
		var in_line := mini(per_line, list.size() - line * per_line)
		var gap := 2.0 * maxf(float(width) / in_line, 1.0) if in_line > 1 else 2.0
		var y := height / 2.0 + (slot - (in_line - 1) / 2.0) * minf(gap, 3.0)
		companies.append(list[i])
		var sqs := BattleSquads.split([list[i]] as Array[BattleUnit])
		BattleSquads.place(list[i], Vector2(x - face.x * (first_line + line) * 2.0, y), face)
		for sq in sqs:  # 조금씩 흐트러지게 (두 편이 완전히 거울처럼 서면 거리 같음 판정이 목록 순서로 갈려 한쪽이 유리)
			sq.pos += Vector2(world.rng.randf_range(-0.05, 0.05), world.rng.randf_range(-0.05, 0.05))
		units.append_array(sqs)
	return ceili(list.size() / float(per_line))


# ─────────────────────────────────────────────
# 한 틱
# ─────────────────────────────────────────────

func step() -> void:
	if finished:
		return
	tick += 1
	BattleSquads.sync_companies(self)  # 전령이 찾아갈 백인단 위치
	grid.rebuild(units)
	BattleOrders.update(self)
	var order := turn_order()
	for u in order:
		u.flanked_this_tick = false
		_decide_state(u)
	for u in order:
		_move(u)
	_separate()
	grid.rebuild(units)
	BattleArchery.shoot(self)  # 궁병의 화살 (들판 전투만. SiegeBattle.step 은 부르지 않음)
	BattleCombat.resolve(self)
	for u in units:  # 기병 돌격 시간과 달려온 거리 (BattleUnit.is_charging)
		u.runup = 0 if u.state == State.ENGAGED else (u.runup + 1 if u.state == State.ADVANCE else 0)
		u.engaged_ticks = u.engaged_ticks + 1 if u.state == State.ENGAGED else 0
	BattleSquads.update_morale(self)
	_check_end()


func turn_order() -> Array[BattleUnit]:  # 판단·움직이는 순서 (BattleSpace)
	return BattleSpace.turn_order(self)


func run_to_end() -> void:
	while not finished:
		step()


## 패주·후퇴 판단 (설계서 4-B-4, 4-B-5)
func _decide_state(u: BattleUnit) -> void:
	if not u.is_on_field():
		return
	if u.alive_count == 0:
		u.state = State.GONE
		return
	if u.morale <= GameConfig.ROUT_MORALE:
		if u.state != State.ROUT:
			u.state = State.ROUT
			BattleSquads.on_rout(self, u)  # 형제 십이 흔들림
		u.opponent = null
		return
	if u.is_fighting() and u.order == BattleOrders.Order.WITHDRAW and _withdraw_retreats(u):
		u.state = State.RETREAT
		u.opponent = null
		return
	# 전군 돌격 명령을 받은 부대는 체력이 낮아도 물러나지 않음
	if u.is_fighting() and u.order != BattleOrders.Order.CHARGE and u.average_hp() <= GameConfig.RETREAT_STAMINA:
		u.state = State.RETREAT
		u.opponent = null
		return
	if u.state == State.ENGAGED and (u.opponent == null or not u.opponent.is_on_field() \
			or u.pos.distance_to(u.opponent.pos) > GameConfig.ENGAGE_RANGE):
		u.opponent = null
		u.state = State.HOLD if u.order == BattleOrders.Order.HOLD else State.ADVANCE


## 후퇴 명령이 "전장 이탈"인지 (공성 수비측은 성안에서 물러나 지키므로 false)
func _withdraw_retreats(_u: BattleUnit) -> bool:
	return true


func _move(u: BattleUnit) -> void:
	if u.state == State.ADVANCE and u.order == BattleOrders.Order.HOLD:
		u.state = State.HOLD
	match u.state:
		State.HOLD:
			_hold(u)
		State.ADVANCE:
			var target := u.aim
			if target == null or not target.is_on_field() or (tick + u.slot) % GameConfig.RETARGET_TICKS == 0:
				target = BattleTactics.pick_target(self, u)  # 통솔이 높을수록 상대를 골라 침
				if target == null:
					target = nearest_enemy(u, false)  # 싸우는 적이 없으면 달아나는 적을 추격
				u.aim = target  # 몇 틱마다만 다시 고름 (십이 많아 매 틱 고르면 느림)
			if target == null:
				return
			# 적 대열을 뚫고 지나갈 수 없음: 노리던 적이 아니어도 칼이 닿는 적이 있으면 그 적과 맞붙음
			var block := grid.nearest(u.pos, u.side, GameConfig.ENGAGE_RANGE, reach_filter(u))
			if block != null:
				target = block
			var d := target.pos - u.pos
			u.facing = d.normalized()
			if d.length() <= GameConfig.ENGAGE_RANGE:
				u.state = State.ENGAGED
				u.opponent = target
				u.charge_ok = u.runup >= GameConfig.CAVALRY_CHARGE_RUNUP  # 충분히 달려와야 돌격
			elif _keeps_range(u, target):
				pass  # 궁병: 사거리 안이면 멈춰 서서 쏨 (BattleArchery)
			else:
				FieldWalk.go(self, u, target.pos, minf(GameConfig.MOVE_SPEED * _speed_mult(u), d.length() - GameConfig.ENGAGE_RANGE * 0.9))
		State.ENGAGED:
			if u.opponent != null:
				u.facing = (u.opponent.pos - u.pos).normalized()
		State.RETREAT:
			# 적을 바라본 채 자기 진영 쪽으로 천천히
			var home := _home_dir(u)
			var enemy := nearest_enemy(u, true)
			if enemy != null:
				u.facing = (enemy.pos - u.pos).normalized()
			FieldWalk.go(self, u, u.pos + home * width, GameConfig.RETREAT_SPEED * _speed_mult(u))
		State.ROUT:
			var home2 := _home_dir(u)
			u.facing = home2  # 등을 보이고 달아남
			FieldWalk.go(self, u, u.pos + home2 * width, GameConfig.ROUT_SPEED * _speed_mult(u))
	if u.state == State.RETREAT or u.state == State.ROUT:
		if u.pos.x < 0.0 or u.pos.x > width:
			if u.state == State.ROUT:
				BattleSquads.on_leave(self, u)  # 형제 십이 아직 싸우면 대열을 버린 패잔병
			u.state = State.GONE  # 전장을 벗어남 (살아서 돌아감)


## 들판 이동 배율: 진형(방진 느림·봉시진 조금 빠름) × 기병(빠름) × 상세 지형(FieldMap.speed_mult, 기병은 평지·길에서만 빠름)
func _speed_mult(u: BattleUnit) -> float:
	var f := BattleFormation.speed_mult(u)
	f *= Weather.speed_mult(weather)  # 비·눈에 땅이 질척함
	if field_map != null:
		return field_map.speed_mult(u.pos, u.cavalry) * f
	return f * (GameConfig.CAVALRY_SPEED_MULT if u.cavalry else 1.0)


## 궁병 사거리와 화살에 맞는 배율 (들판. SiegeBattle 은 사거리가 길고 성벽 뒤 수비병을 가림)
func archer_range() -> float:
	return GameConfig.ARCHER_RANGE
func shot_range(u: BattleUnit, e: BattleUnit) -> float:  # 높은 데서 쏘면 더 멀리 (FieldMap.shot_bonus)
	return archer_range() + (field_map.shot_bonus(u.pos, e.pos) if field_map != null else 0.0)
func cover_mult(_target: BattleUnit) -> float:
	return 1.0


## 화살이 남은 궁병은 적이 사거리(조금 안쪽) 안에 들어오면 더 다가가지 않음. 전군 돌격 명령을 받으면 그대로 달려듦
func _keeps_range(u: BattleUnit, e: BattleUnit) -> bool:
	return u.can_shoot() and u.order != BattleOrders.Order.CHARGE and u.pos.distance_to(e.pos) <= shot_range(u, e) * 0.9


## 진형 사수: 움직이지 않고, 교전 거리 안의 적이 있으면 그쪽을 바라보고 맞섬
func _hold(u: BattleUnit) -> void:
	var e := grid.nearest(u.pos, u.side, GameConfig.ENGAGE_RANGE, reach_filter(u))
	if e != null:
		u.opponent = e
		u.facing = (e.pos - u.pos).normalized()


## 자기 진영 방향 (공격측은 왼쪽, 방어측은 오른쪽)
func _home_dir(u: BattleUnit) -> Vector2:
	return Vector2.LEFT if u.side == 0 else Vector2.RIGHT


## 가장 가까운 적 부대. fighting_only 면 싸우는 부대만
func nearest_enemy(u: BattleUnit, fighting_only: bool) -> BattleUnit:
	var reach := reach_filter(u)
	if not fighting_only:
		return find_enemy(u, reach)
	return find_enemy(u, func(e: BattleUnit) -> bool:
		return (e.is_fighting() or e.state == State.RETREAT) and (not reach.is_valid() or reach.call(e)))


## 칼이 닿을 수 있는 적만 고르는 조건 (들판은 없음. 공성전은 성벽 위·아래를 가름)
func reach_filter(_u: BattleUnit) -> Callable:
	return Callable()


func find_enemy(u: BattleUnit, filter: Callable) -> BattleUnit:  # 조건에 맞는 가장 가까운 적 (BattleSpace)
	return BattleSpace.find_enemy(self, u, filter)


## 십끼리 겹치지 않게 밀어냄 (BattleSpace.separate)
func _separate() -> void:
	BattleSpace.separate(self)


func _check_end() -> void:
	var fighting := [0, 0]
	for u in units:
		if u.is_fighting():
			fighting[u.side] += 1
	if fighting[0] > 0 and fighting[1] > 0 and tick < GameConfig.MAX_BATTLE_TICKS:
		return
	if fighting[0] > 0 and fighting[1] == 0:
		winner = 0
	elif fighting[1] > 0 and fighting[0] == 0:
		winner = 1
	else:
		winner = -1
	finish()


# ─────────────────────────────────────────────
# 전투 끝: 사람 데이터에 결과 반영
# ─────────────────────────────────────────────

func finish() -> void:
	finished = true
	BattleSquads.scatter_broken(self)  # 혼자 무너져 달아나던 십은 흩어진 패잔병
	BattlePursuit.settle_fled(self)  # 흩어진 십: 이긴 쪽은 일부 다시 대열로, 진 쪽은 쫓기거나 고향으로
	var store := world.store
	var chase := BattlePursuit.power(self)  # 이긴 쪽 추격 세기 (기병이 많을수록 셈)
	for u in units:
		var keep_morale := clampi(roundi(u.morale), 0, 150)
		for i in u.members.size():
			if u.alive[i] == 0:
				continue
			var id := u.members[i]
			# 진 쪽 패주병은 쫓겨 일부 베이거나 붙잡힘 (붙잡히면 이긴 쪽 도시 농민·포로 명단)
			if BattlePursuit.chase(self, u, i, chase):
				continue
			escaped[u.side] += 1
			store.set_stamina(id, maxi(int(u.hp[i]), 1))
			store.set_morale(id, keep_morale)
			if u.hits[i] > 0:
				store.add_stat_experience(id, PopulationStore.Stat.MIGHT, u.hits[i] * GameConfig.HIT_XP_MIGHT)
	BattleSquads.merge(self)  # 십의 결과를 백인단(군대)에 돌려씀
	# 이긴 쪽 백인단 지휘관은 통솔 경험치와 공적
	for c in companies:
		var cid := c.commander_id()
		if c.side == winner and cid >= 0 and store.alive[cid] == 1:
			store.add_stat_experience(cid, PopulationStore.Stat.LEADERSHIP, GameConfig.WIN_XP_LEADERSHIP)
			store.merits[cid] += 1


## 전사 처리: 사람 데이터에서 영구 삭제 (설계서 4-B-4 체력 0 = 전사)
func kill_member(u: BattleUnit, i: int) -> void:
	u.alive[i] = 0
	u.alive_count -= 1
	killed[u.side] += 1
	var id := u.members[i]
	var c := u.parent if u.parent != null else u
	var ci := u.parent_idx[i] if u.parent != null else i
	if u.parent != null:
		c.alive[ci] = 0
		c.alive_count -= 1
	c.tick_deaths += 1
	BattleSquads.on_killed(self, u, i)  # 같은 십의 사기 손실 (용사면 더 크게)
	world.cities[world.store.city_id[id]].count("killed")
	LifecycleSystem.die(world, id)
	BattlePursuit.horse_falls(self, u)
	if ci == c.commander:
		# 백인단 지휘관 전사: 모든 십이 흔들리고, 살아 있는 부대원 중에서 승계
		for sq in (c.squads if not c.squads.is_empty() else [u]):
			sq.morale -= GameConfig.MORALE_LOSS_COMMANDER
		BattleCombat.choose_successor(world, c)


func summary() -> String:
	var names := [world.cities[side_city[0]].name, world.cities[side_city[1]].name]
	var w: String = "무승부" if winner < 0 else "%s 승리" % names[winner]
	var part := "%s: 전사 %d(추격 %d) · 포로 %d · 귀환 %d(수습 %d) · 이탈 %d(도적 %d · 유민 %d)"
	return ("%s (%d틱) | " + part + " | " + part) % [w, tick,
		names[0], killed[0], pursuit_killed[0], captured[0], escaped[0], regrouped[0], fled[0], bandits[0], refugees[0],
		names[1], killed[1], pursuit_killed[1], captured[1], escaped[1], regrouped[1], fled[1], bandits[1], refugees[1]]
