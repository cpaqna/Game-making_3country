class_name BattleLine
extends RefCounted
## 이 파일이 하는 일: 들판 전투에서 백인단이 대열을 지키며 싸우게 합니다. (사용자 요청 2026-12-28)
##
## 예전에는 십마다 가장 가까운 적에게 바로 달려들어 가운데로 뭉쳤습니다. 이제는 백인단이 한 덩어리로 움직입니다.
##   - 백인단마다 대열의 중심(anchor)과 맡은 적 백인단(foe)이 있고, 십은 대열 안의 제자리(place)를 지키며 따라감
##   - 진 유지력(keep, 0~1) = 통솔(백부장에 천인장·장군을 섞음, BattleCommand) × LINE_LEAD_SHARE + 훈련도(부대 평균 무력) 나머지.
##     높으면: 옆 백인단과 줄을 맞춰 나아가고, 제자리 가까이 온 적만 상대함
##     낮으면: 제각기 앞서 나가고, 멀리 있는 적에게도 뛰쳐나가 대열이 흐트러짐 (0에 가까우면 예전처럼 저마다 돌격)
##   - 맡을 적은 저마다 "내 앞"의 적부터. 아군이 이미 많이 붙은 적은 피하므로, 적이 가운데로 몰리면 남는 날개가
##     적 대열의 옆으로 돌아가 에워쌈
##   - 제자리에 선 십은 옆 십이 방패로 막아 주어 정면에서 덜 맞음 (LINE_COVER × 진 유지력, taken_mult)
##   - 맞붙은 백인단은 맡은 적을 계속 바라봄 → 뒤에서 들어오는 적은 그대로 뒤를 침 (망치와 모루)
## 전군 돌격 명령을 받은 백인단은 대열을 풀고 저마다 달려듦. 기병이 도는 길은 BattleCavalry. 공성전에는 쓰지 않습니다.

const State := BattleUnit.State


## 백인단의 진 유지력 0~1: 통솔과 훈련도 (전투 시작 때와 지휘관이 바뀌었을 때 셈)
static func discipline(store: PopulationStore, c: BattleUnit) -> float:
	return discipline_with(store, c, BattleCommand.lead(store, c))


## 통솔을 lead 로 볼 때의 진 유지력 (전투 밖 화면에서도 씀)
static func discipline_with(store: PopulationStore, c: BattleUnit, lead: float) -> float:
	var might := 0.0
	var n := 0
	for i in c.members.size():
		if c.alive[i] == 1:
			might += store.might[c.members[i]]
			n += 1
	var a := clampf(inverse_lerp(GameConfig.LINE_LEAD_RANGE[0], GameConfig.LINE_LEAD_RANGE[1], lead), 0.0, 1.0)
	var t := clampf(inverse_lerp(GameConfig.LINE_DRILL_RANGE[0], GameConfig.LINE_DRILL_RANGE[1], might / maxi(n, 1)), 0.0, 1.0)
	return a * GameConfig.LINE_LEAD_SHARE + t * (1.0 - GameConfig.LINE_LEAD_SHARE)


## 지금의 진 유지력: 사기가 떨어지면 함께 떨어지고, 전군 돌격 명령이면 0
static func keep_now(c: BattleUnit, u: BattleUnit) -> float:
	if u.order == BattleOrders.Order.CHARGE:
		return 0.0
	return c.keep * clampf(u.morale / GameConfig.LINE_FULL_MORALE, 0.0, 1.0)


## 매 틱 처음 (sync_companies 다음): 백인단마다 맡을 적·대열 방향·대열 중심을 정함
static func update(b: Battle) -> void:
	var taken := {}  # 적 백인단 → 그 적을 맡은 아군 백인단 수
	for c in b.companies:
		if c.state == State.ADVANCE and c.foe != null and c.foe.state == State.ADVANCE:
			taken[c.foe] = taken.get(c.foe, 0) + 1
	for k in b.companies.size():
		var c := b.companies[k]
		if c.state != State.ADVANCE:
			continue
		c.contact = _contact(c)
		if c.foe == null or c.foe.state != State.ADVANCE or (b.tick + k) % GameConfig.LINE_REPLAN_TICKS == 0:
			if c.foe != null:
				taken[c.foe] = taken.get(c.foe, 0) - 1
			c.foe = BattleCavalry.pick_foe(b, c) if c.cavalry else pick_foe(b, c, taken)
			if c.foe != null:
				taken[c.foe] = taken.get(c.foe, 0) + 1
			c.keep = discipline(b.world.store, c)
	var holders := {}  # 적 백인단 → 그 정면을 붙들고 있는 아군 백인단
	for c in b.companies:
		if c.state == State.ADVANCE and c.contact > 0 and c.foe != null and not holders.has(c.foe):
			holders[c.foe] = c
	var front := [_front(b, 0), _front(b, 1)]
	for c in b.companies:
		if c.state == State.ADVANCE and c.foe != null:
			_wrap(c, holders.get(c.foe))
			_turn(c)
			_march(b, c, front[c.side])


