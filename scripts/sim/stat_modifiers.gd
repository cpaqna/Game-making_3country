class_name StatModifiers
extends RefCounted
## 나이·성별에 따른 능력치 보정을 계산합니다. (설계서 2-B)
##
## PopulationStore 에 저장된 값은 "원래 실력"이고,
## 실제로 일하거나 싸울 때는 여기서 계산한 "보정된 실력"을 씁니다.
## 예) 원래 무력 60인 65세 노인 → 60 × 0.45 = 실전 무력 27
##
## 무력·역부·체력처럼 몸을 쓰는 능력만 나이 영향을 크게 받고,
## 농업·행정·통솔·모사처럼 경험으로 쌓는 능력은 나이가 들어도 유지됩니다.


## 나이에 따른 "몸 쓰는 능력" 배율
static func physical_age_factor(age: int) -> float:
	if age < GameConfig.ADULT_AGE:
		return 0.0  # 아동은 노동·전투 불가
	if age < 20:
		return GameConfig.AGE_FACTOR_YOUTH
	if age <= 35:
		return GameConfig.AGE_FACTOR_PEAK
	if age <= GameConfig.PRIME_END_AGE:
		return GameConfig.AGE_FACTOR_PRIME
	if age <= GameConfig.MIDDLE_END_AGE:
		return GameConfig.AGE_FACTOR_MIDDLE
	return GameConfig.AGE_FACTOR_OLD


## 성별에 따른 "몸 쓰는 능력(역부·전투)" 배율
static func physical_gender_factor(gender: int) -> float:
	if gender == PopulationStore.Gender.MALE:
		return GameConfig.MALE_PHYSICAL_FACTOR
	return GameConfig.FEMALE_PHYSICAL_FACTOR


## 성별에 따른 농업 배율
static func farming_gender_factor(gender: int) -> float:
	if gender == PopulationStore.Gender.MALE:
		return GameConfig.MALE_FARMING_FACTOR
	return GameConfig.FEMALE_FARMING_FACTOR


## 성별에 따른 상업·방직(재화 생산) 배율
static func commerce_gender_factor(gender: int) -> float:
	if gender == PopulationStore.Gender.MALE:
		return GameConfig.MALE_COMMERCE_FACTOR
	return GameConfig.FEMALE_COMMERCE_FACTOR


## 실전 무력 = 원래 무력 × 나이 배율 × 성별 배율 (+ 군수품 보너스는 전투에서 따로: Gear)
static func effective_might(store: PopulationStore, id: int, today: int) -> float:
	var age := store.get_age(id, today)
	return store.might[id] * physical_age_factor(age) * physical_gender_factor(store.gender[id])


## 실제 역부(토목·수송) 능력
static func effective_labor(store: PopulationStore, id: int, today: int) -> float:
	var age := store.get_age(id, today)
	return store.labor[id] * physical_age_factor(age) * physical_gender_factor(store.gender[id])


## 실제 농업 능력. 나이가 들어도 숙련도는 유지되므로 성인이기만 하면 나이 배율 없음.
static func effective_farming(store: PopulationStore, id: int, today: int) -> float:
	if store.get_age(id, today) < GameConfig.ADULT_AGE:
		return 0.0
	return store.farming[id] * farming_gender_factor(store.gender[id])


## 전투·공병에 투입할 수 있는 나이인지 (60세 이상은 불가)
static func can_do_physical_service(age: int) -> bool:
	return age >= GameConfig.ADULT_AGE and age <= GameConfig.MIDDLE_END_AGE
