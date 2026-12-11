extends SceneTree
## 화면 없이(명령줄에서) 인구 생성을 돌려 보고 통계를 출력하는 점검 도구입니다.
## 실행: godot --headless --path . --script res://tools/headless_check.gd
## 개발 중 "코드가 제대로 도는지" 빠르게 확인할 때 씁니다. 게임에는 포함되지 않습니다.


func _init() -> void:
	var started := Time.get_ticks_msec()
	var world := World.create_new(190)
	var elapsed := Time.get_ticks_msec() - started
	print("생성 완료: %d명, %d ms, 날짜 %s" % [world.store.alive_count, elapsed, world.date_text()])

	var summaries := PopulationStats.summarize(world)
	for i in world.cities.size():
		var s: Dictionary = summaries[i]
		print("[%s] 인구 %d (남 %d/여 %d) 기혼 %d" % [world.cities[i].name, s.total, s.male, s.female, s.married])
		print("   연령: ", s.age_bands, "  직업: ", s.roles, "  계급: ", s.ranks)
		print("   성인 평균 능력치: ", s.avg_stats.map(func(v): return snappedf(v, 0.1)))

	_check_children_have_parents(world)
	_check_maps(world)
	_check_determinism()
	var talents := FamousPeopleLoader.find_talents(world, 85)
	print("인재(잠재력 85+): %d명" % talents.size())
	for id in talents.slice(talents.size() - 14):
		print("   ", world.store.to_dictionary(id, world.today))
	quit()


## 아이들 중 부모가 연결된 비율
func _check_children_have_parents(world: World) -> void:
	var store := world.store
	var children := 0
	var linked := 0
	for id in store.size():
		if store.get_age(id, world.today) < GameConfig.ADULT_AGE:
			children += 1
			if store.mother_id[id] != PopulationStore.NO_ID:
				linked += 1
	print("아동 %d명 중 부모 연결 %d명 (%.1f%%)" % [children, linked, 100.0 * linked / maxi(children, 1)])


## 도시 지도: 성문 4개, 성벽이 네모 테두리, 농지 수 = 농민 × 1.1 ÷ 100
func _check_maps(world: World) -> void:
	var summaries := PopulationStats.summarize(world)
	for city in world.cities:
		var counts := city.map.count_structures()
		var r := city.map.wall_radius
		var expected_walls := 8 * r - 4  # 네모 테두리 칸 수(8r) − 성문 4칸
		var farms_expected: int = ceili(summaries[city.id].roles[PopulationStore.Role.FARMER] * GameConfig.START_FARM_HEADROOM / GameConfig.FARMERS_PER_FARM_TILE)
		var ok: bool = counts.get(CityMap.Structure.GATE, 0) == 4 and counts.get(CityMap.Structure.WALL, 0) == expected_walls \
				and counts.get(CityMap.Structure.FARMLAND, 0) == farms_expected
		print("[%s 지도] 성문 %d, 성벽 %d(기대 %d), 농지 %d(기대 %d), 이방 %d → %s" % [city.name,
			counts.get(CityMap.Structure.GATE, 0), counts.get(CityMap.Structure.WALL, 0), expected_walls,
			counts.get(CityMap.Structure.FARMLAND, 0), farms_expected, counts.get(CityMap.Structure.HOUSING, 0),
			"OK" if ok else "실패"])


## 같은 seed 로 두 번 만들면 결과가 같은지 확인
func _check_determinism() -> void:
	var a := World.create_new(7)
	var b := World.create_new(7)
	var same := a.store.names == b.store.names and a.store.might == b.store.might \
			and a.cities[0].map.structure == b.cities[0].map.structure
	print("같은 seed 재현성: ", "OK" if same else "실패")
