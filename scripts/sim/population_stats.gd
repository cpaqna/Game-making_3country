class_name PopulationStats
extends RefCounted
## 도시별 인구 통계를 계산합니다. (대시보드와 점검 도구가 사용)
##
## 9만 명을 한 번만 훑어서 3개 도시의 통계를 한꺼번에 만듭니다.
## 결과는 화면이 바로 쓸 수 있도록 숫자만 담은 Dictionary 입니다.

## 연령 구간 이름 (설계서 2-B)
const AGE_BAND_NAMES := ["아동 0~13", "청장년 14~45", "중장년 46~59", "노년 60+"]


## 도시 ID 순서대로 통계 사전 배열을 돌려줍니다.
## 각 사전의 키: total, male, female, married, age_bands[4], roles[6], ranks[6],
##              avg_stats[6](성인 평균), adult_count
static func summarize(world: World) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for c in world.cities:
		result.append(_empty_summary())

	var store := world.store
	for id in store.size():
		if store.alive[id] == 0:
			continue
		var s: Dictionary = result[store.city_id[id]]
		s.total += 1
		if store.gender[id] == PopulationStore.Gender.MALE:
			s.male += 1
		else:
			s.female += 1
		if store.spouse_id[id] != PopulationStore.NO_ID:
			s.married += 1
		var age := store.get_age(id, world.today)
		s.age_bands[_age_band(age)] += 1
		s.roles[store.role[id]] += 1
		s.ranks[store.rank[id]] += 1
		if age >= GameConfig.ADULT_AGE:
			s.adult_count += 1
			for stat in 6:
				s.avg_stats[stat] += store.get_stat(id, stat)

	for s in result:
		if s.adult_count > 0:
			for stat in 6:
				s.avg_stats[stat] /= float(s.adult_count)
	return result


static func _empty_summary() -> Dictionary:
	return {
		"total": 0, "male": 0, "female": 0, "married": 0, "adult_count": 0,
		"age_bands": [0, 0, 0, 0],
		"roles": [0, 0, 0, 0, 0, 0],
		"ranks": [0, 0, 0, 0, 0, 0],
		"avg_stats": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	}


static func _age_band(age: int) -> int:
	if age < GameConfig.ADULT_AGE:
		return 0
	if age <= GameConfig.PRIME_END_AGE:
		return 1
	if age <= GameConfig.MIDDLE_END_AGE:
		return 2
	return 3
