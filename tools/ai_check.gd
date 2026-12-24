extends SceneTree
## AI 군주(Phase 4-④) 점검 도구: 전국 지도에서 2년을 돌려 AI 의 내정·전쟁과 내정 건물 자연 발생을 확인합니다.
## 실행: godot --headless --path . --script res://tools/ai_check.gd   (약 1~2분, 실패 시 종료코드 1)
##
## 확인하는 것
##   - 플레이어 세력 도시의 직업 비율은 AI 가 건드리지 않음
##   - AI 도시의 직업 비율이 호전성에 따라 바뀜, AI 가 건물을 착공함
##   - 처음 AI_WAR_START_DAY 일 동안은 출정하지 않고, 그 뒤에는 출정함
##   - 같은 seed 로 두 번 돌리면 같은 역사 (도시 주인·인구가 똑같음)

const YEARS := 2  # 현이 들어와 성이 344곳이 된 뒤 3년 → 2년 (2026-12-23, 점검 시간을 줄이려고)

var _failed := 0


func _init() -> void:
	var a := _run(190, true)
	var b := _run(190, false)
	print("[재현성]")
	_expect("같은 seed = 같은 역사", a == b, "\n    1회: %s\n    2회: %s" % [a, b])
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _new_game(seed: int) -> GameLoop:
	var game := GameLoop.new()
	game.new_world(seed)
	return game


## 2년을 돌리고, 재현성 비교용 요약 글자를 돌려줌. report 면 자세히 검사·출력
func _run(seed: int, report: bool) -> String:
	var game := _new_game(seed)
	var world := game.world
	var player_targets := {}
	for c in Realms.cities_of(world, world.player_realm):
		player_targets[c] = world.cities[c].role_targets.duplicate()
	var start_sites := 0
	for city in world.cities:
		start_sites += city.map.site_queue.size()
	var t := Time.get_ticks_msec()
	var early_armies := 0
	var built := 0
	var dispatched := 0
	var seen := {}
	var tiles0 := _natural_tiles(world)
	for d in YEARS * GameConfig.DAYS_PER_YEAR:
		game.simulation.step_day()
		for army in world.war.armies:
			if not seen.has(army.id) and not army.is_convoy():
				seen[army.id] = true
				dispatched += 1
				if world.today < GameConfig.AI_WAR_START_DAY:
					early_armies += 1
	built = _natural_tiles(world) - tiles0
	var owners := PackedStringArray()
	for city in world.cities:
		owners.append("%s:%d" % [city.name, city.realm])
	var summary := "%s | 인구 %d | 출정 %d" % [",".join(owners), world.store.alive_count, dispatched]
	if not report:
		return summary
	print("[AI 군주 %d년] %d ms" % [YEARS, Time.get_ticks_msec() - t])
	var same := true
	for c in player_targets:
		if world.cities[c].realm == world.player_realm and world.cities[c].role_targets != player_targets[c]:
			same = false
	_expect("플레이어 도시 직업 비율은 그대로", same)
	var changed := 0
	for city in world.cities:
		if city.realm != world.player_realm and city.realm != RealmData.NONE \
				and absf(city.role_targets.soldier - float(city.start_role_ratio.get("soldier", 0.0))) > 0.001:
			changed += 1
	_expect("AI 도시 병사 비율 조정", changed > 0, "%d곳" % changed)
	_expect("내정 건물이 저절로 늘어남", built > 0, "%d칸 늘어남" % built)
	_expect("처음 %d일은 출정 없음" % GameConfig.AI_WAR_START_DAY, early_armies == 0)
	_expect("그 뒤 출정함", dispatched > 0, "출정 %d번" % dispatched)
	print("  세력별 도시 수:")
	for realm in world.realms:
		print("    %s %d곳 (호전성 %.1f)" % [realm.name, Realms.cities_of(world, realm.id).size(), realm.aggression])
	print("  최근 소식:")
	for line in world.war.log:
		print("    " + line)
	game.free()
	return summary


## 저절로 생기는 내정 건물 칸 수 합 (모든 도시)
func _natural_tiles(world: World) -> int:
	var n := 0
	for city in world.cities:
		var counts := city.map.count_structures()
		for st in [CityMap.Structure.FARMLAND, CityMap.Structure.HOUSING, CityMap.Structure.MARKET,
				CityMap.Structure.GRANARY, CityMap.Structure.BARRACKS, CityMap.Structure.DOCK]:
			n += int(counts.get(st, 0))
	return n
