class_name CityReport
extends RefCounted
## 이 파일이 하는 일: 옆 패널(상태창)에 보여 줄 "도시" 글자(BBCode)를 만듭니다. (화면 전용, 데이터를 읽기만 함)
##   - city_brief: 패널 맨 위에 늘 보이는 짧은 요약 (이름·세력 + 핵심 숫자 8개 + 경고)
##   - city_text: [도시 현황] 탭 (개요·물자·인구·건물·연령·직업·장교·능력치를 묶음별 표로)
## 세력·인재 탭 글자는 RealmReport, 글자 모양(제목·표·색)은 ReportStyle 이 맡습니다.
## 가독성 정리 (2026-12-16): 긴 문장을 "이름 숫자" 표로 바꾸고, 같은 숫자를 위·아래에 두 번 쓰지 않음.

const S := preload("res://scripts/view/report_style.gd")


## 패널 맨 위 요약 (인구 조사 값이라 가벼움). 자세한 건 [도시 현황] 탭에 있음
static func city_brief(world: World, city_id: int) -> String:
	var city := world.cities[city_id]
	var t := "[font_size=22][b]%s[/b][/font_size]   %s\n" % [city.name, S.realm_chip(world, city.realm)]
	t += S.dim(city.description) + "\n"
	if not Intel.knows_city(world, world.player_realm, city_id):
		# 정보망 밖: 누구나 아는 것(주인·대략 인구)만 (Phase 4-⑥)
		t += S.kv([["인구", "%s명" % Intel.rough_count(city.census.population)]], 1)
		t += S.dim("정보망 밖이라 병력·군량을 모릅니다.") + "\n"
		return t
	t += S.kv([
		["인구", "%s / %s" % [comma(city.census.population), comma(city.pop_cap)]],
		["병사", comma(city.census.soldiers)],
		["식량", "%s일분" % comma(int(city.food_reserve_days()))],
		["치안 (백성 곡식)", str(int(city.security))],
		["교화", str(int(city.education))],
		["세율", "%d%% %s" % [roundi(city.tax_rate * 100), S.dim("(먹고살 %d%%)" % roundi(city.subsistence_tax * 100))]],
		["살림", _pct_color(city.civil_food_ratio)],
		["결산일", "매달 %d일" % city.settle_day],
		["백성 곡식", "%s일분" % comma(int(city.civil_food / maxf(city.daily.get("civil_need", 0.0), 1.0)))],
	])
	t += _alerts(city)
	return t


## 요약 아래 경고 줄들 (없으면 빈 글자)
static func _alerts(city: CityData) -> String:
	var t := ""
	if city.civil_hunger > 0.0:
		t += S.alert("백성이 덜 먹는 중: 치안·생산이 떨어지고 백성이 떠납니다")
	elif NaturalGrowth.land_pressure(city) >= GameConfig.LAND_ALERT_SHARE:
		t += S.alert("땅이 빠듯함: 더 늘면 백성 몫이 모자랍니다", false)
	if city.military_hardship > 0.0:
		t += S.alert("비축이 모자라 병사 사기가 떨어지고 탈영이 늘어납니다")
	if city.starving_days > 0:
		t += S.alert("이번 달 비축 식량이 바닥난 날 %d일" % city.starving_days)
	if city.bandits > 0:
		t += S.alert("성 둘레 도적 %d명 (치안 하락·식량 노략)" % city.bandits)
	for w in FacilityText.warnings(city):
		t += S.alert(w, false)
	return t


## 100% 아래면 붉게
static func _pct_color(ratio: float) -> String:
	var text := "%d%%" % roundi(ratio * 100)
	return text if ratio >= 0.995 else "[color=%s]%s[/color]" % [S.BAD, text]


