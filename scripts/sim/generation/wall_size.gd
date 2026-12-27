class_name WallSize
extends RefCounted
## 성 크기(성벽 반지름)와 도시 지도 크기를 정합니다. (사용자 요청 2026-12-15: 성 크기는 인구수에 맞추고, 고증 자료가 있으면 그것을 씀)
##
## 정하는 순서 (위에 있는 것이 먼저):
##   1. cities.json map 의 wall_radius (칸 수를 직접 적은 값. 시험장 testbed_cities.json 이 씀)
##   2. cities.json map 의 wall_m = [동서 m, 남북 m] (발굴·사료로 알려진 실제 성벽 크기 = 고증)
##      게임의 성벽은 네모라서 둘레가 같은 정사각형으로 바꿔 씀: 한 변 = (동서 + 남북) ÷ 2
##   3. castle = 현성 대·중·소 등급 (CastleClass, 군에 딸린 현. 2026-12-27)
##   4. 모두 없으면 인구로 어림: 반지름 = WALL_RADIUS_PER_SQRT_PEOPLE × √(그 성의 게임 속 인구)
##      (WALL_RADIUS_MIN ~ WALL_RADIUS_MAX 사이로 자름)
## 지도 한 변은 성벽 바깥으로 CITY_MAP_MARGIN 칸씩 농지·들판을 둘 만큼 (최소 MAP_SIZE).


## 성벽 반지름(칸). people = 처음 만든 그 성의 인구
static func radius(city: CityData, people: int) -> int:
	var s := city.map_settings
	if s.has("wall_radius"):
		return int(s.wall_radius)
	if s.has("wall_m"):
		var side_m := (float(s.wall_m[0]) + float(s.wall_m[1])) / 2.0
		return maxi(GameConfig.WALL_RADIUS_MIN, roundi(side_m / 2.0 / GameConfig.CITY_TILE_METERS))
	if s.has("castle"):
		return CastleClass.radius(int(s.castle))
	var r := roundi(GameConfig.WALL_RADIUS_PER_SQRT_PEOPLE * sqrt(float(maxi(people, 0))))
	return clampi(r, GameConfig.WALL_RADIUS_MIN, GameConfig.WALL_RADIUS_MAX)


## 지도 한 변의 칸 수 (짝수로 맞춰 중심이 가운데 오게)
static func map_size(wall_radius: int) -> int:
	var need := 2 * (wall_radius + GameConfig.CITY_MAP_MARGIN)
	return maxi(GameConfig.MAP_SIZE, need + need % 2)


## 어디서 온 크기인지 (화면 설명용): "고증", "인구", "지정", "등급"
static func source(city: CityData) -> String:
	if city.map_settings.has("wall_radius"):
		return "지정"
	if city.map_settings.has("wall_m"):
		return "고증"
	if city.map_settings.has("castle"):
		return "등급"
	return "인구"
