class_name AiWar
extends RefCounted
## AI 군주의 전쟁 판단. (Phase 4-④)
##
## 매달 한 번, 호전성 확률로 출정을 고민합니다. 한 번 출정했다고 정해진 기간을 쉬지 않습니다
## (사용자 결정 2027-01-02: "60일은 무조건 쉬는거야? 그럼 안되지"). 남는 병사와 식량이 있으면 여러 곳을 함께 칩니다.
##   - 후보: 내 도시와 길로 바로 이어진 다른 세력(또는 공백지) 도시
##   - 가까운 내 성부터 최대 AI_ATTACK_MAX_CITIES 곳의 병력을 모아 함께 보냄 (비슷한 때 닿는 성만, 2026-12-20)
##   - 보낼 병력 = 출발 도시 병사 × (1 - 남길 비율). 위협받는 도시는 더 많이 남김
##     성 살림 AI_WAR_RESERVE_DAYS 일분을 남기고 감당할 만큼만 (affordable, 2026-12-23)
##     단 치중대 수레·식량으로 꾸릴 수 있는 만큼만, 수송대가 닿지 못할 만큼 먼 곳은 후보에서 뺌 (Supply.reach_count)
##   - 수비 힘 = 목표 도시 병사(아는 만큼: Intel.believed_soldiers) × AiStrategy.defense_factor (지력 낮으면 AI_NAIVE_DEFENSE_FACTOR, 높으면 포위전을 알아 AI_BLOCKADE_DEFENSE_FACTOR)
##   - 보낼 병력 ÷ 수비 힘 이 (기준 - 호전성 × 감소폭) 이상이어야 출정
##     기회가 있으면 기준을 낮춤: 강할 때 큰 성·굶주린 성·빈집. 커진 이웃에는 다른 적과 싸우는 틈이 아니면 안 나섬 (AiOpportunity)
##   - 그래도 모자라거나 보급선이 너무 먼 곳: 수비가 AI_RAID_MAX_DEFENDERS 이하면 치중대만으로 닿는 성 하나가
##     수비 힘 × AI_RAID_RATIO 를 보내 닿자마자 강습 (_raid, 2026-12-20)
##   - 장기 판단(AiStrategy, 2026-12-21): 세력 지력이 높을수록 기준에 장기 배율을 곱함 (방어선·두 번째 전선·회복·빈집 위험)
##   - 그런 후보 중 "힘의 비율 × 목표 인구 ÷ 거리 ÷ 기회 배율" 이 큰 곳부터, 보낸 만큼 여력을 덜어 내며
##     남은 병사로도 기준을 넘는 곳을 차례로 모두 공격 (2027-01-02, 전에는 한 번에 한 곳)
## 이미 군대가 나가 있는 성도 더 보낼 수 있지만, 나간 병사까지 합친 수의 남길 비율은 늘 성에 남깁니다 (can_spare).
## 이미 노리는 목표, 다른 군대가 공성 중인 도시는 건너뜁니다.


