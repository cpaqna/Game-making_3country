class_name Talent
extends RefCounted
## 인재 시스템: 과거(문과·무과), 무관 공적 승진, 특채(천거) (사용자 결정 2026-12-12)
##
## [원칙] 누구나 낮은 능력치로 시작해 경험으로 자람. 잠재력(potential)은 성장 한계와 속도를 정하지만 화면에는 숨김.
##   지금 능력치만 공개되므로, 과거는 "지금 능력치"로 뽑고, 특채는 숨은 잠재력을 알아보는 드문 행운.
##   역사 인물은 잠재력이 높은 평범한 사람으로 섞여 있음 (famous_people.json). 역사를 알면 어디를 노릴지 앎.
##
## [과거] 해마다 EXAM_MONTH 1일, 모든 세력의 성마다 (AI 도 같은 규칙):
##   문과: 20~50세 남성 백성 중 모사+행정 점수로 → 문관. 정원 = 문관 빈자리 + 성인 수에 따른 추가 자리.
##         문관 빈자리는 과거·특채로만 채움 (RoleAllocator 가 백성 중에서 저절로 데려오지 않음).
##         추가 합격자만큼 직업 배분이 가장 못한 문관을 물러나게 함 → 해마다 조금씩 세대교체.
##   무과: 16~40세 남성 백성·평병사 중 무력+통솔 점수로 → 백부장(하급 무관). 정원 = 병사 100명당 백부장 자리 중 빈 곳.
##   교화도(학당) 높은 성의 합격자는 시험 능력치를 조금 더 받음 (EXAM_EDU_BONUS).
## [승진] 매달: 싸움에 이긴 지휘관이 받는 공적(merits)이 쌓이면 백부장 → 천인장(자리 있을 때) → 장군.
## [특채] 매달 성마다 드문 확률 (교화도 × 세력 강함): 잠재력 높은 숨은 인재를 발탁해 문관이나 백부장으로.

const Role := PopulationStore.Role
const Rank := PopulationStore.Rank
const Origin := PopulationStore.Origin
const Gender := PopulationStore.Gender


## 매달 1일 (TalentSystem)
static func monthly(world: World) -> void:
	if world.get_month() == GameConfig.EXAM_MONTH:
		exams(world)
	promote_by_merit(world)
	recommend(world)


# ─────────────────────────────────────────────
# 과거
# ─────────────────────────────────────────────

## 모든 성에서 문과·무과를 치름. 결과는 CityData.last_exam, 플레이어 성은 알림
static func exams(world: World) -> void:
	var store := world.store
	var n := world.cities.size()
	# 성별 지원자 (Vector2i(점수×100, ID)), 지금 문관 수, 지금 백부장 이상 무관 수, 병사 수
	var civil: Array = []
	var military: Array = []
	var officials := PackedInt32Array()
	var officers := PackedInt32Array()
	var soldiers := PackedInt32Array()
	for i in n:
		civil.append([])
		military.append([])
	officials.resize(n)
	officers.resize(n)
	soldiers.resize(n)
	# [속도] 30만 명을 한 번 훑음: 배열을 지역 변수로
	var alive := store.alive
	var city_of := store.city_id
	var roles := store.role
	var ranks := store.rank
	var genders := store.gender
	var birth := store.birth_day
	var army := store.army_id
	var rng := world.rng
	var noise := GameConfig.EXAM_NOISE
	var year_days := GameConfig.DAYS_PER_YEAR
	var c_young := world.today - GameConfig.EXAM_CIVIL_MIN_AGE * year_days
	var c_old := world.today - (GameConfig.EXAM_CIVIL_MAX_AGE + 1) * year_days
	var m_young := world.today - GameConfig.EXAM_MILITARY_MIN_AGE * year_days
	var m_old := world.today - (GameConfig.EXAM_MILITARY_MAX_AGE + 1) * year_days
	for id in store.size():
		if alive[id] == 0:
			continue
		var c := city_of[id]
		var r := roles[id]
		if r == Role.OFFICIAL:
			officials[c] += 1
			continue
		if r == Role.SOLDIER:
			soldiers[c] += 1
			if ranks[id] >= Rank.CENTURION:
				officers[c] += 1
				continue
		if genders[id] != Gender.MALE or army[id] >= 0:
			continue
		var b := birth[id]
		if r == Role.FARMER and b <= c_young and b > c_old:
			var s := store.politics[id] + store.admin[id] + rng.randf_range(-noise, noise)
			if s >= GameConfig.EXAM_PASS_SCORE:
				civil[c].append(Vector2i(int(s * 100.0), id))
		if (r == Role.FARMER or (r == Role.SOLDIER and ranks[id] <= Rank.SQUAD_LEADER)) and b <= m_young and b > m_old:
			var s2 := store.might[id] + store.leadership[id] + rng.randf_range(-noise, noise)
			if s2 >= GameConfig.EXAM_PASS_SCORE:
				military[c].append(Vector2i(int(s2 * 100.0), id))
	for city in world.cities:
		var ci := city.id
		var adults: int = city.census.get("adults", 0)
		var target := int(round(city.role_targets.get("official", 0.0) * adults))
		var civil_seats := maxi(target - officials[ci], 0) + maxi(adults / GameConfig.EXAM_EXTRA_PER_ADULTS, 1)
		var military_seats := maxi(soldiers[ci] / GameConfig.SOLDIERS_PER_CENTURION - officers[ci], 0)
		var passed_civil := _pick(world, city, civil[ci], civil_seats, Origin.CIVIL_EXAM)
		var passed_military := _pick(world, city, military[ci], military_seats, Origin.MILITARY_EXAM)
		city.last_exam = {"year": world.get_year(), "civil": passed_civil, "military": passed_military}
		if city.realm == world.player_realm and city.realm != RealmData.NONE:
			FoodRelief.alert(world, city, "exam", exam_text(world, city), 0)


