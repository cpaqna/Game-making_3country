class_name AiOpportunity
extends RefCounted
## AI 군주가 "기회"를 보고 출정하는 판단 (2026-12-20, 사용자 결정).
##
## 싸움은 손해가 크니 평소에는 넉넉히 이길 때만 나서지만(AiWar 의 기준), 이런 때는 기준을 낮춰 나섬:
##   ① 강할 때 큰 먹잇감: 내 국력이 상대 세력보다 AI_DOMINANT_RATIO 배 이상이고, 목표 성 인구가 AI_PRIZE_POPULATION 이상
##      (쉽게 이기고 흡수할 사람이 많음) → 기준 × AI_OPP_DOMINANT_MULT
##   ② 굶주린 성: 아는 성(정보망 안)의 비축이 AI_OPP_HUNGER_DAYS 일분보다 적거나 백성 굶주림이 AI_OPP_HUNGER_LEVEL 이상
##      (포위하면 금방 떨어짐) → 기준 × AI_OPP_HUNGER_MULT
##   ③ 빈집: 그 성의 군대가 출정해 나가 있어 성안 병력의 AI_OPP_EMPTY_SHARE 이상이 비었음 → 기준 × AI_OPP_EMPTY_MULT,
##      수비 병력은 지금 성에 남은 만큼으로 셈
## [커진 이웃] 상대 세력의 국력이 내 국력의 AI_BIG_NEIGHBOR_RATIO 배를 넘으면 혼자서는 나서지 않음.
##   다만 그 세력이 다른 적과 싸우는 중(군대가 나가 있거나 성이 남에게 포위됨)이면 그 틈을 노릴 수 있음.
##   그 세력이 내 국력의 AI_TOO_STRONG_RATIO 배를 넘으면 빈집이라도 치지 않음 (쳐 봐야 곧 다시 빼앗김, 사용자 2026-12-20).
## ④ 강한 이웃(내 국력의 AI_BIG_NEIGHBOR_RATIO 배 이상)이 다른 적과 싸우느라 바쁘면, 그 틈에 나보다 약한 세력을 침
##    → 기준 × AI_OPP_GAP_MULT (역사: 강자가 다른 곳에 묶인 사이 약소 세력을 아우름)
## 국력 = 성의 병사(남의 성은 아는 만큼: Intel.believed_soldiers) + 들판에 나가 있는 군대 병사.


## 목표 성 하나를 평가: {"blocked": 나서지 않음, "mult": 기준에 곱할 값, "defense_cap": 빈집이면 지금 남은 병사(-1 = 없음),
## "reasons": 기회 이름 목록}
static func assess(world: World, me: RealmData, dst: int) -> Dictionary:
	var target := world.cities[dst]
	var out := {"blocked": false, "mult": 1.0, "defense_cap": -1.0, "reasons": PackedStringArray()}
	var mine := realm_power(world, me.id, me.id)
	var theirs := realm_power(world, me.id, target.realm) if target.realm != RealmData.NONE else 0.0
	var busy := target.realm != RealmData.NONE and is_busy(world, target.realm)
	# 너무 강한 세력: 빈집이라도 치지 않음 (쳐 봐야 곧 다시 빼앗김)
	if theirs > mine * GameConfig.AI_TOO_STRONG_RATIO:
		out.blocked = true
		return out
	# 커진 이웃: 혼자서는 안 나섬. 싸울 만한 차이이고 다른 적과 싸우는 틈이면 예외
	if theirs > mine * GameConfig.AI_BIG_NEIGHBOR_RATIO and not busy:
		out.blocked = true
		return out
	# ④ 강한 이웃이 다른 적과 싸우느라 바쁜 틈: 나보다 약한 세력을 칠 기회 (뒤를 걱정할 일이 적음)
	if theirs < mine and strong_neighbor_busy(world, me.id, mine):
		out.mult *= GameConfig.AI_OPP_GAP_MULT
		out.reasons.append("강한 이웃이 바쁜 틈")
	# ① 강할 때 큰 먹잇감
	if mine >= theirs * GameConfig.AI_DOMINANT_RATIO and target.census.population >= (GameConfig.AI_PRIZE_POPULATION if target.seat < 0 else GameConfig.AI_PRIZE_POPULATION_COUNTY):
		out.mult *= GameConfig.AI_OPP_DOMINANT_MULT
		out.reasons.append("강한 국력·큰 성")
	# ② 굶주린 성 (정보망 안에서 아는 성만)
	if Intel.knows_city(world, me.id, dst) and (target.food_reserve_days() < GameConfig.AI_OPP_HUNGER_DAYS
			or target.civil_hunger >= GameConfig.AI_OPP_HUNGER_LEVEL):
		out.mult *= GameConfig.AI_OPP_HUNGER_MULT
		out.reasons.append("굶주린 성")
	# ③ 빈집: 그 성 군대가 나가 있음 (출정은 눈에 띄니 다 안다고 봄)
	var away := armies_away_from(world, dst)
	if away > 0 and away >= GameConfig.AI_OPP_EMPTY_SHARE * (away + target.census.soldiers):
		out.mult *= GameConfig.AI_OPP_EMPTY_MULT
		out.defense_cap = target.census.soldiers
		out.reasons.append("빈집")
	elif busy and theirs > mine * GameConfig.AI_BIG_NEIGHBOR_RATIO:
		out.reasons.append("큰 세력이 다른 적과 싸우는 틈")
	return out


