class_name BattleCavalry
extends RefCounted
## 이 파일이 하는 일: 들판 전투에서 날개 기병이 움직이는 방법입니다. (사용자 요청 2026-12-28: 망치와 모루)
##
##   1. WAIT   보병 대열보다 조금 뒤 바깥에서 따라가며 기다림
##   2. 적 기병이 있으면 먼저 그 기병과 싸움 → 기병 싸움에서 이긴 쪽만 다음으로 갈 수 있음
##   3. SWING  보병끼리 맞붙을 때쯤(모루) 전장 바깥으로 크게 돌아 적 대열 뒤로 감
##   4. STRIKE 뒤에서 궁병, 이미 맞붙어 있는 창병 순으로 들이침 (망치)
## 진 유지력(BattleLine.discipline)이 CAVALRY_SWING_KEEP 보다 낮은 기병은 돌아갈 줄 모르고 눈앞의 적에게 바로 달려듦.
## 우리 보병이 없으면(기병만 남은 군대) 기다리지 않고 바로 침.

const State := BattleUnit.State
enum Stage { WAIT, SWING, STRIKE }


## 기병이 맡을 적: 싸우는 적 기병 → (돌아온 뒤) 궁병·맞붙은 창병 → 가까운 적
static func pick_foe(b: Battle, c: BattleUnit) -> BattleUnit:
	var guarded := _guarded(b, c)
	var near: BattleUnit = null
	var best := INF
	var rider: BattleUnit = null
	var best_rider := INF
	for e in b.companies:
		if e.side == c.side or e.state != State.ADVANCE:
			continue
		var d := c.pos.distance_to(e.pos)
		if e.cavalry and not guarded.has(e) and d < best_rider and c.keep >= GameConfig.CAVALRY_SWING_KEEP:
			best_rider = d
			rider = e
		if e.cavalry and guarded.has(e) and c.keep >= GameConfig.CAVALRY_SWING_KEEP:
			continue  # 다른 아군 기병이 이미 맡음 → 남는 기병은 뒤로 돌아감
		var score := d
		if c.keep >= GameConfig.CAVALRY_SWING_KEEP:
			if e.archer:
				score -= GameConfig.CAVALRY_WANT_ARCHER
			elif e.contact > 0:
				score -= GameConfig.CAVALRY_WANT_PINNED  # 우리 보병과 맞붙어 등을 보이는 적
		if e == c.foe:
			score -= GameConfig.LINE_STICK
		if score < best:
			best = score
			near = e
	if c.contact > 0 and c.foe != null and c.foe.state == State.ADVANCE:
		return c.foe  # 맞붙은 동안에는 바꾸지 않음
	if rider != null:
		c.swing = Stage.STRIKE if best_rider < GameConfig.CAVALRY_MEET_RANGE else Stage.WAIT
		return rider
	if c.swing == Stage.STRIKE and c.foe != null and c.foe.cavalry:
		c.swing = Stage.WAIT  # 적 기병을 물리쳤으니 이제 뒤로 돌 차례
	return near


## 다른 아군 기병이 이미 충분히 맡은 적 기병 (한 백인단에 한 백인단씩. 그래서 기병이 많은 쪽은 남는 기병이 뒤로 돎)
static func _guarded(b: Battle, c: BattleUnit) -> Dictionary:
	var out := {}
	for o in b.companies:
		if o != c and o.side == c.side and o.cavalry and o.state == State.ADVANCE and o.foe != null and o.foe.cavalry:
			out[o.foe] = true
	return out


