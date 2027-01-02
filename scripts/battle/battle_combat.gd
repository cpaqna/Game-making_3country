class_name BattleCombat
extends RefCounted
## 교전 계산: 붙어 있는 적 부대끼리 서로 치고 맞는 부분입니다. (설계서 4-B-2 ~ 4-B-4)
##
## 공격하는 부대의 전열(앞쪽 30명)이 한 사람씩 한 번 칩니다.
##   피해 = HIT_DAMAGE × 2 × 내 실력 ÷ (내 실력 + 상대 실력) × 충돌 각도 배율 × 무작위(0.5~1.5)
##   실력 = 실전 무력(나이·성별 보정) × 전투 경험(XP_FULL 이 되어야 제 무력이 다 나옴) × 사기 배율(사기 100 = 1.0) × 탈진 배율(체력 30 이하면 0.5)
##     × 지휘 배율(LEAD_POWER: 십인장의 무력·통솔, 백부장·천인장·장군의 통솔, BattleCommand) (사용자 결정 2027-01-01)
##   기병 돌격: 기병이 교전을 시작한 뒤 CAVALRY_CHARGE_TICKS 틱 동안 피해 × CAVALRY_CHARGE_MULT
##     (들판 전투만. 진형 사수 중인 상대에게는 돌격이 먹히지 않음 = 창벽. 평지·길에서, 또는 비탈을 달려 내려올 때.
##     내리막이면 돌격 덤이 커지고 오르막이면 작아짐: FieldMap.charge_impact, 사용자 결정 2026-12-28)
## 병종 (사용자 결정 2026-12-13): 창병의 정면에는 기병 돌격이 안 먹히고 창병은 기병을 SPEAR_VS_CAVALRY 배로 침.
##   궁병은 들판에서 맞붙으면 실력 ARCHER_MELEE_MULT 배 (화살은 BattleArchery. 공성전에서는 아직 보병과 같음)
##   지형 (야전 상세 격자 FieldMap): 맞는 쪽 발밑 방어 × 치는 쪽 발밑 × 오르막 배율
## 맞는 쪽:
##   정면이면 상대 전열 30명 중 한 명이 맞음
##   측면·후방이면 대열이 무너져 부대원 누구나 맞을 수 있음 (중·후열 약체도 피해)
## 체력이 0이 되면 전사 (사람 데이터에서 영구 삭제)

const State := BattleUnit.State


