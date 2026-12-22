class_name AiDeploy
extends RefCounted
## AI 군주의 병력 재배치 (2026-12-20, 50년 시뮬에서 찾은 문제: 큰 세력의 병사가 안쪽 성에 쌓이고 국경 성은 비어
## 더 나아가지도 지키지도 못하던 것).
##
## 매달 AI_THINK_DAY 에(AiLordSystem, 출정 판단 다음) 세력마다 한 번:
##   - 국경 성 = 우리 편이 아닌 성과 길로 이어진 성, 안쪽 성 = 나머지
##   - 보내는 성: 출정 중이 아닌 안쪽 성 중 병사가 가장 많은 성. 병사의 AI_INTERIOR_KEEP 만 남기고 나머지를 보냄
##     (AI_MIN_ARMY 보다 적으면 보내지 않음)
##   - 받는 성: 포위되지 않은 국경 성 중 "위협(AiWar.threat_to) - 병사" 가 가장 큰 성 (모두 넉넉하면 병사가 가장 적은 성)
##   - 내 땅만 지나는 길로 실제로 걸어가 그 성에 들어감 (Expedition.dispatch, 출정 비용 금은 똑같이 듦)
##   - 출정 준비 (2026-12-21): 위협에 모자란 국경 성이 없으면 대신 AiWar 가 고른 "다음에 칠 성 앞의 내 성"
##     (RealmData.ai_stage_city, 모든 세력; 2026-12-22 전에는 지력이 있는 세력만)으로 보내고, 보내는 성 수레의 AI_STAGE_CART_SHARE 도 함께 옮김
## 이렇게 모인 국경 병력이 다음 달부터 AiWar 의 출정 재료가 됨.


static func plan(world: World, realm: RealmData) -> void:
	var cities := Realms.cities_of(world, realm.id)
	var frontier: Array[int] = []
	var interior: Array[int] = []
	for c in cities:
		if is_frontier(world, c):
			frontier.append(c)
		else:
			interior.append(c)
	if frontier.is_empty() or interior.is_empty():
		return
	# 보내는 성: 병사가 가장 많은 안쪽 성
	var donor := -1
	for c in interior:
		if AiWar._army_out_from(world, c) or world.war.besieged(c):
			continue
		if donor < 0 or world.cities[c].census.soldiers > world.cities[donor].census.soldiers:
			donor = c
	if donor < 0:
		return
	var src := world.cities[donor]
	var count := int(src.census.soldiers * (1.0 - GameConfig.AI_INTERIOR_KEEP))
	count = mini(count, int(src.gold / AiWar._gold_per_soldier()))
	count = count / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
	if count < GameConfig.AI_MIN_ARMY:
		return
	# 받는 성: 위협에 비해 병사가 가장 모자란 국경 성 (내 땅만 지나 닿을 수 있는 성)
	var best := -1
	var best_gap := -INF
	for c in frontier:
		if world.war.besieged(c) or Realms.find_path(world, donor, c, realm.id).is_empty():
			continue
		var gap: float = AiWar.threat_to(world, c) - world.cities[c].census.soldiers
		if gap > best_gap:
			best_gap = gap
			best = c
	# 출정 준비 (2026-12-21): 모자란 국경 성이 없으면 다음에 칠 성 앞(AiWar 가 고른 ai_stage_city)에 모음
	var stage := realm.ai_stage_city
	var staging := false
	if best_gap <= 0.0 and stage >= 0 and stage != donor and world.cities[stage].realm == realm.id \
			and not world.war.besieged(stage) and not Realms.find_path(world, donor, stage, realm.id).is_empty():
		best = stage
		staging = true
	if best < 0:
		return
	var path := Realms.find_path(world, donor, best, realm.id)
	# 짧은 길이면 병사 휴대 식량만으로 빨리 감, 길면 치중대를 데리고 감
	var with_train := Realms.path_days(world, path) > GameConfig.SOLDIER_CARRY_DAYS
	var army := Expedition.dispatch(world, donor, count, best, with_train)
	if army == null:
		return
	army.label = "%s %s → %s 이동" % [realm.name, src.name, world.cities[best].name]
	if staging and army.carts == 0 and realm.ai_stage_target >= 0:
		# 수레도 앞으로 옮겨 그 성에서 수송대 흐름을 꾸릴 수 있게 함 (닿으면 수레·수송인이 그 성에 남음).
		# 준비 성에 모일 병사를 먹일 만큼까지만 (수송인도 사람이라 너무 옮기면 그 성 식량·인구가 흔들림)
		var dest := world.cities[best]
		var want := int((dest.census.soldiers + count) * Supply.flow_carts_per_soldier(world, best, realm.ai_stage_target)) - dest.carts
		want = mini(want, int(src.carts * GameConfig.AI_STAGE_CART_SHARE))
		if want > 0:
			Supply.attach_train(world, army, donor, want)
			army.settle_train = true


## 국경 성인지: 우리 편(같은 세력·동맹)이 아닌 성과 길로 바로 이어져 있음
static func is_frontier(world: World, city_id: int) -> bool:
	var city := world.cities[city_id]
	for n in city.neighbors:
		if not world.diplomacy.friendly(world.cities[n].realm, city.realm):
			return true
	return false