## 내 이웃(내 성과 길로 이어진 성의 주인) 중 강한 세력이 다른 적과 싸우느라 바쁜지
static func strong_neighbor_busy(world: World, me: int, mine: float) -> bool:
	var key := ["바쁜 이웃", me]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var seen := {}
	for c in Realms.cities_of(world, me):
		for n in world.cities[c].neighbors:
			var r := world.cities[n].realm
			if r == me or r == RealmData.NONE or seen.has(r):
				continue
			seen[r] = true
			if realm_power(world, me, r) > mine * GameConfig.AI_BIG_NEIGHBOR_RATIO and is_busy(world, r):
				return ThinkMemo.keep(key, true)
	return ThinkMemo.keep(key, false)


## viewer 가 보는 realm 의 국력: 성 병사(자기 세력은 실제, 남은 아는 만큼) + 들판의 군대 병사
static func realm_power(world: World, viewer: int, realm: int) -> float:
	var key := ["국력", viewer, realm]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var p := 0.0
	for c in Realms.cities_of(world, realm):
		p += world.cities[c].census.soldiers if realm == viewer else Intel.believed_soldiers(world, viewer, c)
	for a in world.war.armies:
		if a.realm == realm and not a.is_convoy() and a.state != Army.State.DONE:
			p += a.alive_count()
	return ThinkMemo.keep(key, p)


## 이 세력이 다른 적과 싸우는 중인지: 공격하러 나간 군대가 있거나, 그 세력 성이 포위·강습당하고 있음
static func is_busy(world: World, realm: int) -> bool:
	var key := ["전쟁 중", realm]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	for a in world.war.armies:
		if a.realm == realm and not a.is_convoy() and not a.sally and a.mission == Army.Mission.ATTACK \
				and a.state != Army.State.DONE and world.cities[a.target_city].realm != realm:
			return ThinkMemo.keep(key, true)
	for c in Realms.cities_of(world, realm):
		if world.war.besieged(c):
			return ThinkMemo.keep(key, true)
	return ThinkMemo.keep(key, false)


## 이 성에서 나가 있는 군대 병사 수 (공격하러 나간 군대만, 출격대 제외)
static func armies_away_from(world: World, city_id: int) -> int:
	var n := 0
	var owner := world.cities[city_id].realm
	for a in world.war.armies:
		if a.home_city == city_id and a.realm == owner and not a.is_convoy() and not a.sally \
				and a.mission == Army.Mission.ATTACK and a.state != Army.State.DONE:
			n += a.alive_count()
	return n
