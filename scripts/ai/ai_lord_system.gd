class_name AiLordSystem
extends SimSystem
## AI 군주: 플레이어가 아닌 세력들이 스스로 나라를 꾸리고 전쟁을 합니다. (Phase 4-④)
##
## 매달 GameConfig.AI_THINK_DAY 일에, 플레이어 세력을 뺀 모든 세력이 차례로 생각합니다.
##   1. 내정 (AiDomestic.plan_roles): 식량·위협·호전성을 보고 도시별 병사·역부·상인 비율을 정함
##   2. 건설 (AiDomestic.plan_building): 모자란 시설(농지·이방·공방·병영·관시)을 착공
##   3. 전쟁 (AiWar.plan): 이길 만한 이웃 도시가 있으면 수비 병력을 남기고 출정
##   (먼저) 정보 (Intel.remember, AiScouts.plan): 아는 성의 병력을 기억하고, 모르는 이웃 성에는 척후를 보냄 (Phase 4-⑥)
##   AI 는 플레이어처럼 아는 정보로만 판단합니다.
## 플레이어와 똑같은 규칙(RoleAllocator 목표, ConstructionSystem.order, Expedition.dispatch)만 씁니다.
## AI 만의 특별한 힘은 없습니다. 무작위는 world.rng 만 씁니다 (같은 seed = 같은 역사).


func get_system_name() -> String:
	return "AI 군주"


func on_day(world: World) -> void:
	if world.get_day_of_month() != GameConfig.AI_THINK_DAY:
		return
	think_all(world)


## 모든 AI 세력이 한 번씩 생각함 (검사 도구에서도 부름)
static func think_all(world: World) -> void:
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
			AiDomestic.plan_building(world, realm, world.cities[c])
		AiWar.plan(world, realm)
