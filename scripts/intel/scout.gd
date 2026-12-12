class_name Scout
extends RefCounted
## 척후 하나 (Phase 4-⑥). 내 도시의 병사 몇 명이 지도 위 한 자리로 가서 머물며 둘레를 봅니다.
## 길을 따르지 않고 샛길로 곧장 가고 옵니다. 규칙은 Scouts, 시야는 Vision 이 씁니다.
## 척후병은 실제 사람이며 PopulationStore.army_id 에 이 척후 번호(군대 번호와 같은 번호 줄)가 적혀
## 나가 있는 동안 도시 인구 조사·직업 배분·유민에서 빠집니다.

enum State {
	GO,     # 정한 자리로 가는 중
	WATCH,  # 그 자리에 숨어서 살피는 중
	BACK,   # 돌아오는 중
	DONE,   # 돌아왔거나 잡힘 (곧 목록에서 지움)
}
const STATE_NAMES := ["가는 중", "살피는 중", "돌아오는 중", "끝"]

var id := 0
var realm := RealmData.NONE
var home_city := 0
## 척후병 ID
var members := PackedInt32Array()
## 지금 위치와 살필 자리 (전국 지도 좌표)
var pos := Vector2.ZERO
var target := Vector2.ZERO
var state := State.GO
## 남은 군량 (일분, 1명당 하루 1)
var food := 0.0
var label := ""


## 살아 있는 척후병 수
func alive_count(store: PopulationStore) -> int:
	var n := 0
	for pid in members:
		if store.alive[pid] == 1 and store.army_id[pid] == id:
			n += 1
	return n


## 돌아갈 곳까지 남은 일수
func days_to(p: Vector2) -> float:
	return pos.distance_to(p) / GameConfig.SCOUT_SPEED
