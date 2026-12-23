class_name ExamSeats
extends RefCounted
## 이 파일이 하는 일: 과거 정원을 세고, 과거 결과를 글자로 적습니다 (Talent.exams 가 부름, 2026-12-23 현을 넣으며 나눔)
##
## 문과: 문관 빈자리 + 성인 EXAM_EXTRA_PER_ADULTS 명당 1 (군을 나누지 않은 성은 최소 1, 현은 사람이 적어 0일 수 있음)
## 무과: 백부장 빈자리. 현에 흩어진 병사는 함께 모이는 현들(Commandery.group)을 한 묶음으로 셈하고 집결지에서 뽑음


static func civil(city: CityData, adults: int, officials: int) -> int:
	var target := int(round(city.role_targets.get("official", 0.0) * adults))
	var extra := adults / GameConfig.EXAM_EXTRA_PER_ADULTS
	return maxi(target - officials, 0) + (maxi(extra, 1) if city.seat < 0 else extra)


## soldiers·officers = 성 번호마다 병사 수·무관 수 (묶음의 현들은 결산일이 같아 함께 채워져 있음)
static func military(world: World, base_id: int, soldiers: PackedInt32Array, officers: PackedInt32Array) -> int:
	var men := 0
	var heads := 0
	for c in Commandery.group(world, base_id):
		men += soldiers[c]
		heads += officers[c]
	return maxi(men / GameConfig.SOLDIERS_PER_CENTURION - heads, 0)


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
