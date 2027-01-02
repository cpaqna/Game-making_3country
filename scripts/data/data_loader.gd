class_name DataLoader
extends RefCounted
## data 폴더의 JSON 파일을 읽어 오는 도우미입니다.
## JSON 파일은 메모장으로도 고칠 수 있어서, 코드를 몰라도 시작 설정을 바꿀 수 있습니다.

const CITIES_PATH := "res://data/cities.json"
const FAMOUS_PEOPLE_PATH := "res://data/famous_people.json"
const REALMS_PATH := "res://data/realms.json"
const WORLD_MAP_PATH := "res://data/world_map.json"
## 점검 도구 전용 3개 성 시험장 (Phase 1~3 숫자 고정)
const TESTBED_PATH := "res://data/testbed_cities.json"


## JSON 파일 하나를 읽어서 Dictionary 로 돌려줍니다. 실패하면 빈 사전을 돌려주고 오류를 출력합니다.
static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("파일이 없습니다: " + path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("JSON 형식이 잘못되었습니다: " + path)
		return {}
	return parsed


## 도시 목록을 읽어 CityData 배열로 돌려줍니다. 배열 순서 = 도시 ID 순서.
## city_limit > 0 이면 점검 도구용 3개 성 시험장(testbed_cities.json)에서 ID가 그보다 작은 도시만 읽습니다.
## 0 이면 진짜 게임 지도(옛 18개 성 + 하북·중원의 현, CountyLoader), GameConfig.NO_COUNTIES 면 현을 뺀 18개 성만 (점검 도구용)
## 각 도시의 neighbors(인접 도시)는 roads(길) 목록으로 채웁니다.
static func load_cities(city_limit: int = 0) -> Array[CityData]:
	var result: Array[CityData] = []
	var data := load_json(_cities_path(city_limit))
	# 실제 인구(historical_population)를 게임 속 개인 수로 줄이는 비율
	var scale := float(data.get("population_scale", 1.0))
	for d in data.get("cities", []):
		var c := CityData.from_dict(d, scale)
		if city_limit <= 0 or c.id < city_limit:
			result.append(c)
	result.sort_custom(func(a: CityData, b: CityData) -> bool: return a.id < b.id)
	var roads := load_roads(result.size(), city_limit)
	if city_limit == 0:
		CountyLoader.add_counties(result, scale)
		roads = CountyLoader.merge_roads(roads, result)
	for road in roads:
		result[road.x].neighbors.append(road.y)
		result[road.y].neighbors.append(road.x)
	return result


## 길 목록. 각 길은 Vector2i(도시A, 도시B). city_count 이상 번호가 섞인 길은 뺍니다.
static func load_roads(city_count: int, city_limit: int = 0) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for pair in load_json(_cities_path(city_limit)).get("roads", []):
		var a := int(pair[0])
		var b := int(pair[1])
		if a < city_count and b < city_count and a != b:
			result.append(Vector2i(a, b))
	return result


## 물길 목록 (data/waterways.json). 돌려주는 값: Vector2i(작은 ID, 큰 ID) → 물길 사전 (Waterways)
const WATERWAYS_PATH := "res://data/waterways.json"
static func load_waterways(city_count: int) -> Dictionary:
	var result := {}
	for r in load_json(WATERWAYS_PATH).get("routes", []):
		var a := int(r[0])
		var b := int(r[1])
		if a < city_count and b < city_count and a != b:
			result[Vector2i(mini(a, b), maxi(a, b))] = Waterways.from_row(r)
	return result


static func _cities_path(city_limit: int) -> String:
	return TESTBED_PATH if city_limit > 0 else CITIES_PATH


## 세력 목록 (배열 순서 = 세력 ID)
## with_counties 가 false 면(현이 없는 옛 지도) 현까지 있는 지도에만 나오는 세력(counties_only, 모두 뒤쪽 번호)은 뺌
static func load_realms(with_counties: bool = true) -> Array[RealmData]:
	var result: Array[RealmData] = []
	for d in load_json(REALMS_PATH).get("realms", []):
		if with_counties or not d.get("counties_only", false):
			result.append(RealmData.from_dict(d))
	result.sort_custom(func(a: RealmData, b: RealmData) -> bool: return a.id < b.id)
	return result


## 전국 지도 지형 데이터 (지도 크기·바탕 그림·강·호수·지명). 화면 그리기용
static func load_world_map() -> Dictionary:
	return load_json(WORLD_MAP_PATH)


## 처음에 플레이어가 맡는 세력 ID
static func load_player_realm() -> int:
	return int(load_json(REALMS_PATH).get("player_realm", 0))


## 역사 인물 목록(사전 배열)을 돌려줍니다.
static func load_famous_people() -> Array:
	var data := load_json(FAMOUS_PEOPLE_PATH)
	return data.get("people", [])