## 점수 높은 순으로 seats 명을 뽑아 임명. 문과 합격자가 앞서 무과에도 붙었으면 건너뜀
static func _pick(world: World, city: CityData, applicants: Array, seats: int, origin: int) -> PackedInt32Array:
	var store := world.store
	var passed := PackedInt32Array()
	if seats <= 0 or applicants.is_empty():
		return passed
	applicants.sort()
	applicants.reverse()
	for v in applicants:
		if passed.size() >= seats:
			break
		var id: int = v.y
		if store.origin[id] != Origin.NONE and store.role[id] == Role.OFFICIAL:
			continue  # 이번 문과에 이미 붙음
		appoint(world, id, origin)
		passed.append(id)
		city.count("passed")
	return passed


## 한 사람을 관리·장교로 임명: 문과·문관 특채 → 문관, 무과·무관 특채 → 백부장 병사.
## 시험 능력치에 교화도 보너스를 더함 (잠재력은 넘지 않음)
static func appoint(world: World, id: int, origin: int, civil_track: bool = true) -> void:
	var store := world.store
	var city := world.cities[store.city_id[id]]
	var civil := origin == Origin.CIVIL_EXAM or (origin == Origin.RECOMMENDED and civil_track)
	var bonus := city.education / 100.0 * GameConfig.EXAM_EDU_BONUS
	var stats := [PopulationStore.Stat.POLITICS, PopulationStore.Stat.ADMIN] if civil \
			else [PopulationStore.Stat.MIGHT, PopulationStore.Stat.LEADERSHIP]
	if origin != Origin.RECOMMENDED:
		for st in stats:
			store.add_stat_experience(id, st, bonus)
	if civil:
		store.set_role(id, Role.OFFICIAL, world.today)
		store.set_rank(id, Rank.OFFICIAL)
	else:
		if store.role[id] != Role.SOLDIER:
			store.set_role(id, Role.SOLDIER, world.today)
		store.set_rank(id, Rank.CENTURION)
	store.set_origin(id, origin)


## 과거 결과 글자 (알림·인재 탭)
static func exam_text(world: World, city: CityData) -> String:
	var e := city.last_exam
	if e.is_empty():
		return "%s: 아직 과거를 치르지 않았습니다 (해마다 %d월)" % [city.name, GameConfig.EXAM_MONTH]
	var store := world.store
	var civil: PackedInt32Array = e.civil
	var military: PackedInt32Array = e.military
	var t := "%s %d년 과거: 문과 %d명, 무과 %d명 급제" % [city.name, int(e.year), civil.size(), military.size()]
	if not civil.is_empty():
		t += " · 문과 장원 %s(모사 %d·행정 %d)" % [store.names[civil[0]], int(store.politics[civil[0]]), int(store.admin[civil[0]])]
	if not military.is_empty():
		t += " · 무과 장원 %s(무력 %d·통솔 %d)" % [store.names[military[0]], int(store.might[military[0]]), int(store.leadership[military[0]])]
	return t


# ─────────────────────────────────────────────
# 공적 승진
# ─────────────────────────────────────────────

## 공적이 쌓인 백부장은 천인장(병사 1000명당 한 자리)으로, 천인장은 장군으로. 승진하면 공적을 씀
static func promote_by_merit(world: World) -> void:
	var store := world.store
	var n := world.cities.size()
	var soldiers := PackedInt32Array()
	var chiliarchs := PackedInt32Array()
	soldiers.resize(n)
	chiliarchs.resize(n)
	var ready: Array[int] = []  # 공적이 승진 기준을 넘은 사람
	var alive := store.alive
	var roles := store.role
	var ranks := store.rank
	var merits := store.merits
	var city_of := store.city_id
	for id in store.size():
		if alive[id] == 0 or roles[id] != Role.SOLDIER:
			continue
		soldiers[city_of[id]] += 1
		var rk := ranks[id]
		if rk == Rank.CHILIARCH:
			chiliarchs[city_of[id]] += 1
		if (rk == Rank.CENTURION and merits[id] >= GameConfig.PROMOTE_MERITS_CHILIARCH) \
				or (rk == Rank.CHILIARCH and merits[id] >= GameConfig.PROMOTE_MERITS_GENERAL):
			ready.append(id)
	for id in ready:
		var c := city_of[id]
		var city := world.cities[c]
		var new_rank := Rank.GENERAL
		if ranks[id] == Rank.CENTURION:
			if chiliarchs[c] >= maxi(soldiers[c] / GameConfig.SOLDIERS_PER_CHILIARCH, 1):
				continue  # 천인장 자리가 없음
			new_rank = Rank.CHILIARCH
			chiliarchs[c] += 1
		store.set_rank(id, new_rank)
		store.merits[id] = 0
		city.count("promoted")
		if city.realm == world.player_realm:
			FoodRelief.alert(world, city, "promote", "%s %s(이)가 공을 세워 %s(으)로 승진했습니다 (통솔 %d·무력 %d)" % [
				city.name, store.names[id], PopulationStore.RANK_NAMES[new_rank],
				int(store.leadership[id]), int(store.might[id])], 0)


