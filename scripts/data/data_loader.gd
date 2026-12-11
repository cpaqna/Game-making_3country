class_name DataLoader
extends RefCounted
## data 폴더의 JSON 파일을 읽어 오는 도우미입니다.
## JSON 파일은 메모장으로도 고칠 수 있어서, 코드를 몰라도 시작 설정을 바꿀 수 있습니다.

const CITIES_PATH := "res://data/cities.json"
const FAMOUS_PEOPLE_PATH := "res://data/famous_people.json"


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
static func load_cities() -> Array[CityData]:
	var result: Array[CityData] = []
	var data := load_json(CITIES_PATH)
	for d in data.get("cities", []):
		result.append(CityData.from_dict(d))
	result.sort_custom(func(a: CityData, b: CityData) -> bool: return a.id < b.id)
	return result


## 역사 인물 목록(사전 배열)을 돌려줍니다.
static func load_famous_people() -> Array:
	var data := load_json(FAMOUS_PEOPLE_PATH)
	return data.get("people", [])