## 기다리던 기병이 움직여도 되는지. 움직일 때 다음 단계(SWING·STRIKE)로 바꿈
static func ready(b: Battle, c: BattleUnit, dist: float, front: float) -> bool:
	if c.foe.cavalry:
		return true  # 적 기병에게는 바로 감
	var pinned := _anvil(b, c.side)
	if c.keep < GameConfig.CAVALRY_SWING_KEEP or front == INF:
		c.swing = Stage.STRIKE
		return true
	if pinned:
		c.swing = Stage.SWING
		c.way = _corner(b, c)
		return true
	# 아직 보병이 맞붙지 않음: 대열보다 앞서지 않게 조금 뒤에서 따라감
	return c.anchor.dot(BattleLine.ahead(c.side)) < front - GameConfig.CAVALRY_WAIT_BEHIND


## 우리 창병이 적과 맞붙었거나 곧 맞붙는지 (모루가 섰는지. 도는 동안 맞붙도록 조금 일찍 떠남)
static func _anvil(b: Battle, side: int) -> bool:
	for c in b.companies:
		if c.side == side and not c.cavalry and not c.archer and c.foe != null \
				and (c.contact > 0 or c.pos.distance_to(c.foe.pos) < GameConfig.CAVALRY_GO_RANGE):
			return true
	return false


## 우리 보병(궁병 포함)이 하나라도 실제로 맞붙었는지. 맞붙기 전에 다 돌았으면 적 뒤에서 기다림
static func _engaged(b: Battle, side: int) -> bool:
	for c in b.companies:
		if c.side == side and not c.cavalry and c.contact > 0:
			return true
	return false


## 도는 길의 모퉁이: 먼저 적 대열 끝보다 바깥으로 벌리고, 그 바깥 줄을 따라 적 뒤로, 다 지나면 뒤쪽 가운데로 다가섬
static func _corner(b: Battle, c: BattleUnit) -> Vector2:
	var dir := BattleLine.ahead(c.side).x
	var up := c.anchor.y < b.height / 2.0
	var edge := b.height / 2.0
	var front := INF  # 적 대열의 가장 앞 (우리 쪽)
	var back := -INF  # 적 대열의 가장 뒤
	for u in b.units:
		if u.side == c.side or u.cavalry or not u.is_fighting():
			continue
		edge = minf(edge, u.pos.y) if up else maxf(edge, u.pos.y)
		front = minf(front, u.pos.x * dir)
		back = maxf(back, u.pos.x * dir)
	if back == -INF:
		return c.foe.pos
	var out := -1.0 if up else 1.0
	var lane := clampf(edge + out * GameConfig.CAVALRY_SWING_WIDE, BattleDeploy.EDGE, b.height - BattleDeploy.EDGE)
	var at := c.anchor.x * dir
	var x := back + GameConfig.CAVALRY_SWING_DEEP
	if at < back and (c.anchor.y - lane) * out < -1.0:
		# 아직 바깥 줄에 못 들어섬: 적 앞을 지나치지 않게, 적 대열 앞에서 먼저 옆으로 벌림
		x = minf(at + absf(c.anchor.y - lane), maxf(at, front - GameConfig.CAVALRY_SWING_DEEP))
	return Vector2(clampf(x * dir, 2.0, b.width - 2.0), lane)


## 적 대열을 다 지나 뒤에 와 있는지
static func _behind(b: Battle, c: BattleUnit) -> bool:
	var dir := BattleLine.ahead(c.side).x
	for u in b.units:
		if u.side != c.side and not u.cavalry and u.is_fighting() and u.pos.x * dir > c.anchor.x * dir - GameConfig.CAVALRY_SWING_NEAR:
			return false
	return true


## 매 틱: 뒤로 다 돌았으면 들이침. 도는 사이 적 기병이 막아서면 그 기병부터
static func update(b: Battle) -> void:
	for c in b.companies:
		if not c.cavalry or c.state != State.ADVANCE or c.swing != Stage.SWING:
			continue
		if c.foe == null or c.foe.cavalry or c.contact > 0:
			c.swing = Stage.STRIKE
			continue
		c.way = _corner(b, c)
		if _behind(b, c) and _engaged(b, c.side):
			c.swing = Stage.STRIKE
			c.foe = pick_foe(b, c)
