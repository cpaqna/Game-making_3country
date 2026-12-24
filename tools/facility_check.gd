extends SceneTree
## 건물 효과(농지·학당·이방 등)와 내정 건물 자연 발생을 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/facility_check.gd

const S := CityMap.Structure
var failures := 0


func _init() -> void:
	_check_start()
	_check_farmland()
	_check_natural()
	_check_pasture()
	_check_school()
	_check_housing()
	_check_barracks()
	_check_granary()
	_check_market_dock()
	_check_demolish()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 시작 지도는 농지가 모든 백성을 받아 주고, 집은 20% 여유
func _check_start() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	for city in world.cities:
		var f := city.facilities
		var ok: bool = f.farm_cover >= 1.0 and f.crowding < 1.0 \
				and f.education_target >= city.education
		_expect("%s 시작 상태" % city.name, ok, "농지 %d칸(가동 %.0f%%), 이방 %d칸 수용 %d명 / 정착 %d명 (%.0f%%), 학당 %d칸 교화 목표 %.0f (지금 %.0f)" % [
			f.farm_tiles, f.farm_cover * 100,
			f.housing_tiles, f.housing_capacity, int(Facilities.settled_people(city)), f.crowding * 100,
			f.school_tiles, f.education_target, city.education])


## 농지 절반을 없애면 식량 생산이 줄고, 다시 지으면 회복
func _check_farmland() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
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


## 내정 건물은 저절로 생김: 농지를 없애면 다시 개간되지만 농업 한계까지만, 인구 한계도 계산됨
func _check_natural() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var city := world.cities[0]
	_expect("농업 한계와 인구 한계", city.farm_limit > city.facilities.farm_tiles and city.pop_cap > city.census.population,
		"농지 %d/%d칸, 인구 %d / 한계 %d" % [city.facilities.farm_tiles, city.farm_limit, city.census.population, city.pop_cap])
	var removed := _remove(city.map, S.FARMLAND, 0.5)
	Facilities.refresh(city)
	var low: int = city.facilities.farm_tiles
	for k in 12:
		NaturalGrowth.monthly(world)
	var need := ceili(float(city.census.farmers) / GameConfig.FARMERS_PER_FARM_TILE)
	_expect("없앤 농지가 백성 수만큼 저절로 다시 생김", city.facilities.farm_tiles >= need * 0.97 and city.facilities.farm_tiles <= need,
		"%d칸 → %d칸 (1년, 백성 몫 %d칸)" % [low, city.facilities.farm_tiles, need])
	city.farm_limit = low + 5
	_remove(city.map, S.FARMLAND, 1.0)
	Facilities.refresh(city)
	for k in 24:
		NaturalGrowth.monthly(world)
	_expect("농업 한계까지만 생김", city.facilities.farm_tiles == city.farm_limit, "%d칸 (한계 %d)" % [city.facilities.farm_tiles, city.farm_limit])
	var houses: int = city.facilities.housing_tiles
	_remove(city.map, S.HOUSING, 0.5)
	for k in 12:
		NaturalGrowth.monthly(world)
	_expect("집도 인구에 맞춰 다시 생김", city.facilities.housing_tiles >= houses * 0.9 and city.facilities.crowding < 1.0,
		"이방 %d칸 (처음 %d칸), 과밀 %.0f%%" % [city.facilities.housing_tiles, houses, city.facilities.crowding * 100])
	city.pop_cap = int(city.census.population * 0.9)
	_expect("인구 한계를 넘으면 땅 압박이 1 이상", NaturalGrowth.land_pressure(city) >= 1.0,
		"땅 압박 %.2f" % NaturalGrowth.land_pressure(city))


## 목축지 (2026-12-22): 목축 적합도가 있는 성에서 농지를 못 얻은 백성이 목축지 한계까지 가축을 치고,
## 그 소출은 세금 없이 백성 곡식으로. 적합도가 없는 성에는 생기지 않음
func _check_pasture() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	sim.step_day()
	var north := world.cities[0]
	var south := world.cities[1]
	north.horse_breed = 0.02
	south.horse_breed = 0.0
	for c in [north, south]:
		c.farm_limit = maxi(int(c.facilities.farm_tiles * 0.6), 1)  # 땅이 모자라 땅 없는 백성이 생기게
		NaturalGrowth.set_pasture_limit(c)
		Facilities.refresh(c)
	_expect("목축지 한계: 적합도 있는 성만", north.pasture_limit > 0 and south.pasture_limit == 0,
		"북 %d칸 · 남 %d칸" % [north.pasture_limit, south.pasture_limit])
	for k in 36:
		NaturalGrowth.monthly(world)
	var f: Dictionary = north.facilities
	_expect("땅 없는 백성이 있으면 목축지가 한계까지 생김", int(f.pasture_tiles) > 0 and int(f.pasture_tiles) <= north.pasture_limit,
		"%d칸 (한계 %d)" % [f.pasture_tiles, north.pasture_limit])
	_expect("적합도 없는 성엔 목축지가 안 생김", int(south.facilities.pasture_tiles) == 0, "%d칸" % south.facilities.pasture_tiles)
	_expect("목자 = 목축지 칸 × 목자 수 (땅 없는 백성 안에서)", int(f.herders) > 0 and int(f.herders) <= int(f.pasture_tiles) * GameConfig.HERDERS_PER_PASTURE_TILE,
		"목자 %d명" % f.herders)
	sim.step_day()
	var d: Dictionary = north.daily
	_expect("목축 소출은 세금 없이 백성 몫", float(d.pasture) > 0.0 and is_equal_approx(float(d.food_in), float(d.harvest) * north.tax_rate * Registry.collected_share(north)),
		"하루 목축 %.0f · 세금 %.0f" % [d.pasture, d.food_in])
	var cap0 := north.pop_cap
	north.pasture_limit = 0
	NaturalGrowth.update_pop_cap(north)
	_expect("목축지가 인구 한계를 늘림", cap0 > north.pop_cap, "%d → 목축지 없으면 %d" % [cap0, north.pop_cap])


