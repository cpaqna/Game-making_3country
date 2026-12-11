class_name FacilityText
extends RefCounted
## 건물 효과(Facilities 계산 결과)를 화면용 글자로 만듭니다. (View 도우미)
## 대시보드와 지도 화면이 같은 문장을 쓰도록 한곳에 모았습니다.


## 한 줄 요약. 예) "농지 235칸 (농민 100% 경작) · 공방 9칸 (100%) · 이방 수용 60,300명 중 83% · 학당 3칸 (교화 목표 60)"
static func summary(city: CityData) -> String:
	var f := city.facilities
	return "농지 %d칸 (농민 %d%% 경작) · 공방 %d칸 (장인 %d%% 수용) · 이방 %d칸 (%s명 중 %d%% 거주) · 학당 %d칸 (교화 목표 %d)" % [
		f.farm_tiles, roundi(f.farm_cover * 100), f.workshop_tiles, roundi(f.workshop_cover * 100),
		f.housing_tiles, _comma(f.housing_capacity), roundi(f.crowding * 100),
		f.school_tiles, int(maxf(f.education_target, 0.0))]


## 모자란 건물 경고 목록 (없으면 빈 배열). 플레이어가 무엇을 지어야 할지 알려 줌
static func warnings(city: CityData) -> PackedStringArray:
	var f := city.facilities
	var out := PackedStringArray()
	if f.farm_cover < 0.99:
		out.append("농지 부족: 땅 없는 농민 %d명 (생산 30%%)" % roundi(city.census.farmers * (1.0 - f.farm_cover)))
	if f.workshop_cover < 0.99:
		out.append("공방 부족 (군수 생산 50%)")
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
