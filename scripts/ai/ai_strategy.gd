class_name AiStrategy
extends RefCounted
## AI 군주의 장기 판단 (사용자 결정 2026-12-21: 딱딱한 제한 대신, 지력에 따라 멀리 내다보는 판단).
##
## [세력 지력] 군주와 높은 문관(모사가 높은 순 AI_COUNCIL_SIZE 명)의 모사를 직위로 가중 평균 (군주 AI_WISDOM_RULER_WEIGHT,
##   문관은 순서대로 AI_COUNCIL_WEIGHTS, 충성 LOYALTY_COUNCIL_MIN 이상만 — 빼앗은 성의 모사는 마음을 열어야 셈). 매달 AI 가 생각하기 전에 update_wisdom 이 RealmData.ai_wisdom 에 적음.
##   지력 → 내다보는 힘 foresight (AI_WISDOM_MIN 이하 0 ~ AI_WISDOM_FULL 이상 1).
## [장기 점수] 출정 후보마다 AiWar 의 눈앞 판단(병력비 ≥ 기준 × 기회 배율)에 장기 배율을 한 번 더 곱함:
##   배율 = 1 + foresight × (방어선 + 두 번째 전선 - 주적 집중 + 회복 기간 + 빈집 위험 - 얻는 사람)
##   - 방어선: 이 성을 얻으면 맞닿는 적 성이 몇 개 늘어나는지 (내 성 수 대비)
##   - 두 번째 전선: 이미 싸우는 주적(최근 AI_MAIN_ENEMY_DAYS 안에 싸운 가장 센 세력)이 있는데 딴 세력을 침 (주적 국력 ÷ 내 국력)
##   - 주적 집중: 그 주적의 성을 치면 덜어 줌 (한 세력과 끝장을 보는 편이 이득)
##   - 회복 기간: 잃을 병사(수비 × AI_EXPECTED_LOSS_PER_DEFENDER) ÷ 한 해에 다시 뽑을 병사(인구 × AI_RECRUIT_PER_YEAR) ÷ AI_RECOVERY_REF_YEARS
##   - 빈집 위험: 보내서 새로 생기는 수비 부족(그 성을 노리는 적 AiWar.threat_to 대비, 치러 가는 성 몫은 뺌) ÷ 그 위협
##   - 얻는 사람: 목표 성 인구 ÷ 내 인구 (흡수할 사람이 많으면 덜어 줌)
##   지력이 낮으면 각 항목에 AI_JUDGE_NOISE × (1 - foresight) 만큼 오차가 끼고, foresight 가 0 이면 눈앞 이득만 봄.
## 배율은 AI_STRATEGY_MULT_MIN ~ AI_STRATEGY_MULT_MAX.
## 또 지력이 높을수록 성 수비를 덜 두려워함 (defense_factor: 포위전이면 성벽이 싸우지 않음). 플레이어와 같은 정보만 씀 (남의 병력은 Intel 로 아는 만큼).

## 모든 세력의 지력을 다시 셈 (매달 한 번, 인구 명부를 한 번 훑음)
static func update_wisdom(world: World) -> void:
	var store := world.store
	var by_realm := {}  # 세력 → 문관 모사 목록
	var role := store.role
	var alive := store.alive
	var city := store.city_id
	var army := store.army_id
	var politics := store.politics
	var judge := PackedFloat32Array()
	for realm in world.realms:
		judge.append(Patronage.judgment(world, realm.id))
	for id in store.special_ids():
		if alive[id] == 0 or role[id] != PopulationStore.Role.OFFICIAL or army[id] >= 0:
			continue
		if not Loyalty.counsels(store, id):
			continue  # 아직 마음을 열지 않은 문관은 계책을 내지 않음 (2026-12-22)
		var r: int = world.cities[city[id]].realm
		if r < 0:
			continue
		if not by_realm.has(r):
			by_realm[r] = []
		# 참모 고르기 (2026-12-22, Patronage): 용인술 높은 군주는 모사 순, 낮은 군주는 아첨·운 순으로 곁에 둠
		var score := Patronage.blend(judge[r], politics[id], Patronage.steady_favor(store, id))
		by_realm[r].append(Vector2(score, politics[id]))
	for realm in world.realms:
		var list: Array = by_realm.get(realm.id, [])
		list.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x > y.x)
		var council := []
		for v in list.slice(0, GameConfig.AI_COUNCIL_WEIGHTS.size()):
			council.append(v.y)
		realm.ai_wisdom = wisdom_of(world, realm, council, true)


