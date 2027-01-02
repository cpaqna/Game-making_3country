class_name RealmReport
extends RefCounted
## 이 파일이 하는 일: 옆 정보창의 [세력]·[인재] 탭 내용 조각(ReportStyle)을 만듭니다. (화면 전용, 데이터를 읽기만 함)
##   - realm_text: 고른 도시 세력의 군주·도시 표(줄을 누르면 전국 지도에서 그 도시로) + 모든 세력 비교 표
##   - talent_text: 고른 도시의 문관·무관 명단 표와 과거·천거 소식 (잠재력은 숨김)

const S := preload("res://scripts/view/report_style.gd")


## [세력] 탭 전체
static func realm_text(world: World, selected_city: int) -> Array:
	return realm_cities(world, selected_city) + realm_table(world)


## 고른 도시가 속한 세력: 군주, 누가 움직이는지, 도시 표
static func realm_cities(world: World, selected_city: int) -> Array:
	var realm := world.cities[selected_city].realm
	var s := Realms.totals(world, realm)
	var known := Intel.knows_realm(world, world.player_realm, realm)
	var out := [S.section(Realms.realm_name(world, realm)), S.stats([
		S.stat("성", "%d곳" % s.cities),
		S.stat("인구", S.short(s.population) if known else Intel.rough_count(s.population)),
		S.stat("병사", S.comma(s.soldiers) if known else "?", "" if known else "정보망 밖"),
		S.stat("군량", S.short(s.food) if known else "?", "" if known else "정보망 밖", {"tip": FoodTip.realm(world, realm)} if known else {}),
	])]
	var ruler := Realms.ruler_text(world, realm)
	var cut := ruler.find(" (")
	out.append(S.row("군주", ruler if cut < 0 else ruler.left(cut), "" if cut < 0 else ruler.substr(cut + 2).trim_suffix(")").replace("·", " · ")))
	out.append_array(_mood(world, realm))
	out.append(S.section("거느린 성", false, "누르면 지도 가운데로"))
	var ids := Realms.cities_of(world, realm)
	# 군끼리 모아 보이게: 군치소 → 딸린 현 (2026-12-23). 주인 없는 땅은 너무 많아 고른 성의 군만
	if realm == RealmData.NONE and world.cities[selected_city].seat >= 0:
		ids = ids.filter(func(c: int) -> bool: return world.cities[c].seat == world.cities[selected_city].seat)
	ids.sort_custom(func(a: int, b: int) -> bool: return _order(world, a) < _order(world, b))
	var rows := []
	for id in ids:
		var c := world.cities[id]
		var opt := {"link": str(id), "on": id == selected_city}
		var name := ("    " if Governors.is_county(c) else "") + c.name
		if not Intel.knows_city(world, world.player_realm, id):
			rows.append(S.line([name, Intel.rough_count(c.census.population), ["?", "dim"], ["?", "dim"], ["?", "dim"]], opt))
			continue
		var days := int(c.food_reserve_days())
		rows.append(S.line([name, S.comma(c.census.population), S.comma(c.census.soldiers),
			["%s일" % S.comma(days), S.low(days, 30, 90)], [str(int(c.security)), S.low(c.security, 25, 45)]], opt))
	out.append(S.table(["성", "인구", "병사", "군량", "치안"], rows))
	return out


## 도시 표 순서: 군치소 번호 → 치소 먼저 → 번호
static func _order(world: World, id: int) -> int:
	var c := world.cities[id]
	return (c.seat if c.seat >= 0 else id) * 10000 + (id + 1 if Governors.is_county(c) else 0)


## 모든 세력 비교 표 (성이 많은 순)
static func realm_table(world: World) -> Array:
	var rows := []
	for r in world.realms:
		var s := Realms.totals(world, r.id)
		var name := r.name + (" (나)" if r.id == world.player_realm else "")
		var opt := {"chip": r.color, "mark": r.mark, "on": r.id == world.player_realm, "n": s.cities}
		var capital := Realms.capital(world, r.id)
		if capital >= 0:  # 누르면 수도로 (사용자 요청 2027-01-02)
			opt.merge({"link": str(capital), "tip": "수도 %s" % world.cities[capital].name})
		if Intel.knows_realm(world, world.player_realm, r.id):
			rows.append(S.line([name, s.cities, S.short(s.population), S.comma(s.soldiers), S.short(s.food)], opt))
		else:  # 정보망 밖 도시가 있으면 도시 수·대략 인구만
			rows.append(S.line([name, s.cities, Intel.rough_count(s.population), ["?", "dim"], ["?", "dim"]], opt))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.n > b.n)
	return [S.section("천하 세력", false, "누르면 수도로"), S.table(["세력", "성", "인구", "병사", "군량"], rows),
		S.note("?는 정보망 밖에 있는 성이 있어 모르는 값입니다.")]


