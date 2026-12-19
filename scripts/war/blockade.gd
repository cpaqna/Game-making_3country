class_name Blockade
extends RefCounted
## 적 성 하나를 둘러싼 포위 (2026-12-19 포위전, 사용자 요청: 성은 굶겨서 떨어뜨리는 것이 정석).
##
## 군대가 적 성에 닿으면 바로 성벽을 오르지 않고 성을 둘러쌉니다.
## 둘러싸인 성은 성 밖 들판 수확이 끊기고 백성도 성 비축을 나눠 먹어 비축이 빠르게 줄어듭니다.
## 비축이 바닥나 가고, 포위가 길어지고, 구원군이 오지 않으면 성안에서 항복하거나 누군가 성문을 엽니다.
## 이 파일은 그릇만이고, 규칙은 Blockades 에 있습니다.

## 둘러싼 도시 ID
var city := -1
## 둘러싼 세력 (포위군 주인)
var realm := -1
## 포위에 참여한 군대들 (같은 세력·동맹. 첫 번째가 주력 = 강습할 때 성벽에 붙는 군대)
var armies: Array[Army] = []
## 포위를 시작한 날
var start_day := 0
## 오늘 계산한 "성이 떨어질 압력" (0~1, 화면 표시용)
var pressure := 0.0
## 성안 군대가 마지막으로 출격한 날 (BlockadeBattles, 출격을 너무 자주 하지 않게)
var last_sally_day := -100000


## 포위군 중 지금 야전(구원군·출격)을 치르는 군대가 있는지
func fighting() -> bool:
	for a in armies:
		if a.state == Army.State.BATTLE:
			return true
	return false


## 포위한 지 며칠
func days(world: World) -> int:
	return world.today - start_day


## 포위군 병사 수 합계
func soldiers() -> int:
	var n := 0
	for a in armies:
		n += a.alive_count()
	return n
