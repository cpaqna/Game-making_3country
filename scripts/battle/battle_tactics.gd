class_name BattleTactics
extends RefCounted
## 장수 능력이 전투에 미치는 효과 (사용자 결정 2026-12-13)
##
## 통솔 (백인단 지휘관의 통솔에 천인장·장군의 통솔을 섞은 값, 십인장 몫까지 BattleCommand.lead) = 명령 속도 · 부대 사기 · 부대 AI 지능
##   - 명령 속도: 전령이 닿은 뒤 부대가 명령대로 움직이기까지 ORDER_DELAY_MAX_TICKS × (1 - 통솔/100) 틱
##   - 사기: 전사·측면 피습으로 잃는 사기가 통솔 100 에서 LEAD_MORALE_CUT 만큼 덜함
##   - 지능: 통솔이 낮으면 가장 가까운 적에게 그냥 달려들고, 높을수록 상대를 골라 침
##       · 이미 다른 아군과 싸우는 적의 옆·뒤로 들어갈 수 있을 때 (옆구리)
##       · 궁병 (붙으면 약함), 사기가 무너져 가는 적
##       · 기병은 창병의 정면을 피함 (창벽)
##     점수 = 거리 - 통솔/100 × 이점 합. 이점이 커도 너무 멀면 가까운 적을 침
## 무력 = 개인 전투력에만 (BattleCombat.power). 무력 HERO_MIGHT 이상 용사는 자기 십(10명)의 사기만 받침 (BattleSquads)

const State := BattleUnit.State


## 백인단에 미치는 통솔 (백부장·천인장·장군, 지휘관이 없으면 0)
static func leadership(battle: Battle, u: BattleUnit) -> float:
	return BattleCommand.lead(battle.world.store, u)


## 명령이 닿은 뒤 따르기까지 걸리는 틱
static func reaction_ticks(battle: Battle, u: BattleUnit) -> int:
	return roundi(GameConfig.ORDER_DELAY_MAX_TICKS * (1.0 - clampf(leadership(battle, u) / 100.0, 0.0, 1.0)))


## 백인단이 잃는 사기에 곱하는 배율 (통솔)
static func morale_loss_factor(battle: Battle, u: BattleUnit) -> float:
	return 1.0 - GameConfig.LEAD_MORALE_CUT * clampf(leadership(battle, u) / 100.0, 0.0, 1.0)


## 전진하는 부대가 노릴 적 (싸우는 적 중에서. 없으면 null)
static func pick_target(battle: Battle, u: BattleUnit) -> BattleUnit:
	var smart := clampf(leadership(battle, u) / 100.0, 0.0, 1.0)
	var near := battle.nearest_enemy(u, true)
	if near == null or smart <= 0.0:
		return near
	var d0 := u.pos.distance_to(near.pos)
	if d0 > GameConfig.GRID_SEARCH:
		return near  # 적이 아직 멀면 가장 가까운 쪽으로 다가감
	# 이점을 다 더해도 이보다 먼 적은 가까운 적보다 나을 수 없음
	var reach := d0 + smart * GameConfig.TACTIC_SCAN
	var allowed := battle.reach_filter(u)
	var best: BattleUnit = near
	var best_score := d0 - smart * _advantage(u, near)
	var max_gain := smart * (GameConfig.TACTIC_FLANK_BONUS + GameConfig.TACTIC_WEAK_BONUS \
			+ GameConfig.TACTIC_ARCHER_BONUS * (2.0 if u.cavalry else 1.0))
	for e: BattleUnit in battle.grid.query(u.pos, reach):
		if e.side == u.side or not e.is_on_field() or e == near:
			continue
		var d := u.pos.distance_to(e.pos)
		if d - max_gain >= best_score:
			continue  # 이점을 모두 얻어도 지금 고른 적보다 못함 (계산을 건너뜀, 2026-12-23)
		if not (e.is_fighting() or e.state == State.RETREAT):
			continue
		if allowed.is_valid() and not allowed.call(e):
			continue
		var score := d - smart * _advantage(u, e)
		if score < best_score:
			best_score = score
			best = e
	return best


## 그 적을 칠 때의 이점 (칸 단위로 "이만큼 더 멀어도 갈 만함")
static func _advantage(u: BattleUnit, e: BattleUnit) -> float:
	var a := 0.0
	var to_me := (u.pos - e.pos).normalized()
	var facing_me := e.facing.dot(to_me) >= 0.5
	if e.state == State.ENGAGED and e.opponent != null and e.opponent != u and not facing_me:
		a += GameConfig.TACTIC_FLANK_BONUS  # 다른 아군과 싸우는 적의 옆·뒤로 들어갈 수 있음
	if e.archer:
		a += GameConfig.TACTIC_ARCHER_BONUS * (2.0 if u.cavalry else 1.0)
	if e.morale < GameConfig.ROUT_MORALE * 2.0:
		a += GameConfig.TACTIC_WEAK_BONUS  # 무너져 가는 적
	if u.cavalry and not e.archer and not e.cavalry:
		# 창병: 정면에서 들어가게 되면 피함 (적이 나를 바라보고 있으면)
		if facing_me:
			a -= GameConfig.TACTIC_SPEAR_FRONT_PENALTY
	return a
