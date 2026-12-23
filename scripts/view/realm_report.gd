class_name RealmReport
extends RefCounted
## 이 파일이 하는 일: 옆 패널(상태창)의 [세력]·[인재] 탭 글자(BBCode)를 만듭니다. (화면 전용, 데이터를 읽기만 함)
##   - realm_text: 고른 도시 세력의 군주·도시 표(이름을 누르면 그 도시로) + 모든 세력 합계 표
##   - talent_text: 고른 도시의 문관·무관 명단 표와 과거·천거 소식 (잠재력은 숨김)
## 가독성 정리 (2026-12-16) 때 CityReport 에서 나눴습니다. 글자 모양은 ReportStyle.

const S := preload("res://scripts/view/report_style.gd")


## [세력] 탭 전체
static func realm_text(world: World, selected_city: int) -> String:
	return realm_cities_text(world, selected_city) + realm_table(world)


## 고른 도시가 속한 세력: 군주, 누가 움직이는지, 도시 표
static func realm_cities_text(world: World, selected_city: int) -> String:
	var city := world.cities[selected_city]
	var t := S.section(S.realm_chip(world, city.realm), true)
	t += S.kv([["군주", Realms.ruler_text(world, city.realm)], ["다스림", ai_text(world, city.realm)]], 1)
	t += S.section("도시  " + S.dim("(이름을 누르면 그 도시로)"))
	var rows := []
	var ids := Realms.cities_of(world, city.realm)
	# 군끼리 모아 보이게: 군치소 → 딸린 현 (2026-12-23). 주인 없는 땅은 너무 많아 고른 성의 군만
	if city.realm == RealmData.NONE and city.seat >= 0:
		ids = ids.filter(func(c: int) -> bool: return world.cities[c].seat == city.seat)
	ids.sort_custom(func(a: int, b: int) -> bool: return _order(world, a) < _order(world, b))
	for id in ids:
		var c := world.cities[id]
		var name := "%s[url=%d]%s[/url]" % ["▶ " if id == selected_city else "", id, ("  " if Governors.is_county(c) else "") + c.name]
		if not Intel.knows_city(world, world.player_realm, id):
			rows.append([name, Intel.rough_count(c.census.population), "?", "?", "?"])
			continue
		rows.append([name, comma(c.census.population), comma(c.census.soldiers), "%d일" % int(c.food_reserve_days()),
			str(int(c.security))])
	var s := Realms.totals(world, city.realm)
	if Intel.knows_realm(world, world.player_realm, city.realm):
		rows.append([S.gold("합계 %d곳" % s.cities), S.gold(comma(s.population)), S.gold(comma(s.soldiers)), "", ""])
	else:
		rows.append([S.gold("합계 %d곳" % s.cities), S.gold(Intel.rough_count(s.population)), "?", "", ""])
	t += S.table(["도시", "인구", "병사", "식량", "치안"], rows)
	return t


## 도시 표 순서: 군치소 번호 → 치소 먼저 → 번호
static func _order(world: World, id: int) -> int:
	var c := world.cities[id]
	return (c.seat if c.seat >= 0 else id) * 10000 + (id + 1 if Governors.is_county(c) else 0)


## 모든 세력 합계 표
static func realm_table(world: World) -> String:
	var t := S.section("천하 세력")
	var rows := []
	for r in world.realms:
		var s := Realms.totals(world, r.id)
		var name := "[color=%s]■[/color] %s%s" % [S.hex(r.color), r.name, S.gold(" ★") if r.id == world.player_realm else ""]
		if Intel.knows_realm(world, world.player_realm, r.id):
			rows.append([name, s.cities, comma(s.population), comma(s.soldiers), comma(int(s.food))])
		else:  # 정보망 밖 도시가 있으면 도시 수·대략 인구만
			rows.append([name, s.cities, Intel.rough_count(s.population), "?", "?"])
	t += S.table(["세력", "도시", "인구", "병사", "식량"], rows)
	t += S.dim("★ = 내 세력 · ? = 정보망 밖 도시가 있어 모름") + "\n"
	return t


