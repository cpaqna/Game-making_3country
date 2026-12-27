class_name AiDeploy
extends RefCounted
## AI 군주의 병력 재배치 (2026-12-20, 50년 시뮬에서 찾은 문제: 큰 세력의 병사가 안쪽 성에 쌓이고 국경 성은 비어
## 더 나아가지도 지키지도 못하던 것).
##
## 매달 AI_THINK_DAY 에(AiLordSystem, 출정 판단 다음) 세력마다 한 번:
##   - 국경 성 = 우리 편이 아닌 성과 길로 이어진 성, 안쪽 성 = 나머지
##   - 보내는 성: 출정 중이 아닌 안쪽 성 중 병사가 가장 많은 성. 병사의 AI_INTERIOR_KEEP 만 남기고 나머지를 보냄
##     (AI_MIN_ARMY 보다 적으면 보내지 않음)
##   - 받는 성: 포위되지 않은 국경 성 중 "위협(AiWar.threat_to) + 요충지 나루 수비대(KeyPorts) - 병사" 가 가장 큰 성 (모두 넉넉하면 병사가 가장 적은 성)
##   - 내 땅만 지나는 길로 실제로 걸어가 그 성에 들어감 (Expedition.dispatch, 출정 비용 금은 똑같이 듦)
##   - 출정 준비 (2026-12-21): 위협에 모자란 국경 성이 없으면 대신 AiWar 가 고른 "다음에 칠 성 앞의 내 성"
##     (RealmData.ai_stage_city, 모든 세력; 2026-12-22 전에는 지력이 있는 세력만)으로 보냄 (수레는 옮기지 않음: 수레 재고 없음)
## 이렇게 모인 국경 병력이 다음 달부터 AiWar 의 출정 재료가 됨.


static func plan(world: World, realm: RealmData) -> void:
	var cities := Commandery.bases_of(world, realm.id)  # 집결지 단위 (흩어진 현 병사를 합쳐 봄, 2026-12-23)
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
		if donor < 0 or Commandery.soldiers(world, c) > Commandery.soldiers(world, donor):
			donor = c
	if donor < 0:
		return
	var src := world.cities[donor]
	var count := int(Commandery.soldiers(world, donor) * (1.0 - GameConfig.AI_INTERIOR_KEEP))
	count = mini(count, int(Commandery.food(world, donor) * GameConfig.AI_DISPATCH_FOOD_SHARE / AiWar._food_per_soldier()))
	count = count / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
	if count < GameConfig.AI_MIN_ARMY:
		return
	ThinkMemo.begin()  # 고르는 동안은 세계가 안 바뀜
	# 받는 성: 위협에 비해 병사가 가장 모자란 국경 성 (내 땅만 지나 닿을 수 있는 성)
	var best := -1
	var best_gap := -INF
	var reach := world.routes.days_within(world, donor, realm.id)
	for c in frontier:
		if world.war.besieged(c) or reach[c] >= RouteFinder.FAR or room(world, realm, c) < GameConfig.AI_MIN_ARMY:
			continue
		var gap: float = AiWar.threat_to(world, c) + KeyPorts.group_garrison(world, c) - Commandery.soldiers(world, c)
		if gap > best_gap:
			best_gap = gap
			best = c
	ThinkMemo.end()
	# 출정 준비 (2026-12-21): 모자란 국경 성이 없으면 다음에 칠 성 앞(AiWar 가 고른 ai_stage_city)에 모음
	var stage := realm.ai_stage_city
	var staging := false
	if best_gap <= 0.0 and stage >= 0 and stage != donor and world.cities[stage].realm == realm.id \
			and room(world, realm, stage) >= GameConfig.AI_MIN_ARMY and not world.war.besieged(stage) and not Realms.find_path(world, donor, stage, realm.id).is_empty():
		best = stage
		staging = true
	if best < 0:
		return
	count = mini(count, room(world, realm, best)) / GameConfig.EXPEDITION_STEP * GameConfig.EXPEDITION_STEP
	var path := Realms.find_path(world, donor, best, realm.id)
	# 짧은 길이면 병사 휴대 식량만으로 빨리 감, 길면 치중대를 데리고 감
	var with_train := Realms.path_days(world, path) > GameConfig.SOLDIER_CARRY_DAYS
	var army := Expedition.dispatch(world, donor, count, best, with_train, -1, 0, 0, false,
			RiverMarch.worth(world, donor, best, count, 0, with_train))
	if army == null:
		return
	army.label = "%s %s → %s 이동" % [realm.name, src.name, world.cities[best].name]
	# (예전엔 수레도 준비 성으로 옮겼으나 2026-12-22 수레 재고를 없앰: 수송대는 그 성 백성 중 짐꾼을 뽑아 꾸림)


