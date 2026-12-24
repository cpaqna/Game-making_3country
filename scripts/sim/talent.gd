class_name Talent
extends RefCounted
## 인재 시스템: 과거(문과·무과), 무관 공적 승진, 특채(천거) (사용자 결정 2026-12-12)
##
## [원칙] 누구나 낮은 능력치로 시작해 경험으로 자람. 잠재력(potential)은 성장 한계와 속도를 정하지만 화면에는 숨김.
##   지금 능력치만 공개되므로, 과거는 "지금 능력치"로 뽑고, 특채는 숨은 잠재력을 알아보는 드문 행운.
##   역사 인물은 잠재력이 높은 평범한 사람으로 섞여 있음 (famous_people.json). 역사를 알면 어디를 노릴지 앎.
##
## [과거] 해마다 EXAM_MONTH 의 성마다 결산일(SettleDays), 모든 세력의 성마다 (AI 도 같은 규칙):
##   문과: 20~50세 남성 백성 중 모사+행정 점수로 → 문관. 정원 = 문관 빈자리 + 성인 수에 따른 추가 자리.
##         문관 빈자리는 과거·특채로만 채움 (RoleAllocator 가 백성 중에서 저절로 데려오지 않음).
##         추가 합격자만큼 직업 배분이 가장 못한 문관을 물러나게 함 → 해마다 조금씩 세대교체.
##   무과: 16~40세 남성 백성·평병사 중 무력+통솔 점수로 → 백부장(하급 무관). 정원 = 병사 100명당 백부장 자리 중 빈 곳.
##   교화도(학당) 높은 성의 합격자는 시험 능력치를 조금 더 받음 (EXAM_EDU_BONUS).
##   내 성은 정원의 2배수(EXAM_SHORTLIST_FACTOR)를 후보로 올려 CityData.exam_pending 에 두고, 플레이어가 과거 창에서
##   최종 급제자를 고름 (confirm_exam). 세력의 auto_exam 을 켜면 내 성도 AI 처럼 바로 석차순 (자동 선발). EXAM_DECIDE_DAYS 안에 안 고르면 시험관이 석차순으로 뽑음 (auto_confirm). AI 성은 바로 점수순.
## [승진] 매달: 싸움에 이긴 지휘관이 받는 공적(merits)이 쌓이면 백부장 → 천인장(자리 있을 때) → 장군.
## [특채] 매달 성마다 드문 확률 (교화도 × 세력 강함): 잠재력 높은 숨은 인재를 발탁해 문관이나 백부장으로.

const Role := PopulationStore.Role
const Rank := PopulationStore.Rank
const Origin := PopulationStore.Origin
const Gender := PopulationStore.Gender


## 성마다 매달 결산일 (TalentSystem)
static func city_month(world: World, city_ids: PackedInt32Array) -> void:
	# 플레이어가 기한 안에 급제자를 고르지 않았으면 시험관이 점수순으로 뽑음
	for city in world.pick_cities(city_ids):
		if not city.exam_pending.is_empty() and world.today - int(city.exam_pending.day) >= GameConfig.EXAM_DECIDE_DAYS:
			auto_confirm(world, city)
	if world.get_month() == GameConfig.EXAM_MONTH:
		exams(world, city_ids)


## 매달 1일 (TalentSystem)
static func monthly(world: World) -> void:
	promote_by_merit(world)
	recommend(world)


# ─────────────────────────────────────────────
# 과거
# ─────────────────────────────────────────────

