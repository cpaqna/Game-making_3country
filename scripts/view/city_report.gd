class_name CityReport
extends RefCounted
## 이 파일이 하는 일: 옆 정보창에 보여 줄 "도시" 내용 조각(ReportStyle)을 만듭니다. (화면 전용, 데이터를 읽기만 함)
##   - city_brief: 창 맨 위에 늘 보이는 것 (이름·세력 + 큰 숫자 넷 + 경고)
##   - city_text: [도시] 탭. 자주 보는 묶음은 펼쳐 두고, 건물·사람 구성·성 내력은 접어 둠
## 세력·인재 탭은 RealmReport, 자리 잡기와 그리기는 InfoSheet 가 맡습니다.
## 정보창 새 디자인 (2026-12-29): 가장 궁금한 넷(인구·병사·군량·치안)만 크게, 설명은 마우스를 올리면 뜨게.

const S := preload("res://scripts/view/report_style.gd")
const MILITIA_TIP := "민병은 성이 공격받을 때 함께 지키러 나서는 백성입니다. 출정에는 데려갈 수 없습니다"


## 창 맨 위 요약 (인구 조사 값이라 가벼움)
static func city_brief(world: World, city_id: int) -> Array:
	var city := world.cities[city_id]
	var out := [S.title(city.name, city.hanja, Realms.realm_color(world, city.realm),
		Realms.realm_mark(world, city.realm), Realms.realm_name(world, city.realm), city.description)]
	if not Intel.knows_city(world, world.player_realm, city_id):
		# 정보망 밖: 누구나 아는 것(주인·대략 인구)만 (Phase 4-⑥)
		var few := TargetReport.militia(world, city_id)  # 민병은 인구로 어림할 수 있음 (2027-01-02)
		var seen := [S.stat("인구", Intel.rough_count(city.census.population), "어림")]
		if few > 0:
			seen.append(S.stat("민병", "약 %s" % S.comma(few), "어림", {"tip": MILITIA_TIP}))
		out.append(S.stats(seen))
		out.append(S.note("정보망 밖이라 병력과 군량을 모릅니다. 척후를 보내면 볼 수 있습니다."))
		return out
	var food_days := int(city.food_reserve_days())
	var net := int(FoodBook.total(FoodBook.pace(city)))
	var militia := Militia.count(city)  # 공성전이 벌어지면 병사에 더해질 백성 (사용자 요청 2027-01-02)
	var morale := "사기 %d" % int(city.census.get("soldier_morale", 100.0)) if city.census.soldiers > 0 else "지키는 이 없음"
	out.append(S.stats([
		S.stat("인구", S.comma(city.census.population), "한계 %s" % S.comma(city.pop_cap),
			{"ratio": city.census.population / maxf(city.pop_cap, 1.0), "tip": "막대가 가득 차면 이 땅이 먹여 살릴 수 있는 만큼 찬 것입니다"}),
		S.stat("병사", S.comma(city.census.soldiers), "+ 민병 %s" % S.comma(militia) if militia > 0 else morale,
			{"tip": "이 성에 있는 병사입니다. 출정할 때는 같은 군의 현들이 함께 모읍니다" + ("\n" + MILITIA_TIP if militia > 0 else "")}),
		S.stat("군량", "%s일" % S.comma(food_days), "하루 %s%s" % ["+" if net >= 0 else "", S.comma(net)],
			{"tone": S.low(food_days, 30, 90), "tip": FoodTip.city(world, city)}),
		S.stat("치안", str(int(city.security)), "백성 곡식 %s일" % S.comma(int(CivilGranary.days(city))),
			{"ratio": city.security / 100.0, "tone": S.low(city.security, 25, 45), "tip": FoodTip.civil(city)}),
	]))
	out.append_array(_alerts(city))
	return out


## 요약 아래 경고들 (없으면 빈 목록)
static func _alerts(city: CityData) -> Array:
	var out := []
	if city.civil_hunger > 0.0:
		out.append(S.alert("백성이 굶주려 치안과 생산이 떨어지고 떠나는 사람이 늘어납니다"))
	elif NaturalGrowth.land_pressure(city) >= GameConfig.LAND_ALERT_SHARE:
		out.append(S.alert("땅이 빠듯합니다. 사람이 더 늘면 백성 몫이 모자랍니다", false))
	if city.military_hardship > 0.0:
		out.append(S.alert("비축이 모자라 병사 사기가 떨어지고 탈영이 늘어납니다"))
	if city.starving_days > 0:
		out.append(S.alert("이번 달에 비축 식량이 바닥난 날이 %d일 있었습니다" % city.starving_days))
	if city.bandits > 0:
		out.append(S.alert("성 둘레에 도적 %d명이 식량을 노략하고 있습니다" % city.bandits))
	for w in FacilityText.warnings(city):
		out.append(S.alert(w, false))
	return out