static func plan(world: World, realm: RealmData) -> void:
	if world.today < GameConfig.AI_WAR_START_DAY:
		return
	# 쌓아 둔 재력이 넉넉하거나 그 재력으로 병사를 모아 두었으면 조용한 군주도 밖으로 눈을 돌림 (2026-12-24: 유언이 곡식 수십 년치를 쌓고도 나서지 않던 문제)
	var will := realm.aggression + GameConfig.AI_WAR_WEALTH_WILL * maxf(Recruitment.readiness(world, realm),
			Recruitment.wealth(world, PackedInt32Array(Realms.cities_of(world, realm.id))))
	if world.rng.randf() > will:
		return  # 이번 달은 싸우지 않기로 함
	var need := GameConfig.AI_ATTACK_RATIO_BASE - realm.aggression * GameConfig.AI_ATTACK_RATIO_AGGRESSION
	# 여기서 출정을 명하기 전까지는 세계가 바뀌지 않으므로, 되풀이되는 계산은 한 번만 하고 적어 둠
	ThinkMemo.begin()
	# 성마다 내보낼 수 있는 병사 (나가 있는 병사까지 쳐서 남길 몫을 셈, 위협받는 성은 더 남김)
	var spare := {}
	# 군을 현으로 나눈 곳은 집결지 하나로 봄: 흩어진 현 병사를 모두 합쳐 셈 (Commandery, 2026-12-23)
	for src in Commandery.bases_of(world, realm.id):
		var have := Commandery.soldiers(world, src)
		var keep := GameConfig.AI_GARRISON_KEEP_THREAT if threat_to(world, src) > have else GameConfig.AI_GARRISON_KEEP
		var count := mini(mini(can_spare(world, src, keep), have - KeyPorts.group_garrison(world, src)), affordable(world, src, GameConfig.AI_WAR_RESERVE_DAYS))
		count = count / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
		if count >= GameConfig.EXPEDITION_STEP:
			spare[src] = count
	var candidates := _candidates(world, realm.id)
	# 보급로 작전 (2026-12-26): 나루를 먼저 차지해야 먹일 수 있는 목표가 있으면 그 나루를 후보에 넣고 값어치를 올림
	var ops := AiOperation.plan(world, realm, candidates, need)
	for port: int in ops:
		if not candidates.has(port) and not world.diplomacy.friendly(world.cities[port].realm, realm.id) \
				and not _targeted(world, realm.id, port) and not world.war.besieged(port):
			candidates.append(port)
	# 출정 준비 (2026-12-21): 아직 못 치는 성 중 가장 탐나는 곳 앞에 병력을 모음 (AiDeploy)
	# 2026-12-22: 지력과 상관없이 모든 세력이 모음. 지력이 낮으면 장기 배율 없이 눈앞 이득으로 고를 뿐
	# (지력 낮은 큰 세력이 병력을 12개 성에 흩어 둔 채 20년 넘게 아무도 못 치던 문제)
	var wish_score := 0.0
	var wish_dst := -1
	var targets: Array = []  # 칠 수 있는 곳 [[점수, 성], ...]
	for dst in candidates:
		var w := _weigh(world, realm, dst, spare, need, ops)
		if w.wish > wish_score:
			wish_score = w.wish
			wish_dst = dst
		if w.score > 0.0:
			targets.append([w.score, dst])
	realm.ai_stage_target = wish_dst
	realm.ai_stage_city = _supplied_stage(world, realm.id, wish_dst) if wish_dst >= 0 else -1
	ThinkMemo.end()
	_mark_stockpile(world, realm)
	# 점수가 높은 곳부터 보냄. 한 곳에 보낼 때마다 여력이 줄므로 다음 곳은 남은 병사로 다시 따져 봄 (2027-01-02)
	targets.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	for t in targets:
		if spare.is_empty():
			return
		ThinkMemo.begin()  # 앞의 출정으로 세계가 바뀌었으니 쪽지를 새로 씀
		var w := _weigh(world, realm, t[1], spare, need, ops)
		ThinkMemo.end()
		if w.score > 0.0:
			_send(world, realm, t[1], w, spare)


