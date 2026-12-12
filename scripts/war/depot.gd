class_name Depot
extends RefCounted
## 영채 창고 하나 (Phase 4-⑤ 보급 2부). 원정 중 길 위에 세운 군량 기지입니다.
##
## 위치: 도시 a → b (a < b) 사이 길의 t (0~1) 지점. Army.road_t() 와 같은 기준이라 같은 길 위 거리 비교가 쉽습니다.
## 수비대(guard_id 번 군대, Army.Mission.GUARD)가 지키고, 뒤쪽 도시의 수송대가 군량을 채우며,
## 가까운 내 군대는 여기서 군량을 꺼내 갑니다. 규칙은 Depots 에 있습니다.

var id := 0
var realm := RealmData.NONE
var a := 0
var b := 0
var t := 0.0
## 쌓인 군량 (일분, 최대 DEPOT_CAPACITY)
var food := 0.0
## 지키는 수비대 군대 번호 (-1 = 없음)
var guard_id := -1
var built_day := 0
## 이름표. 예) "조조군 진류-낙양 영채"
var label := ""
## 수송대를 보낼 수 없다는 소식을 이미 남겼는지
var supply_warned := false


func world_pos(world: World) -> Vector2:
	return world.cities[a].world_pos.lerp(world.cities[b].world_pos, t)


func road_key() -> Vector2i:
	return Vector2i(a, b)


## 지금 지키고 있는 수비대 (없거나 무너졌으면 null)
func guard(world: World) -> Army:
	var g := world.war.find_army(guard_id)
	if g == null or g.state == Army.State.DONE or g.mission != Army.Mission.GUARD:
		return null
	return g
