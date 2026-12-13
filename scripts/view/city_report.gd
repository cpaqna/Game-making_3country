class_name CityReport
extends RefCounted
## 옆 패널에 보여 줄 글자(BBCode)를 만드는 곳입니다. (화면 전용, 데이터를 읽기만 함)
##   - city_brief: 도시 짧은 요약 (실제 군 인구, 물자, 길)
##   - city_text: 도시 자세한 현황 (인구 통계, 연간 집계, 건물, 말, 연령·직업·능력치)
##   - realm_cities_text: 그 도시 세력의 도시 목록 (이름을 누르면 그 도시로)
##   - realm_table: 세력별 합계 표
##   - talent_text: 그 도시의 인재 명단


## 도시 하나의 짧은 요약 (인구 조사 값이라 가벼움)
static func city_brief(world: World, city_id: int) -> String:
	var city := world.cities[city_id]
	var color := Realms.realm_color(world, city.realm).to_html(false)
	var t := "[font_size=22][b]%s[/b][/font_size]  [color=#%s]■[/color] %s\n" % [
		city.name, color, Realms.realm_name(world, city.realm)]
	t += "%s\n" % city.description
	if city.historical_population > 0:
		t += "[color=#bbbbbb]실제 %s 인구 %s명 (140년 호구 조사)[/color]\n" % [city.commandery, comma(city.historical_population)]
	if not Intel.knows_city(world, world.player_realm, city_id):
		# 정보망 밖: 누구나 아는 것(주인·대략 인구)만 (Phase 4-⑥)
		t += "인구 %s명\n" % Intel.rough_count(city.census.population)
		t += "[color=#bbbbbb]정보망 밖이라 병력·군량을 모릅니다. (교화도·상업이 높은 도시는 더 멀리 알고, 척후를 보내면 보입니다)[/color]\n"
	else:
		t += "인구 %s / 한계 %s · 병사 %s · 성인 %s\n" % [comma(city.census.population), comma(city.pop_cap), comma(city.census.soldiers), comma(city.census.adults)]
		# 세금과 백성 살림 (Taxation): 세후 식량 ÷ 먹을 양
		t += "세율 %d%% (먹고살 세율 %d%%) · 백성 살림 %d%% · 상업 발달 %d%%\n" % [roundi(city.tax_rate * 100),
			roundi(city.subsistence_tax * 100), roundi(city.civil_food_ratio * 100), roundi(city.commerce_dev * 100)]
		if city.civil_hunger > 0.0:
			t += "[color=#ff7766]백성이 덜 먹는 중: 치안·생산이 떨어지고 백성이 떠납니다[/color]\n"
		elif NaturalGrowth.land_pressure(city) >= GameConfig.LAND_ALERT_SHARE:
			t += "[color=#ffcc66]땅이 빠듯함: 더 늘면 백성 몫이 모자라집니다[/color]\n"
		if city.military_hardship > 0.0:
			t += "[color=#ff7766]비축이 모자라 병사 사기가 떨어지고 탈영이 늘어납니다[/color]\n"
		# 상인 행렬: 다니는 상단 수와 사 오는 곡식 (사 오는 만큼 인구 한계가 늘어남)
		var caravans := world.trade.count_from(city_id)
		if city.import_rate >= 1.0:
			t += "상단 %d개 다니는 중 · 사 오는 곡식 하루 %s (땅 한계 %s + %s명)\n" % [caravans, comma(int(city.import_rate)),
				comma(city.land_cap), comma(city.pop_cap - city.land_cap)]
		elif caravans > 0:
			t += "상단 %d개가 곡식을 사러 다니는 중\n" % caravans
		t += "식량 %s (비축 %d일) · 군수 %s · 금 %s\n" % [comma(int(city.food)), int(city.food_reserve_days()),
			comma(int(city.goods)), comma(int(city.gold))]
		t += "치안 %d · 교화도 %d · 말 %d필 · 성벽 %d%% · 성문 %d%%\n" % [int(city.security), int(city.education), city.horses,
			int(city.wall_condition), int(city.gate_condition)]
		t += "병사 훈련도(평균 무력) %d · 사기 %d\n" % [int(city.census.get("soldier_might", 0.0)), int(city.census.get("soldier_morale", 100.0))]
	if city.realm == world.player_realm and world.player_realm != RealmData.NONE:
		t += "정보망 %s (교화도 %d + 상업 %d)\n" % [_range_text(Intel.intel_range(city)), int(city.education), int(Intel.commerce(city))]
	var roads := PackedStringArray()
	for n in city.neighbors:
		roads.append("%s %d일" % [world.cities[n].name, Realms.travel_days(world, city.id, n)])
	t += "길: " + ", ".join(roads)
	return t


