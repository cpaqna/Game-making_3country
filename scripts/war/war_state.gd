class_name WarState
extends RefCounted
## 전쟁 상황 전체 (World.war). 움직이는 군대, 벌어지는 전투, 오늘 진행한 전투 틱 수, 최근 소식.
## 값을 바꾸는 규칙은 WarSystem·Expedition·WarOutcome 에 있고, 이 파일은 그릇과 간단한 조회만 합니다.

var armies: Array[Army] = []
var battles: Array[WarBattle] = []
var next_army_id := 1
## 영채 창고 (Phase 4-⑤)
var depots: Array[Depot] = []
var next_depot_id := 1
## 포위 중인 성 (Blockades, 2026-12-19). 성 하나에 하나
var blockades: Array[Blockade] = []
## 척후 (Phase 4-⑥). 번호는 next_army_id 를 같이 씀 (사람의 army_id 가 겹치지 않게)
var scouts: Array[Scout] = []
## 백성이 달려오는 중인 보고 (FarmerWatch). 사전: day(닿는 날), city, realm(보고받는 세력), text, pos
var pending_reports: Array[Dictionary] = []
## 이미 닿은 보고 (새것이 앞, 지도 표시·팝업용). 사전: day(닿은 날), city, text, pos
var reports: Array[Dictionary] = []
## 닿은 보고 수 (화면이 새 보고가 왔는지 알아보는 번호)
var report_serial := 0
## 같은 군대를 같은 도시가 언제 마지막으로 보고했는지: "군대번호:도시번호" → 날짜
var last_sighting: Dictionary = {}
## 오늘 이미 진행한 전투 틱 수 (0 ~ BATTLE_TICKS_PER_DAY). 내 전투를 볼 때는 프레임마다 조금씩 진행
var tick_in_day := 0
## 최근 소식 (새것이 앞). 예) "190년 2월 3일 영천 함락 — 조조군 차지"
var log: Array[String] = []


## 아직 끝나지 않은 전투가 있고, 그중 하나라도 이 세력이 끼어 있는지 (시간 감속 판단)
func has_active_battle_of(world: World, realm_id: int) -> bool:
	for b in battles:
		if not b.battle.finished and not b.raid and b.involves_realm(world, realm_id):
			return true
	return false


func active_battles() -> Array[WarBattle]:
	var out: Array[WarBattle] = []
	for b in battles:
		if not b.battle.finished:
			out.append(b)
	return out


func find_army(army_id: int) -> Army:
	for a in armies:
		if a.id == army_id:
			return a
	return null


func find_depot(depot_id: int) -> Depot:
	for d in depots:
		if d.id == depot_id:
			return d
	return null


## 이 도시를 지금 공격 중인 공성전 (없으면 null)
func siege_at(city_id: int) -> WarBattle:
	for b in battles:
		if b.kind == WarBattle.Kind.SIEGE and b.city == city_id and not b.resolved:
			return b
	return null


## 이 도시를 둘러싼 포위 (없으면 null)
func blockade_at(city_id: int) -> Blockade:
	for b in blockades:
		if b.city == city_id:
			return b
	return null


## 이 도시가 적에게 둘러싸여 있는지: 포위 중이거나 강습(공성전) 중
func besieged(city_id: int) -> bool:
	return blockade_at(city_id) != null or siege_at(city_id) != null


func add_log(world: World, text: String) -> void:
	log.push_front("%s  %s" % [world.date_text(), text])
	if log.size() > GameConfig.WAR_LOG_SIZE:
		log.resize(GameConfig.WAR_LOG_SIZE)