## 세력을 누가 움직이는지: 플레이어 / AI 군주와 그 성향 (Phase 4-④)
static func ai_text(world: World, realm_id: int) -> String:
	if realm_id == RealmData.NONE:
		return "주인 없는 땅 (스스로 움직이지 않음)"
	if realm_id == world.player_realm:
		return "내 세력 (플레이어)"
	var r := world.realms[realm_id]
	var mood := "호전적" if r.aggression >= 0.65 else ("신중함" if r.aggression >= 0.4 else "수비적")
	var t := "AI · %s (호전성 %d%%) %s" % [mood, int(r.aggression * 100), S.dim("매달 %d일에 판단" % GameConfig.AI_THINK_DAY)]
	if world.today < GameConfig.AI_WAR_START_DAY:
		t += S.dim(" · %d일 뒤부터 출정" % (GameConfig.AI_WAR_START_DAY - world.today))
	return t


## 고른 도시의 관리·장교 명단 (문관 + 백부장 이상 무관). 잠재력은 숨김 — 지금 능력치와 출신만 보임 (사용자 결정 2026-12-12)
static func talent_text(world: World, selected_city: int) -> String:
	var city := world.cities[selected_city]
	if not Intel.knows_city(world, world.player_realm, selected_city):
		return S.section("%s 인재" % city.name, true) + "정보망 밖이라 어떤 인재가 있는지 모릅니다."
	var store := world.store
	var t := S.section("%s 인재" % city.name, true)
	t += ExamSeats.exam_text(world, city) + "\n"
	var y := city.this_year
	var pairs := [["올해 급제", "%d명" % int(y.passed)], ["천거", "%d명" % int(y.recommended)], ["공적 승진", "%d명" % int(y.promoted)]]
	t += S.kv(pairs, 3)
	if city.realm == world.player_realm:
		t += S.kv([["천거 기회", "한 해 약 %d%% %s" % [roundi((1.0 - pow(1.0 - Talent.recommend_chance(world, city), 12.0)) * 100.0),
			S.dim("(교화 %d, 세력 강함 %.1f배)" % [int(city.education), Talent.realm_strength(world, city.realm)])]]], 1)
	t += S.dim("과거는 해마다 %d월, 성마다 결산일. 문관 빈자리는 과거·천거로만 채워집니다. 잠재력은 아무도 모릅니다." % GameConfig.EXAM_MONTH) + "\n"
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
	t += S.section("문관 %d명" % civil.size())
	t += _people_table(world, civil, false)
	t += S.section("무관 %d명" % military.size())
	t += _people_table(world, military, true)
	return t


## 사람 명단 표 (위에서 TALENT_SHOW_COUNT 명까지)
static func _people_table(world: World, list: Array[Vector2i], military: bool) -> String:
	if list.is_empty():
		return S.dim("없음") + "\n"
	var store := world.store
	var rows := []
	for entry in list.slice(0, GameConfig.TALENT_SHOW_COUNT):
		var id: int = entry.y
		var origin: String = PopulationStore.ORIGIN_NAMES[store.origin[id]]
		var age := "%d" % store.get_age(id, world.today)
		if military:
			rows.append([store.names[id], age, PopulationStore.RANK_NAMES[store.rank[id]], S.dim(origin),
				int(store.leadership[id]), int(store.might[id]), store.merits[id], int(store.loyalty[id])])
		else:
			rows.append([store.names[id], age, S.dim(origin), int(store.politics[id]), int(store.admin[id]), int(store.loyalty[id])])
	# 충성 (2026-12-22): LOYALTY_COUNCIL_MIN 미만 문관은 아직 계책을 내지 않음 (빼앗은 성에서 남은 사람 등)
	var headers := ["이름", "나이", "계급", "출신", "통솔", "무력", "공적", "충성"] if military else ["이름", "나이", "출신", "모사", "행정", "충성"]
	var t := S.table(headers, rows)
	if list.size() > GameConfig.TALENT_SHOW_COUNT:
		t += S.dim("… 외 %d명" % (list.size() - GameConfig.TALENT_SHOW_COUNT)) + "\n"
	return t


## 12345 → "12,345" (CityReport 와 같은 모양)
static func comma(n: int) -> String:
	return CityReport.comma(n)
