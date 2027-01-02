extends SceneTree
## 화면 오가기 점검: 전국 지도 ↔ 입체 성 화면·입체 들판 전투 (MapStage, 2026-12-27, 2026-12-28). 진짜 첫 화면(main.tscn)을 띄우고
## 마우스 휠·두 번 클릭·Esc 를 흉내 냅니다. 약 50초. 실패 시 종료코드 1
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
	await _check_sheet()
	await _check_double_click()
	await _check_flat()
	await _check_build()
	await _check_siege()
	await _check_stock()
	await preload("res://tools/view_transport_check.gd").run(self)
	await _check_field()
	await _check_supply()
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


## 정보창(InfoSheet): 묶음 제목을 누르면 접히고, 세력 탭의 성 줄을 누르면 그 성으로 (2026-12-29)
func _check_sheet() -> void:
	var panel: SidePanel = board.side_panel
	var sheet := panel.city_sheet
	var tall := sheet.custom_minimum_size.y
	var fold: Dictionary = sheet._hits.filter(func(h: Dictionary) -> bool: return h.link.begins_with(InfoSheet.FOLD))[0]
	await _click(sheet, fold.rect.get_center(), false)
	_expect("묶음 제목을 누르면 접힘", sheet.custom_minimum_size.y < tall, "%d → %d" % [tall, sheet.custom_minimum_size.y])
	await _click(sheet, fold.rect.get_center(), false)
	_expect("다시 누르면 펼쳐짐", sheet.custom_minimum_size.y == tall, "")
	panel.tabs.current_tab = SidePanel.Tab.REALM
	await _frames(3)
	var rows := panel.realm_sheet._hits.filter(func(h: Dictionary) -> bool: return h.link.is_valid_int() and int(h.link) != board.selected_city)
	await _click(panel.realm_sheet, rows[0].rect.get_center(), false)
	_expect("성 줄을 누르면 그 성으로", board.selected_city == int(rows[0].link), "")
	panel.tabs.current_tab = SidePanel.Tab.CITY
	stage.show_country()
	await _frames(3)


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


## 출정 창 군량 칸과 추가 수레대 창 (2027-01-02)
func _check_supply() -> void:
	stage.show_country()
	board._on_player_realm_changed()
	board._on_expedition_pressed()
	var p: ExpeditionPanel = board.expedition_panel
	# 10명 단위 (사용자 요청 2027-01-02): 병사 90·기병(말이 있는 만큼) 20·궁병 30
	p.count_box.value = 90
	p.cavalry_box.value = 20
	p.archer_box.value = 30
	_expect("병사·기병·궁병을 10명 단위로 고름", [p.count_box.value, p.cavalry_box.value, p.archer_box.value] == [90.0, minf(20, p.cavalry_box.max_value), 30.0] and p.cavalry_box.value > 0 and p.count_box.step == 10,
			"%s명 · 기병 %s · 궁병 %s" % [p.count_box.value, p.cavalry_box.value, p.archer_box.value])
	p.provision._days.value = 6
	_expect("군량을 고치면 [알맞게]가 꺼짐", not p.provision.is_auto() and p.provision.days() <= 6, "%d일분" % p.provision.days())
	await _snap("8-expedition")
	await preload("res://tools/view_target_check.gd").run(self, p)
	await preload("res://tools/view_officer_check.gd").run(self, p)
	p._on_go()
	var army: Army = world.war.armies[-1]
	preload("res://tools/view_officer_check.gd").after(self, p, army)
	_expect("정한 만큼 싣고 떠남", not army.is_convoy() and absf(army.food_days() - p.provision.days()) < 0.6, "%.1f일분" % army.food_days())
	army.food = army.daily_food() * 3
	board.side_panel.war_panel.supply_requested.emit(army)
	await _frames(3)
	var w: SupplyWindow = board.supply_window
	_expect("추가 수레대 창이 열리고 보낼 성이 나옴", w.visible and not w._options.is_empty(), "%d곳" % w._options.size())
	w._on_go()
	_expect("[수레대 보내기]로 수송대가 떠남", SupplyRequest.incoming(world, army).size() == 1, "")
	await _snap("9-supply")
	w.close_window()