## 성에서 문과·무과를 치름 (city_ids 를 비우면 모든 성). 결과는 CityData.last_exam, 플레이어 성은 알림
static func exams(world: World, city_ids: PackedInt32Array = PackedInt32Array()) -> void:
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
	# 용인술 (2026-12-22, Patronage): 석차 = 용인 × 시험 점수 + (1 - 용인) × 눈에 든 정도(아첨·운).
	# 시험 점수가 모자라도 눈에 든 정도가 기준을 넘으면 후보에 듦 (용인술 낮은 태수 밑에서는 아첨꾼이 붙음)
	var judge := Patronage.judgment_by_city(world)
	var flattery := store.flattery
	var flat_scale := GameConfig.PATRON_FLATTERY_SCALE * 2.0  # 시험 점수는 능력치 두 개 합이라 두 배
	var luck := GameConfig.PATRON_NOISE * 2.0
	var pass_score := GameConfig.EXAM_PASS_SCORE
	for id in store.people_of(city_ids):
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
			var f := flattery[id] * flat_scale + rng.randf_range(-luck, luck)
			if s >= pass_score or f >= pass_score:
				civil[c].append(Vector2i(int(Patronage.blend(judge[c], s, f) * 100.0), id))
		if (r == Role.FARMER or (r == Role.SOLDIER and ranks[id] <= Rank.SQUAD_LEADER)) and b <= m_young and b > m_old:
			var s2 := store.might[id] + store.leadership[id] + rng.randf_range(-noise, noise)
			var f2 := flattery[id] * flat_scale + rng.randf_range(-luck, luck)
			if s2 >= pass_score or f2 >= pass_score:
				military[c].append(Vector2i(int(Patronage.blend(judge[c], s2, f2) * 100.0), id))
	for city in world.pick_cities(city_ids):
		var ci := city.id
		var adults: int = city.census.get("adults", 0)
		var target := int(round(city.role_targets.get("official", 0.0) * adults))
		var civil_seats := maxi(target - officials[ci], 0) + maxi(adults / GameConfig.EXAM_EXTRA_PER_ADULTS, 1)
		var military_seats := maxi(soldiers[ci] / GameConfig.SOLDIERS_PER_CENTURION - officers[ci], 0)
		if city.realm == world.player_realm and city.realm != RealmData.NONE and not world.realms[city.realm].auto_exam:
			# 내 성: 정원의 EXAM_SHORTLIST_FACTOR 배수를 후보로 올리고, 최종 급제자는 플레이어가 고름 (사용자 결정 2026-12-13)
			if not city.exam_pending.is_empty():
				auto_confirm(world, city)  # 작년 것이 남아 있으면 먼저 정리
			city.exam_pending = {"day": world.today, "year": world.get_year(),
				"civil": _shortlist(civil[ci], civil_seats * GameConfig.EXAM_SHORTLIST_FACTOR), "civil_seats": civil_seats,
				"military": _shortlist(military[ci], military_seats * GameConfig.EXAM_SHORTLIST_FACTOR), "military_seats": military_seats}
			FoodRelief.alert(world, city, "exam", "%s 과거: 문과 후보 %d명(정원 %d), 무과 후보 %d명(정원 %d). 급제자를 골라 주세요 (%d일 안에 안 고르면 시험관이 석차순으로 뽑음)" % [
				city.name, city.exam_pending.civil.size(), civil_seats, city.exam_pending.military.size(), military_seats,
				GameConfig.EXAM_DECIDE_DAYS], 0)
			continue
		var passed_civil := _pick(world, city, _shortlist(civil[ci], civil_seats), civil_seats, Origin.CIVIL_EXAM)
		var passed_military := _pick(world, city, _shortlist(military[ci], military_seats), military_seats, Origin.MILITARY_EXAM)
		city.last_exam = {"year": world.get_year(), "civil": passed_civil, "military": passed_military}
		if city.realm == world.player_realm and city.realm != RealmData.NONE:
			FoodRelief.alert(world, city, "exam", exam_text(world, city) + " (시험관이 석차순으로 뽑음)", 0)


