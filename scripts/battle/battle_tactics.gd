class_name BattleTactics
extends RefCounted
## 장수 능력이 전투에 미치는 효과 (사용자 결정 2026-12-13)
##
## 통솔 (백인단 지휘관의 통솔) = 명령 속도 · 부대 사기 · 부대 AI 지능
##   - 명령 속도: 전령이 닿은 뒤 부대가 명령대로 움직이기까지 ORDER_DELAY_MAX_TICKS × (1 - 통솔/100) 틱
##   - 사기: 전사·측면 피습으로 잃는 사기가 통솔 100 에서 LEAD_MORALE_CUT 만큼 덜함
##   - 지능: 통솔이 낮으면 가장 가까운 적에게 그냥 달려들고, 높을수록 상대를 골라 침
##       · 이미 다른 아군과 싸우는 적의 옆·뒤로 들어갈 수 있을 때 (옆구리)
##       · 궁병 (붙으면 약함), 사기가 무너져 가는 적
##       · 기병은 창병의 정면을 피함 (창벽)
##     점수 = 거리 - 통솔/100 × 이점 합. 이점이 커도 너무 멀면 가까운 적을 침
## 무력 = 개인 전투력에만 (BattleCombat.power). 단, 무력 HERO_MIGHT 이상인 용사는
##   자기 백인단(전투의 가장 작은 단위)의 사기만 받쳐 줌: 용사 1명마다 잃는 사기 HERO_MORALE_CUT 덜함(최대 HERO_MORALE_CUT_MAX),
##   용사가 쓰러지면 그 백인단 사기 HERO_DEATH_MORALE 하락

const State := BattleUnit.State


## 백인단 지휘관의 통솔 (지휘관이 없으면 0)
static func leadership(battle: Battle, u: BattleUnit) -> float:
	var cid := u.commander_id()
	return battle.world.store.leadership[cid] if cid >= 0 else 0.0


## 명령이 닿은 뒤 따르기까지 걸리는 틱
static func reaction_ticks(battle: Battle, u: BattleUnit) -> int:
	return roundi(GameConfig.ORDER_DELAY_MAX_TICKS * (1.0 - clampf(leadership(battle, u) / 100.0, 0.0, 1.0)))


## 잃는 사기에 곱하는 배율 (통솔·용사)
static func morale_loss_factor(battle: Battle, u: BattleUnit) -> float:
	var lead := clampf(leadership(battle, u) / 100.0, 0.0, 1.0)
	var hero := minf(u.heroes * GameConfig.HERO_MORALE_CUT, GameConfig.HERO_MORALE_CUT_MAX)
	return (1.0 - GameConfig.LEAD_MORALE_CUT * lead) * (1.0 - hero)


## 백인단 안의 살아 있는 용사 수 (전투를 시작할 때 셈)
static func count_heroes(world: World, u: BattleUnit) -> int:
	var n := 0
	for i in u.members.size():
		if u.alive[i] == 1 and world.store.might[u.members[i]] >= GameConfig.HERO_MIGHT:
			n += 1
	return n


## 쓰러진 사람이 용사였으면 그 백인단 사기가 떨어짐
static func on_member_killed(battle: Battle, u: BattleUnit, id: int) -> void:
	if battle.world.store.might[id] >= GameConfig.HERO_MIGHT and u.heroes > 0:
		u.heroes -= 1
		u.morale -= GameConfig.HERO_DEATH_MORALE


## 전진하는 부대가 노릴 적 (싸우는 적 중에서. 없으면 null)
static func pick_target(battle: Battle, u: BattleUnit) -> BattleUnit:
	var smart := clampf(leadership(battle, u) / 100.0, 0.0, 1.0)
	var best: BattleUnit = null
	var best_score := INF
	for e in battle.units:
		if e.side == u.side or not e.is_on_field():
			continue
		if not (e.is_fighting() or e.state == State.RETREAT):
			continue
		var d := u.pos.distance_to(e.pos)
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