## 세력별 합계 표
static func realm_table(world: World, selected_city: int) -> String:
	var t := "[b]세력 현황[/b]\n[table=5]"
	for h in ["세력 (군주)", "도시", "인구", "병사", "식량"]:
		t += "[cell][b]%s[/b]  [/cell]" % h
	for r in world.realms:
		var s := Realms.totals(world, r.id)
		var mark := " ★" if r.id == world.player_realm else ""
		t += "[cell][color=#%s]■[/color] %s%s  [/cell]" % [r.color.to_html(false), r.name, mark]
		if Intel.knows_realm(world, world.player_realm, r.id):
			t += "[cell]%d  [/cell][cell]%s  [/cell][cell]%s  [/cell][cell]%s[/cell]" % [
				s.cities, comma(s.population), comma(s.soldiers), comma(int(s.food))]
		else:  # 정보망 밖 도시가 있으면 도시 수·대략 인구만
			t += "[cell]%d  [/cell][cell]%s  [/cell][cell]?  [/cell][cell]?[/cell]" % [s.cities, Intel.rough_count(s.population)]
	t += "[/table]\n[color=#bbbbbb]? = 정보망 밖 도시가 있어 모름[/color]\n"
	var r_id := world.cities[selected_city].realm
	t += "\n[b]%s 군주[/b]: %s" % [Realms.realm_name(world, r_id), Realms.ruler_text(world, r_id)]
	return t


