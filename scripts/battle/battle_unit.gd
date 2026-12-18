class_name BattleUnit
extends RefCounted
## 전장의 백인단 하나 (설계서 4-B-1: 화면에는 부대 블록, 속은 개인 ID 배열)
##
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
var commander := -1
## 지금 붙어 싸우는 상대 (없으면 null). 교전 중엔 이 상대 쪽을 바라봄
var opponent: BattleUnit = null
## 이번 틱에 측면·후방을 맞았는지 (사기 감소용)
var flanked_this_tick := false
## 전령이 전해 준 마지막 명령 (BattleOrders.Order). 0 = 없음 → 기본 AI
var order := 0
## 이번 전투에서 이 부대가 친 횟수 (사람별, 무력 경험치용)
var hits := PackedInt32Array()
## 기병 백인단인지 (부대 전체가 말을 탐, Horses) / 데리고 있는 말 수 (말을 잃으면 줄고, 돌아오면 도시 마구간으로)
var cavalry := false
var horses := 0
## 십(10명) 단위 사기 손실과 달아난 사람 표시 (BattleSquads)
var squad_loss := PackedFloat32Array()
var fled := PackedByteArray()
## 진형 (BattleFormation.Kind: 횡진·방진·봉시진)
var formation := 0
## 전령이 전한 뒤 아직 따르지 않은 명령과 남은 틱 (BattleTactics.reaction_ticks)
var pending_order := 0
var order_wait := 0
## 궁병 백인단인지 (사용자 결정 2026-12-13: 창병·궁병·기병) / 남은 일제 사격 횟수 / 다음 사격까지 남은 틱
## 기병도 궁병도 아니면 창병 (기본 보병)
var archer := false
var volleys := 0
var reload := 0
## 이번 틱에 화살을 쏜 상대 (화면에 화살 선을 그릴 때만 씀)
var shot_target: BattleUnit = null
## 기병 돌격: 이번 교전을 시작한 뒤 지난 틱 수 (CAVALRY_CHARGE_TICKS 안이면 돌격 배율)
var engaged_ticks := 0
## 공성전 수비 (2026-12-18 사용자: 성벽 위에 군사가 올라가야 함): 맡은 성벽 칸(없으면 NO_POST)과 성벽 위에 올라가 있는지
## (SiegeWallPosts). 성벽 위 부대는 성 밖 적과 칼을 맞대지 않고 쏘기만 하며, 성가퀴 뒤라 덜 맞음
const NO_POST := Vector2i(-1, -1)
var wall_post := NO_POST
var on_wall := false


## 병종 이름
func kind_name() -> String:
	if cavalry:
		return "기병"
	return "궁병" if archer else "창병"


## 아직 쏠 화살이 있는 궁병인지
func can_shoot() -> bool:
	return archer and volleys > 0


func is_fighting() -> bool:
	return state == State.ADVANCE or state == State.ENGAGED or state == State.HOLD


## 지금 돌격 중인지 (기병이 교전을 막 시작했을 때)
func is_charging() -> bool:
	return cavalry and state == State.ENGAGED and engaged_ticks < GameConfig.CAVALRY_CHARGE_TICKS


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


func commander_id() -> int:
	return members[commander] if commander >= 0 else -1
