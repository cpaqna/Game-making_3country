extends SceneTree
## 인재 시스템(과거·공적 승진·특채, 잠재력 성장)을 화면 없이 점검하는 도구입니다. 대부분 시험장(3개 성)을 씁니다.
## 실행: godot --headless --path . --script res://tools/talent_check.gd  (약 1분, 실패 시 종료코드 1)

const Role := PopulationStore.Role
const Rank := PopulationStore.Rank
const Origin := PopulationStore.Origin

var failures := 0


func _init() -> void:
	_check_growth()
	_check_exam()
	_check_edu_bonus()
	_check_promotion()
	_check_recommend()
	_check_famous()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])


func _sim(world: World) -> Simulation:
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	sim.add_system(TalentSystem.new())
	return sim


func _count(world: World, city_id: int, role: int) -> int:
	var n := 0
	var s := world.store
	for id in s.size():
		if s.alive[id] == 1 and s.city_id[id] == city_id and s.role[id] == role:
			n += 1
	return n


## 잠재력이 높을수록 같은 경험에서 더 많이 자라고, 잠재력을 넘지는 않음
func _check_growth() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var s := world.store
	var a := s.add_person("갑", PopulationStore.Gender.MALE, 0, 0)
	var b := s.add_person("을", PopulationStore.Gender.MALE, 0, 0)
	s.set_potential(a, 95)
	s.set_potential(b, 40)
	s.set_stat(a, PopulationStore.Stat.MIGHT, 20.0)
	s.set_stat(b, PopulationStore.Stat.MIGHT, 20.0)
	s.add_stat_experience(a, PopulationStore.Stat.MIGHT, 5.0)
	s.add_stat_experience(b, PopulationStore.Stat.MIGHT, 5.0)
	_expect("잠재력이 높으면 더 빨리 자람", s.might[a] - 20.0 > (s.might[b] - 20.0) * 1.5,
		"같은 경험 5 → 잠재력 95: +%.1f, 잠재력 40: +%.1f" % [s.might[a] - 20.0, s.might[b] - 20.0])
	s.add_stat_experience(b, PopulationStore.Stat.MIGHT, 100.0)
	_expect("잠재력을 넘지 않음", s.might[b] <= 40.0, "%.1f (잠재력 40)" % s.might[b])