## 세력을 누가 움직이는지: 플레이어 / AI 군주와 그 성향 (Phase 4-④)
static func _mood(world: World, realm_id: int) -> Array:
	if realm_id == RealmData.NONE:
		return [S.note("한나라 관리와 수비병이 성을 지킬 뿐, 밖으로 쳐들어오지는 않습니다.")]
	if realm_id == world.player_realm:
		return []
	var r := world.realms[realm_id]
	var mood := "호전적" if r.aggression >= 0.65 else ("신중함" if r.aggression >= 0.4 else "수비적")
	var sub := "매달 %d일에 출정을 정합니다" % GameConfig.AI_THINK_DAY
	if world.today < GameConfig.AI_WAR_START_DAY:
		sub = "%d일 뒤부터 출정합니다" % (GameConfig.AI_WAR_START_DAY - world.today)
	return [S.row("성향", "%s %d" % [mood, int(r.aggression * 100)], sub)]


## 고른 도시의 관리·장교 명단 (문관 + 백부장 이상 무관). 잠재력은 숨김 — 지금 능력치와 출신만 보임 (사용자 결정 2026-12-12)
static func talent_text(world: World, selected_city: int) -> Array:
	var city := world.cities[selected_city]
	if not Intel.knows_city(world, world.player_realm, selected_city):
		return [S.section("인재"), S.note("정보망 밖이라 어떤 인재가 있는지 모릅니다.")]
	var store := world.store
	# 문관·무관을 계급과 능력치 순으로
	var civil: Array[Vector2i] = []
	var military: Array[Vector2i] = []
	for id in store.resident_ids(selected_city):
		if store.alive[id] == 0 or store.city_id[id] != selected_city:
			continue
		if store.role[id] == PopulationStore.Role.OFFICIAL:
			civil.append(Vector2i(int(store.politics[id] + store.admin[id]), id))
		elif store.role[id] == PopulationStore.Role.SOLDIER and store.rank[id] >= PopulationStore.Rank.CENTURION:
			military.append(Vector2i(store.rank[id] * 1000 + int(store.leadership[id] + store.might[id]), id))
	civil.sort()
	civil.reverse()
	military.sort()
	military.reverse()
	var out := [S.section("문관 %d명" % civil.size()) ] + _people(world, civil, false)
	out += [S.section("무관 %d명" % military.size())] + _people(world, military, true)
	# 과거와 천거
	var y := city.this_year
	out.append(S.section("과거와 천거"))
	out.append(S.stats([S.stat("올해 급제", "%d명" % int(y.passed)), S.stat("천거", "%d명" % int(y.recommended)),
		S.stat("공적 승진", "%d명" % int(y.promoted))]))
	if city.realm == world.player_realm:
		out.append(S.row("한 해에 천거가 있을 확률", "%d%%" % roundi((1.0 - pow(1.0 - Talent.recommend_chance(world, city), 12.0)) * 100.0),
			"교화 %d · 세력 강함 %.1f배" % [int(city.education), Talent.realm_strength(world, city.realm)]))
	out.append(S.note(ExamSeats.exam_text(world, city)))
	out.append(S.note("과거는 해마다 %d월 결산일에 치릅니다. 문관 빈자리는 과거와 천거로만 채워집니다." % GameConfig.EXAM_MONTH))
	return out


## 사람 명단 표 (위에서 TALENT_SHOW_COUNT 명까지). 75 넘는 능력치는 풀색으로 눈에 띄게
static func _people(world: World, list: Array[Vector2i], military: bool) -> Array:
	if list.is_empty():
		return [S.note("없습니다.")]
	var store := world.store
	var rows := []
	for entry in list.slice(0, GameConfig.TALENT_SHOW_COUNT):
		var id: int = entry.y
		var tip := "%d세 · %s 출신" % [store.get_age(id, world.today), PopulationStore.ORIGIN_NAMES[store.origin[id]]]
		# 충성 (2026-12-22): LOYALTY_COUNCIL_MIN 미만 문관은 아직 계책을 내지 않음 (빼앗은 성에서 남은 사람 등)
		var loyalty := [int(store.loyalty[id]), S.low(store.loyalty[id], GameConfig.LOYALTY_COUNCIL_MIN, 0)]
		if military:
			tip += " · 전투 경험 %d" % int(store.experience[id])
			rows.append(S.line([store.names[id], [PopulationStore.RANK_NAMES[store.rank[id]], "dim"], _stat(store.leadership[id]),
				_stat(store.might[id]), store.merits[id], loyalty], {"tip": tip}))
		else:
			rows.append(S.line([store.names[id], [store.get_age(id, world.today), "dim"], _stat(store.politics[id]),
				_stat(store.admin[id]), loyalty], {"tip": tip}))
	var out := [S.table(["이름", "계급", "통솔", "무력", "공적", "충성"] if military else ["이름", "나이", "모사", "행정", "충성"], rows)]
	if list.size() > GameConfig.TALENT_SHOW_COUNT:
		out.append(S.note("이 밖에 %d명이 더 있습니다." % (list.size() - GameConfig.TALENT_SHOW_COUNT)))
	return out


static func _stat(v: float) -> Array:
	return [int(v), "good" if v >= 75.0 else ""]
