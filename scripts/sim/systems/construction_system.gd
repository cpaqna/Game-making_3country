class_name ConstructionSystem
extends SimSystem
## 방어건물 공사와 성벽 관리를 처리합니다. (설계서 4-A. 2026-12-12부터 방어건물만 짓고, 일손은 백성의 노역)
##
## [착공] 플레이어가 지도에서 칸을 고르면 order() 가 불림
##   - 지을 수 있는 자리인지 확인 (빈 평지, 성안/성 밖/강가 규칙)
##   - 금·군수물자를 미리 내고, 그 칸을 "공사 현장"으로 표시한 뒤 대기열 맨 뒤에 넣음
## [철거] demolish(): 지어진 건물을 바로 허묾 (비용·환급 없음. 성벽·성문·해자·태수부·오벽은 불가)
## [매일] 도시의 노역 작업력(census.labor_power)을 대기열 앞쪽 현장들에 나눠 투입
##   - 공사량이 다 차면 완공: 구조물이 생기고 현장 표시가 지워짐
##   - 휴농기(10~2월)엔 노역에 나가는 백성이 많아 빨리 지어짐
##   - 공사가 없으면 노역은 성벽 관리에 (Walls). 공사 중엔 성벽이 서서히 낡음
## [매달] 성벽·성문 칸 수를 다시 셈

const S := CityMap.Structure


func get_system_name() -> String:
	return "건설"


func on_month_start(world: World) -> void:
	for city in world.cities:
		Walls.recount(city)


func on_day(world: World) -> void:
	for city in world.cities:
		_work_city(city)


func _work_city(city: CityData) -> void:
	var m := city.map
	var power: float = city.census.labor_power * GameConfig.WORK_PER_LABOR_POINT
	city.daily.work = power
	if m.site_queue.is_empty():
		Walls.daily(city, power)  # 공사가 없으면 노역은 성벽 관리에
		return
	Walls.daily(city, 0.0)  # 방어건물을 짓는 동안은 노역이 모두 공사판에 감 → 성벽이 낡음 (금으로 관리하면 메움)
	if power <= 0.0:
		return
	var active := mini(m.site_queue.size(), GameConfig.MAX_ACTIVE_SITES)
	var share := power / active
	var finished: Array[int] = []
	for k in active:
		var i := m.site_queue[k]
		var info := BuildingCatalog.info(m.site_structure[i])
		m.site_progress[i] += share
		if m.site_progress[i] >= float(info.get("work", 0.0)):
			finished.append(i)
	for i in finished:
		m.structure[i] = m.site_structure[i]
		m.site_structure[i] = S.NONE
		m.site_progress[i] = 0.0
		m.site_queue.erase(i)
		city.count("built")
	if not finished.is_empty():
		Facilities.refresh(city)
		Walls.recount(city)  # 새 성벽 칸도 관리 대상


## 착공 요청. 성공하면 빈 문자열, 실패하면 이유를 돌려줍니다. (화면에 그대로 보여줌)
static func order(world: World, city_id: int, x: int, y: int, structure: int) -> String:
	var city := world.cities[city_id]
	var m := city.map
	var info := BuildingCatalog.info(structure)
	if info.is_empty():
		return "지을 수 없는 건물입니다."
	var reason := placement_problem(m, x, y, str(info.place))
	if reason != "":
		return reason
	if city.gold < info.gold or city.goods < info.goods:
		return "비용이 모자랍니다 (금 %d, 군수 %d 필요)." % [int(info.gold), int(info.goods)]
	city.gold -= info.gold
	city.goods -= info.goods
	var i := m.index(x, y)
	m.site_structure[i] = structure
	m.site_progress[i] = 0.0
	m.site_queue.append(i)
	return ""


## 그 자리에 지을 수 없는 이유 (지을 수 있으면 빈 문자열)
static func placement_problem(m: CityMap, x: int, y: int, place: String) -> String:
	if not m.in_bounds(x, y):
		return "지도 밖입니다."
	if m.has_site(x, y):
		return "이미 공사 중인 칸입니다."
	if not m.is_buildable(x, y):
		return "빈 평지에만 지을 수 있습니다."
	var inside := m.is_inside_wall(x, y)
	match place:
		"inside":
			if not inside:
				return "성안에만 지을 수 있습니다."
		"outside":
			if inside:
				return "성 밖에만 지을 수 있습니다."
		"riverside":
			if inside or not m.is_riverside(x, y):
				return "성 밖 강가에만 지을 수 있습니다."
	return ""


## 착공을 취소합니다. 비용의 절반을 돌려받습니다. (성공 시 true)
static func cancel(world: World, city_id: int, x: int, y: int) -> bool:
	var city := world.cities[city_id]
	var m := city.map
	if not m.in_bounds(x, y) or not m.has_site(x, y):
		return false
	var i := m.index(x, y)
	var info := BuildingCatalog.info(m.site_structure[i])
	city.gold += float(info.get("gold", 0.0)) * 0.5
	city.goods += float(info.get("goods", 0.0)) * 0.5
	m.site_structure[i] = S.NONE
	m.site_progress[i] = 0.0
	m.site_queue.erase(i)
	return true


## 철거할 수 없는 구조물 (성의 뼈대와 호족 땅). 성벽·해자는 공성전 지형이라 Phase 3 에서 따로 다룸
const PROTECTED := [S.NONE, S.WALL, S.GATE, S.MOAT, S.GOVERNOR, S.MANOR]


## 지어진 구조물을 허뭅니다. 비용 없이 바로 빈 땅이 되고 돌려받는 것도 없습니다.
## 성공하면 빈 문자열, 안 되면 이유를 돌려줍니다.
static func demolish(world: World, city_id: int, x: int, y: int) -> String:
	var city := world.cities[city_id]
	var m := city.map
	if not m.in_bounds(x, y):
		return "지도 밖입니다."
	var s := m.get_structure(x, y)
	if s in PROTECTED:
		return "허물 수 없는 칸입니다." if s != S.NONE else "허물 건물이 없습니다."
	m.set_structure(x, y, S.NONE)
	Facilities.refresh(city)  # 사라진 건물 효과를 바로 반영
	return ""


## 남은 공사량 합계 ÷ 하루 작업력 = 대기열이 모두 끝나기까지 걸리는 대략적인 일수
static func estimated_days(city: CityData) -> int:
	var power: float = city.census.labor_power * GameConfig.WORK_PER_LABOR_POINT
	if power <= 0.0:
		return -1
	var remaining := 0.0
	var m := city.map
	for i in m.site_queue:
		remaining += float(BuildingCatalog.info(m.site_structure[i]).get("work", 0.0)) - m.site_progress[i]
	return ceili(remaining / power)