static func city_text(world: World, city: CityData, s: Dictionary) -> String:
	if not Intel.knows_city(world, world.player_realm, city.id):
		return "[font_size=20][b]%s[/b][/font_size]  [color=#%s]■[/color] %s\n인구 %s명\n\n정보망 밖이라 자세한 사정을 모릅니다.\n" % [
			city.name, Realms.realm_color(world, city.realm).to_html(false), Realms.realm_name(world, city.realm),
			Intel.rough_count(city.census.population)] \
			+ "내 도시의 교화도·상업을 높이면 정보망이 넓어지고, 척후를 보내 근처를 살피면 보입니다."
	var t := "[font_size=20][b]%s[/b][/font_size]  [color=#%s]■[/color] %s  (%s)\n" % [city.name,
		Realms.realm_color(world, city.realm).to_html(false), Realms.realm_name(world, city.realm), city.description]
	t += "인구 %s명  (남 %s / 여 %s)\n" % [comma(s.total), comma(s.male), comma(s.female)]
	t += "기혼 %s명 (%s쌍)\n" % [comma(s.married), comma(s.married / 2)]
	t += "올해  출생 %s / 사망 %s / 결혼 %s쌍 / 성인 %s\n" % _yearly_values(city.this_year)
	t += "작년  출생 %s / 사망 %s / 결혼 %s쌍 / 성인 %s\n" % _yearly_values(city.last_year)
	t += "유민  올해 떠남 %s / 들어옴 %s / 정착 %s   (작년 %s / %s / %s)\n" % [
		comma(city.this_year.fled), comma(city.this_year.arrived), comma(city.this_year.settled),
		comma(city.last_year.fled), comma(city.last_year.arrived), comma(city.last_year.settled)]
	if city.this_year.killed > 0 or city.last_year.killed > 0:
		t += "[color=salmon]전사  올해 %s명 (작년 %s명)[/color]\n" % [comma(city.this_year.killed), comma(city.last_year.killed)]
	var d := city.daily
	t += "[b]식량[/b] %s (비축 %d일)   하루 +%s / −%s\n" % [
		comma(int(city.food)), int(city.food_reserve_days()), comma(int(d.food_in)), comma(int(d.food_out))]
	t += "[b]군수[/b] %s (하루 +%s)   [b]금[/b] %s (하루 +%s / −%s)\n" % [
		comma(int(city.goods)), comma(int(d.goods_in)), comma(int(city.gold)), comma(int(d.gold_in)), comma(int(d.gold_out))]
	t += "[b]건물[/b] " + FacilityText.summary(city) + "\n"
	t += "　　 " + FacilityText.summary2(city) + "\n"
	for w in FacilityText.warnings(city):
		t += "[color=orange]⚠ %s[/color]\n" % w
	t += "[b]말[/b] %d필%s (하루 식량 %d)\n" % [city.horses, " · 말 산지: 매달 새끼를 침" if city.horse_land else "",
		int(city.horses * GameConfig.HORSE_FOOD_PER_DAY)]
	t += "치안 %d / 교화도 %d" % [int(city.security), int(city.education)]
	if city.starving_days > 0:
		t += "   [color=red]이번 달 굶은 날 %d일[/color]" % city.starving_days
	if city.last_year.starved > 0:
		t += "   [color=orange]작년 굶어 죽음 %s명[/color]" % comma(city.last_year.starved)
	t += "\n\n"

	t += "[b]연령 구간[/b]\n"
	for i in PopulationStats.AGE_BAND_NAMES.size():
		t += "  %s: %s명 (%d%%)\n" % [PopulationStats.AGE_BAND_NAMES[i], comma(s.age_bands[i]), _pct(s.age_bands[i], s.total)]

	t += "\n[b]직업[/b]\n"
	for i in PopulationStore.ROLE_NAMES.size():
		t += "  %s: %s명\n" % [PopulationStore.ROLE_NAMES[i], comma(s.roles[i])]

	t += "\n[b]장교[/b]  무관: 백부장 %d / 천인장 %d / 장군 %d (십인장 %d) · 문관 %d\n" % [
		s.ranks[PopulationStore.Rank.CENTURION], s.ranks[PopulationStore.Rank.CHILIARCH], s.ranks[PopulationStore.Rank.GENERAL],
		s.ranks[PopulationStore.Rank.SQUAD_LEADER], s.ranks[PopulationStore.Rank.OFFICIAL]]
	t += "이번 달 노역에 나간 백성 약 %s명 (휴농기 10~2월에 많음)\n" % comma(int(city.census.get("corvee", 0)))

	t += "[b]성인 평균 능력치[/b]\n  "
	for i in PopulationStore.STAT_NAMES.size():
		t += "%s %.1f  " % [PopulationStore.STAT_NAMES[i], s.avg_stats[i]]

	return t


## 고른 도시가 속한 세력의 도시 목록. 도시 이름을 누르면 그 도시로 바뀜
static func realm_cities_text(world: World, selected_city: int) -> String:
	var city := world.cities[selected_city]
	var t := "[b]%s 도시[/b]   (이름을 누르면 그 도시를 봅니다)\n" % Realms.realm_name(world, city.realm)
	t += "군주: %s\n" % Realms.ruler_text(world, city.realm)
	t += "%s\n\n" % ai_text(world, city.realm)
	for id in Realms.cities_of(world, city.realm):
		var c := world.cities[id]
		var mark := "▶ " if id == selected_city else "　"
		if not Intel.knows_city(world, world.player_realm, id):
			t += "%s[url=%d]%s[/url]  인구 %s · (정보망 밖)\n" % [mark, id, c.name, Intel.rough_count(c.census.population)]
			continue
		t += "%s[url=%d]%s[/url]  인구 %s · 병사 %s · 식량 %d일 · 금 %s\n" % [mark, id, c.name,
			comma(c.census.population), comma(c.census.soldiers), int(c.food_reserve_days()), comma(int(c.gold))]
	var s := Realms.totals(world, city.realm)
	if Intel.knows_realm(world, world.player_realm, city.realm):
		t += "\n[b]합계[/b] 도시 %d · 인구 %s · 병사 %s\n" % [s.cities, comma(s.population), comma(s.soldiers)]
	else:
		t += "\n[b]합계[/b] 도시 %d · 인구 %s · 병사 ?\n" % [s.cities, Intel.rough_count(s.population)]
	t += "\n길로 이어진 도시: "
	var parts := PackedStringArray()
	for n in city.neighbors:
		parts.append("[url=%d]%s[/url](%s, %d일)" % [n, world.cities[n].name, Realms.realm_name(world, world.cities[n].realm),
			Realms.travel_days(world, city.id, n)])
	t += ", ".join(parts)
	return t