# ─────────────────────────────────────────────
# 특채 (천거)
# ─────────────────────────────────────────────

## 세력 강함: 세력 인구 ÷ 세력 평균 인구 (RECOMMEND_STRENGTH_MIN~MAX)
static func realm_strength(world: World, realm_id: int) -> float:
	var pops := {}
	for c in world.cities:
		if c.realm != RealmData.NONE:
			pops[c.realm] = int(pops.get(c.realm, 0)) + int(c.census.get("population", 0))
	if not pops.has(realm_id) or pops.is_empty():
		return GameConfig.RECOMMEND_STRENGTH_MIN
	var total := 0
	for k in pops:
		total += int(pops[k])
	var avg := float(total) / pops.size()
	return clampf(float(pops[realm_id]) / maxf(avg, 1.0), GameConfig.RECOMMEND_STRENGTH_MIN, GameConfig.RECOMMEND_STRENGTH_MAX)


## 한 달 특채 확률
static func recommend_chance(world: World, city: CityData) -> float:
	if city.realm == RealmData.NONE:
		return 0.0
	return GameConfig.RECOMMEND_BASE_CHANCE * city.education / GameConfig.RECOMMEND_EDU_REF * realm_strength(world, city.realm)


## 매달 성마다 확률로 숨은 인재 한 명을 발탁
static func recommend(world: World) -> void:
	for city in world.cities:
		if world.rng.randf() < recommend_chance(world, city):
			recommend_in(world, city)


## 그 성의 숨은 고잠재력 인재 중 한 명을 발탁 (잠재력이 높을수록 잘 뽑힘). 뽑힌 ID, 없으면 -1
static func recommend_in(world: World, city: CityData) -> int:
	var store := world.store
	var young := world.today - GameConfig.RECOMMEND_MIN_AGE * GameConfig.DAYS_PER_YEAR
	var old := world.today - (GameConfig.RECOMMEND_MAX_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var ids := PackedInt32Array()
	var weights := PackedFloat32Array()
	var total := 0.0
	for id in store.size():
		if store.alive[id] == 0 or store.city_id[id] != city.id or store.army_id[id] >= 0:
			continue
		if store.potential[id] < GameConfig.RECOMMEND_MIN_POTENTIAL or store.origin[id] != Origin.NONE:
			continue
		if store.gender[id] != Gender.MALE:
			continue  # 관직은 남성만 (RoleAllocator 규칙과 같음)
		var r := store.role[id]
		if not (r == Role.FARMER or (r == Role.SOLDIER and store.rank[id] <= Rank.SQUAD_LEADER)):
			continue
		if store.birth_day[id] > young or store.birth_day[id] <= old:
			continue
		var w := pow(store.potential[id] - GameConfig.RECOMMEND_MIN_POTENTIAL + 1.0, 2.0)
		ids.append(id)
		weights.append(w)
		total += w
	if ids.is_empty():
		return -1
	var roll := world.rng.randf() * total
	var pick := ids[ids.size() - 1]
	for i in ids.size():
		roll -= weights[i]
		if roll <= 0.0:
			pick = ids[i]
			break
	# 지금 능력치 중 어느 쪽 재주가 더 드러났는지로 문관·무관을 정함
	var civil_track := store.politics[pick] + store.admin[pick] >= store.might[pick] + store.leadership[pick]
	appoint(world, pick, Origin.RECOMMENDED, civil_track)
	city.count("recommended")
	if city.realm == world.player_realm:
		FoodRelief.alert(world, city, "recommend", "%s에서 %s(%d세)(이)가 천거되어 %s(이)가 되었습니다. 지금은 %s이지만 재주가 범상치 않다는 평입니다" % [
			city.name, store.names[pick], store.get_age(pick, world.today), "문관" if civil_track else "백부장",
			stat_brief(store, pick)], 0)
	return pick


## "모사 40·행정 35·무력 20·통솔 25" 같은 지금 능력치 요약
static func stat_brief(store: PopulationStore, id: int) -> String:
	return "모사 %d·행정 %d·무력 %d·통솔 %d" % [int(store.politics[id]), int(store.admin[id]), int(store.might[id]), int(store.leadership[id])]
