class_name LifecycleSystem
extends SimSystem
## 나이 먹기와 관련된 일을 처리합니다. (설계서 2-B)
##
## 매일, "오늘이 생일인 사람"만 골라서 (BirthdayIndex)
##   1. 14세가 된 아이 → 성인 발현: 부모 능력치 + 도시 교화도로 첫 능력치가 정해지고 농민이 됨
##   2. 연령별 사망 검사: 방금 보낸 한 해(만 나이 - 1)의 사망 확률(GameConfig.YEARLY_DEATH_CHANCE)로 사망.
##      첫돌 검사가 영아 사망(0세 줄)입니다.
##
## 나이는 생일(birth_day)에서 자동 계산되므로 따로 "나이 +1"을 할 필요가 없습니다.
## 매년 1월 1일에는 도시별 올해 집계(출생·사망 등)를 작년 칸으로 옮깁니다.

const Role := PopulationStore.Role
const NO_ID := PopulationStore.NO_ID


func get_system_name() -> String:
	return "생애주기"


func on_year_start(world: World) -> void:
	for city in world.cities:
		city.roll_yearly_counts()
	world.store.compact_lists()  # 한 해 동안 죽거나 이사 간 사람을 명단에서 지움


func on_day(world: World) -> void:
	var store := world.store
	for id in world.birthdays.get_birthdays(world.today):
		if store.alive[id] == 0:
			continue
		var age := store.get_age(id, world.today)
		if age == GameConfig.ADULT_AGE:
			come_of_age(world, id)
		if world.rng.randf() < yearly_death_chance(age - 1):  # 방금 보낸 한 해의 사망 확률
			die(world, id)


## 나이대별 1년 사망 확률을 표에서 찾습니다.
static func yearly_death_chance(age: int) -> float:
	for row in GameConfig.YEARLY_DEATH_CHANCE:
		if age <= row[0]:
			return row[1]
	return 1.0


## 사망 처리: 저장소에서 사망 표시 + 도시 집계
static func die(world: World, id: int) -> void:
	world.cities[world.store.city_id[id]].count("deaths")
	world.store.kill(id)


## 14세 성인 발현 (설계서 2-B)
## 능력치 = (자기 잠재력 기반 무작위값)과 (부모 평균 능력치)를 섞은 값 + 교화도 보너스
## 발현 후에는 노동·징병 인구에 들어가며, 일단 농민으로 시작합니다.
static func come_of_age(world: World, id: int) -> void:
	var store := world.store
	var rng := world.rng
	var city := world.cities[store.city_id[id]]
	var father := store.father_id[id]
	var mother := store.mother_id[id]
	var has_parents := father != NO_ID and mother != NO_ID
	var edu_bonus := city.education / 100.0 * GameConfig.EDUCATION_STAT_BONUS
	# 역사 인물 아이는 한계와 능력치가 자료로 이미 정해져 있음 (2026-12-22) → 그대로 두고 일만 시작
	var preset := store.stat_caps[id * PopulationStore.STAT_COUNT] > 0
	if not preset:
		PopulationGenerator.roll_caps(world, id)  # 잠재력 총량을 능력치마다 나눔 (2026-12-22)

	for stat in PopulationStore.Stat.values() if not preset else []:
		var own := store.stat_cap(id, stat) * rng.randf_range(GameConfig.START_STAT_RATIO_MIN, GameConfig.START_STAT_RATIO_MAX)
		var value := own
		if has_parents:
			# 부모의 현재 실력은 평생 쌓은 것이므로, 아이에게는 절반만 반영
			var parent_avg := (store.get_stat(father, stat) + store.get_stat(mother, stat)) * 0.5 * 0.5
			value = lerpf(own, parent_avg, GameConfig.STAT_INHERIT_WEIGHT)
		var learned := edu_bonus if stat < PopulationStore.Stat.JUDGMENT else 0.0  # 용인술·아첨은 배워서 늘지 않음
		store.set_stat(id, stat, minf(value + learned, store.stat_cap(id, stat)))

	if store.role[id] == Role.CHILD:
		store.set_role(id, Role.FARMER)
	city.count("adults")
