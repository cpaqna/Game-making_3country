class_name BuildActions
extends RefCounted
## 이 파일이 하는 일: 도시 칸을 눌렀을 때의 건설 처리(착공·공사 취소·철거)와 공사 현황·칸 정보 글자를 만듭니다.
## (입체 성 화면에 건설 옮기기 2026-12-18)
##
## 위에서 본 지도(WorldView)와 입체 성 화면(IsoCityView)이 같은 규칙을 쓰도록 한곳에 모았습니다.
## 실제로 데이터를 바꾸는 일은 ConstructionSystem 에 요청만 하고, 여기서는 그 결과를 글자로 돌려줍니다.


## 고른 도구(BuildPalette 의 도구 번호)로 칸 (x, y) 를 눌렀을 때 처리. 반환 = 결과 글자 (도구가 없으면 "")
static func apply(world: World, city_id: int, x: int, y: int, tool: int) -> String:
	if tool == BuildPalette.NO_TOOL:
		return ""
	var city := world.cities[city_id]
	if city.realm != world.player_realm:
		return "%s은(는) 내 세력 도시가 아니라 건설할 수 없습니다." % city.name
	if tool == BuildPalette.CANCEL_TOOL:
		var ok := ConstructionSystem.cancel(world, city_id, x, y)
		return "공사를 취소했습니다 (비용 절반 반환)." if ok else "공사 중인 칸이 아닙니다."
	if tool == BuildPalette.DEMOLISH_TOOL:
		var name: String = CityMap.STRUCTURE_NAMES[city.map.get_structure(x, y)]
		var problem := ConstructionSystem.demolish(world, city_id, x, y)
		return problem if problem != "" else "%s 철거." % name
	var problem := ConstructionSystem.order(world, city_id, x, y, tool)
	return problem if problem != "" else "%s 착공!" % BuildingCatalog.info(tool).name


## 공사 현황 한 줄: 현장 수, 노역 백성, 하루 작업력, 예상 일수, 남은 금·군수 (+ 방금 한 일의 결과 또는 도움말)
static func status_text(city: CityData, tool: int, message: String, help: String) -> String:
	var days := ConstructionSystem.estimated_days(city)
	var text := "[%s 공사] 현장 %d곳 · 노역 백성 %d명 · 하루 작업력 %.0f · 모두 끝나기까지 약 %s · 금 %d · 군수 %d" % [
		city.name, city.map.site_queue.size(), int(city.census.get("corvee", 0)), city.census.labor_power * GameConfig.WORK_PER_LABOR_POINT,
		("%d일" % days) if days >= 0 else "?", int(city.gold), int(city.goods)]
	if tool == BuildPalette.NO_TOOL:
		text += "   |   " + help
	elif message != "":
		text += "   |   " + message
	return text


## 칸 하나의 정보 한 줄: 도시 (x, y) 성안/성 밖 · 지형 · 구조물 (공사 중이면 진행률)
static func tile_text(world: World, city_id: int, x: int, y: int) -> String:
	var city := world.cities[city_id]
	var m := city.map
	var where := "성안" if m.is_inside_wall(x, y) else "성 밖"
	var text := "%s (%d, %d)  %s · 지형 %s · %s" % [city.name, x, y, where,
			CityMap.TERRAIN_NAMES[m.get_terrain(x, y)], CityMap.STRUCTURE_NAMES[m.get_structure(x, y)]]
	var ratio := site_ratio(m, x, y)
	if ratio >= 0.0:
		text += " · %s 공사 중 %d%%" % [CityMap.STRUCTURE_NAMES[m.site_structure[m.index(x, y)]], roundi(ratio * 100.0)]
	return text


## 공사 현장의 진행률 0~1. 현장이 아니면 -1
static func site_ratio(m: CityMap, x: int, y: int) -> float:
	var i := m.index(x, y)
	var site := m.site_structure[i]
	if site == CityMap.Structure.NONE:
		return -1.0
	var work := float(BuildingCatalog.info(site).get("work", 1.0))
	return clampf(m.site_progress[i] / work, 0.0, 1.0)
