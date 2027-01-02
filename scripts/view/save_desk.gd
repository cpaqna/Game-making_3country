class_name SaveDesk
extends Node
## 이 파일이 하는 일: 저장과 불러오기를 화면과 잇습니다. (사용자 요청 2027-01-02)
##
##   - [저장] 단추 창(SaveWindow)과 시작 화면(StartCover)
##   - 자동 저장: 시간이 흐른 실제 시간 AUTOSAVE_SECONDS 마다, 그리고 창을 닫아 게임을 끌 때
##   - 불러오는 동안 화면 덮기, 불러온 뒤에는 멈춘 채로 시작 (스페이스바로 이어 감)
## 파일을 다루는 일은 SaveGame, 세계를 바꿔 끼우는 일은 GameLoop.resume_world 가 합니다.

## 저장된 천하를 불러왔을 때 (그 천하의 번호)
signal resumed(world_seed: int)
## 시작 화면에서 [새 천하]를 골랐을 때
signal new_requested

var window: SaveWindow
var cover: StartCover
var _game: GameLoop
var _screen: Control
var _toast: ReportToast
## 지금 천하의 번호 (저장 머리글에 적음)
var _seed := 0
## 지난 자동 저장 뒤 시간이 흐른 실제 시간(초)
var _played := 0.0
## 마지막으로 저장하거나 불러온 게임 속 시각, 그 뒤로 누른 것이 있는지 (둘 다 그대로면 끌 때 저장하지 않음)
var _kept_at := 0.0
var _touched := false
## 뒤에서 쓰는 자동 저장의 결과를 아직 안 봤는지
var _writing := false
var _busy := false


func setup(game: GameLoop, screen: Control, toast: ReportToast) -> void:
	_game = game
	_screen = screen
	_toast = toast
	window = SaveWindow.new()
	screen.add_child(window)
	window.build(game.time)
	window.save_requested.connect(save_to)
	window.load_requested.connect(load_from)
	game.days_advanced.connect(_on_days_advanced)


## 새 천하를 만든 뒤 (Dashboard 가 부름)
func begin(world_seed: int) -> void:
	_seed = world_seed
	_played = 0.0
	_keep()
	window.can_save = true


## 지금 상태가 파일에 있음
func _keep() -> void:
	_kept_at = _game.world.now()
	_touched = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey:
		_touched = true  # 멈춘 채로 명령만 내리고 꺼도 잃지 않게


## 저장한 천하가 있으면 시작 화면을 띄우고 true
func offer_start() -> bool:
	if SaveGame.latest() == "":
		return false
	cover = StartCover.new()
	cover.build()
	_screen.add_child(cover)
	_screen.move_child(window, -1)  # [불러오기] 창이 시작 화면 위에
	cover.continue_requested.connect(load_from)
	cover.list_requested.connect(window.open_window)
	cover.new_requested.connect(func() -> void:
		_drop_cover()
		new_requested.emit())
	return true


func _drop_cover() -> void:
	if cover != null:
		cover.queue_free()
		cover = null


func save_to(slot: String) -> void:
	var ok := SaveGame.write(_game.world, slot, _seed)
	if ok:
		_keep()
		_played = 0.0
	window.refresh()
	window.say("저장했습니다." if ok else SaveGame.problem, not ok)


func load_from(slot: String) -> void:
	if _busy:
		return
	_busy = true
	var loading := await LoadingCover.show_over(_screen, _game, "저장한 천하를 불러오는 중입니다…")
	var head := SaveGame.peek(slot)
	var world := SaveGame.read(slot)
	_busy = false
	if world == null:  # 못 읽으면 하던 천하(또는 시작 화면)로 돌아감
		loading.finish()
		if not window.visible:
			window.open_window()
		window.say(SaveGame.problem, true)
		return
	window.close_window()
	_drop_cover()
	_game.time.request_pause(TimeManager.MANUAL_REASON)
	_game.resume_world(world)
	begin(int(head.seed))
	loading.finish()
	resumed.emit(_seed)


func _process(delta: float) -> void:
	if _game.world != null and not _game.time.is_paused():
		_played += delta
	if _writing and not SaveGame.busy():
		_writing = false
		if not SaveGame.finish():
			_toast.note("자동 저장을 하지 못했습니다. " + SaveGame.problem)


func _on_days_advanced() -> void:
	if _played >= GameConfig.AUTOSAVE_SECONDS:
		auto_save(false)


## 자동 저장 (wait = 다 쓸 때까지 기다림)
func auto_save(wait: bool) -> void:
	_played = 0.0
	SaveGame.finish()  # 앞의 자동 저장이 끝나야 오래된 자리를 제대로 고름
	if SaveGame.write(_game.world, SaveGame.next_auto(), _seed, wait):
		_keep()
		_writing = not wait
	else:
		_toast.note("자동 저장을 하지 못했습니다. " + SaveGame.problem)


## 창을 닫아 게임을 끌 때
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or _game == null:
		return
	if _game.world != null and cover == null and (_touched or not is_equal_approx(_game.world.now(), _kept_at)):
		auto_save(true)
	SaveGame.finish()
