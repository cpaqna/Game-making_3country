class_name TimeManager
extends RefCounted
## 게임 시간의 흐름을 관리합니다. (설계서 1장 시간 진행 - Active Pause)
##
## - 평소에는 실시간으로 흐르고, 1배속부터 16배속까지 고를 수 있습니다.
## - 스페이스바로 직접 멈추거나(수동 일시정지),
##   내정·건설·인사 창을 열면 자동으로 멈춥니다(창 일시정지).
##
## [일시정지 사유 방식]
## 창이 여러 개 동시에 열릴 수 있으므로, 멈춰야 하는 "사유"를 이름으로 모아 둡니다.
## 사유가 하나라도 남아 있으면 시간이 멈춥니다. 예) {"manual", "내정창"}
## 창을 닫을 때 자기 사유만 빼면 되므로, 다른 창이 열려 있으면 계속 멈춰 있습니다.
##
## 이 파일은 "몇 때(한 때 = 6시간)가 지나야 하는지"만 계산합니다. 실제로 시간을 진행하는 일은 Simulation 이 합니다.

## 일시정지 상태나 배속이 바뀌면 알려 줍니다 (화면 갱신용)
signal state_changed

## 스페이스바로 멈춘 경우의 사유 이름
const MANUAL_REASON := "manual"

## 현재 배속 (GameConfig.SPEED_LEVELS 중 하나)
var speed := 1
## 아직 한 때(6시간)가 되지 못하고 쌓여 있는 시간(초)
var _accumulated := 0.0
## 아직 한 틱이 되지 못하고 쌓여 있는 전투 틱 (내 전투가 있을 때만 씀)
var _tick_accumulated := 0.0
## 현재 걸려 있는 일시정지 사유들 (키만 사용)
var _pause_reasons := {}


func is_paused() -> bool:
	return not _pause_reasons.is_empty()


func is_manually_paused() -> bool:
	return _pause_reasons.has(MANUAL_REASON)


## 이 사유의 일시정지가 걸려 있는지
func has_pause_reason(reason: String) -> bool:
	return _pause_reasons.has(reason)


## 스페이스바: 수동 일시정지를 켜고 끕니다.
## (창 때문에 멈춘 상태는 스페이스바로 풀리지 않습니다. 창을 닫아야 풀립니다.)
func toggle_manual_pause() -> void:
	if is_manually_paused():
		release_pause(MANUAL_REASON)
	else:
		request_pause(MANUAL_REASON)


## 이 사유로 시간을 멈춥니다. 예) 내정 창을 열 때 request_pause("내정창")
func request_pause(reason: String) -> void:
	if _pause_reasons.has(reason):
		return
	_pause_reasons[reason] = true
	state_changed.emit()


## 이 사유로 걸었던 일시정지를 풉니다. 다른 사유가 남아 있으면 계속 멈춰 있습니다.
func release_pause(reason: String) -> void:
	if not _pause_reasons.has(reason):
		return
	_pause_reasons.erase(reason)
	state_changed.emit()


## 배속을 바꿉니다. 목록에 없는 값이면 무시합니다.
func set_speed(new_speed: int) -> void:
	if not GameConfig.SPEED_LEVELS.has(new_speed) or new_speed == speed:
		return
	speed = new_speed
	state_changed.emit()


## 실제로 흐른 시간(delta 초)을 받아서, 이번에 진행해야 할 때(6시간) 수를 돌려줍니다.
## 매 화면 프레임마다 한 번씩 부릅니다. 멈춰 있으면 항상 0.
func advance(delta: float) -> int:
	if is_paused():
		return 0
	_accumulated += delta * speed
	var quarters := int(_accumulated / GameConfig.SECONDS_PER_QUARTER_AT_1X)
	if quarters <= 0:
		return 0
	_accumulated -= quarters * GameConfig.SECONDS_PER_QUARTER_AT_1X
	if quarters > GameConfig.MAX_QUARTERS_PER_FRAME:
		quarters = GameConfig.MAX_QUARTERS_PER_FRAME
		_accumulated = 0.0
	return quarters


## 지금 때가 얼마나 지났는지 (0~1). 남의 전투를 그동안 조금씩 나눠 계산할 때 씀 (GameLoop)
func quarter_progress() -> float:
	return clampf(_accumulated / GameConfig.SECONDS_PER_QUARTER_AT_1X, 0.0, 1.0)


## 내 전투가 벌어지는 동안: "전투 틱" 단위로 시간을 셉니다. (세상 전체가 함께 느려짐)
## 1배속에서 1초에 BATTLE_TICKS_PER_SECOND 틱. 멈춰 있으면 0
func advance_ticks(delta: float) -> int:
	if is_paused():
		return 0
	_tick_accumulated += delta * speed * GameConfig.BATTLE_TICKS_PER_SECOND
	var ticks := int(_tick_accumulated)
	_tick_accumulated -= ticks
	if ticks > GameConfig.MAX_TICKS_PER_FRAME:
		ticks = GameConfig.MAX_TICKS_PER_FRAME
		_tick_accumulated = 0.0
	return ticks
