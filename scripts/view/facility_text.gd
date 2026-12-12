class_name FacilityText
extends RefCounted
## 건물 효과(Facilities 계산 결과)를 화면용 글자로 만듭니다. (View 도우미)
## 대시보드와 지도 화면이 같은 문장을 쓰도록 한곳에 모았습니다.


## 한 줄 요약. 예) "농지 235/376칸 (백성 100% 경작) · 이방 201칸 (60,300명 중 83% 거주) · 학당 3칸 (교화 목표 60)"
## (내정 건물은 인구에 맞춰 저절로 생김. 농지·관시는 성마다 한계까지만 = NaturalGrowth)
static func summary(city: CityData) -> String:
	var f := city.facilities
	return "농지 %d/%d칸 (백성 %d%% 경작) · 이방 %d칸 (%s명 중 %d%% 거주) · 학당 %d칸 (교화 목표 %d)" % [
		f.farm_tiles, city.farm_limit, roundi(f.farm_cover * 100),
		f.housing_tiles, _comma(f.housing_capacity), roundi(f.crowding * 100),
		f.school_tiles, int(maxf(f.education_target, 0.0))]


## 둘째 줄 요약. 예) "병영 6칸 (병사 100% 훈련) · 군창 4칸 (식량 저장 9,000,000) · 관시 11칸 (세금 100%) · 나루터 2칸"
static func summary2(city: CityData) -> String:
	var f := city.facilities
	return "병영 %d칸 (병사 %d%% 훈련) · 군창 %d칸 (식량 저장 한도 %s) · 관시 %d/%d칸 (세금 %d%% 걷힘) · 나루터 %d칸 (교역 금 +%d/일)" % [
		f.barracks_tiles, roundi(f.barracks_cover * 100), f.granary_tiles,
		_comma(int(minf(f.food_capacity, 2e9))), f.market_tiles, city.market_limit, roundi(Facilities.market_efficiency(city) * 100),
		f.dock_tiles, int(f.dock_tiles * GameConfig.DOCK_GOLD_PER_DAY)]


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
