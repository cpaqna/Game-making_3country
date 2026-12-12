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
## 사람마다 들고 나온 무기·갑옷 티어 (0 = 없음). 출정 때 도시 창고에서 나눠 받음 (Arms.equip_units)
var weapon := PackedByteArray()
var armor := PackedByteArray()


func is_fighting() -> bool:
	return state == State.ADVANCE or state == State.ENGAGED or state == State.HOLD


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
