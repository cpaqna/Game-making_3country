class_name FacilityText
extends RefCounted
## 건물 효과(Facilities 계산 결과)를 화면용 글자로 만듭니다. (View 도우미)
## 대시보드와 지도 화면이 같은 문장을 쓰도록 한곳에 모았습니다.


## 건물 표의 줄들: [건물, 칸 수, 효과] (상태창 건물 표, 2026-12-16 가독성 정리)
## (내정 건물은 인구에 맞춰 저절로 생김. 농지·관시는 성마다 한계까지만 = NaturalGrowth)
static func rows(city: CityData) -> Array:
	var f := city.facilities
	return [
		["농지", "%d/%d" % [f.farm_tiles, city.farm_limit], "백성 %d%% 경작" % roundi(f.farm_cover * 100)],
		["이방", "%d" % f.housing_tiles, "%s명 살 집 · %d%% 참" % [_comma(f.housing_capacity), roundi(f.crowding * 100)]],
		["학당", "%d/%d" % [f.school_tiles, Culture.school_limit(city)], "교화 목표 %d · 새 학당 한 해 %d%%" % [
			int(maxf(f.education_target, 0.0)), roundi(Culture.yearly_chance(city) * 100.0)]],
		["병영", "%d" % f.barracks_tiles, "병사 %d%% 훈련" % roundi(f.barracks_cover * 100)],
		["군창", "%d" % f.granary_tiles, "식량 %s까지 저장" % _comma(int(minf(f.food_capacity, 2e9)))],
		["관시", "%d/%d" % [f.market_tiles, city.market_limit], "세금 %d%% 걷힘" % roundi(Facilities.market_efficiency(city) * 100)],
		["나루터", "%d" % f.dock_tiles, "교역 금 하루 +%d" % int(f.dock_tiles * GameConfig.DOCK_GOLD_PER_DAY)],
	]


## 모자란 건물 경고 목록 (없으면 빈 배열). 내정 건물은 저절로 생기므로, 한계에 닿았거나 따라잡는 중임을 알려 줌
static func warnings(city: CityData) -> PackedStringArray:
	var f := city.facilities
	var out := PackedStringArray()
	if f.farm_cover < 0.99:
		out.append("농지 부족: 땅 없는 백성 %d명 (생산 30%%)%s" % [roundi(city.census.farmers * (1.0 - f.farm_cover)), " · 농업 한계" if f.farm_tiles >= city.farm_limit else " · 개간 중"])
	if f.barracks_cover < 0.99:
		out.append("병영 부족 (훈련 느림)")
	if f.market_cover < 0.99:
		out.append("관시 부족 (세금 덜 걷힘)")
	if city.daily.get("food_spoiled", 0.0) > 0.0:
		out.append("군창이 꽉 참: 식량이 하루 %s씩 썩음" % _comma(int(city.daily.food_spoiled)))
	if f.crowding >= 1.0:
		out.append("집 부족: 결혼·출산 감소, 유민 정착 불가")
	elif f.crowding >= 0.9:
		out.append("집이 거의 다 참")
	return out


## 12345 → "12,345"
static func _comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
