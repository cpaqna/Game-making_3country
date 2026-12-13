class_name PopulationPolicy
extends RefCounted
## 성마다 정하는 인구 정책 (사용자 결정 2026-12-12: 인구 정책은 성 단위로)
##
## CityData.policy 사전의 세 가지 켜고 끄기:
##   accept_refugees (유민 받기, 기본 켬): 끄면 유민이 이 성으로 옮겨 오지도 정착하지도 않음 (땅이 빠듯한 성의 기근을 막음)
##   encourage_births (출산 장려, 기본 끔): 출산 확률 × POLICY_BIRTH_FACTOR, 아이 하나에 금 POLICY_BIRTH_GOLD (금이 없으면 효과 없음)
##   tax_relief (세금 경감, 기본 끔): 세금(성인 1인당 몫) × POLICY_TAX_RELIEF_SHARE, 대신 유민이 몰려오고(매력도 +) 덜 떠남
## 화면은 내정 창(AdminPanel), AI 는 plan_ai 로 스스로 정함.

const KEYS := ["accept_refugees", "encourage_births", "tax_relief"]
const NAMES := {"accept_refugees": "유민 받기", "encourage_births": "출산 장려", "tax_relief": "세금 경감"}


static func defaults() -> Dictionary:
	return {"accept_refugees": true, "encourage_births": false, "tax_relief": false}


static func is_on(city: CityData, key: String) -> bool:
	return bool(city.policy.get(key, defaults()[key]))


## 출산 확률 배율 (출산 장려를 켰고 금이 있으면)
static func birth_factor(city: CityData) -> float:
	if is_on(city, "encourage_births") and city.gold >= GameConfig.POLICY_BIRTH_GOLD:
		return GameConfig.POLICY_BIRTH_FACTOR
	return 1.0


## 아이가 태어날 때: 출산 장려 중이면 금을 냄
static func pay_birth(city: CityData) -> void:
	if is_on(city, "encourage_births") and city.gold >= GameConfig.POLICY_BIRTH_GOLD:
		city.gold -= GameConfig.POLICY_BIRTH_GOLD


## 세금(성인 1인당 몫) 배율
static func tax_factor(city: CityData) -> float:
	return GameConfig.POLICY_TAX_RELIEF_SHARE if is_on(city, "tax_relief") else 1.0


## 유민이 고를 때 매력도에 더하는 값
static func attract_bonus(city: CityData) -> float:
	return GameConfig.POLICY_TAX_RELIEF_ATTRACT if is_on(city, "tax_relief") else 0.0


## 떠날 압력 배율
static func flight_factor(city: CityData) -> float:
	return GameConfig.POLICY_TAX_RELIEF_FLIGHT if is_on(city, "tax_relief") else 1.0


static func accepts_refugees(city: CityData) -> bool:
	return is_on(city, "accept_refugees")


## AI 군주가 정함: 땅이 빠듯하면 유민을 막고, 땅이 남고 금이 넉넉하면 출산 장려, 치안이 무너지면 세금 경감
static func plan_ai(city: CityData) -> void:
	var pressure := NaturalGrowth.land_pressure(city)
	city.policy["accept_refugees"] = pressure < GameConfig.AI_POLICY_REFUSE_PRESSURE
	city.policy["encourage_births"] = pressure < GameConfig.AI_POLICY_BIRTH_PRESSURE and city.gold > GameConfig.AI_POLICY_BIRTH_GOLD
	city.policy["tax_relief"] = city.security < GameConfig.AI_POLICY_RELIEF_SECURITY
