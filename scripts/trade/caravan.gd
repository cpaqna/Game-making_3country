class_name Caravan
extends RefCounted
## 상단(상인 행렬) 하나 (사용자 결정 2026-12-12: 상인이 지도 위를 실제로 오가며 곡식을 사 옴).
##
## 곡식이 모자란 상업 도시(home)가 금을 들려 보내 → 곡식이 남는 도시(seller)에서 사서 → 싣고 돌아옵니다.
## 위치는 군대(Army)와 같은 방식: path(지나갈 도시 ID 목록)의 leg 번째 도시 → leg+1 번째 도시 사이 progress(0~1).
## 상인은 백성의 장사(commerce_power)를 묶어 나타낸 것이라 인구 명부의 사람이 아닙니다 (직업 "상인" 없음).
## 규칙(보내기·걷기·사기·약탈·길 막힘)은 Merchants 에 있습니다.

enum Leg {
	GOING,      # 금을 들고 사러 가는 중
	RETURNING,  # 곡식을 싣고 돌아오는 중
	DONE,       # 집에 닿았거나 약탈당함 (곧 목록에서 지움)
}
const LEG_NAMES := ["사러 감", "돌아옴", "끝"]

var id := 0
var realm := RealmData.NONE
var home_city := 0
var seller_city := 0
var leg_state := Leg.GOING
var path: Array[int] = []
var leg := 0
var progress := 0.0
## 어제의 길 위 위치 (군대와 지나쳤는지 판정)
var prev_road_t := 0.0
## 들고 가는 금 / 싣고 오는 곡식
var gold := 0.0
var food := 0.0
## 이번 거래 값 (곡식 1 당 금, 사러 갈 때 정해 둠)
var price := 0.0


func from_city() -> int:
	return path[leg]


func to_city() -> int:
	return path[mini(leg + 1, path.size() - 1)]


func is_on_road() -> bool:
	return leg < path.size() - 1


## 지도 위 위치 (두 도시 사이를 progress 만큼)
func world_pos(world: World) -> Vector2:
	var a := world.cities[from_city()].world_pos
	var b := world.cities[to_city()].world_pos
	return a.lerp(b, progress)


## 길 하나를 작은 ID → 큰 ID 방향 0~1 로 본 위치 (군대 Army.road_t 와 같은 기준)
func road_t() -> float:
	return progress if from_city() < to_city() else 1.0 - progress


func road_key() -> Vector2i:
	return Vector2i(mini(from_city(), to_city()), maxi(from_city(), to_city()))