## [도시 현황] 탭. 길 이름은 눌러서 그 도시로 갈 수 있음 ([url])
static func city_text(world: World, city: CityData, s: Dictionary) -> String:
	if not Intel.knows_city(world, world.player_realm, city.id):
		return S.section("정보망 밖", true) + "자세한 사정을 모릅니다.\n\n" \
			+ S.dim("내 도시의 교화도·상업을 높이면 정보망이 넓어지고, 척후를 보내 근처를 살피면 보입니다.") \
			+ "\n" + _overview(world, city)
	var t := _overview(world, city, true)
	t += _supplies(city)
	t += _people(city, s)
	t += S.section("건물  " + S.dim("(인구에 맞춰 저절로 생김)"))
	t += S.table(["건물", "칸", "효과"], FacilityText.rows(city))
	t += S.section("연령")
	var ages := []
	for i in PopulationStats.AGE_BAND_NAMES.size():
		ages.append([PopulationStats.AGE_BAND_NAMES[i], comma(s.age_bands[i]), S.dim("%d%%" % _pct(s.age_bands[i], s.total))])
	t += S.table(["구간", "명", "비율"], ages)
	t += S.section("직업")
	var roles := []
	for i in PopulationStore.ROLE_NAMES.size():
		roles.append([PopulationStore.ROLE_NAMES[i], comma(s.roles[i])])
	t += S.kv(roles, 3)
	t += S.dim("이번 달 노역에 나간 백성 약 %s명 (휴농기 10~2월에 많음)" % comma(int(city.census.get("corvee", 0)))) + "\n"
	t += S.section("장교")
	var R := PopulationStore.Rank
	t += S.kv([["장군", s.ranks[R.GENERAL]], ["천인장", s.ranks[R.CHILIARCH]], ["백부장", s.ranks[R.CENTURION]],
		["십인장", s.ranks[R.SQUAD_LEADER]], ["문관", s.ranks[R.OFFICIAL]]], 3)
	t += S.section("성인 평균 능력치")
	var stats := []
	for i in s.avg_stats.size():  # 앞의 여섯 가지만 (용인술·아첨은 화면에 보이지 않음)
		stats.append([PopulationStore.STAT_NAMES[i], "%.1f" % s.avg_stats[i]])
	t += S.kv(stats, 3)
	return t


## 개요: 성 크기·태수·호구 장부·성벽·날씨·정보망·실제 인구·길 (누구나 아는 것 + 내 도시면 정보망)
static func _overview(world: World, city: CityData, first := false) -> String:
	var t := S.section("개요", first)
	var pairs := []
	if city.seat >= 0:
		# 군과 치소, 함께 병사를 모으는 현들 (Commandery, 2026-12-23)
		var at := "치소" if city.seat == city.id else "치소 [url=%d]%s[/url]" % [city.seat, world.cities[city.seat].name]
		pairs.append(["소속", "%s %s" % [city.commandery, S.dim("(%s%s)" % [at, " · " + city.hanja if city.hanja != "" else ""])]])
		if city.realm == world.player_realm and city.realm != RealmData.NONE:
			var b := Commandery.base(world, city.id)
			pairs.append(["출정 묶음", "현 %d곳 · 병사 %s명 %s" % [Commandery.group(world, city.id).size(),
				comma(Commandery.soldiers(world, city.id)), S.dim("(집결지 %s)" % world.cities[b].name)]])
	if city.map != null:
		# 성 크기는 누구나 앎. 고증 = 실제 성벽 크기, 인구 = 인구로 어림, 등급 = 현성 대·중·소 (WallSize)
		var side_km := (city.map.wall_radius * 2 + 1) * GameConfig.CITY_TILE_METERS / 1000.0
		pairs.append(["성 크기", "한 변 약 %.1fkm %s" % [side_km, S.dim("(%s)" % {"고증": "실제 성벽 고증", "인구": "인구로 어림",
			"지정": "시험장 지정", "등급": "%s · 성문 %d곳" % [
			"%s성" % CastleClass.NAMES[city.map.castle], GameConfig.CASTLE_GATES[city.map.castle]]}[WallSize.source(city)])]])
	if Intel.knows_city(world, world.player_realm, city.id):
		pairs.append([Governors.title(city), GovernorWindow.governor_text(world, city)])
		pairs.append(["호구 장부", "백성의 %d%% %s" % [roundi(city.registered * 100), S.dim("(문관 자리 %d/%d · 걷힌 세금 %d%%)" % [
			int(city.registry.filled), int(city.registry.posts), roundi(Registry.collected_share(city) * 100)])]])
		pairs.append(["성벽·성문", "%d%% · %d%%" % [int(city.wall_condition), int(city.gate_condition)]])
		pairs.append(["병사", "훈련(평균 무력) %d · 사기 %d" % [int(city.census.get("soldier_might", 0.0)),
			int(city.census.get("soldier_morale", 100.0))]])
	if world.weather.size() == world.cities.size():
		pairs.append(["오늘 날씨", Weather.NAMES[world.weather[city.id]]])  # 비·눈이면 활·행군·기병 돌격이 약해짐
	if city.realm == world.player_realm and world.player_realm != RealmData.NONE:
		pairs.append(["정보망", "%s %s" % [range_text(Intel.intel_range(city)), S.dim("(교화 %d)" % int(city.education))]])
	if city.historical_population > 0:
		# 140년 조사는 군 전체(현 여러 개) 인구. 190년 값은 난리 피해를 어림한 것.
		pairs.append(["실제 인구", "%s명 → %s명 %s" % [comma(city.historical_population),
			comma(roundi(city.historical_population * city.loss_190)), S.dim("(%s 140년→190년%s)" % [city.commandery,
				", 군 인구를 현에 나눈 어림" if city.seat >= 0 else ""])]])
	var roads := PackedStringArray()
	for n in city.neighbors:
		roads.append("[url=%d]%s[/url] %s" % [n, world.cities[n].name, S.dim("%d일" % Realms.travel_days(world, city.id, n))])
	pairs.append(["길", ", ".join(roads)])
	var ways := PackedStringArray()  # 강을 따라 바로 다음 나루까지 (수송선이 다님, Waterways)
	for n in Waterways.neighbors(world, city.id):
		ways.append("[url=%d]%s[/url] %s" % [n, world.cities[n].name, S.dim("%d일" % ceili(Waterways.days(world, city.id, n)))])
	if not ways.is_empty():
		pairs.append(["뱃길", ", ".join(ways)])
	var key := KeyPorts.info(world, city.id)  # 빼앗기면 보급로가 끊기는 나루 (2026-12-26)
	if not key.is_empty():
		var why := PackedStringArray()
		if key.cut > 0.0:
			why.append("%s명이 사는 뱃길이 끊김" % comma(int(key.cut)))
		why.append("적의 배가 %s명이 사는 곳까지 들어옴" % comma(int(key.open / GameConfig.KEY_PORT_OPEN_SHARE)))
		pairs.append(["요충지 나루", "빼앗기면 %s%s" % [", ".join(why), S.dim(" (그래서 병사 %d명을 먼저 둠)" % key.garrison) if city.realm == world.player_realm else ""]])
	return t + S.kv(pairs, 1)


