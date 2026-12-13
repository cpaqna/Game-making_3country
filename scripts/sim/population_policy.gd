class_name PopulationPolicy
extends RefCounted
## 성마다 정하는 인구 정책 (사용자 결정 2026-12-12·13: 인구 정책은 성 단위로)
##
## 1. 유민 받기 (CityData.policy["accept_refugees"], 기본 켬)
##    끄면 유민이 이 성으로 옮겨 오지도 정착하지도 않음 (땅이 빠듯한 성이 굶주림을 막음).
##    켜 두면 낯선 사람이 드나들어 치안 회복이 조금 느림 (POLICY_REFUGEE_SECURITY_RECOVERY 배).
## 2. 세율 (CityData.tax_rate) - 효과는 Taxation 에 있음:
##    낮추면 출산 증가, 유민 유입, 상업 발달 / 높이면 비축이 늘지만 백성 살림이 빠듯해짐
## (출산 장려는 사용자 결정 2026-12-13 으로 뺌)
## 화면은 내정 창(AdminPanel), AI 는 plan_ai 로 스스로 정함.

const KEYS := ["accept_refugees"]
const NAMES := {"accept_refugees": "유민 받기"}


static func defaults() -> Dictionary:
	return {"accept_refugees": true}


static func is_on(city: CityData, key: String) -> bool:
	return bool(city.policy.get(key, defaults()[key]))


static func accepts_refugees(city: CityData) -> bool:
	return is_on(city, "accept_refugees")


## 치안 회복 속도 배율: 유민을 받으면 조금 느림
static func security_recovery_factor(city: CityData) -> float:
	return GameConfig.POLICY_REFUGEE_SECURITY_RECOVERY if accepts_refugees(city) else 1.0


## 세율을 바꿈 (TAX_MIN~TAX_MAX, 1% 단위)
static func set_tax(city: CityData, rate: float) -> void:
	city.tax_rate = clampf(snappedf(rate, 0.01), GameConfig.TAX_MIN, GameConfig.TAX_MAX)


## AI 군주가 정함:
##   유민: 땅이 빠듯하거나(AI_POLICY_REFUSE_PRESSURE) 백성이 굶으면 막음
##   세율: 백성이 굶거나 치안이 무너지면 내리고, 비축이 모자라면 올리고, 아니면 먹고살 세율 쪽으로
static func plan_ai(world: World, city: CityData) -> void:
	city.policy["accept_refugees"] = NaturalGrowth.land_pressure(city) < GameConfig.AI_POLICY_REFUSE_PRESSURE \
			and city.civil_hunger <= 0.0
	var t := city.tax_rate
	if city.civil_hunger > 0.0 or city.security < GameConfig.AI_TAX_CUT_SECURITY:
		t -= GameConfig.TAX_STEP
	elif city.food_reserve_days() < GameConfig.AI_TAX_RAISE_FOOD_DAYS or city.gold < GameConfig.AI_TAX_RAISE_GOLD:
		t += GameConfig.TAX_STEP
	else:
		t = move_toward(t, city.subsistence_tax, GameConfig.TAX_STEP)  # 평소엔 먹고살 세율 쪽으로
	set_tax(city, minf(t, GameConfig.AI_TAX_MAX))
