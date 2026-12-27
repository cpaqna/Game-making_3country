extends SceneTree
## 화면 오가기 점검: 전국 지도 ↔ 입체 성 화면 (MapStage, 2026-12-27). 진짜 첫 화면(main.tscn)을 띄우고
## 마우스 휠·두 번 클릭·Esc 를 흉내 냅니다. 약 40초. 실패 시 종료코드 1
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/view_check.gd
##       (그림 묶음을 실제로 그려야 하므로 --headless 로는 안 됨. 환경 변수 SHOT_DIR 을 주면 화면을 그 폴더에 저장)

var failures := 0
var board: Control
var stage: MapStage
var iso: IsoCityView
var view: WorldView
var world: World


func _init() -> void:
	root.size = Vector2i(1600, 900)
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	while board == null or board.world == null:
		await process_frame
		for n in root.find_children("*", "", true, false):
			if "side_panel" in n and "stage" in n:
				board = n
	stage = board.stage
	iso = stage.iso_view
	view = stage.world_view
	world = board.world
	board.game.time.request_pause("점검")
	await _frames(20)
	await _check_wheel()
	await _check_double_click()
	await _check_flat()
	await _check_build()
	await _check_siege()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 성 위에서 휠 확대 → 입체, 끝까지 축소 → 그 성이 가운데인 전국 지도
func _check_wheel() -> void:
	var c := world.cities[Realms.cities_of(world, world.player_realm)[0]]
	_expect("처음은 전국 지도", view.is_visible_in_tree() and not iso.visible, "")
	await _snap("1-country")
	view.look_at_city(c.id, 0.5)
	await _frames(2)
	var steps := 0
	while not iso.visible and steps < 30:
		await _wheel(view, view.size / 2.0, MOUSE_BUTTON_WHEEL_UP)
		steps += 1
	_expect("성 위에서 휠로 확대하면 입체로", iso.visible and iso._city_id == c.id and not view.is_visible_in_tree(), "%d번 굴림" % steps)
	_expect("옆 패널도 그 도시, 그대로 보임", board.selected_city == c.id and board.side_panel.is_visible_in_tree(), "")
	_expect("입체 화면이 옆 패널을 가리지 않음", not iso.get_global_rect().intersects(board.side_panel.get_global_rect()), "")
	await _frames(20)
	await _snap("2-iso-city")
	steps = 0
	while iso.visible and steps < 40:
		await _wheel(iso, iso.size / 2.0, MOUSE_BUTTON_WHEEL_DOWN)
		steps += 1
	_expect("끝까지 축소하면 전국 지도로", not iso.visible and view.is_visible_in_tree(), "%d번 굴림" % steps)
	_expect("그 성이 화면 가운데", view.to_screen(c.world_pos).distance_to(view.size / 2.0) < 2.0, "")
	_expect("한 번에 다시 들어가지 않을 만큼 물러남", view.tile_px() * GameConfig.WORLD_ZOOM_STEP < GameConfig.ISO_ENTER_TILE_PX, "")
	await _snap("3-back")


## 두 번 클릭하면 날아가서 입체로, 옆 패널 링크는 입체에서 바로 다른 성으로, Esc 로 나감
func _check_double_click() -> void:
	var c := world.cities[1]
	view.look_at_city(c.id, 0.3)
	await _frames(2)
	await _click(view, view.to_screen(c.world_pos), true)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	_expect("두 번 클릭하면 입체로", iso.visible and iso._city_id == c.id, "")
	board.side_panel.city_link_clicked.emit(5)
	await _frames(3)
	_expect("입체에서 도시 이름을 누르면 그 성으로 바뀜", iso.visible and iso._city_id == 5 and board.selected_city == 5, "")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await _frames(2)
	_expect("Esc 로 전국 지도로", not iso.visible, "")
	# 날아가는 도중에 휠을 굴리면 멈추고, 뒤늦게 입체로 끌려가지 않음
	stage.go_to_city(3)
	await _frames(3)
	await _wheel(view, Vector2(5, 5), MOUSE_BUTTON_WHEEL_DOWN)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	_expect("날아가다 휠을 굴리면 멈춤", not iso.visible, "")


