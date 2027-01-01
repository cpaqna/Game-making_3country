class_name BattleUnit
extends RefCounted
## 부대 하나: 백인단(100명) 또는 전장에서 움직이는 십(什, 10명) (설계서 4-B-1: 화면에는 부대 블록, 속은 개인 ID 배열)
##
## 2026-12-18 사용자 결정 "모든 전투를 10인단으로": 군대(Army)·출정·편성은 백인단으로 하고,
## 전투가 시작되면 BattleSquads.split 이 백인단마다 십(같은 BattleUnit 클래스, parent = 그 백인단)으로 나눕니다.
## 전장에서 움직이고 싸우고 사기를 잃는 것은 십이고, 백인단은 지휘관·전령 명령·사기 연대를 묶는 지휘 단위입니다.
## 전투가 끝나면 BattleSquads.merge 가 십의 결과(생사·체력·사기·말)를 백인단에 돌려씁니다.
## members 는 사람 ID 목록이고, 앞쪽 FRONT_LINE_SIZE 명(살아 있는 사람 기준)이 전열입니다.
## 체력(hp)은 전투 동안 여기서 소수점까지 계산하고, 끝날 때 사람 데이터(stamina)에 돌려씁니다.
## 사기는 부대 단위로 계산하고 끝날 때 부대원 모두에게 적용합니다.

enum State {
	ADVANCE,  # 가까운 적에게 전진
	ENGAGED,  # 교전 중
	HOLD,     # 진형 사수 (제자리에서 맞섬)
	RETREAT,  # 질서 후퇴 (적을 바라본 채 물러남)
	ROUT,     # 패주 (등 돌려 달아남. 맞으면 후방 배율)
	GONE,     # 전장을 벗어났거나 전멸
}
const STATE_NAMES := ["전진", "교전", "사수", "후퇴", "패주", "이탈"]