## 군주와 문관 모사 목록으로 세력 지력 (가중 평균). 아무도 없으면 0
## presorted 면 officials 를 이미 고른 순서(참모 자리 순)대로 씀
static func wisdom_of(world: World, realm: RealmData, officials: Array, presorted: bool = false) -> float:
	if not presorted:
		officials.sort()
		officials.reverse()
	var sum := 0.0
	var weight := 0.0
	var rid := realm.ruler_id
	if rid >= 0 and rid < world.store.size() and world.store.alive[rid] == 1:
		sum += world.store.politics[rid] * GameConfig.AI_WISDOM_RULER_WEIGHT
		weight += GameConfig.AI_WISDOM_RULER_WEIGHT
	for i in mini(officials.size(), GameConfig.AI_COUNCIL_WEIGHTS.size()):
		sum += float(officials[i]) * GameConfig.AI_COUNCIL_WEIGHTS[i]
		weight += GameConfig.AI_COUNCIL_WEIGHTS[i]
	return sum / weight if weight > 0.0 else 0.0


## 지력 → 내다보는 힘 (0~1)
static func foresight(realm: RealmData) -> float:
	return clampf((realm.ai_wisdom - GameConfig.AI_WISDOM_MIN) / (GameConfig.AI_WISDOM_FULL - GameConfig.AI_WISDOM_MIN), 0.0, 1.0)


## 성 수비 병사를 몇 배로 볼지: 지력이 높을수록 포위(굶기기)로 떨어뜨릴 수 있음을 알아 덜 두려워함
## 2026-12-22: 지력이 낮아도 AI_NAIVE_DEFENSE_FACTOR (전에는 강습 시절 값 AI_SIEGE_DEFENSE_FACTOR 2.0이라
## 지력 낮은 큰 세력이 병사 1.3배로는 아무 성도 못 쳐 전쟁이 멈춤. 지금은 도착하면 포위가 기본)
static func defense_factor(realm: RealmData) -> float:
	return lerpf(GameConfig.AI_NAIVE_DEFENSE_FACTOR, GameConfig.AI_BLOCKADE_DEFENSE_FACTOR, foresight(realm))