## [도시] 탭
static func city_text(world: World, city: CityData, s: Dictionary) -> Array:
	if not Intel.knows_city(world, world.player_realm, city.id):
		return _near(world, city) + _about(world, city, false)
	return _rule(world, city) + _army(world, city) + _supplies(world, city) + _near(world, city) + _changes(city) \
			+ _buildings(city) + _make_up(city, s) + _about(world, city, true)


## 다스림: 태수·호구 장부·세율·살림·교화
static func _rule(world: World, city: CityData) -> Array:
	var who := GovernorWindow.governor_text(world, city)
	var cut := who.find(" (")
	var over := city.tax_rate > city.subsistence_tax + 0.005
	var living := city.civil_food_ratio
	return [
		S.section("다스림"),
		S.row(Governors.title(city), who if cut < 0 else who.left(cut), "" if cut < 0 else who.substr(cut + 2).trim_suffix(")").replace("·", " · ")),
		S.row("호구 장부", "%d%%" % roundi(city.registered * 100), "문관 자리 %d곳 중 %d곳 참 · 세금 %d%% 걷힘" % [
			int(city.registry.posts), int(city.registry.filled), roundi(Registry.collected_share(city) * 100)],
			{"ratio": city.registered, "tip": "장부에 오른 백성에게서만 세금을 걷고 병사를 뽑습니다"}),
		S.row("세율", "%d%%" % roundi(city.tax_rate * 100), "균형세율 %d%%" % roundi(city.subsistence_tax * 100),
			{"tone": "bad" if over else ""}),
		S.row("백성 살림", "%d%%" % roundi(living * 100), "", {"tone": S.low(living, 0.9, 0.995), "tip": "100%면 배불리 먹고 있는 것입니다"}),
		S.row("교화", str(int(city.education)), "", {"tip": "높을수록 인재가 많이 나오고 정보망이 넓어집니다"}),
	]


## 군사: 함께 모으는 병사·훈련·성벽
static func _army(world: World, city: CityData) -> Array:
	var out := [S.section("군사")]
	if city.seat >= 0 and city.realm == world.player_realm and city.realm != RealmData.NONE:
		# 함께 병사를 모으는 현들 (Commandery, 2026-12-23)
		var n := Commandery.group(world, city.id).size()
		out.append(S.row("출정할 수 있는 병사", "%s명" % S.comma(Commandery.soldiers(world, city.id)),
			"같은 군의 현성 %d곳을 모두 집결했을 때" % n if n > 1 else ""))
	var militia := Militia.count(city)
	if militia > 0:
		out.append(S.row("성을 지킬 사람", "%s명" % S.comma(Militia.defenders(city)),
			"병사 %s + 민병 %s" % [S.comma(city.census.soldiers), S.comma(militia)], {"tip": MILITIA_TIP}))
		if city.census.soldiers > 0:  # 맨 위 병사 칸에는 민병이 대신 보이므로 사기는 여기에
			out.append(S.row("병사 사기", str(int(city.census.get("soldier_morale", 100.0)))))
	out.append(S.row("병사 무력", str(int(city.census.get("soldier_might", 0.0))), "", {"tip": "병사들의 평균 무력"}))
	out.append(S.row("병사 경험", str(int(city.census.get("soldier_xp", 0.0))), "", {"tip": "훈련과 실전으로 쌓은 전투 경험(0~100). 훈련만으로는 %d까지 오릅니다" % int(GameConfig.TRAIN_BATTLE_XP_CAP)}))
	out.append(S.row("성벽", "%d%%" % int(city.wall_condition), "", {"tone": S.low(city.wall_condition, 40, 70)}))
	out.append(S.row("성문", "%d%%" % int(city.gate_condition), "", {"tone": S.low(city.gate_condition, 40, 70)}))
	var key := KeyPorts.info(world, city.id)  # 빼앗기면 보급로가 끊기는 나루 (2026-12-26)
	if not key.is_empty():
		var why := PackedStringArray()
		if key.cut > 0.0:
			why.append("%s명이 사는 뱃길이 끊기고" % S.comma(int(key.cut)))
		why.append("적의 배가 %s명이 사는 곳까지 들어옵니다" % S.comma(int(key.open / GameConfig.KEY_PORT_OPEN_SHARE)))
		out.append(S.row("요충지 나루", "수비대 %d명" % key.garrison if city.realm == world.player_realm else "",
			"빼앗기면 " + ", ".join(why), {"tone": "warn"}))
	if city.realm == world.player_realm and city.seat >= 0 and BorderGuard.level(world, city.id) != BorderGuard.INNER:  # 국경 방어선 (2027-01-01)
		var front := BorderGuard.level(world, city.id) == BorderGuard.FRONT
		out.append(S.row("국경 방어선", "맞닿은 현" if front else "뒷줄 현", "", {"tone": "warn" if front else "",
			"tip": "같은 군의 병사를 안쪽 현보다 %s배쯤 더 둡니다" % String.num(BorderGuard.weight(world, city.id), 1)}))
	var lost := ConvoyRaids.lost_to(world, world.player_realm, city.id)  # 길목에서 우리 수송대를 덮친 성 (2027-01-01)
	if lost > 0.0 and city.realm != world.player_realm:
		out.append(S.row("우리 수송대 습격", "식량 %s 빼앗김" % S.comma(int(lost)), "", {"tone": "bad", "tip": "최근 한 해 동안 이 성의 병사가 길목에서 빼앗아 간 식량"}))
	if city.this_year.raided_food > 0 and city.realm == world.player_realm:
		out.append(S.row("길목 습격", "올해 식량 %s 빼앗음" % S.comma(city.this_year.raided_food)))
	return out


