class_name AiLordSystem
extends SimSystem
## AI 군주: 플레이어가 아닌 세력들이 스스로 나라를 꾸리고 전쟁을 합니다. (Phase 4-④)
##
## 매달 GameConfig.AI_THINK_DAY 일에, 플레이어 세력을 뺀 모든 세력이 차례로 생각합니다.
##   1. 내정 (AiDomestic.plan_roles): 식량·위협·호전성을 보고 도시별 병사·문관 비율을 정함
##   2. 구원 (AiRelief.plan): 포위당한 내 성이 있으면 이길 만큼 모아 구원군을 보냄
##   3. 전쟁 (AiWar.plan, 장기 판단은 AiStrategy: 세력 지력이 높을수록 방어선·두 번째 전선·회복·빈집 위험을 내다봄)
##   4. 재배치 (AiDeploy.plan): 안쪽 성에 쌓인 병사를 위협받는(또는 빈) 국경 성으로 옮김: 이길 만한 이웃 도시가 있으면 수비 병력을 남기고 출정
##   (먼저) 정보 (Intel.remember, AiScouts.plan): 아는 성의 병력을 기억하고, 모르는 이웃 성에는 척후를 보냄 (Phase 4-⑥)
##   AI 는 플레이어처럼 아는 정보로만 판단합니다.
## 플레이어와 똑같은 규칙(RoleAllocator 목표, Expedition.dispatch)만 씁니다.
## AI 만의 특별한 힘은 없습니다. 무작위는 world.rng 만 씁니다 (같은 seed = 같은 역사).


func get_system_name() -> String:
	return "AI 군주"


func on_day(world: World) -> void:
	if world.get_day_of_month() != GameConfig.AI_THINK_DAY:
		return
	think_all(world)


## 모든 AI 세력이 한 번씩 생각함 (검사 도구에서도 부름)
static func think_all(world: World) -> void:
	Recruitment.count_origins(world)  # 고장마다 병사로 나간 사람 수 (2026-12-24)
	AiStrategy.update_wisdom(world)  # 세력 지력 (장기 판단, 2026-12-21)
	for realm in world.realms:
		if realm.id == world.player_realm:
			continue
		var cities := Realms.cities_of(world, realm.id)
		if cities.is_empty():
			continue  # 망한 세력
		Intel.remember(world, realm)
		AiScouts.plan(world, realm)
		for c in cities:
			AiDomestic.plan_roles(world, realm, world.cities[c])
		StockPolicy.plan_ai(world, realm)  # 나라 식량에 맞춰 성마다 비축할 일수 (2027-01-01)
		AiRelief.plan(world, realm)  # 포위당한 내 성에 구원군 (2026-12-19 포위전 2단계)
		AiWar.plan(world, realm)
		AiDeploy.plan(world, realm)  # 안쪽 성 병력을 국경으로 (2026-12-20)
		Intel.forget_net(realm)