## 목표 하나를 따져 봄: {"wish": 출정 준비를 할 만한 정도, "score": 칠 만한 정도(0 = 안 침), "plan": _gather 꼴의 병력,
## "assault": 바로 강습, "reasons": 기회 이름}
static func _weigh(world: World, realm: RealmData, dst: int, spare: Dictionary, need: float, ops: Dictionary) -> Dictionary:
	var out := {"wish": 0.0, "score": 0.0, "plan": [], "assault": false, "reasons": PackedStringArray()}
	var target := world.cities[dst]
	# 기회 (2026-12-20 사용자 결정): 강할 때 큰 성·굶주린 성·빈집이면 기준을 낮추고, 커진 이웃에는 혼자 안 나섬
	var opp := AiOpportunity.assess(world, realm, dst)
	if opp.blocked:
		return out
	# 수비 병력은 아는 만큼만 (정보망·척후로 알면 실제, 아니면 기억·어림, Phase 4-⑥)
	var believed := Intel.believed_soldiers(world, realm.id, dst)
	if opp.defense_cap >= 0.0:
		believed = minf(believed, opp.defense_cap)  # 빈집: 지금 남은 병사만
	believed += _sibling_help(world, realm.id, dst)  # 같은 군의 다른 현에서 모여 올 구원 병력 (2026-12-23)
	believed += Militia.believed_extra(target, believed)  # 병사가 없는(또는 주인 없는) 성은 민병도 수비로 셈 (2026-12-23)
	# 여러 성의 병력을 모음 (2026-12-20: 성 하나로만 치다 큰 세력도 멈추던 문제). 치중대·수송대로 먹일 수 있는 만큼만
	var gathered := _gather(world, spare, dst)
	var total := _total(gathered)
	var defense := believed * AiStrategy.defense_factor(realm)
	var ratio := total / maxf(defense, 1.0)
	# 장기 판단 (2026-12-21): 지력이 높을수록 방어선·두 번째 전선·회복·빈집 위험을 따져 기준을 올리거나 내림
	var strat := AiStrategy.assess(world, realm, dst, gathered if not gathered.is_empty() else _raid(world, spare, dst, believed), believed)
	var bar: float = need * opp.mult * strat.mult * (GameConfig.AI_OP_BAR_MULT if ops.has(dst) else 1.0)
	var worth: float = target.census.population + 1000 + (ops[dst].worth if ops.has(dst) else 0.0)
	var robbed := ConvoyRaids.lost_to(world, realm.id, dst)  # 우리 수송대를 덮친 성은 먼저 치려 함 (2027-01-01)
	if robbed > 0.0:
		worth += minf(robbed * GameConfig.AI_RAIDER_WORTH_PER_FOOD, GameConfig.AI_RAIDER_WORTH_MAX)
		bar *= GameConfig.AI_RAIDER_BAR_MULT
	if _supplied_stage(world, realm.id, dst) >= 0:
		out.wish = worth / maxf(defense, 100.0) / opp.mult / strat.mult
	if total < min_army(target) or ratio < bar:
		# 오래 포위할 보급선은 안 되지만 수비가 아주 적으면: 치중대만 끌고 가 닿자마자 치는 짧은 출정 (2026-12-20, 장안 문제)
		gathered = _raid(world, spare, dst, believed)
		total = _total(gathered)
		if total < min_army(target):
			return out
		ratio = total / maxf(believed * GameConfig.AI_SIEGE_DEFENSE_FACTOR, 1.0)
		if ratio < GameConfig.AI_RAID_RATIO * strat.mult:
			return out  # 장기로 보면 안 칠 곳
		out.assault = true
	else:
		gathered = _trim(gathered, maxi(min_army(target), ceili(defense * bar * GameConfig.AI_SEND_MARGIN)))
	# 기회가 클수록(기준이 많이 낮아질수록), 가까울수록, 클수록 먼저 고름
	out.score = minf(ratio, 4.0) * worth / maxf(gathered[0][2], 1) / opp.mult / strat.mult
	out.plan = gathered
	out.reasons = opp.reasons.duplicate()
	if ops.has(dst):
		out.reasons.append("%s(으)로 가는 뱃길 보급로를 열려고" % world.cities[ops[dst].goal].name)
	if robbed > 0.0:
		out.reasons.append("우리 수송대를 습격하는 성이라")
	if out.assault:
		out.reasons.append("수비가 적어 바로 강습")
	return out


## 모은 병력에서 want 명까지만 씀 (가까운 성부터). 이길 만큼만 보내고 나머지는 다른 곳에 쓰려고 (2027-01-02)
static func _trim(plan: Array, want: int) -> Array:
	var out: Array = []
	var left := ceili(float(want) / GameConfig.EXPEDITION_STEP) * GameConfig.EXPEDITION_STEP
	for item in plan:
		if left <= 0:
			break
		var n := mini(item[1], left)
		out.append([item[0], n, item[2]])
		left -= n
	return out


