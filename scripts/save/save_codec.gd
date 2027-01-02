class_name SaveCodec
extends RefCounted
## 이 파일이 하는 일: 게임 세계(World) 전체를 저장할 수 있는 바이트로 바꾸고(pack), 다시 세계로 되살립니다(unpack). (사용자 요청 2027-01-02)
##
## [저장할 값을 하나하나 적지 않는 까닭]
## 세계에서 시작해 이어진 모든 객체를 따라가며 변수를 빠짐없이 담습니다. 그래서 성·군대·전투에 변수를 새로 더해도
## 저장 코드를 고칠 필요가 없고, 빠뜨릴 일도 없습니다. 새로 만든 "클래스"만 아래 types 에 한 줄 적으면 됩니다.
## (적지 않은 클래스를 만나면 problem 에 까닭을 남기고 저장하지 않음. tools/save_check.gd 가 확인)
##
## [모양] 객체와 종류가 정해진 배열(Array[Army] 등)은 번호를 붙여 표에 담고, 가리키는 자리에는 번호만 적음(Vector4i).
## 여러 곳에서 같은 객체를 가리키면(포위와 전투가 같은 군대를 가리키는 등) 되살린 뒤에도 같은 객체입니다.
##
## [옛 저장 파일] 나중에 변수가 늘면 그 값은 기본값으로, 없어진 변수는 무시합니다.

## 저장하는 클래스: 이름 → 스크립트. 파일에는 이름이 적히므로 이름을 바꾸지 말 것
var types := {
	"World": World, "PopulationStore": PopulationStore, "IdList": IdList, "BirthdayIndex": BirthdayIndex,
	"CityData": CityData, "CityMap": CityMap, "RealmData": RealmData, "CommanderyGroups": CommanderyGroups,
	"DiplomacyState": DiplomacyState, "Scout": Scout,
	"WarState": WarState, "Army": Army, "Blockade": Blockade, "Depot": Depot, "WarBattle": WarBattle,
	"Battle": Battle, "BattleUnit": BattleUnit, "BattleGrid": BattleGrid, "FieldMap": FieldMap,
	"BattleGroup": BattleCommand.Group, "Messenger": BattleOrders.Messenger,
	"SiegeBattle": SiegeBattle, "SiegeMap": SiegeMap, "SiegeFront": SiegeFront,
}
## 담지 않는 변수: 다른 값에서 언제든 다시 계산되는 길찾기 기억, 따로 담는 무작위 계산기
const SKIP := {
	"World": ["rng", "routes"],
	"FieldMap": ["_walk"],
	"SiegeMap": ["astar"],
}
## 종류가 정해진 배열을 표에 담을 때의 이름
const LIST := "[]"

## 저장하지 못한 까닭 (비어 있으면 괜찮음)
var problem := ""
var _names := {}    # 스크립트 → 이름
var _fields := {}   # 이름 → 담을 변수 이름들
var _numbers := {}  # 객체 → 표의 번호
var _queue: Array = []  # 번호 차례대로의 객체와 배열
var _made: Array = []   # 되살린 객체와 배열 (번호 차례)


func _init() -> void:
	for key: String in types:
		_names[types[key]] = key


# ─────────────────────────────────────────────
# 세계 → 바이트
# ─────────────────────────────────────────────

## 세계 전체를 바이트로. 못 담는 것이 있으면 빈 배열 (까닭은 problem)
func pack(world: World) -> PackedByteArray:
	_mark(world)
	var table: Array = []
	var i := 0
	while i < _queue.size():  # 담는 동안 새로 만난 객체가 뒤에 계속 붙음
		var it: Variant = _queue[i]
		table.append(_list_row(it) if it is Array else _object_row(it))
		i += 1
	if problem != "":
		return PackedByteArray()
	return var_to_bytes({"table": table, "seed": world.rng.seed, "state": world.rng.state})


## 객체 한 줄: [이름, 그대로인 변수들, 번호가 섞인 변수들]
func _object_row(o: Object) -> Array:
	var kind: String = _names.get(o.get_script(), "")
	if kind == "":
		var script: Script = o.get_script()
		problem = "저장할 줄 모르는 것: %s" % (script.resource_path if script != null else o.get_class())
		return []
	var plain := {}
	var linked := {}
	for f: String in _fields_of(kind, o):
		var v: Variant = o.get(f)
		if _has_link(v):
			linked[f] = _encode(v)
		else:
			plain[f] = v
	return [kind, plain, linked]