## 평원(교화 20)에 학당 3칸을 더 지으면 교화도가 매달 오름
func _check_school() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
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
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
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


## 병영을 모두 없애면 병사 무력이 덜 오름
func _check_barracks() -> void:
	var gains := []
	for remove in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		var sim := _sim(world)
		var city := world.cities[0]
		if remove:
			_remove(city.map, S.BARRACKS, 1.0)
		Facilities.refresh(city)
		# 무력 한계(능력치마다 다름, 2026-12-22)에 걸려 훈련 효과가 가려지지 않게 모두 100으로
		for id in world.store.size():
			world.store.set_stat_cap(id, PopulationStore.Stat.MIGHT, 100)
		# 처음 병사였던 사람들만 따라감 (새로 뽑힌 병사의 무력이 평균을 흔들지 않게, 2026-12-22)
		var start := {}
		for id in world.store.size():
			if world.store.alive[id] == 1 and world.store.city_id[id] == 0 and world.store.role[id] == PopulationStore.Role.SOLDIER:
				start[id] = world.store.might[id]
		for d in 180:
			sim.step_day()
		var sum := 0.0
		var n := 0
		for id in start:
			if world.store.alive[id] == 1 and world.store.role[id] == PopulationStore.Role.SOLDIER:
				sum += world.store.might[id] - float(start[id])
				n += 1
		gains.append(sum / maxi(n, 1))
	_expect("병영 제거 → 훈련 느려짐", gains[1] < gains[0] * 0.6, "병사 평균 무력 6개월 상승 %.2f → %.2f" % gains)


## 평원은 식량이 남아돌아도 군창 한도를 넘으면 썩음. 군창을 늘리면 덜 썩음
func _check_granary() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[2]
	city.food = city.facilities.food_capacity * 2.0
	sim.step_day()
	var spoiled: float = city.daily.food_spoiled
	_expect("저장 한도 초과 → 식량이 썩음", spoiled > 0.0, "한도 %d, 하루 %d 썩음" % [int(city.facilities.food_capacity), int(spoiled)])
	var cap_before: float = city.facilities.food_capacity
	var added := 0
	for i in city.map.structure.size():
		if added < 2 and city.map.inside_wall[i] == 1 and city.map.structure[i] == S.NONE \
				and city.map.terrain[i] == CityMap.Terrain.PLAINS:
			city.map.structure[i] = S.GRANARY
			added += 1
	Facilities.refresh(city)
	_expect("군창 2칸 추가 → 저장 한도 증가", city.facilities.food_capacity >= cap_before + 2 * GameConfig.FOOD_PER_GRANARY_TILE - 1.0,
			"%d → %d" % [int(cap_before), int(city.facilities.food_capacity)])


## 나루터: 강가 도시는 나루터 칸만큼 한 달에 배를 만들 수 있고, 나루터를 없애면 못 만듦 (2026-12-22: 관시·나루터 금 수입 없앰)
func _check_market_dock() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	var sim := _sim(world)
	var city := world.cities[0]
	sim.step_day()
	var docks: int = city.facilities.dock_tiles
	city.food = 1e6
	var boats0 := city.boats
	var built := Boats.build(city, 100)
	_expect("나루터 칸만큼 한 달에 배를 만듦 (군주 식량)", docks > 0 and built == docks * GameConfig.BOATS_PER_DOCK_PER_MONTH
			and city.boats == boats0 + built and is_equal_approx(city.food, 1e6 - built * GameConfig.BOAT_FOOD_COST),
			"나루터 %d칸 → %d척" % [docks, built])
	Boats.month_start(world)
	_remove(city.map, S.DOCK, 1.0)
	Facilities.refresh(city)
	_expect("나루터가 없으면 배를 못 만듦", Boats.can_build(city) == 0, "")


## 철거: 농지는 허물 수 있고 성벽은 안 됨
func _check_demolish() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var city := world.cities[0]
	var m := city.map
	var farm := -1
	for i in m.structure.size():
		if m.structure[i] == S.FARMLAND:
			farm = i
			break
	var tiles_before: int = city.facilities.farm_tiles
	var err := ConstructionSystem.demolish(world, 0, farm % m.width, farm / m.width)
	_expect("농지 철거", err == "" and m.structure[farm] == S.NONE and city.facilities.farm_tiles == tiles_before - 1,
			"농지 %d → %d칸" % [tiles_before, city.facilities.farm_tiles])
	var wall_err := ConstructionSystem.demolish(world, 0, m.center.x + m.wall_radius, m.center.y + 1)
	_expect("성벽은 철거 불가", wall_err != "", wall_err)


func _soldier_might(world: World, city_id: int) -> float:
	var store := world.store
	var total := 0.0
	var n := 0
	for id in store.size():
		if store.alive[id] == 1 and store.city_id[id] == city_id and store.role[id] == PopulationStore.Role.SOLDIER:
			total += store.might[id]
			n += 1
	return total / maxi(n, 1)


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