var side := 0
var city_id := 0
var label := ""
var state := State.ADVANCE
var pos := Vector2.ZERO
var facing := Vector2.RIGHT
## 부대원 ID, 각자의 전투 중 체력, 생존 여부
var members := PackedInt32Array()
var hp := PackedFloat32Array()
var alive := PackedByteArray()
var alive_count := 0
var start_count := 0
var morale := 100.0
## 지휘관 (members 안의 위치). 전사하면 생존자 중 통솔+무력 최고가 승계
## 십은 백인단 지휘관이 그 십에 있을 때만 그 위치, 아니면 -1 (지휘관 능력은 commander_id() 로 백인단 것을 씀)
var commander := -1
## 십이면 소속 백인단과, 십의 i 번째 사람이 백인단 members 의 몇 번째인지 (백인단이면 null)
var parent: BattleUnit = null
var parent_idx := PackedInt32Array()
## 백인단이면 전투 중 나뉜 십들 (BattleSquads.split)
var squads: Array = []
## 백인단이면 이번 틱에 전사한 부대원 수 (BattleSquads.update_morale 이 모든 십의 사기에 씀)
var tick_deaths := 0
## 이번 틱 Battle.units 안의 순번 (BattleGrid.rebuild 가 적음)
var slot := 0
## 지금 붙어 싸우는 상대 (없으면 null). 교전 중엔 이 상대 쪽을 바라봄
var opponent: BattleUnit = null
## 전진하며 노리는 적 (RETARGET_TICKS 마다 다시 고름)
var aim: BattleUnit = null
## 이번 틱에 측면·후방을 맞았는지 (사기 감소용)
var flanked_this_tick := false
## 전령이 전해 준 마지막 명령 (BattleOrders.Order). 0 = 없음 → 기본 AI
var order := 0
## 이번 전투에서 이 부대가 친 횟수 (사람별, 무력 경험치용)
var hits := PackedInt32Array()
## 기병 백인단인지 (부대 전체가 말을 탐, Horses) / 데리고 있는 말 수 (말을 잃으면 줄고, 돌아오면 도시 마구간으로)
var cavalry := false
var horses := 0
## 대열이 무너져 전장 밖으로 흩어진 사람 표시 (BattleSquads.on_leave)
var fled := PackedByteArray()
## 진형 (BattleFormation.Kind: 횡진·방진·봉시진)
var formation := 0
## 전령이 전한 뒤 아직 따르지 않은 명령과 남은 틱 (BattleTactics.reaction_ticks)
var pending_order := 0
var order_wait := 0
## 궁병 백인단인지 (사용자 결정 2026-12-13: 창병·궁병·기병) / 남은 일제 사격 횟수 / 다음 사격까지 남은 틱
## 기병도 궁병도 아니면 창병 (기본 보병)
var archer := false
## 민병(성 백성이 나서 지킴, Militia): 쫓기거나 붙잡히거나 도적이 되지 않고 그대로 성의 백성으로 남음
var militia := false
var volleys := 0
var reload := 0
## 이번 틱에 화살을 쏜 상대 (화면에 화살 선을 그릴 때만 씀)
var shot_target: BattleUnit = null
## 기병 돌격: 이번 교전을 시작한 뒤 지난 틱 수 (CAVALRY_CHARGE_TICKS 안이면 돌격 배율)
var engaged_ticks := 0
## 기병 돌격은 교전 전에 CAVALRY_CHARGE_RUNUP 틱 이상 달려왔을 때만 (십이 적을 하나 무찌르고 바로 옆 십에 또 돌격하지 못하게)
var runup := 0
var charge_ok := false
## 십이 무너질 때 형제 십은 아직 싸우고 있었는지 (BattleSquads.on_rout)
var broke_alone := false
## 공성전 수비 (2026-12-18 사용자: 성벽 위에 군사가 올라가야 함): 맡은 성벽 칸(없으면 NO_POST)과 성벽 위에 올라가 있는지
## (SiegeWallPosts). 성벽 위 부대는 성 밖 적과 칼을 맞대지 않고 쏘기만 하며, 성가퀴 뒤라 덜 맞음
const NO_POST := Vector2i(-1, -1)
var wall_post := NO_POST
var wall_slot := 0  # 한 성벽 칸에 여러 십이 섬: 칸 안 몇 번째 자리 (WALL_SQUADS_PER_TILE)
var on_wall := false
## 공성전 길찾기 기억 (SiegeBattle._walk): 같은 목표·같은 지도 판이면 길을 다시 찾지 않음
var path_goal := Vector2i(-1, -1)
var path_cells: Array[Vector2i] = []
var path_ver := -1
## 공성전 4면 공격 (SiegeAssault): 맡은 면(SiegeBattle.fronts 번호), 할 일(SiegeAssault.Task), 맡은 사다리 칸(성벽),
## 사다리를 오른 틱 수 (0 = 안 오르는 중)
var front := 0
var task := 0
var ladder := NO_POST
var climb := 0
## 들판 대열 (BattleLine, 2026-12-28). 백인단: 대열 중심, 대열이 보는 각도, 맡은 적 백인단, 진 유지력(0~1), 맞붙은 십 수,
## 기병 단계(BattleCavalry.Stage)와 돌아가는 모퉁이, 맞붙은 뒤 지난 틱
var anchor := Vector2.ZERO
var line_angle := 0.0
var foe: BattleUnit = null
var keep := 0.0
var contact := 0
var swing := 0
var way := Vector2.ZERO
## 보병이 적의 옆구리 바깥(way)으로 돌아가는 중인지 (BattleLine 에워싸기)
var wrapping := false
## 십: 대열 안의 제자리 (x = 앞, y = 옆)
var place := Vector2.ZERO
## 백인단: 속한 천인대와 군 (BattleCommand, 전투 중에만), 출정 때 장군으로 정한 사람이 이끄는 백인단인지
var regiment: BattleCommand.Group = null
var corps: BattleCommand.Group = null
var chief := false
## 십: 십인장이 members 의 몇 번째인지 (-1 = 비어 있음). 백인단: 백부장 자격 없는 사람이 전투 중에 이어받았는지
var sergeant := -1
var acting := false
var task_slot := 0  # 같은 일을 맡은 십 중 몇 번째 (설 자리 나누기)


## 병종 이름
func kind_name() -> String:
	if cavalry:
		return "기병"
	return "궁병" if archer else "창병"


## 아직 쏠 화살이 있는 궁병인지
func can_shoot() -> bool:
	return archer and volleys > 0


## 백인단에 쏠 화살이 남은 십이 있는지
func volleys_left() -> bool:
	for sq: BattleUnit in squads:
		if sq.is_fighting() and sq.can_shoot():
			return true
	return false


func is_fighting() -> bool:
	return state == State.ADVANCE or state == State.ENGAGED or state == State.HOLD


## 지금 돌격 중인지 (기병이 교전을 막 시작했을 때)
func is_charging() -> bool:
	return cavalry and charge_ok and state == State.ENGAGED and engaged_ticks < GameConfig.CAVALRY_CHARGE_TICKS


func is_on_field() -> bool:
	return state != State.GONE


## 살아 있는 사람 중 앞에서부터 n명의 위치(members 인덱스)
func front_indices(n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in members.size():
		if alive[i] == 1:
			out.append(i)
			if out.size() >= n:
				break
	return out


## 살아 있는 모든 사람의 위치
func alive_indices() -> PackedInt32Array:
	return front_indices(members.size())


func average_hp() -> float:
	if alive_count == 0:
		return 0.0
	var total := 0.0
	for i in members.size():
		if alive[i] == 1:
			total += hp[i]
	return total / alive_count


## 지휘관 사람 ID. 십이면 소속 백인단 지휘관 (없으면 -1)
func commander_id_any() -> int:  # 방금 쓰러졌어도
	return members[commander] if commander >= 0 else -1


func commander_id() -> int:
	if parent != null:
		return parent.commander_id()
	return members[commander] if commander >= 0 and alive[commander] == 1 else -1