## 세력을 누가 움직이는지: 플레이어 / AI 군주와 그 성향 (Phase 4-④)
static func ai_text(world: World, realm_id: int) -> String:
	if realm_id == RealmData.NONE:
		return "주인 없는 땅 (스스로 움직이지 않음)"
	if realm_id == world.player_realm:
		return "내 세력 (플레이어가 다스림)"
	var r := world.realms[realm_id]
	var mood := "호전적" if r.aggression >= 0.65 else ("신중함" if r.aggression >= 0.4 else "수비적")
	var t := "AI 군주 · 성향 %s (호전성 %d%%) · 매달 %d일에 내정·건설·출정을 판단" % [mood, int(r.aggression * 100), GameConfig.AI_THINK_DAY]
	if world.today < GameConfig.AI_WAR_START_DAY:
		t += " · %d일 뒤부터 출정" % (GameConfig.AI_WAR_START_DAY - world.today)
	return t


## 고른 도시의 잠재력 85 이상 인재 명단 (역사 인물 + 무명 인재)
static func talent_text(world: World, selected_city: int) -> String:
	if not Intel.knows_city(world, world.player_realm, selected_city):
		return "[b]%s 인재 명단[/b]\n정보망 밖이라 어떤 인재가 있는지 모릅니다." % world.cities[selected_city].name
	var store := world.store
	var ids := PackedInt32Array()
	for id in FamousPeopleLoader.find_talents(world, 85):
		if store.city_id[id] == selected_city:
			ids.append(id)
	# 잠재력 높은 순으로 정렬해서 상위 GameConfig.TALENT_SHOW_COUNT 명만 보여줍니다.
	var sorted: Array[Vector2i] = []
	for id in ids:
		sorted.append(Vector2i(store.potential[id], id))
	sorted.sort()
	sorted.reverse()
	var t := "[b]%s 인재 명단 (잠재력 85 이상 %d명 중 상위 %d명)[/b]   이름(도시, 나이, 직업/계급) 잠재력 · 현재 통솔/무력/모사/행정\n" % [
		world.cities[selected_city].name, ids.size(), mini(ids.size(), GameConfig.TALENT_SHOW_COUNT)]
	var parts := PackedStringArray()
	for entry in sorted.slice(0, GameConfig.TALENT_SHOW_COUNT):
		var id: int = entry.y
		parts.append("%s(%s,%d세,%s/%s) 잠재력 %d · %d/%d/%d/%d" % [
			store.names[id], world.cities[store.city_id[id]].name, store.get_age(id, world.today),
			PopulationStore.ROLE_NAMES[store.role[id]], PopulationStore.RANK_NAMES[store.rank[id]],
			store.potential[id], store.leadership[id], store.might[id], store.politics[id], store.admin[id]])
	t += "\n".join(parts)
	return t


## 지도 거리 → "행군 약 N일 거리"
static func _range_text(dist: float) -> String:
	return "행군 약 %d일 거리" % maxi(int(round(dist / GameConfig.MAP_UNITS_PER_MARCH_DAY)), 1)


## 연간 집계 사전 → 화면용 숫자 4개 (출생, 사망, 결혼, 성인 발현)
static func _yearly_values(counts: Dictionary) -> Array:
	return [comma(counts.births), comma(counts.deaths), comma(counts.marriages), comma(counts.adults)]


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
