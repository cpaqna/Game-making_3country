class_name ThinkMemo
extends RefCounted
## 이 파일이 하는 일: AI 군주가 출정할 곳을 고르는 동안, 같은 계산의 답을 적어 두는 쪽지입니다. (2026-12-24 속도 개선)
##
## 전국의 현이 들어와 큰 세력은 칠 만한 성이 수백 곳입니다. 후보마다 "우리 세력의 국력", "이 성을 노리는 위협" 같은
## 똑같은 값을 처음부터 다시 세느라 하루 계산이 몇 초씩 걸렸습니다.
## begin() 과 end() 사이에는 세계가 바뀌지 않아야 합니다 (AiWar 가 후보를 고르는 동안만). 그래서 답은 적어 두지 않을 때와 똑같습니다.
##
## 쓰는 법: 함수 첫머리에서 `if ThinkMemo.on and ThinkMemo.data.has(key): return ThinkMemo.data[key]`,
##          끝에서 `return ThinkMemo.keep(key, 답)`. key 는 [이름, 숫자, ...] 배열

static var on := false
static var data := {}


static func begin() -> void:
	on = true
	data = {}


static func end() -> void:
	on = false
	data = {}


## 쪽지를 쓰는 중이면 적어 두고, 답을 그대로 돌려줌
static func keep(key: Array, value: Variant) -> Variant:
	if on:
		data[key] = value
	return value