## _weigh 의 계획대로 출정시키고, 보낸 만큼 spare 에서 덜어 냄
static func _send(world: World, realm: RealmData, dst: int, w: Dictionary, spare: Dictionary) -> void:
	var sent := 0
	for item in w.plan:
		var count: int = item[1]
		# 기병: 가진 말 한도 안에서 AI_CAVALRY_SHARE, 궁병: AI_ARCHER_SHARE (10명 단위, 사용자 결정 2026-12-13: 병종)
		var cavalry := int(count * GameConfig.AI_CAVALRY_SHARE)
		var archers := roundi(count * GameConfig.AI_ARCHER_SHARE / GameConfig.EXPEDITION_MIN) * GameConfig.EXPEDITION_MIN
		if Expedition.dispatch(world, item[0], count, dst, true, -1, cavalry, archers, w.assault,
				RiverMarch.worth(world, item[0], dst, count, cavalry)) != null:
			sent += count
			spare[item[0]] -= count
			if spare[item[0]] < GameConfig.EXPEDITION_STEP:
				spare.erase(item[0])
	if sent <= 0:
		return
	var why := (" (기회: %s)" % ", ".join(w.reasons)) if not w.reasons.is_empty() else ""
	if w.plan.size() > 1 or why != "":
		world.war.add_log(world, "%s, %d개 성에서 %d명을 모아 %s을(를) 침%s" % [realm.name, w.plan.size(), sent,
				world.cities[dst].name, why])


## 이 집결지에서 더 내보낼 수 있는 병사: 이미 출정해 있는 병사까지 합친 수의 keep 은 성에 남김 (2027-01-02)
static func can_spare(world: World, base: int, keep: float) -> int:
	var have := Commandery.soldiers(world, base)
	var away := 0
	for a in world.war.armies:
		if a.home_city == base and a.mission == Army.Mission.ATTACK and not a.is_convoy():
			away += a.alive_count()
	return maxi(int(have - (have + away) * keep), 0)


## 준비 성(ai_stage_city)의 묶음에만 군량 모으기를 켬 → 매달 1일 뒤쪽 성들이 군량을 날라 옴 (FoodRelief.stock_up, 2026-12-24)
static func _mark_stockpile(world: World, realm: RealmData) -> void:
	var stage := Commandery.base(world, realm.ai_stage_city) if realm.ai_stage_city >= 0 else -1
	for b in Commandery.bases_of(world, realm.id):
		for c in Commandery.group(world, b):
			world.cities[c].policy["stockpile"] = b == stage


## dst 를 치러 갈 때 병력을 모을 내 성: dst 와 길로 맞닿은 내 성 중 길이 가장 짧은 성 (없으면 -1)
static func stage_for(world: World, realm_id: int, dst: int) -> int:
	var best := -1
	var best_days := INF
	for c in world.cities[dst].neighbors:
		if world.cities[c].realm != realm_id:
			continue
		var d := Realms.route_days(world, c, dst)
		if d >= 0 and d < best_days:
			best_days = d
			best = c
	return Commandery.base(world, best) if best >= 0 else -1


## 목표 성과 같은 군·같은 주인인 다른 현들의 병사 × AI_SIBLING_HELP_SHARE: 성을 둘러싸면 그 병사들이 모여 구하러 옴
static func _sibling_help(world: World, me: int, dst: int) -> float:
	var target := world.cities[dst]
	if target.seat < 0 or target.realm == RealmData.NONE:
		return 0.0
	var n := 0.0
	for c in Commandery.group(world, dst):
		if c != dst:
			n += Intel.believed_soldiers(world, me, c)
	return n * GameConfig.AI_SIBLING_HELP_SHARE