## 문관 빈자리는 저절로 안 채워지고 3월 과거로 채워짐. 무과는 백부장 빈자리를 채움. 합격자는 물러나지 않음
func _check_exam() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[0]
	var before := _count(world, 0, Role.OFFICIAL)
	RoleAllocator.set_target(world, 0, "official", city.role_targets.official * 2.0)
	city.registered = 1.0  # 호구 장부가 완전할 때 (병사가 목표만큼 뽑힘)
	RoleAllocator.set_target(world, 0, "soldier", city.role_targets.soldier * 1.5)
	_expect("문관 목표를 올려도 백성에서 저절로 뽑지 않음", _count(world, 0, Role.OFFICIAL) == before,
		"문관 %d → %d명" % [before, _count(world, 0, Role.OFFICIAL)])
	city.realm = world.player_realm
	var ai_city := world.cities[2]
	ai_city.realm = (world.player_realm + 1) % world.realms.size()
	sim.step_days(GameConfig.DAYS_PER_MONTH * 2 + 1)  # 3월 1일 과거
	var p := city.exam_pending
	_expect("내 성: 3월에 정원의 2배수를 후보로 올림", not p.is_empty() and p.civil.size() <= p.civil_seats * 2 and p.civil.size() > p.civil_seats
		and p.military.size() <= p.military_seats * 2 and p.military.size() > p.military_seats,
		"문과 후보 %d명/정원 %d, 무과 후보 %d명/정원 %d" % [p.get("civil", []).size(), p.get("civil_seats", 0),
		p.get("military", []).size(), p.get("military_seats", 0)])
	_expect("AI 성은 바로 점수순으로 뽑음", ai_city.exam_pending.is_empty() and not ai_city.last_exam.is_empty(),
		ExamSeats.exam_text(world, ai_city))
	if p.is_empty():
		return
	# 플레이어가 고름: 문과는 후보 명단 아래쪽(점수 낮은 쪽)에서, 정원보다 1명 더 골라 봄 (정원까지만 급제)
	var civil_list: PackedInt32Array = p.civil
	var pick := Array(civil_list.slice(civil_list.size() - int(p.civil_seats) - 1))
	var outsider: int = world.store.size() - 1  # 후보가 아닌 사람 ID (마지막 줄)
	pick.append(outsider)
	var military_list: PackedInt32Array = p.military
	Talent.confirm_exam(world, city, pick, Array(military_list))
	var e := city.last_exam
	_expect("내가 고른 사람이 급제 (정원까지만, 후보 밖은 안 됨)", e.civil.size() == int(p.civil_seats)
		and e.civil[0] == pick[0] and not e.civil.has(outsider) and city.exam_pending.is_empty(),
		"고른 %d명 → 급제 %d명" % [pick.size(), e.civil.size()])
	_expect("3월에 과거를 치름", not e.is_empty() and int(e.year) == 190, str(e.keys()))
	if e.is_empty():
		return
	var civil: PackedInt32Array = e.civil
	var military: PackedInt32Array = e.military
	var s := world.store
	var after := _count(world, 0, Role.OFFICIAL)
	_expect("문과 급제자가 문관 빈자리를 채움", civil.size() >= before / 2 and after > before,
		"급제 %d명, 문관 %d → %d명 · %s" % [civil.size(), before, after, ExamSeats.exam_text(world, city)])
	var ok := true
	for id in civil:
		ok = ok and s.role[id] == Role.OFFICIAL and s.origin[id] == Origin.CIVIL_EXAM
	_expect("문과 급제자 = 문관, 출신 문과", ok and not civil.is_empty(), "")
	ok = true
	for id in military:
		ok = ok and s.role[id] == Role.SOLDIER and s.rank[id] == Rank.CENTURION and s.origin[id] == Origin.MILITARY_EXAM
	_expect("무과 급제자 = 백부장 (병사가 늘어 빈자리)", ok and not military.is_empty(), "%d명" % military.size())
	# 장원은 지원자 중 점수가 가장 높은 축
	# 문관을 줄이면 능력치 낮은 사람부터 물러나고, 특채된 사람은 능력치가 낮아도 남음
	var weak := s.add_person("정", PopulationStore.Gender.MALE, world.today - 25 * GameConfig.DAYS_PER_YEAR, 0)
	s.set_role(weak, Role.FARMER)
	Talent.appoint(world, weak, Origin.RECOMMENDED, true)
	var star := -1
	for id in s.size():
		if s.names[id] == "순욱" and s.alive[id] == 1:
			star = id
	RoleAllocator.set_target(world, 0, "official", city.role_targets.official * 0.5)
	_expect("문관을 줄여도 특채된 사람·능력 높은 문관은 남음", s.role[weak] == Role.OFFICIAL and (star < 0 or s.role[star] == Role.OFFICIAL),
		"문관 %d명, 특채 %s, 순욱 %s" % [_count(world, 0, Role.OFFICIAL), PopulationStore.ROLE_NAMES[s.role[weak]],
		PopulationStore.ROLE_NAMES[s.role[star]] if star >= 0 else "없음"])
	# 자동 선발 켜기 전 191년: 안 고르면 기한 뒤 시험관이 석차순으로 뽑음, 안 고르면 기한 뒤 시험관이 점수순으로 뽑음
	sim.step_days(GameConfig.DAYS_PER_YEAR + GameConfig.EXAM_DECIDE_DAYS)
	_expect("해마다 과거, 안 고르면 기한 뒤 석차순", int(city.last_exam.year) == 191 and city.exam_pending.is_empty()
		and _has_report(world, "시험관"), ExamSeats.exam_text(world, city))
	# 자동 선발을 켜면 192년 과거는 후보 명단 없이 바로 뽑음
	world.realms[world.player_realm].auto_exam = true
	sim.step_days(GameConfig.DAYS_PER_YEAR - GameConfig.EXAM_DECIDE_DAYS + 1)
	_expect("자동 선발: 기다리지 않고 바로 석차순", int(city.last_exam.year) == 192 and city.exam_pending.is_empty(),
		ExamSeats.exam_text(world, city))


## 교화도(학당) 높은 성의 합격자는 시험 능력치를 조금 더 받음
func _check_edu_bonus() -> void:
	var gains := []
	for edu in [0.0, 100.0]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var s := world.store
		var city := world.cities[0]
		city.education = edu
		var id := s.add_person("병", PopulationStore.Gender.MALE, world.today - 25 * GameConfig.DAYS_PER_YEAR, 0)
		s.set_role(id, Role.FARMER)
		s.set_potential(id, 90)
		s.set_stat(id, PopulationStore.Stat.POLITICS, 40.0)
		Talent.appoint(world, id, Origin.CIVIL_EXAM)
		gains.append(s.politics[id] - 40.0)
	_expect("교화도 높은 성 합격자는 능력치가 조금 더 높음", gains[1] > gains[0] + 2.0 and gains[1] < 15.0,
		"모사 +%.1f (교화 0) vs +%.1f (교화 100)" % [gains[0], gains[1]])