## 에워싸기: 맡은 적을 아군이 이미 정면에서 붙들고 있으면, 그 적의 옆구리 바깥(c.way)으로 먼저 돌아감.
## 가운데가 아니라 바깥쪽(그 아군에서 멀어지는 쪽)으로 돎. 진 유지력이 낮으면 돌 줄 모르고 정면에 겹쳐 밀어 넣음
static func _wrap(c: BattleUnit, holder: BattleUnit) -> void:
	if c.cavalry:
		return
	c.wrapping = false
	if holder == null or holder == c or c.contact > 0 or c.archer or c.keep < GameConfig.CAVALRY_SWING_KEEP:
		return
	var out := signf(c.anchor.y - holder.anchor.y)
	c.way = c.foe.pos + Vector2(0.0, (out if out != 0.0 else 1.0) * GameConfig.LINE_WRAP_TILES)
	c.wrapping = c.anchor.distance_to(c.way) > GameConfig.CAVALRY_SWING_NEAR


## 맞붙어 싸우는 십 수
static func _contact(c: BattleUnit) -> int:
	var n := 0
	for sq: BattleUnit in c.squads:
		if sq.state == State.ENGAGED:
			n += 1
	return n


## 군대가 나아가는 방향 (공격측은 오른쪽, 방어측은 왼쪽)
static func ahead(side: int) -> Vector2:
	return Vector2.RIGHT if side == 0 else Vector2.LEFT


## 보병이 맡을 적 백인단: 앞으로 떨어진 거리 + 옆으로 벗어난 거리(진 유지력이 높을수록 크게 봄) + 이미 붙은 아군 수
static func pick_foe(b: Battle, c: BattleUnit, taken: Dictionary) -> BattleUnit:
	var best: BattleUnit = null
	var best_score := INF
	var lane := c.keep * GameConfig.LINE_LANE_WEIGHT
	for e in b.companies:
		if e.side == c.side or e.state != State.ADVANCE:
			continue
		var d := e.pos - c.pos
		var score: float = d.length() + absf(d.y) * lane + taken.get(e, 0) * GameConfig.LINE_CROWD * c.keep
		if e == c.foe:
			score -= GameConfig.LINE_STICK + (GameConfig.LINE_STICK * 2.0 if c.contact > 0 else 0.0)  # 맡은 적을 쉽게 바꾸지 않음
		if e.cavalry and c.contact == 0:
			score += GameConfig.LINE_AVOID_CAVALRY * c.keep  # 발 빠른 기병을 쫓아 대열을 허물지 않음
		if score < best_score:
			best_score = score
			best = e
	return best


## 줄 맞추기: 아직 맞붙지 않은 우리 창병 대열이 얼마나 나아갔는지 (평균). 창병이 없으면 INF (기다리지 않음)
static func _front(b: Battle, side: int) -> float:
	var total := 0.0
	var n := 0
	for c in b.companies:
		if c.side == side and c.state == State.ADVANCE and not c.cavalry and not c.archer:
			total += c.anchor.dot(ahead(side))
			n += 1
	return total / n if n > 0 else INF


## 대열 방향: 맡은 적 쪽으로 조금씩 돌림. 맞붙은 뒤에는 거의 못 돎 (뒤에서 온 적에게 바로 돌아서지 못함)
static func _turn(c: BattleUnit) -> void:
	var want := goal(c) - c.anchor
	if want.length() > 0.2:
		c.line_angle = rotate_toward(c.line_angle, want.angle(), GameConfig.LINE_TURN_ENGAGED if c.contact > 0 else GameConfig.LINE_TURN)
	c.facing = Vector2.from_angle(c.line_angle)


## 대열 중심이 향할 곳: 맡은 적 백인단에서 가장 가까운 십. 도는 중이면 도는 길의 모퉁이
static func goal(c: BattleUnit) -> Vector2:
	if c.cavalry and c.swing == BattleCavalry.Stage.SWING:
		return c.way
	if c.wrapping:
		return c.way
	var at := c.foe.pos
	var best := INF
	for sq: BattleUnit in c.foe.squads:
		if sq.is_fighting():
			var d := sq.pos.distance_squared_to(c.anchor)
			if d < best:
				best = d
				at = sq.pos
	return at


