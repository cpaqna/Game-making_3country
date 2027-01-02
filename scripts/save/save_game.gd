class_name SaveGame
extends RefCounted
## 이 파일이 하는 일: 저장 파일을 쓰고, 읽고, 목록을 보여 줍니다. (사용자 요청 2027-01-02)
##
## [자리] 직접 고르는 자리 SAVE_SLOTS 개("1"~)와 저절로 쓰는 자리 SAVE_AUTO_SLOTS 개("auto1"~, 가장 오래된 것부터 덮어씀)
## [어디에] user://saves/ (윈도우: %APPDATA%/Godot/app_userdata/<게임 이름>/saves). 게임 폴더 밖이라 게임을 업데이트해도 남음
## [파일 모양] 표시 글자 → 판 번호 → 머리글(날짜·세력 등, 목록은 이것만 읽어 빠름) → 압축한 세계 (SaveCodec)
## 다 쓴 뒤에 이름을 바꿔 끼우므로, 쓰다가 꺼져도 먼저 있던 저장은 그대로입니다.
##
## 세계를 바이트로 바꾸는 일(1~2초)만 게임을 멈추고 하고, 압축해 쓰는 일은 뒤에서(다른 스레드) 합니다.

const MAGIC := 0x56533354
## 파일 모양이 바뀌어 옛 파일을 못 읽게 되면 1 올림. (변수가 늘거나 준 것만으로는 올리지 않음, SaveCodec)
const FORMAT := 1
const EXT := ".sav"

## 저장하는 곳 (점검 도구는 다른 폴더를 씀)
static var folder := "user://saves"
## 마지막으로 읽기나 쓰기에 실패한 까닭
static var problem := ""
static var _task := -1
static var _result := ""


static func manual_slots() -> Array[String]:
	var out: Array[String] = []
	for i in GameConfig.SAVE_SLOTS:
		out.append(str(i + 1))
	return out


static func auto_slots() -> Array[String]:
	var out: Array[String] = []
	for i in GameConfig.SAVE_AUTO_SLOTS:
		out.append("auto%d" % (i + 1))
	return out


static func path_of(slot: String) -> String:
	return folder.path_join(slot + EXT)


## 그 자리에 저장. 성공하면 true (실제로 다 쓰였는지는 finish 로 확인)
## wait = false 면 압축과 쓰기를 뒤에서 하고 바로 돌아옴
static func write(world: World, slot: String, world_seed: int, wait := true) -> bool:
	finish()  # 앞의 저장이 아직 쓰는 중이면 기다림
	problem = ""
	var codec := SaveCodec.new()
	var bytes := codec.pack(world)
	if codec.problem != "":
		problem = codec.problem
		return false
	_task = WorkerThreadPool.add_task(_store.bind(slot, header(world, world_seed), bytes))
	return finish() if wait else true


## 뒤에서 쓰던 저장이 끝나기를 기다림. 잘 쓰였으면 true
static func finish() -> bool:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		problem = _result
	return problem == ""


## 뒤에서 아직 쓰는 중인지
static func busy() -> bool:
	return _task >= 0 and not WorkerThreadPool.is_task_completed(_task)


## 목록에 보여 줄 머리글
static func header(world: World, world_seed: int) -> Dictionary:
	var me := world.player_realm
	var mine: Variant = Realms.cities_of(world, me) if me >= 0 else []
	var soldiers := 0
	for c in mine:
		soldiers += int(world.cities[c].census.get("soldiers", 0))
	return {
		"date": world.date_text(), "saved_at": Time.get_unix_time_from_system(), "seed": world_seed,
		"realm": world.realms[me].name if me >= 0 else "", "mark": world.realms[me].mark if me >= 0 else "",
		"cities": mine.size(), "soldiers": soldiers, "people": world.store.alive_count,
	}


## (다른 스레드) 압축해서 임시 파일에 쓰고, 다 쓰였으면 제 이름으로 바꿈
static func _store(slot: String, head: Dictionary, bytes: PackedByteArray) -> void:
	_result = ""
	DirAccess.make_dir_recursive_absolute(folder)
	var temp := path_of(slot) + ".tmp"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		_result = "저장 폴더에 쓸 수 없습니다. (%s)" % error_string(FileAccess.get_open_error())
		return
	var packed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
	f.store_32(MAGIC)
	f.store_32(FORMAT)
	f.store_var(head)
	f.store_64(bytes.size())
	f.store_64(packed.size())
	f.store_buffer(packed)
	f.flush()
	var bad := f.get_error() != OK
	f.close()
	if bad or not _whole(temp, packed.size()):
		DirAccess.remove_absolute(temp)
		_result = "저장하지 못했습니다. 디스크 공간을 확인해 주세요."
		return
	if DirAccess.rename_absolute(temp, path_of(slot)) != OK:
		_result = "저장 파일을 바꿔 쓰지 못했습니다."


## 내용까지 다 쓰인 파일인지
static func _whole(path: String, size: int) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	return f != null and f.get_length() > size


## 그 자리의 머리글만 읽음. 비어 있으면 {} (못 읽는 파일이면 {"broken": 까닭})
static func peek(slot: String) -> Dictionary:
	if not FileAccess.file_exists(path_of(slot)):
		return {}
	var f := _open(slot)
	if f == null:
		return {"broken": problem}
	var head: Variant = f.get_var()
	return head if head is Dictionary else {"broken": "저장 파일이 깨졌습니다."}


static func _open(slot: String) -> FileAccess:
	var f := FileAccess.open(path_of(slot), FileAccess.READ)
	if f == null or f.get_length() < 16 or f.get_32() != MAGIC:
		problem = "저장 파일이 깨졌습니다."
		return null
	if f.get_32() != FORMAT:
		problem = "다른 판의 게임에서 저장해 읽을 수 없습니다."
		return null
	return f


## 저장한 세계를 되살림. 못 읽으면 null (까닭은 problem)
static func read(slot: String) -> World:
	finish()
	problem = ""
	var f := _open(slot)
	if f == null:
		return null
	f.get_var()
	var size: int = f.get_64()
	var packed_size: int = f.get_64()
	problem = "저장 파일이 깨졌습니다."
	if size <= 0 or packed_size <= 0 or packed_size != f.get_length() - f.get_position():
		return null
	var bytes := f.get_buffer(packed_size).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != size:
		return null
	var codec := SaveCodec.new()
	var world := codec.unpack(bytes)
	problem = codec.problem
	return world


static func erase(slot: String) -> void:
	finish()
	if FileAccess.file_exists(path_of(slot)):
		DirAccess.remove_absolute(path_of(slot))


## 다음 자동 저장이 쓸 자리: 빈자리, 없으면 가장 오래된 것
static func next_auto() -> String:
	var best := ""
	var oldest := INF
	for slot in auto_slots():
		var at: float = peek(slot).get("saved_at", -1.0)
		if at < oldest:
			oldest = at
			best = slot
	return best


## 가장 나중에 저장한 자리 (없으면 "")
static func latest() -> String:
	var best := ""
	var newest := -1.0
	for slot in manual_slots() + auto_slots():
		var at: float = peek(slot).get("saved_at", -1.0)
		if at > newest:
			newest = at
			best = slot
	return best
