class_name IdList
extends RefCounted
## 사람 ID 를 작은 번호부터 줄 세워 담아 두는 "명단"입니다. (2026-12-23 속도 개선)
##
## [왜 필요한가]
## 전국 백성이 백만 명을 넘으면 "이 성의 병사"를 찾을 때마다 전체 인구를 훑는 것이 가장 느립니다.
## 그래서 PopulationStore 가 "산 사람", "성마다 사는 사람", "백성이 아닌 직업" 명단을 따로 들고 있습니다.
##
## [주의] 명단은 "넉넉한 명단"입니다. 죽었거나 이사 간 사람이 잠시 남아 있을 수 있습니다.
## 꺼내 쓰는 쪽에서 alive·city_id·role 을 반드시 다시 확인하세요. (빠진 사람은 절대 없습니다)
## 남은 이름은 해마다 PopulationStore.compact_lists 가 지웁니다.
##
## ID 순서가 늘 작은 번호부터라서, 전체를 훑던 때와 무작위 수를 쓰는 순서가 같습니다 (같은 seed = 같은 결과).

var _ids := PackedInt32Array()  # 줄 세운 명단
var _added: Array[int] = []     # 새로 들어왔지만 아직 줄 세우지 않은 ID (다음에 꺼낼 때 합침)


## 명단에 넣습니다. 이미 있으면 아무 일도 없습니다.
func add(id: int) -> void:
	var n := _ids.size()
	if n == 0 or id > _ids[n - 1]:
		_ids.append(id)  # 새로 태어난 사람은 번호가 가장 크므로 맨 뒤
		return
	if _ids[_ids.bsearch(id)] != id:
		_added.append(id)


## 작은 번호부터 줄 선 ID 명단의 복사본. (도는 도중에 명단이 바뀌어도 안전하도록 복사해서 줌)
func ids() -> PackedInt32Array:
	if not _added.is_empty():
		_added.sort()
		var fresh := PackedInt32Array()
		var last := -1
		for id in _added:
			if id != last and _ids[_ids.bsearch(id)] != id:  # 같은 사람이 두 번 들어온 경우를 거름
				fresh.append(id)
			last = id
		_ids.append_array(fresh)
		_ids.sort()
		_added.clear()
	return _ids.duplicate()


## 명단을 통째로 바꿉니다. sorted_ids 는 작은 번호부터 줄 서 있어야 합니다.
func replace(sorted_ids: PackedInt32Array) -> void:
	_ids = sorted_ids
	_added.clear()


func size() -> int:
	return _ids.size() + _added.size()
