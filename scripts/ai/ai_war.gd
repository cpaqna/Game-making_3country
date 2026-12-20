class_name AiWar
extends RefCounted
## AI 군주의 전쟁 판단. (Phase 4-④)
##
## 매달 한 번, 출정을 쉬는 기간이 아니면 호전성 확률로 출정을 고민합니다.
##   - 후보: 내 도시와 길로 바로 이어진 다른 세력(또는 공백지) 도시
##   - 보낼 병력 = 출발 도시 병사 × (1 - 남길 비율). 위협받는 도시는 더 많이 남김
##     단 치중대 수레·식량으로 꾸릴 수 있는 만큼만, 수송대가 닿지 못할 만큼 먼 곳은 후보에서 뺌 (Supply.reach_count)
##   - 수비 힘 = 목표 도시 병사(아는 만큼: Intel.believed_soldiers) × AI_SIEGE_DEFENSE_FACTOR (성벽·해자)
##   - 보낼 병력 ÷ 수비 힘 이 (기준 - 호전성 × 감소폭) 이상이어야 출정
##     기회가 있으면 기준을 낮춤: 강할 때 큰 성·굶주린 성·빈집. 커진 이웃에는 다른 적과 싸우는 틈이 아니면 안 나섬 (AiOpportunity)
##   - 그런 후보 중 "힘의 비율 × 목표 인구 ÷ 거리" 가 가장 큰 곳 한 곳만 공격
## 이미 출정한 도시, 이미 노리는 목표, 다른 군대가 공성 중인 도시는 건너뜁니다.


static func plan(world: World, realm: RealmData) -> void:
	if world.today < GameConfig.AI_WAR_START_DAY or world.today < realm.ai_next_war_day:
		return
	if world.rng.randf() > realm.aggression:
		return  # 이번 달은 싸우지 않기로 함
	var need := GameConfig.AI_ATTACK_RATIO_BASE - realm.aggression * GameConfig.AI_ATTACK_RATIO_AGGRESSION
	var best_score := 0.0
	var best_src := -1
	var best_dst := -1
	var best_count := 0
	var best_reasons := PackedStringArray()
	for src in Realms.cities_of(world, realm.id):
		if _army_out_from(world, src):
			continue
		var city := world.cities[src]
		var keep := GameConfig.AI_GARRISON_KEEP_THREAT if threat_to(world, src) > city.census.soldiers else GameConfig.AI_GARRISON_KEEP
		var count := int(city.census.soldiers * (1.0 - keep))
		if count < GameConfig.AI_MIN_ARMY:
			continue
		for dst in city.neighbors:
			var target := world.cities[dst]
			if world.diplomacy.friendly(target.realm, realm.id) or _targeted(world, realm.id, dst) or world.war.besieged(dst):
				continue
			# 수비 병력은 아는 만큼만 (정보망·척후로 알면 실제, 아니면 기억·어림, Phase 4-⑥)
			# 치중대·수송대로 먹일 수 있는 만큼만 (너무 멀면 0: 도착하자마자 굶던 문제, 2026-12-19)
			var sendable := Supply.reach_count(world, src, dst, count)
			if sendable < GameConfig.AI_MIN_ARMY:
				continue
			# 기회 (2026-12-20 사용자 결정): 강할 때 큰 성·굶주린 성·빈집이면 기준을 낮추고, 커진 이웃에는 혼자 안 나섬
			var opp := AiOpportunity.assess(world, realm, dst)
			if opp.blocked:
				continue
			var believed := Intel.believed_soldiers(world, realm.id, dst)
			if opp.defense_cap >= 0.0:
				believed = minf(believed, opp.defense_cap)  # 빈집: 지금 남은 병사만
			var defense := maxf(believed * GameConfig.AI_SIEGE_DEFENSE_FACTOR, 1.0)
			var ratio := sendable / defense
			if ratio < need * opp.mult:
				continue
			# 기회가 클수록(기준이 많이 낮아질수록) 먼저 고름
			var score: float = minf(ratio, 4.0) * (target.census.population + 1000) / maxf(Realms.travel_days(world, src, dst), 1) / opp.mult
			if score > best_score:
				best_score = score
				best_src = src
				best_dst = dst
				best_count = sendable
				best_reasons = opp.reasons
	if best_src < 0:
		return
	# 출정 비용(금)이 모자라면 낼 수 있는 만큼만 보냄
	var per_soldier := GameConfig.DISPATCH_GOLD_PER_SOLDIER + GameConfig.CAVALRY_GOLD_EXTRA * GameConfig.AI_CAVALRY_SHARE \
			+ GameConfig.ARCHER_GOLD_EXTRA * GameConfig.AI_ARCHER_SHARE
	var affordable := int(world.cities[best_src].gold / per_soldier) / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
	best_count = mini(best_count, affordable)
	if best_count < GameConfig.EXPEDITION_STEP:
		return
	# 기병: 가진 말 한도 안에서 출정 병력의 AI_CAVALRY_SHARE 까지 태움
	var cavalry := int(best_count * GameConfig.AI_CAVALRY_SHARE)
	# 궁병: 출정 병력의 AI_ARCHER_SHARE (백인단 단위로 반올림, 사용자 결정 2026-12-13: 병종)
	var archers := roundi(best_count * GameConfig.AI_ARCHER_SHARE / GameConfig.UNIT_SIZE) * GameConfig.UNIT_SIZE
	if Expedition.dispatch(world, best_src, best_count, best_dst, true, -1, cavalry, archers) != null:
		realm.ai_next_war_day = world.today + GameConfig.AI_WAR_COOLDOWN_DAYS
		if not best_reasons.is_empty():
			world.war.add_log(world, "%s, %s을(를) 칠 기회로 봄 (%s)" % [realm.name, world.cities[best_dst].name, ", ".join(best_reasons)])


## 이 도시를 노릴 수 있는 적의 힘: 이웃 다른 세력 도시 병사 × AI_NEIGHBOR_THREAT_SHARE + 이 도시로 오는 적군
static func threat_to(world: World, city_id: int) -> float:
	var city := world.cities[city_id]
	var t := 0.0
	for n in city.neighbors:
		var other := world.cities[n]
		# 동맹의 국경은 위협으로 보지 않음 → 그 도시 병력을 다른 전선에 씀 (Phase 4-⑥)
		if not world.diplomacy.friendly(other.realm, city.realm) and other.realm != RealmData.NONE:
			t += Intel.believed_soldiers(world, city.realm, n) * GameConfig.AI_NEIGHBOR_THREAT_SHARE
	for a in world.war.armies:
		if not world.diplomacy.friendly(a.realm, city.realm) and a.mission == Army.Mission.ATTACK and a.target_city == city_id \
				and Intel.sees_threat(world, city.realm, a):  # 알아챈 적군만
			t += a.alive_count()
	return t


static func _army_out_from(world: World, city_id: int) -> bool:
	for a in world.war.armies:
		if a.home_city == city_id and a.mission == Army.Mission.ATTACK:
			return true
	return false


static func _targeted(world: World, realm_id: int, city_id: int) -> bool:
	for a in world.war.armies:
		if a.realm == realm_id and a.mission == Army.Mission.ATTACK and a.target_city == city_id:
			return true
	return false
