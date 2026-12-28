class_name BattleArchery
extends RefCounted
## 궁병의 화살 (사용자 결정 2026-12-13: 병종을 창병·궁병·기병으로 나눔)
##
## 들판 전투에서 화살이 남은 궁병 백인단은 ARCHER_RANGE 칸(약 350m) 안의 가장 가까운 적에게
## ARCHER_VOLLEY_TICKS 틱마다 한 번 일제 사격을 합니다. 한 전투에 ARCHER_VOLLEYS 번까지 (화살이 떨어지면 맞붙어 싸움. 전투마다 다시 채움).
##   - 부대원 모두가 쏨 (화살은 앞 사람 머리 위로 날아감). 한 발이 맞을 확률 = ARCHER_HIT_CHANCE,
##     사거리 끝으로 갈수록 ARCHER_FAR_HIT 배까지 줄어듦
##   - 맞으면 피해 = ARCHER_DAMAGE × 2 × 쏜 사람 실력 ÷ (쏜 사람 + 맞은 사람 실력) × 무작위(0.5~1.5)
##     × 지형(맞은 쪽이 숲·언덕이면 덜, 늪·물속이면 더) × 진형 사수 배율
##   - 높은 데서 쏘면 사거리가 늘고 올려 쏘면 줄어듦 (Battle.shot_range, 사용자 결정 2026-12-28)
##   - 화살은 대열 누구에게나 떨어짐 (전열만이 아님)
##   - 맞붙어 싸우는 중(교전)·후퇴·패주 중인 궁병은 쏘지 않음
## 공성전 (2026-12-15): 공격측 궁병만 여기서 쏨 (사거리 SIEGE_ARCHER_RANGE). 성문이 뚫리기 전 성벽 뒤 수비병은
##   SIEGE_WALL_COVER 배만 맞음 (SiegeBattle.cover_mult). 수비측 궁병은 SiegeBattle._wall_shooting 에서 성벽 위 사격을 더 세게 함

const State := BattleUnit.State


## 한 틱: 궁병 부대의 사격 (only_side >= 0 이면 그 편만)
static func shoot(battle: Battle, only_side: int = -1) -> void:
	for u in battle.units:
		if only_side >= 0 and u.side != only_side:
			continue
		u.shot_target = null
		if not u.can_shoot() or not (u.state == State.ADVANCE or u.state == State.HOLD):
			continue
		if _company_in_melee(u):
			continue  # 백인단의 다른 십이 칼을 맞대고 있으면 활을 놓고 백병전 채비 (2026-12-18 십 단위)
		var target := target_of(battle, u)
		if target == null:
			continue
		u.shot_target = target
		u.facing = (target.pos - u.pos).normalized()
		if u.reload > 0:
			u.reload -= 1
			continue
		u.reload = GameConfig.ARCHER_VOLLEY_TICKS - 1
		u.volleys -= 1
		_volley(battle, u, target)


## 사거리 안에서 가장 가까운 적 부대 (없으면 null). 앞줄 아군 머리 위로 난전 중인 적에게도 쏨
static func target_of(battle: Battle, u: BattleUnit) -> BattleUnit:
	if battle.field_map == null:
		return battle.grid.nearest(u.pos, u.side, battle.archer_range())
	# 들판: 적마다 높이 차이로 사거리가 다름
	return battle.grid.nearest(u.pos, u.side, battle.archer_range() + GameConfig.FIELD_SHOT_BONUS_MAX,
			func(e: BattleUnit) -> bool: return u.pos.distance_to(e.pos) <= battle.shot_range(u, e))


## 같은 백인단의 십이 교전 중인지
static func _company_in_melee(u: BattleUnit) -> bool:
	if u.parent == null:
		return false
	for sq: BattleUnit in u.parent.squads:
		if sq.state == State.ENGAGED:
			return true
	return false


## 그 적 십이 우리 편과 맞붙어 있는지 (교전 거리 안에 성벽 아래 우리 편이 있음)
static func _in_melee(battle: Battle, e: BattleUnit) -> bool:
	for o: BattleUnit in battle.grid.query(e.pos, GameConfig.ENGAGE_RANGE):
		if o.side != e.side and o.is_on_field() and o.on_wall == e.on_wall and o.pos.distance_to(e.pos) <= GameConfig.ENGAGE_RANGE:
			return true
	return false


## 일제 사격 한 번
static func _volley(battle: Battle, u: BattleUnit, target: BattleUnit) -> void:
	var store := battle.world.store
	var rng := battle.world.rng
	var today := battle.world.today
	var dist := u.pos.distance_to(target.pos)
	var chance := GameConfig.ARCHER_HIT_CHANCE * lerpf(1.0, GameConfig.ARCHER_FAR_HIT, clampf(dist / battle.shot_range(u, target), 0.0, 1.0))
	chance *= Weather.archer_mult(battle.weather)  # 비 오는 날: 젖은 활시위·화살깃
	if _in_melee(battle, target):
		chance *= GameConfig.ARCHER_INTO_MELEE  # 아군과 맞붙은 적: 아군을 피해 조심스레 쏨 (2026-12-18 십 단위)
	var cut := GameConfig.HOLD_DAMAGE_TAKEN if target.state == State.HOLD else 1.0
	cut *= battle.cover_mult(target)  # 공성전: 성벽 뒤 수비병은 덜 맞음
	if battle.field_map != null:
		cut *= battle.field_map.damage_mult(u.pos, target.pos)
	var shooter_morale := u.morale / 100.0
	var target_morale := target.morale / 100.0
	for i in u.members.size():
		if u.alive[i] == 0:
			continue
		if rng.randf() >= chance:
			continue
		if target.alive_count == 0:
			return
		var pool := target.alive_indices()
		var di := pool[rng.randi() % pool.size()]
		var a_pow := BattleCombat.power(store, u, i, shooter_morale, today)
		var d_pow := BattleCombat.power(store, target, di, target_morale, today)
		var dmg := GameConfig.ARCHER_DAMAGE * 2.0 * a_pow / maxf(a_pow + d_pow, 0.01) * cut * rng.randf_range(0.5, 1.5)
		target.hp[di] -= dmg
		u.hits[i] += 1
		if target.hp[di] <= 0.0:
			battle.kill_member(target, di)
