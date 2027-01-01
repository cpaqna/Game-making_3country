class_name PopulationPolicy
extends RefCounted
## 성마다 정하는 인구 정책 (사용자 결정 2026-12-12·13: 인구 정책은 성 단위로)
##
## 1. 유민 받기 (CityData.policy["accept_refugees"], 기본 켬)
##    끄면 유민이 이 성으로 옮겨 오지도 정착하지도 않음 (땅이 빠듯한 성이 굶주림을 막음).
##    켜 두면 유민이 백성 곡식을 나눠 먹어 곡식 일수(= 치안)가 줄 수 있음 (2026-12-22).
## 2. 세율 (CityData.tax_rate) - 효과는 Taxation 에 있음:
##    낮추면 출산 증가, 유민 유입, 상업 발달 / 높이면 비축이 늘지만 백성 살림이 빠듯해짐
## 3. 구휼 (CityData.policy["relief"], 기본 끔, 2026-12-24): 군주 비축을 풀어 먼 곳의 유민까지 불러 정착시킴 (RefugeeRelief)
## 4. 군량 모으기 (CityData.policy["stockpile"], 기본 끔, 2026-12-24): 앞쪽 성에 출정할 군량을 미리 쌓음 (FoodRelief.stock_up)
## 5. 수송대 호위 (policy["escort"], 기본 켬)·길목 습격 (policy["raid"], 기본 켬), 2027-01-01: ConvoyEscort·ConvoyRaids
## (출산 장려는 사용자 결정 2026-12-13 으로 뺌)
## 화면은 내정 창(AdminPanel), AI 는 plan_ai 로 스스로 정함.

const KEYS := ["accept_refugees", "relief", "stockpile", "escort", "raid"]
const NAMES := {"accept_refugees": "유민 받기", "relief": "구휼", "stockpile": "군량 모으기", "escort": "수송대 호위", "raid": "길목 습격"}
const TIPS := {
	"accept_refugees": "끄면 유민이 이 성으로 오지도 정착하지도 않습니다. 켜 두면 유민이 백성 곡식을 나눠 먹습니다",
	"relief": "군주 식량을 풀어 유민을 먹이고 정착할 밑천을 줍니다. 소문을 듣고 먼 곳의 유민도 찾아옵니다.\n비축이 모자라거나 성이 포위되면 저절로 쉽니다",
	"stockpile": "내 세력의 다른 군에서 남는 군주 식량을 이곳으로 날라 와 출정할 군량을 쌓습니다.\n수송대가 길을 걸어오고 짐꾼이 오가며 먹으므로 먼 곳에서는 덜 닿습니다",
	"escort": "적 성 곁을 지나는 수송대에 병사를 딸려 보냅니다. 그동안 성을 지키는 병사가 줄어듭니다",
	"raid": "가까운 길을 지나는 적 수송대를 성안 병사가 나가 덮칩니다.\n이기면 식량을 빼앗고, 호위가 강하면 나가지 않습니다",
}


static func defaults() -> Dictionary:
	return {"accept_refugees": true, "relief": false, "stockpile": false, "escort": true, "raid": true}


static func is_on(city: CityData, key: String) -> bool:
	return bool(city.policy.get(key, defaults()[key]))


static func accepts_refugees(city: CityData) -> bool:
	return is_on(city, "accept_refugees")


## 세율을 바꿈 (TAX_MIN~TAX_MAX, 1% 단위)
static func set_tax(city: CityData, rate: float) -> void:
	city.tax_rate = clampf(snappedf(rate, 0.01), GameConfig.TAX_MIN, GameConfig.TAX_MAX)


## AI 군주가 정함:
##   유민: 땅이 빠듯하거나(AI_POLICY_REFUSE_PRESSURE) 백성이 굶으면 막음
##   세율: 백성이 굶거나 치안이 무너지면 내리고, 비축이 모자라면 올리고, 아니면 먹고살 세율 쪽으로
static func plan_ai(world: World, city: CityData) -> void:
	city.policy["accept_refugees"] = NaturalGrowth.land_pressure(city) < GameConfig.AI_POLICY_REFUSE_PRESSURE \
			and city.civil_hunger <= 0.0
	# 구휼: 비축이 아주 넉넉하고, 부른 사람이 살 땅이 있거나 병사 자리가 비어 있을 때 (2026-12-24)
	var wealth := Recruitment.wealth(world, PackedInt32Array([city.id]))
	var room: bool = city.pop_cap > int(city.census.population) * (1.0 + GameConfig.AI_RELIEF_ROOM_SHARE) \
			or float(city.role_targets.soldier) * int(city.census.adults) > int(city.census.soldiers) * (1.0 + GameConfig.AI_RELIEF_ROOM_SHARE)
	city.policy["relief"] = wealth > GameConfig.AI_RELIEF_POLICY_WEALTH and room
	if city.policy["relief"]:
		city.policy["accept_refugees"] = true
	var t := city.tax_rate
	if city.civil_hunger > 0.0 or city.security < GameConfig.AI_TAX_CUT_SECURITY:
		t -= GameConfig.TAX_STEP
	elif city.food_reserve_days() < GameConfig.AI_TAX_RAISE_FOOD_DAYS:
		t += GameConfig.TAX_STEP
	else:
		t = move_toward(t, city.subsistence_tax, GameConfig.TAX_STEP)  # 평소엔 먹고살 세율 쪽으로
	set_tax(city, minf(t, GameConfig.AI_TAX_MAX))