static func _march(b: Battle, c: BattleUnit, front: float) -> void:
	var to := goal(c)
	var dist := c.anchor.distance_to(to)
	var u := _guide(c)
	if u == null or u.order == BattleOrders.Order.HOLD:
		c.anchor = c.pos
		return
	var keep := keep_now(c, u)
	var speed := GameConfig.MOVE_SPEED * b._speed_mult(u)
	if c.swing == BattleCavalry.Stage.WAIT and c.cavalry and not BattleCavalry.ready(b, c, dist, front):
		speed = 0.0  # 날개 기병: 보병이 맞붙기를 기다림
	elif c.archer and c.volleys_left() and dist <= b.shot_range(u, c.foe) * 0.85:
		speed = 0.0  # 궁병: 사거리 안이면 멈춰 쏨
	elif u.formation == BattleFormation.Kind.SQUARE and dist <= GameConfig.SQUARE_STAND_RANGE:
		speed = 0.0  # 방진: 적이 다가오면 멈춰 서서 받아냄
	elif c.contact > 0:
		speed *= GameConfig.LINE_PUSH_SPEED if dist > GameConfig.ENGAGE_RANGE else 0.0
	elif not c.cavalry and dist > GameConfig.LINE_RUSH_RANGE and front < INF:
		# 옆 백인단보다 앞서 있으면 천천히: 진 유지력이 높을수록 줄을 잘 맞춤
		var lead := c.anchor.dot(ahead(c.side)) - front
		if c.archer:
			lead += GameConfig.LINE_ARCHER_BEHIND
		speed *= 1.0 - keep * clampf(lead / GameConfig.LINE_WAIT_TILES, 0.0, 0.9)
	# 십들이 뒤처지면 기다림
	if c.pos.distance_to(c.anchor) > GameConfig.LINE_LAG:
		speed *= 0.3
	if speed <= 0.0:
		return
	# 대열 중심도 절벽을 돌아감 (FieldWalk 는 부대를 옮기므로 백인단 자리를 잠깐 빌림)
	var real := c.pos
	c.pos = c.anchor
	FieldWalk.go(b, c, to, minf(speed, dist))
	c.anchor = c.pos.clamp(Vector2(0.5, 0.5), Vector2(b.width - 0.5, b.height - 0.5))
	c.pos = real


## 대열을 대표하는 십 (속도·명령을 볼 때): 싸울 수 있는 첫 십
static func _guide(c: BattleUnit) -> BattleUnit:
	for sq: BattleUnit in c.squads:
		if sq.is_fighting():
			return sq
	return null


## 십의 제자리 (전장 좌표). 진 유지력이 낮으면 십마다 조금씩 벗어남. 절벽에 걸리면 대열 중심 쪽으로 당김
static func spot(b: Battle, c: BattleUnit, u: BattleUnit, keep: float) -> Vector2:
	var loose := (1.0 - keep) * GameConfig.LINE_RAGGED
	var n := u.parent_idx[0]
	var off := u.place + Vector2(sin(n * 1.7), cos(n * 2.9)) * loose
	var step := c.facing * off.x + c.facing.orthogonal() * off.y
	if b.field_map != null and b.field_map.has_cliffs():
		for k in 3:
			if not b.field_map.is_cliff(c.anchor + step):
				break
			step *= 0.5
	return c.anchor + step


## 전진하는 십을 옮김 (Battle._move). 싸울 적이 가까우면 false (Battle 이 예전처럼 적에게 보냄)
static func follow(b: Battle, u: BattleUnit) -> bool:
	var c := u.parent
	if c == null or c.foe == null or c.state != State.ADVANCE:
		return false
	var keep := keep_now(c, u)
	if keep < GameConfig.LINE_BROKEN:
		return false
	var at := spot(b, c, u, keep)
	if c.cavalry and c.swing != BattleCavalry.Stage.STRIKE:
		pass  # 도는 중에는 가까운 적을 쫓지 않음 (칼이 닿으면 Battle 이 맞붙임)
	else:
		var leash := lerpf(GameConfig.LINE_LEASH[0], GameConfig.LINE_LEASH[1], keep)
		if u.formation == BattleFormation.Kind.SQUARE:
			leash = GameConfig.LINE_LEASH[1]  # 방진에서는 뛰쳐나가지 않음
		var e := b.grid.nearest(u.pos, u.side, leash)
		if e != null and e.is_fighting() and e.pos.distance_to(at) <= leash + GameConfig.ENGAGE_RANGE:
			return false
	var d := at - u.pos
	u.facing = c.facing
	if d.length() < GameConfig.MOVE_SPEED * 0.5:
		u.runup = 0  # 거의 서 있음: 달려온 것이 아니므로 기병 돌격이 되지 않음
	if d.length() > 0.05:
		FieldWalk.go(b, u, at, minf(GameConfig.MOVE_SPEED * b._speed_mult(u) * GameConfig.LINE_CATCH_UP, d.length()))
	return true


## 제자리를 지키는 십이 정면에서 덜 맞는 배율 (옆·뒤를 맞으면 소용없음. 방진은 사방을 막음)
static func taken_mult(b: Battle, def: BattleUnit, broken: bool) -> float:
	var c := def.parent
	if broken or c == null or c.foe == null or b is SiegeBattle:
		return 1.0
	var keep := keep_now(c, def)
	var off := def.pos.distance_to(spot(b, c, def, 1.0))
	var cover := GameConfig.LINE_COVER
	if def.formation == BattleFormation.Kind.SQUARE:
		cover = GameConfig.SQUARE_COVER  # 촘촘히 붙어 서는 진이라 서투른 부대도 절반은 막아 냄
		keep = 0.5 + 0.5 * keep
	return 1.0 - cover * keep * clampf(1.0 - (off - GameConfig.LINE_COVER_TILES) / GameConfig.LINE_COVER_TILES, 0.0, 1.0)