## 들판 전투: 확대·전투 이름으로 들어가기, 병사 수, 명령, 지형 높이, 평면 보기, 시야, 끝난 뒤
func _check_field() -> void:
	stage.show_country()
	var wb := _start_field()
	if wb == null:
		_expect("들판 전투 시험 군대", false, "")
		return
	var field := stage.field_view
	view.look_at_point(wb.world_pos)
	await _frames(2)
	var steps := 0
	while not field.visible and not iso.visible and steps < 30:
		await _wheel(view, view.size / 2.0, MOUSE_BUTTON_WHEEL_UP)
		steps += 1
	await _frames(5)
	_expect("들판 전투 자리에서 확대하면 입체 들판으로", field.visible and field.shown == wb and not view.is_visible_in_tree(), "%d번 굴림" % steps)
	_expect("전쟁 탭에 그 전투와 명령 버튼", board.side_panel.war_panel.selected == wb and board.side_panel.war_panel.order_buttons.get_child_count() > 0, "")
	await _snap("6-field-start")
	while not wb.battle.finished and wb.battle.killed[0] + wb.battle.killed[1] < 60:
		wb.battle.step()
	board.side_panel.refresh_war()
	await _frames(20)
	var on_field := 0
	for u in wb.battle.units:
		on_field += 1 if u.is_on_field() and u.alive_count > 0 else 0
	_expect("전장의 십마다 병사 무리 하나", field._layer._troops.size() == on_field and on_field > 0, "%d무리" % on_field)
	await _snap("7-field-fight")
	field.focus_field(_fight_center(wb), 1.3)
	await _snap("8-field-near")
	# 땅 좌표 ↔ 그림 좌표: 높낮이가 있어도 마우스 아래 칸을 맞게 찾음
	var worst := 0.0
	var steep := 0.0
	var fm := wb.battle.field_map
	for y in range(1, fm.height, 3):
		for x in range(1, fm.width, 3):
			var p := Vector2(x + 0.5, y + 0.5)
			if fm.is_cliff(p):
				continue
			worst = maxf(worst, field._terrain.field_at(field._terrain.ground_pos(p)).distance_to(p))
			for d: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:  # 화면 앞쪽(front)으로 갈수록 오르는 비탈
				steep = maxf(steep, (fm.height_at(Vector2(x, y) + d) - fm.height_at(Vector2(x, y))) * fm.front)
	_expect("마우스 아래 전장 칸을 맞게 찾음", worst < 0.3, "가장 크게 %.2f칸 어긋남" % worst)
	_expect("비탈이 뒤쪽 땅을 가릴 만큼 가파르지 않음", steep <= GameConfig.FIELD_BACK_SLOPE_MAX + 0.1, "%.1f" % steep)
	field.flat_requested.emit(wb)
	await _frames(3)
	_expect("평면 보기로 바뀜", not field.visible and view.is_detailed() and view.field_battle_at(wb.world_pos) == wb, "")
	board.side_panel.war_panel.fly_requested.emit(wb.world_pos)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	_expect("전투 이름을 누르면 다시 입체로", field.visible and field.shown == wb, "")
	stage.go_to_city(3)
	await _frames(3)
	_expect("들판에서 도시 이름을 누르면 그 성으로", iso.visible and not field.visible, "")
	stage.go_to_point(wb.world_pos)
	await _frames(3)
	_expect("성에서 전투 이름을 누르면 바로 들판으로", field.visible and not iso.visible, "")
	# 끝난 전투는 결과를 보여 주고 그대로 남음
	wb.battle.run_to_end()
	await _frames(5)
	_expect("끝나면 결과를 보여 줌", field.visible and field._battle_label.text.contains("전투 끝"), field._battle_label.text)
	await _snap("9-field-end")
	await _wheel(field, field.size / 2.0, MOUSE_BUTTON_WHEEL_DOWN)
	steps = 0
	while field.visible and steps < 40:
		await _wheel(field, field.size / 2.0, MOUSE_BUTTON_WHEEL_DOWN)
		steps += 1
	_expect("끝까지 축소하면 전국 지도로", not field.visible and view.is_visible_in_tree(), "")
	# 남의 전투가 내 시야 밖이면 입체로 못 들어감
	var other := WarBattle.new()
	other.armies = wb.armies
	other.battle = wb.battle
	other.world_pos = Vector2(1, 1)
	var me := world.player_realm
	for r in world.realms.size():
		if r != wb.armies[0].realm and r != wb.armies[1].realm:
			world.player_realm = r
	_expect("시야 밖 남의 전투는 안 보임", not IsoFieldView.can_show(world, other), "")
	world.player_realm = me


## 내 군대와 이웃 세력 군대를 들판에서 맞붙임 (내 병사가 넉넉한 성은 공성전 점검에서 골라 둔 세력)
func _start_field() -> WarBattle:
	var mine: CityData = null
	var foe: CityData = null
	for c in world.cities:
		if c.realm == world.player_realm and (mine == null or c.census.soldiers > mine.census.soldiers):
			mine = c
		elif c.realm >= 0 and c.realm != world.player_realm and (foe == null or c.census.soldiers > foe.census.soldiers):
			foe = c
	if mine == null or foe == null:
		return null
	var armies: Array[Army] = []
	for c: CityData in [mine, foe]:
		var men := mini(int(Commandery.soldiers(world, c.id)), 800)
		var target: int = c.neighbors[0]
		for id: int in c.neighbors:
			if world.cities[id].realm != c.realm:
				target = id
		var a := Expedition.dispatch(world, c.id, men, target)
		if a == null:
			print("   ", Expedition.problem(world, c.id, men, target))
			return null
		armies.append(a)
	WarSystem.start_field(world, armies[0], armies[1])
	return world.war.battles.back()


## 맞붙어 싸우는 부대들의 가운데
func _fight_center(wb: WarBattle) -> Vector2:
	var total := Vector2.ZERO
	var n := 0
	for u in wb.battle.units:
		if u.state == BattleUnit.State.ENGAGED:
			total += u.pos
			n += 1
	return total / maxi(n, 1)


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


## 비축 창 (2027-01-01): 막대를 움직이면 정책과 나라 식량 셈이 바뀌고, 성 하나를 따로 정하고 되돌림
func _check_stock() -> void:
	var w: StockWindow = board.stock_window
	var realm := world.realms[world.player_realm]
	w.open_window()
	await _frames(3)
	await _snap("stock-1")
	var before := w._facts.text
	w._slider.value = 700.0
	await _frames(3)
	_expect("막대로 국경 현성 일수를 바꿈", realm.stock_days["border"] == 700.0 and w._facts.text != before, w._verdict.text)
	w._city_pick.select(0)
	w._add_exception()
	w._slider.value = 300.0
	await _frames(3)
	await _snap("stock-2")
	_expect("성 하나만 따로 정함", w._on is int and world.cities[w._on].stock_days == 300.0, str(w._on))
	w._on_drop()
	_expect("예외를 없애면 정책대로", w._on is String and w._cards.size() == StockPolicy.KEYS.size(), "")
	realm.stock_days = StockPolicy.default_days()
	StockPolicy.changed(world, realm.id)
	w.close_window()
	await _frames(2)