## 점수 높은 순으로 count 명의 ID (후보 명단)
static func _shortlist(applicants: Array, count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if count <= 0:
		return out
	applicants.sort()
	applicants.reverse()
	for v in applicants:
		if out.size() >= count:
			break
		out.append(v.y)
	return out


## 아직 관직에 나갈 수 있는 후보인지 (그사이 죽거나 출정·임명되지 않았는지)
static func still_eligible(world: World, id: int) -> bool:
	var s := world.store
	if s.alive[id] == 0 or s.army_id[id] >= 0 or s.origin[id] != Origin.NONE:
		return false
	return s.role[id] == Role.FARMER or (s.role[id] == Role.SOLDIER and s.rank[id] <= Rank.SQUAD_LEADER)


## 플레이어가 고른 급제자로 과거를 마침. 정원을 넘거나 후보가 아닌 사람은 빼고, 실제 급제자 목록을 돌려줌
static func confirm_exam(world: World, city: CityData, civil_ids: Array, military_ids: Array) -> Dictionary:
	var e := city.exam_pending
	if e.is_empty():
		return {}
	var passed_civil := PackedInt32Array()
	var passed_military := PackedInt32Array()
	var civil_list: PackedInt32Array = e.civil
	var military_list: PackedInt32Array = e.military
	# 후보 명단 순서(시험 점수순)대로 훑어 고른 사람만 → 장원은 고른 사람 중 점수 1등
	for id in civil_list:
		if passed_civil.size() < int(e.civil_seats) and civil_ids.has(id) and still_eligible(world, id):
			appoint(world, id, Origin.CIVIL_EXAM)
			passed_civil.append(id)
			city.count("passed")
	for id in military_list:
		if passed_military.size() < int(e.military_seats) and military_ids.has(id) and still_eligible(world, id):
			appoint(world, id, Origin.MILITARY_EXAM)
			passed_military.append(id)
			city.count("passed")
	city.last_exam = {"year": int(e.year), "civil": passed_civil, "military": passed_military}
	city.exam_pending = {}
	return city.last_exam


## 기한이 지나면 후보 명단 위에서부터 정원만큼 (시험관이 점수순으로)
static func auto_confirm(world: World, city: CityData) -> void:
	var e := city.exam_pending
	var civil_list: PackedInt32Array = e.civil
	var military_list: PackedInt32Array = e.military
	confirm_exam(world, city, Array(civil_list), Array(military_list))
	FoodRelief.alert(world, city, "exam", exam_text(world, city) + " (시험관이 석차순으로 뽑음)", 0)


## 후보 명단(점수순) 위에서부터 seats 명을 임명 (AI 성). 이번 문과에 이미 붙은 사람은 건너뜀
static func _pick(world: World, city: CityData, ids: PackedInt32Array, seats: int, origin: int) -> PackedInt32Array:
	var passed := PackedInt32Array()
	for id in ids:
		if passed.size() >= seats:
			break
		if not still_eligible(world, id):
			continue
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
	store.set_loyalty(id, GameConfig.APPOINTED_LOYALTY)  # 지금 군주에게 뽑힌 사람 (2026-12-22)


## 과거 결과 글자 (알림·인재 탭)
static func exam_text(world: World, city: CityData) -> String:
	var p := city.exam_pending
	if not p.is_empty():
		return "%s %d년 과거: 급제자를 고르는 중 (문과 후보 %d명·정원 %d, 무과 후보 %d명·정원 %d)" % [
			city.name, int(p.year), p.civil.size(), int(p.civil_seats), p.military.size(), int(p.military_seats)]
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
	for id in store.special_ids():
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
		if not Patronage.promotes(world, city.realm, id):
			continue  # 용인술 낮은 군주는 공이 있어도 아첨하지 않는 사람을 잘 안 올려 줌 (2026-12-22)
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
## 여러 성을 이어서 볼 때는 Realms.populations 를 한 번만 불러 pops 로 넘김
static func realm_strength(world: World, realm_id: int, pops: Dictionary = {}) -> float:
	if pops.is_empty():
		pops = Realms.populations(world)
	if not pops.has(realm_id) or pops.is_empty():
		return GameConfig.RECOMMEND_STRENGTH_MIN
	var total := 0
	for k in pops:
		total += int(pops[k])
	var avg := float(total) / pops.size()
	return clampf(float(pops[realm_id]) / maxf(avg, 1.0), GameConfig.RECOMMEND_STRENGTH_MIN, GameConfig.RECOMMEND_STRENGTH_MAX)


## 한 달 특채 확률
static func recommend_chance(world: World, city: CityData, pops: Dictionary = {}) -> float:
	if city.realm == RealmData.NONE:
		return 0.0
	return GameConfig.RECOMMEND_BASE_CHANCE * city.education / GameConfig.RECOMMEND_EDU_REF * realm_strength(world, city.realm, pops)


## 매달 성마다 확률로 숨은 인재 한 명을 발탁
static func recommend(world: World) -> void:
	var pops := Realms.populations(world)
	for city in world.cities:
		if world.rng.randf() < recommend_chance(world, city, pops):
			recommend_in(world, city)


## 이번 특채가 아첨꾼에게 가는지 (용인 j 가 낮을수록 자주)
static func rng_pick_flatterer(world: World, j: float) -> bool:
	return world.rng.randf() < (1.0 - j) * GameConfig.PATRON_FLATTERER_RECOMMEND


## 그 성의 숨은 고잠재력 인재 중 한 명을 발탁 (잠재력이 높을수록 잘 뽑힘). 뽑힌 ID, 없으면 -1
static func recommend_in(world: World, city: CityData) -> int:
	var store := world.store
	var young := world.today - GameConfig.RECOMMEND_MIN_AGE * GameConfig.DAYS_PER_YEAR
	var old := world.today - (GameConfig.RECOMMEND_MAX_AGE + 1) * GameConfig.DAYS_PER_YEAR
	var ids := PackedInt32Array()
	var weights := PackedFloat32Array()
	var total := 0.0
	# 용인술이 낮은 태수에게는 숨은 인재 대신 아첨꾼이 천거됨 (2026-12-22, Patronage)
	var j := Patronage.city_judgment(world, city)  # 천거는 태수의 일 (2026-12-23)
	var flatterers := rng_pick_flatterer(world, j)
	# [속도] 성마다 부르므로 배열을 지역 변수로
	var alive := store.alive
	var army_id := store.army_id
	var origin := store.origin
	var gender := store.gender
	var flattery := store.flattery
	var potential := store.potential
	var roles := store.role
	var rank := store.rank
	var birth_day := store.birth_day
	var city_id := store.city_id
	for id in store.resident_ids(city.id):
		if alive[id] == 0 or city_id[id] != city.id or army_id[id] >= 0:
			continue
		if origin[id] != Origin.NONE or gender[id] != Gender.MALE:
			continue  # 관직은 남성만 (RoleAllocator 규칙과 같음)
		var w := 0.0
		if flatterers:
			if flattery[id] < GameConfig.PATRON_FLATTERER_MIN:
				continue
			w = pow(flattery[id] - GameConfig.PATRON_FLATTERER_MIN + 1.0, 2.0)
		else:
			if potential[id] < GameConfig.RECOMMEND_MIN_POTENTIAL:
				continue
			w = pow(potential[id] - GameConfig.RECOMMEND_MIN_POTENTIAL + 1.0, 2.0)
		var r := roles[id]
		if not (r == Role.FARMER or (r == Role.SOLDIER and rank[id] <= Rank.SQUAD_LEADER)):
			continue
		if birth_day[id] > young or birth_day[id] <= old:
			continue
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