static func resolve(battle: Battle) -> void:
	var today := battle.world.today
	# 모든 부대의 "누구를 칠지"를 먼저 정한 뒤 동시에 침 (먼저 계산된 쪽이 유리하지 않게)
	var pairs: Array = []
	for u in battle.units:
		if not (u.state == State.ENGAGED or u.state == State.HOLD):
			continue
		var target := u.opponent
		if target == null or not target.is_on_field() or u.pos.distance_to(target.pos) > GameConfig.ENGAGE_RANGE:
			target = _adjacent_enemy(battle, u)
		if target != null:
			pairs.append([u, target])
	# 후퇴·패주 중인 부대는 치지 않지만, 바로 옆 적에게 맞음 (위 pairs 에서 target 으로 들어감)
	# 치는 순서를 섞음: 목록 앞쪽(공격측) 십이 늘 먼저 쳐서 상대가 받아치기 전에 쓰러뜨리는 치우침을 없앰
	var rng := battle.world.rng
	for i in range(pairs.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = pairs[i]
		pairs[i] = pairs[j]
		pairs[j] = tmp
	var wall_hits := {}  # 성벽 위 싸움: 한 십을 한 틱에 칠 수 있는 적 십 수 (좁은 성벽 길은 양쪽에서만 붙음)
	for p in pairs:
		if p[0].on_wall and p[1].on_wall:
			var n: int = wall_hits.get(p[1], 0)
			if n >= GameConfig.WALL_MELEE_MAX_ATTACKERS:
				continue
			wall_hits[p[1]] = n + 1
		_attack(battle, p[0], p[1], today)


## 교전 거리 안의 아무 적 부대 (가장 가까운 것)
static func _adjacent_enemy(battle: Battle, u: BattleUnit) -> BattleUnit:
	# 성벽 위와 아래는 칼이 닿지 않음 (공성전 reach_filter)
	return battle.grid.nearest(u.pos, u.side, GameConfig.ENGAGE_RANGE, battle.reach_filter(u))


## 충돌 각도 배율: 맞는 부대가 바라보는 방향과, 맞는 부대에서 본 공격자 방향의 각도
## 십은 소속 백인단 대열이 바라보는 방향으로 셈 (난전에서 이웃 십이 서로 옆을 막아 줌. 백인단 대열의 옆·뒤를 쳐야 측면)
static func angle_multiplier(attacker: BattleUnit, defender: BattleUnit) -> float:
	var to_attacker := (attacker.pos - defender.pos).normalized()
	var face := defender.parent.facing if defender.parent != null else defender.facing
	var dot := face.dot(to_attacker)
	if dot >= 0.5:      # 정면 ±60도
		return GameConfig.FRONT_MULT
	if dot >= -0.5:     # 측면
		return GameConfig.FLANK_MULT
	return GameConfig.REAR_MULT  # 후방


static func _attack(battle: Battle, atk: BattleUnit, def: BattleUnit, today: int) -> void:
	var store := battle.world.store
	var rng := battle.world.rng
	var raw := angle_multiplier(atk, def)
	if atk.on_wall and def.on_wall:
		raw = GameConfig.FRONT_MULT  # 성벽 길은 한 칸 폭: 옆·뒤로 돌아 칠 수 없음 (백인단 대열 방향은 성벽 위와 무관)
	var broken := BattleFormation.breaks(def, raw)  # 방진은 옆·뒤를 맞아도 무너지지 않음
	var mult := BattleFormation.angle_mult(def, raw)
	if broken:
		def.flanked_this_tick = true
	var atk_front := atk.front_indices(GameConfig.FRONT_LINE_SIZE)
	var def_pool := def.alive_indices() if broken else def.front_indices(GameConfig.FRONT_LINE_SIZE)
	if def_pool.is_empty():
		return
	var atk_morale := atk.morale / 100.0 * BattleCommand.power_mult(store, atk)
	var def_morale := def.morale / 100.0 * BattleCommand.power_mult(store, def)
	var cut := 1.0
	if def.state == State.RETREAT:
		# 질서 후퇴: 지휘관 통솔이 높을수록 덜 맞음
		var lead := BattleCommand.lead(store, def)
		cut = 1.0 - GameConfig.RETREAT_DAMAGE_CUT * lead / 100.0
	if def.state == State.HOLD:
		cut *= GameConfig.HOLD_DAMAGE_TAKEN  # 진형 사수: 대열을 굳게 지켜 덜 맞음
	elif atk.is_charging() and not (battle is SiegeBattle) and charge_works(def, broken):
		var impact := 1.0 if battle.field_map == null else battle.field_map.charge_impact(atk.pos, def.pos)  # 0 = 돌격할 수 없는 땅
		cut *= 1.0 + (GameConfig.CAVALRY_CHARGE_MULT - 1.0) * Weather.charge_mult(battle.weather) * impact  # 기병 돌격 (진창이면 덜) (사수 중인 창벽, 창병 정면, 숲·늪·구릉에서는 먹히지 않음)
	if def.cavalry and not atk.cavalry and not atk.archer:
		cut *= GameConfig.SPEAR_VS_CAVALRY  # 창병이 기병을 침 (긴 창으로 말을 찌름)
	if battle.field_map != null:
		cut *= battle.field_map.damage_mult(atk.pos, def.pos)  # 지형: 높은 곳·숲은 덜 맞고 늪·물속은 더 맞음
	cut *= BattleLine.taken_mult(battle, def, broken)  # 대열의 제자리를 지키는 십은 정면에서 덜 맞음
	cut *= BattleFormation.attack_mult(atk)  # 진형: 봉시진은 세게, 방진은 약하게 침
	var field := not (battle is SiegeBattle)
	for ai in atk_front:
		if def.alive_count == 0:
			return
		var di := def_pool[rng.randi() % def_pool.size()]
		if def.alive[di] == 0:
			continue
		var a_pow := power(store, atk, ai, atk_morale, today)
		var d_pow := power(store, def, di, def_morale, today)
		if field and atk.archer:
			a_pow *= GameConfig.ARCHER_MELEE_MULT  # 궁병은 맞붙으면 약함 (들판 전투만)
		if field and def.archer:
			d_pow *= GameConfig.ARCHER_MELEE_MULT
		var dmg := GameConfig.HIT_DAMAGE * 2.0 * a_pow / maxf(a_pow + d_pow, 0.01) * mult * cut * rng.randf_range(0.5, 1.5)
		def.hp[di] -= dmg
		atk.hits[ai] += 1
		atk.hp[ai] = maxf(atk.hp[ai] - GameConfig.FATIGUE_PER_TICK, 1.0)
		if def.hp[di] <= 0.0:
			battle.kill_member(def, di)


## 기병 돌격이 먹히는 상대인지: 궁병·기병, 또는 옆·뒤를 맞은 부대 (창병의 정면은 창벽이라 안 먹힘)
static func charge_works(def: BattleUnit, broken: bool) -> bool:
	if def.formation == BattleFormation.Kind.SQUARE:
		return false  # 방진에는 돌격이 안 먹힘
	return def.archer or def.cavalry or broken


## 한 사람(부대 u 의 i 번째)의 실전 전투력. morale_factor = 사기 배율 × 지휘 배율
static func power(store: PopulationStore, u: BattleUnit, i: int, morale_factor: float, today: int) -> float:
	var id := u.members[i]
	var p := StatModifiers.effective_might(store, id, today) * morale_factor \
			* lerpf(GameConfig.XP_RAW, 1.0, minf(store.experience[id] / GameConfig.XP_FULL, 1.0))
	if u.hp[i] <= GameConfig.EXHAUSTED_STAMINA:
		p *= GameConfig.EXHAUSTED_FACTOR
	return maxf(p, 0.1)


## 지휘관 전사 시 승계: 살아 있는 부대원 중 통솔 + 무력 합이 가장 높은 사람 (설계서 2-C 현장 임시 승격)
## u 는 백인단 (십을 주면 그 백인단). 십들의 지휘관 표시(commander)도 맞춤
static func choose_successor(world: World, u: BattleUnit) -> void:
	if u.parent != null:
		u = u.parent
	var store := world.store
	# 백부장 이상이 남아 있으면 그 사람이, 모두 전사했으면 계급이 모자라도 이어받음 (사용자 결정 2027-01-01)
	# 처음부터 자격 있는 사람이 없던 백인단은 그대로 빈자리 (앞장선 사람일 뿐)
	var had := u.acting or BattleCommand.can_lead(store, u.commander_id_any(), PopulationStore.Rank.CENTURION)
	var best := -1
	var best_score := -1.0
	for i in u.members.size():
		if u.alive[i] == 0:
			continue
		var id := u.members[i]
		var score := store.leadership[id] + store.might[id]
		if BattleCommand.can_lead(store, id, PopulationStore.Rank.CENTURION):
			score += 1000.0
		if score > best_score:
			best_score = score
			best = i
	u.commander = best
	u.acting = had and best_score < 1000.0
	u.chief = false  # 출정 때 정한 총지휘·천인장이 쓰러짐
	u.regent = false
	for sq in u.squads:
		sq.commander = sq.parent_idx.find(best) if best >= 0 else -1
