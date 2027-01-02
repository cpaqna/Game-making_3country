extends SceneTree
## 이 파일이 하는 일: 저장·불러오기 화면 점검 (2027-01-02). 진짜 첫 화면을 두 번 띄움(껐다 켜기). 실패 시 종료코드 1
##   1) 저장한 것이 없으면 바로 새 천하 → 세력을 바꿔 창에서 저장 → 시간이 흐른 뒤 되돌려 불러오기 → 자동 저장 → 창을 닫을 때 저장
##   2) 다시 켜면 시작 화면 → [이어하기]
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/save_view_check.gd  (약 1분, SHOT_DIR 가능)

var failures := 0
var board: Control


func _init() -> void:
	root.size = Vector2i(1600, 900)
	SaveGame.folder = "user://saves_view_check"
	_run.call_deferred()


func _run() -> void:
	_clean()
	await _start(true)
	var desk: SaveDesk = board.desk
	var game: GameLoop = board.game
	_expect("저장한 것이 없으면 바로 새 천하", desk.cover == null and game.world != null)
	game.time.request_pause("점검")
	var other := 0
	while other == game.world.player_realm or Realms.cities_of(game.world, other).is_empty():
		other += 1
	Realms.set_player_realm(game.world, other)
	board._on_player_realm_changed()
	game.simulation.step_days(3)
	board._refresh_all()
	await _shot("rail")
	var saved_date := game.world.date_text()
	desk.window.open_window()
	desk.window._save.pressed.emit()
	_expect("빈자리에는 한 번에 저장", SaveGame.peek("1").get("date", "") == saved_date, desk.window._note.text)
	await _shot("saved")
	game.simulation.step_days(4)
	desk.window._save.pressed.emit()
	_expect("덮어쓸 때는 되물음", SaveGame.peek("1").date == saved_date and desk.window._armed == desk.window._save)
	await _shot("ask")
	desk.window._load.pressed.emit()
	_expect("불러오기도 되물음", game.world.date_text() != saved_date)
	desk.window._load.pressed.emit()
	await _settle(desk)
	_expect("불러오면 저장한 날로", game.world.date_text() == saved_date and board.world == game.world, game.world.date_text())
	_expect("내 세력도 그대로", game.world.player_realm == other and board.side_panel.player_pick.get_selected_id() == other)
	_expect("멈춘 채로 시작, 창은 닫힘", game.time.is_manually_paused() and not desk.window.visible)
	await _shot("loaded")
	# 자동 저장: 실제 시간이 차면 날이 바뀔 때
	desk._played = GameConfig.AUTOSAVE_SECONDS + 1.0
	game.simulation.step_day()
	game.days_advanced.emit()
	SaveGame.finish()
	_expect("자동 저장", SaveGame.peek("auto1").get("date", "") == game.world.date_text())
	desk._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_expect("흐른 것이 없으면 끌 때 또 저장하지 않음", SaveGame.peek("auto2").is_empty())
	game.simulation.step_day()
	desk._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var last := game.world.date_text()
	_expect("끌 때 저장", SaveGame.peek("auto2").get("date", "") == last)
	# 깨진 파일
	var f := FileAccess.open(SaveGame.path_of("3"), FileAccess.WRITE)
	f.store_string("깨진 파일")
	f.close()
	desk.load_from("3")
	await _settle(desk)
	_expect("못 읽으면 하던 천하 그대로", game.world.date_text() == last and desk.window.visible, desk.window._note.text)
	desk.window.close_window()
	board.queue_free()
	await _frames(3)

	await _start(false)
	desk = board.desk
	_expect("다시 켜면 시작 화면", desk.cover != null and board.game.world == null)
	await _shot("start")
	for code in [KEY_ESCAPE, KEY_SPACE, KEY_2]:  # 세계가 아직 없을 때 눌러도 괜찮은지
		var k := InputEventKey.new()
		k.keycode = code
		k.pressed = true
		root.push_input(k)
	desk.cover.list_requested.emit()
	await _shot("start_list")
	_expect("시작 화면의 창은 불러오기만", desk.window.visible and not desk.window._save.visible)
	desk.window.close_window()
	desk.cover.continue_requested.emit(SaveGame.latest())
	await _settle(desk)
	_expect("이어하기", board.game.world != null and board.game.world.date_text() == last and desk.cover == null)
	board.game.time.release_pause(TimeManager.MANUAL_REASON)
	board.game.time.set_speed(16)
	for i in 120:
		await process_frame
	_expect("이어서 시간이 흐름", board.game.world.date_text() != last, board.game.world.date_text())
	await _shot("continued")
	_clean()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _start(wait_world: bool) -> void:
	board = load("res://scenes/main.tscn").instantiate()
	root.add_child(board)
	while wait_world and board.world == null:
		await process_frame
	await _frames(5)


func _settle(desk: SaveDesk) -> void:
	while desk._busy:
		await process_frame
	await _frames(5)


func _clean() -> void:
	for slot in SaveGame.manual_slots() + SaveGame.auto_slots():
		SaveGame.erase(slot)
	DirAccess.remove_absolute(SaveGame.folder)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(title: String) -> void:
	await _frames(4)
	var dir := OS.get_environment("SHOT_DIR")
	if dir != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join(title + ".png"))


func _expect(title: String, ok: bool, detail := "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		failures += 1