## 물자 표: 보유 · 하루 들어옴 · 하루 나감 (2026-12-22: 금·군수물자 없앰. 군주 식량·백성 곡식·말·배)
static func _supplies(city: CityData) -> String:
	var d := city.daily
	var t := S.section("물자")
	t += S.table(["", "보유", "하루 +", "하루 −"], [
		["식량", comma(int(city.food)), comma(int(d.food_in)), comma(int(d.food_out))],
		["백성 곡식", comma(int(city.civil_food)), "", ""],
		["말", "%d필%s" % [city.horses, S.dim(" (산지)") if city.horse_land else ""], "",
			S.dim("식량 %d" % int(city.horses * GameConfig.HORSE_FOOD_PER_DAY))],
		["배", "%d척" % city.boats, "", ""],
	])
	return t


## 인구: 남녀·기혼 + 올해/작년 집계 표
static func _people(city: CityData, s: Dictionary) -> String:
	var t := S.section("인구")
	t += S.kv([["모두", "%s명" % comma(s.total)], ["남 / 여", "%s / %s" % [comma(s.male), comma(s.female)]],
		["기혼", "%s쌍" % comma(s.married / 2)], ["치안", str(int(city.security))]])
	var y := city.this_year
	var l := city.last_year
	var rows := [
		["출생", comma(y.births), comma(l.births)],
		["사망", comma(y.deaths), comma(l.deaths)],
		["결혼", "%s쌍" % comma(y.marriages), "%s쌍" % comma(l.marriages)],
		["성인이 됨", comma(y.adults), comma(l.adults)],
		["유민 떠남", comma(y.fled), comma(l.fled)],
		["유민 들어옴", comma(y.arrived), comma(l.arrived)],
		["유민 정착", comma(y.settled), comma(l.settled)],
	]
	if y.killed > 0 or l.killed > 0:
		rows.append(["[color=%s]전사[/color]" % S.BAD, comma(y.killed), comma(l.killed)])
	if y.starved > 0 or l.starved > 0:
		rows.append(["[color=%s]굶어 죽음[/color]" % S.BAD, comma(y.starved), comma(l.starved)])
	t += S.table(["", "올해", "작년"], rows)
	return t


## 지도 거리 → "행군 약 N일 거리"
static func range_text(dist: float) -> String:
	return "행군 약 %d일 거리" % maxi(int(round(dist / GameConfig.MAP_UNITS_PER_MARCH_DAY)), 1)


static func _pct(part: int, whole: int) -> int:
	return 0 if whole == 0 else part * 100 / whole


## 12345 → "12,345"
static func comma(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