## 곡식과 물자: 보유 · 하루 들어옴 · 하루 나감 (2026-12-22: 군주 식량·백성 곡식·말·배)
static func _supplies(world: World, city: CityData) -> Array:
	var d := city.daily
	var out := [S.section("곡식과 물자", false, "커서를 올리면 까닭별 내역"), S.table(["", "가진 것", "하루 들어옴", "하루 나감"], [
		S.line(["군주 식량", S.comma(int(city.food)), ["+" + S.comma(int(d.food_in)), "good"], ["−" + S.comma(int(d.food_out)), "bad"]], {"tip": FoodTip.city(world, city)}),
		S.line(["백성 곡식", S.comma(int(city.civil_food)), "", ""], {"tip": FoodTip.civil(city)}),
		S.line(["말", "%d필" % city.horses, "", ["식량 %d" % int(city.horses * GameConfig.HORSE_FOOD_PER_DAY), "dim"]],
			{"tip": "말 산지입니다" if city.horse_land else ""}),
		S.line(["배", "%d척" % city.boats, "", ""]),
	])]
	if city.realm == world.player_realm and city.realm != RealmData.NONE:  # 비축 정책 (2027-01-01)
		out.append(S.row("비축 목표", "%d일분" % int(StockPolicy.days_of(world, city)),
			"이 성만 따로" if city.stock_days >= 0 else StockPolicy.NAMES[StockPolicy.key_of(world, city)],
			{"tip": "비축 창에서 정합니다. 나라 식량이 모자라면 모든 성이 같은 비율로 줄어듭니다"}))
	return out


## 가까운 성: 길과 뱃길 (이름을 누르면 그 도시로)
static func _near(world: World, city: CityData) -> Array:
	var roads := []
	for n in city.neighbors:
		roads.append({"t": world.cities[n].name, "sub": ("들길 " if Realms.is_track(world, city.id, n) else "") + "%dkm %s일" % [
			roundi(city.world_pos.distance_to(world.cities[n].world_pos) * GameConfig.KM_PER_MAP_UNIT), S.days(Realms.travel_days(world, city.id, n))], "link": str(n)})
	var out := [S.section("가까운 성"), S.chips("걸어서", roads)]
	var ways := []  # 강을 따라 바로 다음 나루까지 (수송선이 다님, Waterways)
	for n in Waterways.neighbors(world, city.id):
		ways.append({"t": world.cities[n].name, "sub": "%d일" % ceili(Waterways.days(world, city.id, n)), "link": str(n)})
	if not ways.is_empty():
		out.append(S.chips("배로", ways))
	return out


## 인구 변화: 올해/작년 집계 표
static func _changes(city: CityData) -> Array:
	var y := city.this_year
	var l := city.last_year
	var rows := [
		S.line(["출생", S.comma(y.births), S.comma(l.births)]),
		S.line(["사망", S.comma(y.deaths), S.comma(l.deaths)]),
		S.line(["결혼", "%s쌍" % S.comma(y.marriages), "%s쌍" % S.comma(l.marriages)]),
		S.line(["어른이 됨", S.comma(y.adults), S.comma(l.adults)]),
		S.line(["유민 떠남", S.comma(y.fled), S.comma(l.fled)]),
		S.line(["유민 들어옴", S.comma(y.arrived), S.comma(l.arrived)]),
		S.line(["유민 정착", S.comma(y.settled), S.comma(l.settled)]),
	]
	if y.killed > 0 or l.killed > 0:
		rows.append(S.line([["전사", "bad"], [S.comma(y.killed), "bad"], S.comma(l.killed)]))
	if y.starved > 0 or l.starved > 0:
		rows.append(S.line([["굶어 죽음", "bad"], [S.comma(y.starved), "bad"], S.comma(l.starved)]))
	return [S.section("인구 변화"), S.table(["", "올해", "작년"], rows)]


