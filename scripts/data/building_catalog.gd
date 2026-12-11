class_name BuildingCatalog
extends RefCounted
## data/buildings.json 의 "지을 수 있는 건물 목록"을 읽어 둡니다.
##
## 건물마다: 이름, 공사량(work), 착공 비용(gold, goods), 지을 수 있는 곳(place)
## 숫자는 JSON 파일에서 바꾸면 됩니다.

const PATH := "res://data/buildings.json"

## 구조물 번호 → 건물 정보 사전. 처음 쓸 때 한 번 읽음
static var _by_structure := {}
## 목록 순서 (건설 버튼 순서)
static var _order: Array[int] = []


static func _ensure_loaded() -> void:
	if not _order.is_empty():
		return
	var data := DataLoader.load_json(PATH)
	for b in data.get("buildings", []):
		var key := str(b.get("key", ""))
		if not CityMap.Structure.has(key):
			push_error("buildings.json: 알 수 없는 건물 key " + key)
			continue
		var s: int = CityMap.Structure[key]
		_by_structure[s] = {
			"structure": s,
			"name": str(b.get("name", key)),
			"work": float(b.get("work", 100)),
			"gold": float(b.get("gold", 0)),
			"goods": float(b.get("goods", 0)),
			"place": str(b.get("place", "any")),
		}
		_order.append(s)


## 건설 버튼에 보여줄 건물들의 구조물 번호 목록
static func buildable_list() -> Array[int]:
	_ensure_loaded()
	return _order


## 건물 정보 (없으면 빈 사전)
static func info(structure: int) -> Dictionary:
	_ensure_loaded()
	return _by_structure.get(structure, {})
