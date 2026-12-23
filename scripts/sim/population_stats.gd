class_name PopulationStats
extends RefCounted
## 도시별 인구 통계를 계산합니다. (대시보드와 점검 도구가 사용)
##
## 모든 사람을 한 번만 훑어서 도시별 통계를 한꺼번에 만듭니다.
## 결과는 화면이 바로 쓸 수 있도록 숫자만 담은 Dictionary 입니다.

## 연령 구간 이름 (설계서 2-B)
const AGE_BAND_NAMES := ["아동 0~13", "청장년 14~45", "중장년 46~59", "노년 60+"]


## 도시 ID 순서대로 통계 사전 배열을 돌려줍니다.
## 각 사전의 키: total, male, female, married, age_bands[4], roles[N_ROLES], ranks[6],
##              avg_stats[6](성인 평균), adult_count
## only_city >= 0 이면 그 도시만 자세히 세고, 나머지 도시 칸은 비워 둡니다. (대시보드가 한 도시만 볼 때 빠름)
## [속도] 30만 명을 훑으므로 배열을 지역 변수로 꺼내고, 도시별 합계도 Packed 배열에 모은 뒤 마지막에 사전으로 옮깁니다.
static func summarize(world: World, only_city: int = -1) -> Array[Dictionary]:
	var n := world.cities.size()
	var store := world.store
	var alive := store.alive
	var city_of := store.city_id
	var gender := store.gender
	var spouse := store.spouse_id
	var birth := store.birth_day
	var roles := store.role
	var ranks := store.rank
	var stat_arrays: Array[PackedFloat32Array] = [store.leadership, store.might, store.politics,
			store.admin, store.farming, store.labor]
	var today := world.today
	var adult_day := GameConfig.ADULT_AGE * GameConfig.DAYS_PER_YEAR      # 이 날수보다 어리면 아동
	var middle_day := (GameConfig.PRIME_END_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var old_day := (GameConfig.MIDDLE_END_AGE + 1) * GameConfig.DAYS_PER_YEAR

	var total := PackedInt32Array(); total.resize(n)
	var male := PackedInt32Array(); male.resize(n)
	var married := PackedInt32Array(); married.resize(n)
	var bands := PackedInt32Array(); bands.resize(n * 4)
	var role_counts := PackedInt32Array(); role_counts.resize(n * N_ROLES)
	var rank_counts := PackedInt32Array(); rank_counts.resize(n * 6)
	var adult_list := PackedInt32Array()  # 성인 ID (능력치 평균은 아래에서 따로 한 열씩 계산)

	for id in store.resident_ids(only_city) if only_city >= 0 else store.living_ids():
		if alive[id] == 0:
			continue
		var c := city_of[id]
		if only_city >= 0 and c != only_city:
			continue
		total[c] += 1
		if gender[id] == PopulationStore.Gender.MALE:
			male[c] += 1
		if spouse[id] != PopulationStore.NO_ID:
			married[c] += 1
		var age_days := today - birth[id]
		var band := 0
		if age_days >= adult_day:
			band = 1 if age_days < middle_day else (2 if age_days < old_day else 3)
			adult_list.append(id)
		bands[c * 4 + band] += 1
		role_counts[c * N_ROLES + roles[id]] += 1
		rank_counts[c * 6 + ranks[id]] += 1

	# 성인 평균 능력치: 능력치 한 열씩 성인 목록만 더함
	var stat_sums := PackedFloat64Array(); stat_sums.resize(n * 6)
	var adults := PackedInt32Array(); adults.resize(n)
	for id in adult_list:
		adults[city_of[id]] += 1
	for stat in 6:
		var col := stat_arrays[stat]
		for id in adult_list:
			stat_sums[city_of[id] * 6 + stat] += col[id]

	var result: Array[Dictionary] = []
	for c in n:
		var s := _empty_summary()
		s.total = total[c]
		s.male = male[c]
		s.female = total[c] - male[c]
		s.married = married[c]
		s.adult_count = adults[c]
		for b in 4:
			s.age_bands[b] = bands[c * 4 + b]
		for k in N_ROLES:
			s.roles[k] = role_counts[c * N_ROLES + k]
		for k in 6:
			s.ranks[k] = rank_counts[c * 6 + k]
			if adults[c] > 0:
				s.avg_stats[k] = stat_sums[c * 6 + k] / float(adults[c])
		result.append(s)
	return result


## 직업 가짓수 (PopulationStore.Role 의 개수)
const N_ROLES := 6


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