## AI 군대가 성에 들어왔을 때: 다음에 생각하는 날(AI_THINK_DAY)까지 들어온 병사가 그대로 병사로 남도록 목표 비율을 올려 둠
## (2026-12-24: 결산일이 성마다 달라진 뒤로, 생각하는 날과 결산일 사이에 닿은 증원군이 "목표보다 많은 병사"로 보여
## 며칠 만에 통째로 백성이 되던 문제. 성도에서 보낸 1,700명 가운데 1,500명이 그렇게 사라졌음)
static func on_arrival(world: World, city_id: int) -> void:
	var city := world.cities[city_id]
	if city.realm == RealmData.NONE or city.realm == world.player_realm:
		return
	var adults := Commandery.adults(world, city_id)
	if adults <= 0:
		return
	var share := minf(float(Commandery.soldiers(world, city_id)) / adults, max_share(world, world.realms[city.realm], Commandery.base(world, city_id)))
	if share > float(city.role_targets.soldier):
		Commandery.set_soldier_target(world, city_id, snappedf(share + 0.0005, 0.001))


## 이 묶음에 더 머물 수 있는 병사 수: 머문 뒤 병사가 성인의 max_share 를 넘지 않을 만큼, 오고 있는 병사는 뺌
## (2026-12-24: 작은 국경 현에 수천 명을 보내면 다음 결산에 거의 다 백성이 되어, 넉넉한 성이 달마다 병사를 뽑아 보내며 비어 가던 문제)
static func room(world: World, realm: RealmData, base_id: int) -> int:
	var share := max_share(world, realm, base_id)
	var n := (share * Commandery.adults(world, base_id) - Commandery.soldiers(world, base_id)) / (1.0 - share)
	for a in world.war.armies:
		if a.realm == realm.id and not a.is_convoy() and a.state != Army.State.DONE and Commandery.same_group(world, a.target_city, base_id):
			n -= a.alive_count()
	return maxi(int(n), 0)


## 묶음의 병사 비율 한도. 준비 성은 뒤쪽 성들이 군량을 대므로(FoodRelief.stock_up) 제 땅으로 먹일 수 있는 것보다 많이 머묾
static func max_share(world: World, realm: RealmData, base_id: int) -> float:
	var staging := realm.ai_stage_city >= 0 and Commandery.base(world, realm.ai_stage_city) == base_id
	return GameConfig.AI_STAGE_SOLDIER_MAX if staging and world.cities[base_id].food_reserve_days() >= GameConfig.AI_FOOD_LOW_DAYS \
			else GameConfig.AI_SOLDIER_MAX


## 국경 성인지: 우리 편(같은 세력·동맹)이 아닌 성과 길로 바로 이어져 있음
static func is_frontier(world: World, city_id: int) -> bool:
	var city := world.cities[city_id]
	for c in Commandery.group(world, city_id):  # 묶음의 어느 현이든 닿아 있으면 국경
		for n in world.cities[c].neighbors:
			if not world.diplomacy.friendly(world.cities[n].realm, city.realm):
				return true
		if not KeyPorts.info(world, c).is_empty():
			return true  # 적이 배로 올 수 있는 요충지 나루 (2026-12-26)
	return false
