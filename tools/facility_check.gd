extends SceneTree
## 건물 효과(농지·공방·학당·이방)를 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/facility_check.gd

const S := CityMap.Structure
var failures := 0


func _init() -> void:
	_check_start()
	_check_farmland()
	_check_workshop()
	_check_school()
	_check_housing()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 시작 지도는 농지·공방이 모든 인원을 받아 주고, 집은 20% 여유
func _check_start() -> void:
	var world := World.create_new(190)
	EconomySystem.take_census(world)
	for city in world.cities:
		var f := city.facilities
		var ok: bool = f.farm_cover >= 1.0 and f.workshop_cover >= 1.0 and f.crowding < 1.0 \
				and f.education_target >= city.education
		_expect("%s 시작 상태" % city.name, ok, "농지 %d칸(가동 %.0f%%), 공방 %d칸(%.0f%%), 이방 %d칸 수용 %d명 / 정착 %d명 (%.0f%%), 학당 %d칸 교화 목표 %.0f (지금 %.0f)" % [
			f.farm_tiles, f.farm_cover * 100, f.workshop_tiles, f.workshop_cover * 100,
			f.housing_tiles, f.housing_capacity, int(Facilities.settled_people(city)), f.crowding * 100,
			f.school_tiles, f.education_target, city.education])


## 농지 절반을 없애면 식량 생산이 줄고, 다시 지으면 회복
func _check_farmland() -> void:
	var world := World.create_new(190)
	var sim := _sim(world)
	var city := world.cities[0]
	sim.step_day()
	var before: float = city.daily.food_in
	var removed := _remove(city.map, S.FARMLAND, 0.5)
	Facilities.refresh(city)
	sim.step_day()
	var after: float = city.daily.food_in
	# 절반의 농민이 30%만 생산 → 약 65%
	_expect("농지 절반 제거 → 식량 생산 감소", after < before * 0.7, "하루 %.0f → %.0f (%.0f%%), 농지 %d칸 없앰" % [before, after, after / before * 100, removed.size()])
	for i in removed:
		city.map.structure[i] = S.FARMLAND
	Facilities.refresh(city)
	sim.step_day()
	_expect("농지 복구 → 회복", city.daily.food_in > before * 0.98, "하루 %.0f" % city.daily.food_in)


## 공방을 모두 없애면 군수물자 생산이 절반
func _check_workshop() -> void:
	var world := World.create_new(190)
	var sim := _sim(world)
	var city := world.cities[0]
	sim.step_day()
	var before: float = city.daily.goods_in
	_remove(city.map, S.WORKSHOP, 1.0)
	Facilities.refresh(city)
	sim.step_day()
	var after: float = city.daily.goods_in
	_expect("공방 제거 → 군수물자 절반", absf(after / before - GameConfig.NO_WORKSHOP_EFFICIENCY) < 0.02, "하루 %.1f → %.1f" % [before, after])


## 평원(교화 20)에 학당 3칸을 더 지으면 교화도가 매달 오름
func _check_school() -> void:
	var world := World.create_new(190)
	var sim := _sim(world)
	var city := world.cities[2]
	var start := city.education
	var built := 0
	for i in city.map.structure.size():
		if built < 3 and city.map.inside_wall[i] == 1 and city.map.structure[i] == S.NONE \
				and city.map.terrain[i] == CityMap.Terrain.PLAINS:
			city.map.structure[i] = S.SCHOOL
			built += 1
	Facilities.refresh(city)
	for d in 360:
		sim.step_day()
	_expect("학당 3칸 추가 → 교화도 상승", city.education > start + 5.0, "1년 뒤 %.1f → %.1f (목표 %.0f)" % [start, city.education, city.facilities.education_target])


## 이방을 크게 줄이면 출산이 줄고 유민이 정착하지 못함
func _check_housing() -> void:
	var births := []
	var settled := []
	for crowd in [false, true]:
		var world := World.create_new(190)
		var sim := _sim(world)
		var city := world.cities[2]  # 평원: 유민이 많음
		if crowd:
			_remove(city.map, S.HOUSING, 0.5)
		Facilities.refresh(city)
		for d in 360:
			sim.step_day()
		births.append(city.this_year.births + city.last_year.births)
		settled.append(city.this_year.settled + city.last_year.settled)
		if crowd:
			print("   (평원 이방 절반 제거: 과밀 %.0f%%, 출산 배율 %.2f)" % [city.facilities.crowding * 100, Facilities.crowding_factor(city)])
	_expect("집 부족 → 출산 감소", births[1] < births[0] * 0.5, "1년 출산 %d → %d" % births)
	_expect("집 부족 → 유민 정착 막힘", settled[1] < settled[0] * 0.2, "1년 정착 %d → %d" % settled)


func _sim(world: World) -> Simulation:
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(MigrationSystem.new())
	sim.add_system(ConstructionSystem.new())
	return sim


## 지도에서 구조물 s 를 ratio 비율만큼 지우고, 지운 칸 번호 목록을 돌려줌
func _remove(m: CityMap, s: int, ratio: float) -> Array[int]:
	var tiles: Array[int] = []
	for i in m.structure.size():
		if m.structure[i] == s:
			tiles.append(i)
	var removed: Array[int] = []
	for k in int(ceil(tiles.size() * ratio)):
		m.structure[tiles[k]] = S.NONE
		removed.append(tiles[k])
	return removed


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