## 보급선이 닿는 준비 성 (stage_for 가 수송대로 dst 까지 먹일 수 있는 길이면 그 성, 아니면 -1)
static func _supplied_stage(world: World, realm_id: int, dst: int) -> int:
	var stage := stage_for(world, realm_id, dst)
	return stage if stage >= 0 and Supply.line_ok(world, stage, dst) else -1


## 칠 만한 성: 내 성과 길(배가 있으면 뱃길도)로 바로 이어진, 우리 편이 아니고 아직 노리지 않았고 포위되지 않은 성
static func _candidates(world: World, realm_id: int) -> Array[int]:
	var out: Array[int] = []
	var seen := {}
	for c in Realms.cities_of(world, realm_id):
		var near: Array[int] = world.cities[c].neighbors.duplicate()
		if world.cities[c].boats > 0:
			near.append_array(Waterways.neighbors(world, c))  # 배가 있으면 강으로 바로 닿는 나루도 (2026-12-25)
		for dst in near:
			if seen.has(dst):
				continue
			seen[dst] = true
			var target := world.cities[dst]
			if world.diplomacy.friendly(target.realm, realm_id) or _targeted(world, realm_id, dst) \
					or world.war.besieged(dst):
				continue
			out.append(dst)
	return out


## dst 를 칠 병력 모으기: 가까운 성부터 최대 AI_ATTACK_MAX_CITIES 곳, 가장 가까운 성보다 AI_ATTACK_JOIN_DAYS 일 넘게
## 먼 성은 빼서 비슷한 때 닿게 함. 돌려주는 값 = [[성, 병사 수, 길 일수], ...] (가까운 순)
static func _gather(world: World, spare: Dictionary, dst: int) -> Array:
	var near: Array = []
	for src in spare:
		var route := Realms.route_days(world, src, dst)
		if route < 0:
			continue
		var n := Supply.reach_count(world, src, dst, spare[src])
		n = n / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
		# 배가 넉넉하면 배로: 더 빨리 닿거나, 수레로 못 갈 만큼 많이 감 (RiverMarch, 2026-12-25)
		var river := RiverMarch.plan(world, src, dst)
		if not river.is_empty():
			var by_boat := mini(RiverMarch.max_men(world, src, river, spare[src], GameConfig.AI_CAVALRY_SHARE), int(Supply.flow_soldiers(world, src, dst)))
			by_boat = by_boat / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
			if by_boat >= maxi(n, GameConfig.EXPEDITION_STEP) and RiverMarch.worth(world, src, dst, by_boat, int(by_boat * GameConfig.AI_CAVALRY_SHARE)):
				n = by_boat
				route = minf(route, river.days * GameConfig.CART_SPEED_FACTOR)
		if n >= GameConfig.EXPEDITION_STEP:
			near.append([src, n, route + Muster.days(world, src, Commandery.group(world, src))])
	near.sort_custom(func(x: Array, y: Array) -> bool: return x[2] < y[2])
	var out: Array = []
	for item in near:
		if out.size() >= GameConfig.AI_ATTACK_MAX_CITIES or item[2] > near[0][2] + GameConfig.AI_ATTACK_JOIN_DAYS:
			break
		out.append(item)
	return out


## 기습 강습할 병력: 수비 힘 × AI_RAID_RATIO (최소 AI_MIN_ARMY) 를 치중대만으로 꾸릴 수 있는 가장 가까운 성 하나.
## 수송대 흐름은 따지지 않음(닿자마자 침). 수비가 AI_RAID_MAX_DEFENDERS 를 넘으면 안 함. 돌려주는 값은 _gather 와 같은 꼴
static func _raid(world: World, spare: Dictionary, dst: int, believed: float) -> Array:
	if believed > GameConfig.AI_RAID_MAX_DEFENDERS:
		return []
	var size := maxi(min_army(world.cities[dst]), ceili(believed * GameConfig.AI_SIEGE_DEFENSE_FACTOR * GameConfig.AI_RAID_RATIO))
	size = ceili(float(size) / GameConfig.EXPEDITION_STEP) * GameConfig.EXPEDITION_STEP
	var best: Array = []
	for src in spare:
		if spare[src] < size:
			continue
		var days := Realms.route_days(world, src, dst)
		if days < 0 or Supply.train_count(world, src, days, size) < size:
			continue
		if best.is_empty() or days < best[0][2]:
			best = [[src, size, days]]
	return best