## 출정 후보 하나의 장기 배율. plan = [[출발 성, 병사, 길 일수], ...], believed = 아는 수비 병력
## 돌려주는 값 {"mult": 기준에 곱할 값, "terms": 항목별 값(로그·점검용)}
static func assess(world: World, me: RealmData, dst: int, plan: Array, believed: float) -> Dictionary:
	var f := foresight(me)
	var out := {"mult": 1.0, "terms": {}}
	if f <= 0.0:
		return out  # 지력이 너무 낮음: 눈앞 이득만
	var target := world.cities[dst]
	var mine := AiOpportunity.realm_power(world, me.id, me.id)
	var my_pop := _people(world, me.id)
	var t := {}
	t["방어선"] = _frontier_growth(world, me.id, dst)
	var enemy := main_enemy(world, me.id)
	t["두 번째 전선"] = 0.0
	t["주적 집중"] = 0.0
	if enemy >= 0 and target.realm != enemy:
		t["두 번째 전선"] = clampf(AiOpportunity.realm_power(world, me.id, enemy) / maxf(mine, 1.0), 0.0, 2.0)
	elif enemy >= 0:
		t["주적 집중"] = 1.0
	var loss := believed * GameConfig.AI_EXPECTED_LOSS_PER_DEFENDER
	t["회복 기간"] = loss / maxf(my_pop * GameConfig.AI_RECRUIT_PER_YEAR, 1.0) / GameConfig.AI_RECOVERY_REF_YEARS
	# 빈집 위험: 보내서 새로 생기는 수비 부족 ÷ 그 성들을 노리는 위협 (원래 모자랐던 몫은 출정 탓이 아님)
	var added := 0.0
	var threat_sum := 0.0
	for item in plan:
		var src: int = item[0]
		var have := float(Commandery.soldiers(world, src))
		var threat := AiWar.threat_to(world, src)
		if Commandery.borders(world, src, dst):
			# 치러 가는 성의 병사는 제 성을 지키느라 내 빈집을 못 노림
			threat = maxf(threat - Intel.believed_soldiers(world, me.id, dst) * GameConfig.AI_NEIGHBOR_THREAT_SHARE, 0.0)
		added += maxf(threat - (have - int(item[1])), 0.0) - maxf(threat - have, 0.0)
		threat_sum += threat
	t["빈집 위험"] = minf(added / maxf(threat_sum, 1.0), 2.0)
	t["얻는 사람"] = minf(float(target.census.population) / maxf(my_pop, 1.0), 2.0)
	# 지력이 낮을수록 판단에 오차
	var sd := GameConfig.AI_JUDGE_NOISE * (1.0 - f)
	if sd > 0.0:
		for k in t:
			t[k] = t[k] * maxf(1.0 + world.rng.randfn(0.0, sd), 0.0)
	var p: float = GameConfig.AI_W_FRONTIER * t["방어선"] + GameConfig.AI_W_SECOND_FRONT * t["두 번째 전선"] \
			- GameConfig.AI_W_FOCUS * t["주적 집중"] + GameConfig.AI_W_RECOVERY * t["회복 기간"] \
			+ GameConfig.AI_W_HOME_RISK * t["빈집 위험"] - GameConfig.AI_W_PRIZE * t["얻는 사람"]
	out.mult = clampf(1.0 + f * p, GameConfig.AI_STRATEGY_MULT_MIN, GameConfig.AI_STRATEGY_MULT_MAX)
	out.terms = t
	return out


## 주적: 최근 AI_MAIN_ENEMY_DAYS 안에 싸운 세력 중 가장 센 세력 (없으면 -1)
static func main_enemy(world: World, me: int) -> int:
	var key := ["주적", me]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var best := -1
	var best_power := 0.0
	for r in world.realms:
		if r.id == me or Realms.cities_of(world, r.id).is_empty():
			continue
		if world.today - world.diplomacy.last_war_day(me, r.id) > GameConfig.AI_MAIN_ENEMY_DAYS:
			continue
		var p := AiOpportunity.realm_power(world, me, r.id)
		if best < 0 or p > best_power:
			best = r.id
			best_power = p
	return ThinkMemo.keep(key, best)


## 이 성을 얻으면 맞닿는 적 성(공백지 제외)이 얼마나 늘어나는지 ÷ 내 성 수 (줄면 음수, 최소 -1)
static func _frontier_growth(world: World, me: int, dst: int) -> float:
	var before := _hostile_border(world, me)
	var grown := -1 if before.has(dst) else 0  # 얻은 성은 이제 적 성이 아님
	for n in world.cities[dst].neighbors:
		var r := world.cities[n].realm
		if r != me and r != RealmData.NONE and not world.diplomacy.friendly(r, me) and not before.has(n):
			grown += 1
	return maxf(float(grown) / maxf(Realms.count_of(world, me), 1), -1.0)


## 내 성들과 길로 맞닿은 적 성들 (성 번호 → true)
static func _hostile_border(world: World, me: int) -> Dictionary:
	var key := ["맞닿은 적", me]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var seen := {}
	for c in Realms.cities_of(world, me):
		for n in world.cities[c].neighbors:
			var r := world.cities[n].realm
			if r != me and r != RealmData.NONE and not world.diplomacy.friendly(r, me):
				seen[n] = true
	return ThinkMemo.keep(key, seen)


## 세력의 인구 합 (지난 인구 조사 기준)
static func _people(world: World, me: int) -> int:
	var key := ["인구", me]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var n := 0
	for c in world.cities:
		if c.realm == me:
			n += int(c.census.population)
	return ThinkMemo.keep(key, n)