## 그 세력 군주의 용인술을 100으로 (능력·공적대로만 뽑는 경우를 봄)
func _wise_ruler(world: World, realm_id: int) -> void:
	if realm_id >= 0 and world.realms[realm_id].ruler_id >= 0:
		world.store.judgment[world.realms[realm_id].ruler_id] = 100.0


## 공적이 쌓인 백부장은 천인장 자리가 있으면 승진
func _check_promotion() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var s := world.store
	var city := world.cities[0]
	# 천인장을 모두 백부장으로 내려 자리를 만듦
	var centurion := -1
	for id in s.size():
		if s.alive[id] == 1 and s.city_id[id] == 0 and s.role[id] == Role.SOLDIER:
			if s.rank[id] == Rank.CHILIARCH:
				s.set_rank(id, Rank.CENTURION)
			elif s.rank[id] == Rank.CENTURION and centurion < 0:
				centurion = id
	s.merits[centurion] = GameConfig.PROMOTE_MERITS_CHILIARCH
	_wise_ruler(world, city.realm)  # 용인술 100: 공이 있으면 반드시 올려 줌 (낮은 용인술은 patronage_check)
	var lazy := -1
	for id in s.size():
		if s.alive[id] == 1 and s.city_id[id] == 0 and s.rank[id] == Rank.CENTURION and id != centurion:
			lazy = id
			break
	Talent.promote_by_merit(world)
	_expect("공적 쌓인 백부장 → 천인장", s.rank[centurion] == Rank.CHILIARCH and s.merits[centurion] == 0,
		"%s %s, 공적 %d" % [s.names[centurion], PopulationStore.RANK_NAMES[s.rank[centurion]], s.merits[centurion]])
	_expect("공적 없으면 그대로", s.rank[lazy] == Rank.CENTURION, PopulationStore.RANK_NAMES[s.rank[lazy]])
	_expect("승진 알림", _has_report(world, "승진") or city.realm != world.player_realm, "")


## 특채: 교화도·세력 강함에 비례, 숨은 고잠재력이 뽑힘
func _check_recommend() -> void:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	EconomySystem.take_census(world)
	var city := world.cities[0]
	var base := Talent.recommend_chance(world, city)
	city.education *= 2.0
	var high_edu := Talent.recommend_chance(world, city)
	_expect("교화도가 높으면 천거가 잦음", high_edu > base * 1.9, "한 달 %.2f%% → %.2f%%" % [base * 100, high_edu * 100])
	var strong := Talent.realm_strength(world, city.realm)
	var weak := Talent.realm_strength(world, world.cities[13].realm)  # 하비 (작은 세력)
	_expect("세력이 강하면 천거가 잦음", strong > weak, "%s %.2f배 vs %s %.2f배" % [
		Realms.realm_name(world, city.realm), strong, Realms.realm_name(world, world.cities[13].realm), weak])
	var s := world.store
	_wise_ruler(world, city.realm)  # 아첨꾼 천거(Patronage)는 patronage_check 가 봄: 여기선 용인술 100
	var picks := []
	for k in 5:
		var id := Talent.recommend_in(world, city)
		if id >= 0:
			picks.append(id)
	var ok := picks.size() == 5
	for id in picks:
		ok = ok and s.potential[id] >= GameConfig.RECOMMEND_MIN_POTENTIAL and s.origin[id] == Origin.RECOMMENDED \
				and (s.role[id] == Role.OFFICIAL or s.rank[id] == Rank.CENTURION)
	_expect("천거된 사람은 숨은 고잠재력, 문관이나 백부장이 됨", ok,
		", ".join(picks.map(func(id: int) -> String: return "%s(%s)" % [s.names[id], PopulationStore.RANK_NAMES[s.rank[id]]])))
	_expect("천거 알림 (잠재력 숫자는 말하지 않음)", _has_report(world, "천거") and not _has_report(world, "잠재력"), "")
	# 1년 동안 전국에서 몇 번쯤 천거되는지
	var n := 0
	for m in 12:
		for c in world.cities:
			if world.rng.randf() < Talent.recommend_chance(world, c):
				n += 1
	_expect("천거는 드묾 (전국 1년 0~15번)", n <= 15, "%d번" % n)


## 역사 인물은 숨은 고잠재력으로 섞여 있어 천거될 수 있음 (영천: 곽가·희지재·서서)
func _check_famous() -> void:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	EconomySystem.take_census(world)
	var s := world.store
	var famous := ["곽가", "희지재", "서서"]
	var found := []
	for k in 40:
		var id := Talent.recommend_in(world, world.cities[14])
		if id < 0:
			break
		if s.names[id] in famous:
			found.append(s.names[id])
	_expect("역사 인물도 천거될 수 있음", not found.is_empty(), ", ".join(found))


func _has_report(world: World, word: String) -> bool:
	for r in world.war.reports:
		if str(r.text).contains(word):
			return true
	return false
