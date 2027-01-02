class_name RoadMeeting
extends RefCounted
## 이 파일이 하는 일: 길 위의 군대·수송대·영채가 이번 때(6시간)에 서로 만났는지 가립니다. (2026-12-12 Convoys 에서, 2027-01-02 하루에 여러 구간을 가게 되며 나눔)
## 위치는 길 위의 비율 road_t(0~1, 번호가 작은 성에서 잰 것), 그사이 다 지나온 구간은 Army.trail


## 같은 길에서 가까이 있거나 지난 때와 지금 사이에 서로 지나침
static func close(a: Army, b: Army) -> bool:
	var now := a.road_t() - b.road_t()
	var before := a.prev_road_t - b.prev_road_t
	return absf(now) <= GameConfig.ENCOUNTER_RANGE or now * before < 0.0


## 이번 때에 이 길(작은 성 번호, 큰 성 번호)을 끝까지 지났는지 (그 길 위의 영채를 지나침)
static func went_over(a: Army, road: Vector2i) -> bool:
	for e in a.trail:
		if e.z == 0 and Vector2i(mini(e.x, e.y), maxi(e.x, e.y)) == road:
			return true
	return false


## 군량을 기다리는 군대가 멈춰 있는 길을 수송대가 이번 때에 지나침
static func overtook(convoy: Army, other: Army) -> bool:
	return other.id == convoy.supply_for and other.trail.is_empty() and other.is_on_road() and went_over(convoy, other.pair_key())


## 길 위 한 지점(t)에 가까이 왔거나 지나침
static func close_to(a: Army, t: float) -> bool:
	var now := a.road_t() - t
	var before := a.prev_road_t - t
	return absf(now) <= GameConfig.ENCOUNTER_RANGE or now * before < 0.0