## 이 성을 치러 갈 때 최소 병력. 현은 지키는 사람이 몇십 명이라 백인단 하나로도 나섬 (2026-12-23)
static func min_army(target: CityData) -> int:
	return GameConfig.AI_MIN_ARMY if target.seat < 0 else GameConfig.AI_MIN_ARMY_COUNTY


static func _total(plan: Array) -> int:
	var t := 0
	for item in plan:
		t += item[1]
	return t


## 이 성(과 함께 병사를 모으는 현들) 비축으로 감당할 수 있는 출정 병사 수: 살림 reserve_days 일분을 남기고, 출정 비용과 AI_CAMPAIGN_DAYS 일 군량까지 셈 (2026-12-23)
static func affordable(world: World, city_id: int, reserve_days: float) -> int:
	var spare := 0.0
	for c in Commandery.group(world, city_id):
		spare += world.cities[c].food - FoodRelief.daily_need(world.cities[c]) * reserve_days
	return maxi(int(spare / FoodRelief.campaign_food(GameConfig.AI_CAMPAIGN_DAYS)), 0)


## AI 출정 병사 1명당 드는 출정 비용 식량 (기병·궁병 섞는 비율로 어림)
static func _food_per_soldier() -> float:
	return GameConfig.DISPATCH_FOOD_PER_SOLDIER + GameConfig.CAVALRY_FOOD_EXTRA * GameConfig.AI_CAVALRY_SHARE \
			+ GameConfig.ARCHER_FOOD_EXTRA * GameConfig.AI_ARCHER_SHARE


## 이 도시를 노릴 수 있는 적의 힘: 이웃 다른 세력 도시 병사 × AI_NEIGHBOR_THREAT_SHARE + 이 도시로 오는 적군
## 군을 현으로 나눈 곳은 묶음(Commandery.group) 단위로 봄: 내 현들과 맞닿은 적 묶음의 병사를 한 번씩만 셈 (2026-12-23)
static func threat_to(world: World, city_id: int) -> float:
	var key := ["위협", city_id]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var city := world.cities[city_id]
	var t := 0.0
	var mine := Commandery.group(world, city_id)
	var counted := {}
	for c in mine:
		var near: Array[int] = world.cities[c].neighbors.duplicate()
		if not KeyPorts.info(world, c).is_empty():
			near.append_array(Waterways.neighbors(world, c))  # 요충지 나루는 배로 올 적도 셈 (2026-12-26)
		for n in near:
			var other := world.cities[n]
			# 동맹의 국경은 위협으로 보지 않음 → 그 도시 병력을 다른 전선에 씀 (Phase 4-⑥)
			if world.diplomacy.friendly(other.realm, city.realm) or other.realm == RealmData.NONE:
				continue
			for e in Commandery.group(world, n):
				if not counted.has(e):
					counted[e] = true
					t += Intel.believed_soldiers(world, city.realm, e) * GameConfig.AI_NEIGHBOR_THREAT_SHARE
	for a in world.war.armies:
		if not world.diplomacy.friendly(a.realm, city.realm) and a.mission == Army.Mission.ATTACK and mine.has(a.target_city) \
				and Intel.sees_threat(world, city.realm, a):  # 알아챈 적군만
			t += a.alive_count()
	return ThinkMemo.keep(key, t)


static func _targeted(world: World, realm_id: int, city_id: int) -> bool:
	for a in world.war.armies:
		if a.realm == realm_id and a.mission == Army.Mission.ATTACK and a.target_city == city_id:
			return true
	return false