## 종류가 정해진 배열 한 줄: [이름, 기본 종류, 클래스 이름, 내용, 번호가 섞였는지]
func _list_row(a: Array) -> Array:
	var script: Variant = a.get_typed_script()
	var mixed := false
	for v: Variant in a:
		if _has_link(v):
			mixed = true
			break
	var items: Array = []
	if mixed:
		for v: Variant in a:
			items.append(_encode(v))
	else:
		items.assign(a)
	return [LIST, a.get_typed_builtin(), _names.get(script, "") if script != null else "", items, mixed]


## 담을 변수 이름들 (클래스마다 한 번만 찾음)
func _fields_of(kind: String, o: Object) -> Array:
	if not _fields.has(kind):
		var out: Array = []
		for p in o.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in SKIP.get(kind, []):
				out.append(p.name)
		_fields[kind] = out
	return _fields[kind]


## 객체나 종류가 정해진 배열이 안에 있는지 (없으면 통째로 담아 빠름)
func _has_link(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT:
			return v != null
		TYPE_ARRAY:
			if v.is_typed():
				return true
			for x: Variant in v:
				if typeof(x) >= TYPE_OBJECT and _has_link(x):  # 숫자·글자는 건너뜀
					return true
		TYPE_DICTIONARY:
			for k: Variant in v:
				if _has_link(k) or _has_link(v[k]):
					return true
	return false


func _encode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			return null if v == null else _mark(v)
		TYPE_ARRAY:
			if v.is_typed():
				_queue.append(v)
				return Vector4i(_queue.size() - 1, 0, 0, 0)
			var list: Array = []
			for x: Variant in v:
				list.append(_encode(x))
			return list
		TYPE_DICTIONARY:
			var out := {}
			for k: Variant in v:
				out[_encode(k)] = _encode(v[k])
			return out
	return v


## 객체에 번호를 붙임 (이미 붙었으면 그 번호)
func _mark(o: Object) -> Vector4i:
	if not _numbers.has(o):
		_numbers[o] = _queue.size()
		_queue.append(o)
	return Vector4i(_numbers[o], 0, 0, 0)


# ─────────────────────────────────────────────
# 바이트 → 세계
# ─────────────────────────────────────────────

## 바이트에서 세계를 되살림. 읽을 수 없으면 null (까닭은 problem)
func unpack(bytes: PackedByteArray) -> World:
	var data: Variant = bytes_to_var(bytes)
	if not data is Dictionary or not data.has("table"):
		problem = "저장 파일이 깨졌습니다."
		return null
	var table: Array = data.table
	for row: Array in table:  # 먼저 빈 것을 모두 만들고
		if row[0] == LIST:
			var script: Variant = types[row[2]] if row[2] != "" else null
			_made.append(Array([], row[1], &"RefCounted" if script != null else &"", script))
		elif types.has(row[0]):
			_made.append(types[row[0]].new())
		else:
			problem = "이 게임보다 새로운 판에서 저장한 파일입니다."
			return null
	for i in table.size():  # 그다음 내용을 채움 (서로 가리켜도 괜찮게)
		_fill(_made[i], table[i])
	for o: Variant in _made:
		if o is SiegeMap:
			o.rebuild_paths()
	var world: World = _made[0]
	world.rng.seed = data.seed
	world.rng.state = data.state
	return world


func _fill(it: Variant, row: Array) -> void:
	if row[0] == LIST:
		if row[4]:
			for v: Variant in row[3]:
				it.append(_decode(v))
		else:
			it.assign(row[3])
		return
	for f: String in row[1]:
		it.set(f, row[1][f])  # 없어진 변수면 아무 일 없음
	for f: String in row[2]:
		it.set(f, _decode(row[2][f]))


func _decode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR4I:
			return _made[v.x]
		TYPE_ARRAY:
			var list: Array = []
			for x: Variant in v:
				list.append(_decode(x))
			return list
		TYPE_DICTIONARY:
			var out := {}
			for k: Variant in v:
				out[_decode(k)] = _decode(v[k])
			return out
	return v