static func _buildings(city: CityData) -> Array:
	var out := [S.section("건물", true, "인구에 맞춰 저절로 생김")]
	for r: Array in FacilityText.rows(city):
		out.append(S.row(r[0], r[1], r[2]))
	return out


## 사람 구성: 남녀·직업·나이·장교·능력치
static func _make_up(city: CityData, s: Dictionary) -> Array:
	var total := maxi(s.total, 1)
	var out := [S.section("사람 구성", true),
		S.row("남 / 여", "%s / %s" % [S.comma(s.male), S.comma(s.female)], "혼인한 부부 %s쌍" % S.comma(s.married / 2))]
	var roles := []
	for i in PopulationStore.ROLE_NAMES.size():
		roles.append(S.line([PopulationStore.ROLE_NAMES[i], S.comma(s.roles[i]), ["%d%%" % (s.roles[i] * 100 / total), "dim"]]))
	out.append(S.table(["직업", "명", "비율"], roles))
	out.append(S.note("이번 달 노역에 나간 백성은 약 %s명입니다. 노역은 휴농기(10~2월)에 많습니다." % S.comma(int(city.census.get("corvee", 0)))))
	var ages := []
	for i in PopulationStats.AGE_BAND_NAMES.size():
		ages.append(S.line([PopulationStats.AGE_BAND_NAMES[i], S.comma(s.age_bands[i]), ["%d%%" % (s.age_bands[i] * 100 / total), "dim"]]))
	out.append(S.table(["나이", "명", "비율"], ages))
	var R := PopulationStore.Rank
	out.append(S.table(["장군", "천인장", "백부장", "십인장", "문관"], [
		S.line([s.ranks[R.GENERAL], s.ranks[R.CHILIARCH], s.ranks[R.CENTURION], s.ranks[R.SQUAD_LEADER], s.ranks[R.OFFICIAL]])]))
	var names := []
	var values := []
	for i in s.avg_stats.size():  # 앞의 여섯 가지만 (용인술·아첨은 화면에 보이지 않음)
		names.append(PopulationStore.STAT_NAMES[i])
		values.append("%.1f" % s.avg_stats[i])
	out.append(S.note("어른의 평균 능력치"))
	out.append(S.table(names, [S.line(values)]))
	return out


## 성 내력: 소속·크기·실제 인구 (누구나 아는 것) + 정보망·결산일(known = 정보망 안)
static func _about(world: World, city: CityData, known: bool) -> Array:
	var out := [S.section("성 내력", known)]
	if city.seat >= 0:
		out.append(S.row("소속", city.commandery, "군의 치소" if city.seat == city.id else "치소는 %s" % world.cities[city.seat].name,
			{"link": str(city.seat)} if city.seat != city.id else {}))
	if city.map != null:
		# 고증 = 실제 성벽 크기, 인구 = 인구로 어림, 등급 = 현성 대·중·소 (WallSize)
		var side_km := (city.map.wall_radius * 2 + 1) * GameConfig.CITY_TILE_METERS / 1000.0
		out.append(S.row("성 크기", "한 변 약 %.1fkm" % side_km, {"고증": "실제 성벽 크기", "인구": "인구로 어림한 크기", "지정": "시험장 지정",
			"등급": "%s성 · 성문 %d곳" % [CastleClass.NAMES[city.map.castle], GameConfig.CASTLE_GATES[city.map.castle]]}[WallSize.source(city)]))
	if city.historical_population > 0:
		# 140년 조사는 군 전체(현 여러 개) 인구. 190년 값은 난리 피해를 어림한 것.
		out.append(S.row("역사 속 인구", "%s명" % S.comma(roundi(city.historical_population * city.loss_190)),
			"140년 %s의 %s명에서 난리 피해를 어림%s" % [city.commandery, S.comma(city.historical_population),
				". 군 인구를 현에 나눈 값" if city.seat >= 0 else ""]))
	if world.weather.size() == world.cities.size():
		out.append(S.row("오늘 날씨", Weather.NAMES[world.weather[city.id]], "", {"tip": "비나 눈이 오면 활·행군·기병 돌격이 약해집니다"}))
	if known and city.realm == world.player_realm and world.player_realm != RealmData.NONE:
		out.append(S.row("정보망", range_text(Intel.intel_range(city))))
	if known:
		out.append(S.row("결산일", "매달 %d일" % city.settle_day, "", {"tip": "이날 인구 조사·출산·유민 정착을 셈합니다"}))
	return out


## 지도 거리 → "행군 약 N일 거리"
static func range_text(dist: float) -> String:
	return "행군 약 %d일 거리" % maxi(int(round(dist / GameConfig.MAP_UNITS_PER_MARCH_DAY)), 1)


## 12345 → "12,345"
static func comma(n: int) -> String:
	return ReportStyle.comma(n)