## [평면 보기]: 위에서 본 격자 지도, 건설 도구 줄이 보이고 확대해도 입체로 안 넘어감. 멀리 물러나면 풀림
func _check_flat() -> void:
	stage.enter_city(2)
	await _frames(3)
	iso.flat_requested.emit(2)
	await _frames(3)
	_expect("평면 보기로 바뀜", not iso.visible and view.is_detailed() and stage.palette.visible, "")
	await _wheel(view, view.size / 2.0, MOUSE_BUTTON_WHEEL_UP)
	_expect("평면에서는 확대해도 그대로", not iso.visible, "")
	for i in 20:
		await _wheel(view, view.size / 2.0, MOUSE_BUTTON_WHEEL_DOWN)
	_expect("멀리 물러나면 평면 보기가 풀림", not stage.flat_mode and not stage.palette.visible, "")


## 입체에서 건설 도구를 들고 나가면 도구를 내려놓음 (시간이 멈춘 채 남지 않게)
func _check_build() -> void:
	stage.enter_city(2)
	await _frames(3)
	iso.palette.select_tool(BuildPalette.DEMOLISH_TOOL)
	stage.show_country()
	_expect("나가면 건설 도구를 내려놓음", iso.palette.tool == BuildPalette.NO_TOOL and not board.game.time.has_pause_reason(BuildPalette.PAUSE_REASON), "")


## 내 공성전: 전장으로 가면 입체가 열리고 전쟁 탭에 그 전투와 명령 버튼이 나옴
func _check_siege() -> void:
	# 병사가 가장 많은 성의 세력을 내 세력으로 바꿔 봄 (병사가 넉넉해야 싸움이 오래 감)
	var from := world.cities[0]
	for c in world.cities:
		if c.realm >= 0 and c.census.soldiers > from.census.soldiers:
			from = c
	world.player_realm = from.realm
	var target: CityData = null
	for id: int in from.neighbors:
		if world.cities[id].realm != world.player_realm:
			target = world.cities[id]
	if target == null:
		target = world.cities[0] if world.cities[0].realm != world.player_realm else world.cities[1]
	var men := mini(int(from.census.soldiers), 1000)
	var army := Expedition.dispatch(world, from.id, men, target.id)
	if army == null:
		_expect("공성전 시험 군대", false, Expedition.problem(world, from.id, men, target.id))
		return
	WarSystem.start_siege(world, army, target.id)
	stage.go_to_point(target.world_pos)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	var wb := iso.my_siege()
	_expect("공성전 자리로 가면 입체로", iso.visible and iso._city_id == target.id and wb != null, "")
	_expect("전쟁 탭에 그 전투가 골라짐", wb != null and board.side_panel.war_panel.selected == wb, "")
	for i in 60:
		if wb != null and not wb.battle.finished:
			wb.battle.step()
	board.side_panel.refresh_war()
	await _frames(20)
	_expect("병사가 입체 화면에 보임", iso.my_siege() == wb and iso._battle_label.visible and not iso._battle_layer._troops.is_empty(), iso._battle_label.text)
	await _snap("4-siege")
	iso.focus_center(0.5)
	await _snap("5-siege-near")


# ─────────────────────────────────────────────
# 도구
# ─────────────────────────────────────────────

func _wheel(on: Control, pos: Vector2, button: MouseButton) -> void:
	await _press(on, pos, button, false)


func _click(on: Control, pos: Vector2, twice: bool) -> void:
	await _press(on, pos, MOUSE_BUTTON_LEFT, twice)


func _press(on: Control, pos: Vector2, button: MouseButton, twice: bool) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.double_click = twice and down
		e.position = on.get_global_transform_with_canvas() * pos
		e.global_position = e.position
		root.push_input(e)
	await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _snap(shot: String) -> void:
	var dir := OS.get_environment("SHOT_DIR")
	await _frames(4)
	if dir != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [dir, shot])


func _expect(what: String, ok: bool, detail: String) -> void:
	print("[%s] %s%s" % ["통과" if ok else "실패", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		failures += 1
