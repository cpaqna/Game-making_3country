class_name BattleOrders
extends RefCounted
## 전령 명령 (설계서 4-C: 플레이어는 전투 중 [전령 파견] 버튼으로만 개입)
##
## 버튼을 누르면 그 편 본진(처음 진을 친 곳)에서 전령이 백인단마다 하나씩 출발합니다.
## 전령이 그 백인단(십들의 가운데)에 닿아야 그 백인단의 모든 십에 명령이 적용됩니다. (멀리 있는 부대일수록 늦게 바뀜)
## 닿은 뒤에도 그 백인단 지휘관의 통솔만큼 늦게 따릅니다 (통솔 0 = ORDER_DELAY_MAX_TICKS 틱, 100 = 바로).
##   전군 돌격: 진형 사수·후퇴를 풀고 다시 적에게. 사기 +5, 체력이 낮아도 물러나지 않음
##   진형 사수: 제자리에서 맞섬. 받는 피해 0.8배
##   해자 매립: (공성 공격측) 이 부대도 해자 매립에 가담
##   후퇴: 야전은 질서 후퇴로 전장을 벗어남, 공성 수비측은 성안 깊이(태수부 쪽) 물러나 지킴
##   횡진·방진·봉시진으로: (들판 전투) 진형만 바꿈. 돌격·사수·후퇴 명령은 그대로 (BattleFormation)
##   성 밖 방화: (공성 수비측) 성 밖 건물을 불태워 적을 불길에 휩싸이게 함. 건물은 영구히 사라짐(청야)

enum Order { NONE, CHARGE, HOLD, FILL, WITHDRAW, BURN, FORM_LINE, FORM_SQUARE, FORM_WEDGE }
const ORDER_NAMES := ["없음", "전군 돌격", "진형 사수", "해자 매립", "후퇴", "성 밖 방화", "횡진으로", "방진으로", "봉시진으로"]


class Messenger:
	extends RefCounted
	var side := 0
	var order := 0
	var pos := Vector2.ZERO
	## 목표 백인단 (방화 전령은 null, 대신 dest 로 감)
	var target: BattleUnit = null
	var dest := Vector2.ZERO


## 이 전투에서 그 편이 쓸 수 있는 명령 목록
static func available(battle: Battle, side: int) -> Array[int]:
	var out: Array[int] = [Order.CHARGE, Order.HOLD, Order.WITHDRAW]
	if battle is SiegeBattle:
		if side == 0:
			out.insert(2, Order.FILL)
		else:
			out.append(Order.BURN)
	else:
		out.append_array([Order.FORM_LINE, Order.FORM_SQUARE, Order.FORM_WEDGE])
	return out


## 전령 파견: 본진에서 그 편 백인단마다 전령 하나 (방화는 목표 성문 쪽으로 하나)
static func dispatch(battle: Battle, side: int, order: int) -> int:
	var sent := 0
	if order == Order.BURN:
		var sb := battle as SiegeBattle
		if sb == null or sb.burned:
			return 0
		var m := Messenger.new()
		m.side = side
		m.order = order
		m.pos = battle.hq[side]
		m.dest = SiegeBattle.center_of(sb.gate_tile - sb.out_dir)
		battle.messengers.append(m)
		return 1
	for u in battle.companies:
		if u.side == side and u.is_on_field() and u.state != BattleUnit.State.ROUT:
			var m := Messenger.new()
			m.side = side
			m.order = order
			m.pos = battle.hq[side]
			m.target = u
			battle.messengers.append(m)
			sent += 1
	return sent


## 매 틱: 전령을 움직이고, 닿은 전령의 명령을 적용
static func update(battle: Battle) -> void:
	var arrived: Array = []
	for m in battle.messengers:
		var goal: Vector2 = m.target.pos if m.target != null else m.dest
		m.pos = m.pos.move_toward(goal, GameConfig.MESSENGER_SPEED)
		if m.pos.distance_to(goal) <= 0.6:
			arrived.append(m)
		elif m.target != null and not m.target.is_on_field():
			arrived.append(m)  # 목표 부대가 사라짐 → 전령 소멸
	for m in arrived:
		battle.messengers.erase(m)
		if m.order == Order.BURN:
			(battle as SiegeBattle).burn_outside()
		elif m.target != null and m.target.is_on_field():
			# 명령 속도: 지휘관 통솔이 낮을수록 늦게 따름 (BattleTactics.reaction_ticks). 백인단의 모든 십이 받음
			for sq in (m.target.squads if not m.target.squads.is_empty() else [m.target]):
				if sq.is_on_field():
					sq.pending_order = m.order
					sq.order_wait = BattleTactics.reaction_ticks(battle, sq)
	for u in battle.units:
		if u.pending_order != Order.NONE:
			if u.order_wait > 0:
				u.order_wait -= 1
			else:
				apply(u, u.pending_order)
				u.pending_order = Order.NONE


## 백인단 하나에 명령 적용
static func apply(u: BattleUnit, order: int) -> void:
	if u.state == BattleUnit.State.ROUT or u.state == BattleUnit.State.GONE:
		return  # 패주한 부대는 명령을 듣지 않음 (설계서: 사기 20 이하 명령 불복종)
	if order >= Order.FORM_LINE:
		u.formation = order - Order.FORM_LINE  # 진형만 바꿈 (BattleFormation.Kind 순서와 같음)
		return
	u.order = order
	match order:
		Order.CHARGE:
			u.morale = minf(u.morale + GameConfig.CHARGE_MORALE_BOOST, 150.0)
			if u.state == BattleUnit.State.RETREAT or u.state == BattleUnit.State.HOLD:
				u.state = BattleUnit.State.ADVANCE
		Order.HOLD:
			if u.state == BattleUnit.State.ADVANCE or u.state == BattleUnit.State.RETREAT:
				u.state = BattleUnit.State.HOLD
		Order.FILL:
			if u.state == BattleUnit.State.HOLD or u.state == BattleUnit.State.RETREAT:
				u.state = BattleUnit.State.ADVANCE
