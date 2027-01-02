extends SceneTree
## 마우스 조작과 인재 창·식량 설명 점검 (2027-01-02). 진짜 첫 화면(main.tscn)을 띄우고 마우스를 흉내 냅니다. 약 40초. 실패 시 종료코드 1
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/controls_check.gd
##       (실제로 그려야 하므로 --headless 로는 안 됨. 환경 변수 SHOT_DIR 을 주면 화면을 그 폴더에 저장)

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
	root.add_child(load("res://scenes/main.tscn").instantiate())
	while board == null or board.world == null:
		await process_frame
		for n in root.find_children("*", "", true, false):
			if "side_panel" in n and "stage" in n:
				board = n
	stage = board.stage
	iso = stage.iso_view
	view = stage.world_view
	world = board.world
	for i in 40:  # 식량 장부에 지난달 칸이 생기게
		board.game.simulation.step_day()
	board.game.time.request_pause("점검")
	board._refresh_all()
	await _frames(20)
	await _check_drag()
	await _check_back()
	await _check_realm_tab()
	await _check_movers()
	await _check_food()
	await _check_talent()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 왼쪽 버튼: 끌면 지도가 옮겨지고 성은 안 골라짐, 제자리에서 떼면 성을 고름. 오른쪽 끌기로는 안 옮겨짐
func _check_drag() -> void:
	var c := world.cities[Realms.cities_of(world, world.player_realm)[0]]
	var other := world.cities[c.neighbors[0]]
	board.select_city(other.id)
	view.look_at_city(c.id, 0.3)
	await _frames(2)
	var at := view.to_screen(c.world_pos)
	var before := view.origin
	await _drag(view, at, Vector2(120, 60), MOUSE_BUTTON_LEFT)
	_expect("전국 지도: 왼쪽으로 끌면 그만큼 옮겨짐", (view.origin - before).distance_to(Vector2(120, 60)) < 1.0, str(view.origin - before))
	_expect("성 위에서 끌어도 성은 안 골라짐", board.selected_city == other.id, "")
	before = view.origin
	await _drag(view, view.size / 2.0, Vector2(100, 0), MOUSE_BUTTON_RIGHT)
	_expect("오른쪽으로 끌면 안 옮겨짐", view.origin == before, "")
	await _drag(view, view.to_screen(c.world_pos), Vector2(2, 1), MOUSE_BUTTON_LEFT)
	_expect("손이 조금 떨려도 누른 것으로 쳐 성을 고름", board.selected_city == c.id and view.origin == before, "")
	stage.enter_city(c.id)
	await _frames(20)
	var place := iso._stage.position
	await _drag(iso, iso.size / 2.0, Vector2(-90, 40), MOUSE_BUTTON_LEFT)
	_expect("입체 화면: 왼쪽으로 끌면 옮겨짐", (iso._stage.position - place).distance_to(Vector2(-90, 40)) < 1.0, "")
	# 건설 도구를 들고 끌면 착공하지 않고 옮기기만
	var got := []
	var note := func(_c: int, x: int, y: int) -> void: got.append(Vector2i(x, y))
	iso.tile_clicked.connect(note)
	iso.palette.select_tool(BuildPalette.CANCEL_TOOL)
	await _drag(iso, iso.size / 2.0, Vector2(50, 30), MOUSE_BUTTON_LEFT)
	_expect("건설 도구를 들고 끌면 칸이 안 눌림", got.is_empty(), "")
	await _drag(iso, iso.size / 2.0, Vector2.ZERO, MOUSE_BUTTON_LEFT)
	_expect("제자리에서 누르면 칸이 눌림", got.size() == 1, str(got))
	iso.tile_clicked.disconnect(note)
	await _right()
	_expect("오른쪽 클릭: 먼저 도구를 내려놓음", iso.palette.tool == BuildPalette.NO_TOOL and iso.visible, "")
	await _right()
	_expect("한 번 더: 전국 지도로", not iso.visible, "")


## 오른쪽 클릭 = 지나온 화면을 거꾸로
func _check_back() -> void:
	stage.show_country()
	await _frames(2)
	var cam := view.camera()
	stage.go_to_city(1)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	board.side_panel.city_link_clicked.emit(5)
	await _frames(3)
	_expect("성 1 → 성 5", iso.visible and iso._city_id == 5, "")
	await _right()
	_expect("오른쪽 클릭: 성 1로", iso.visible and iso._city_id == 1 and board.selected_city == 1, "")
	iso.flat_requested.emit(1)
	await _frames(3)
	await _right()
	_expect("평면 보기에서 오른쪽 클릭: 입체로", iso.visible and iso._city_id == 1 and not stage.flat_mode, "")
	await _right()
	_expect("날아오기 전에 보던 지도로", not iso.visible and view.camera() == cam, "")
	await _right()
	_expect("더 돌아갈 곳이 없으면 그대로", not iso.visible and view.camera() == cam, "")
	# 휠로 확대해 들어간 성: 그 성이 가운데인 지도로
	view.look_at_city(3, 0.5)
	await _frames(2)
	for i in 30:
		if not iso.visible:
			await _press(view, view.size / 2.0, MOUSE_BUTTON_WHEEL_UP, true)
			await _press(view, view.size / 2.0, MOUSE_BUTTON_WHEEL_UP, false)
	await _right()
	_expect("휠로 들어간 성에서 오른쪽 클릭: 그 둘레 지도로", not iso.visible and view.to_screen(world.cities[3].world_pos).distance_to(view.size / 2.0) < 2.0, "")
	# 출정 목표를 지도에서 고르는 중: 끌면 지도만 움직이고, 오른쪽 클릭은 그만두고 출정 창으로
	var home: int = Realms.cities_of(world, world.player_realm)[0]
	board.select_city(home)
	stage.enter_city(home)
	board._on_expedition_pressed()
	await _frames(2)
	board._on_target_map()
	await _frames(2)
	cam = view.camera()
	await _drag(view, view.size / 2.0, Vector2(90, 40), MOUSE_BUTTON_LEFT)
	_expect("목표 고르는 중 끌기: 지도만 움직임", stage.target_overlay.visible and view.camera() != cam, "")
	await _right()
	_expect("오른쪽 클릭: 고르기를 그만두고 출정 창으로", not stage.target_overlay.visible and board.expedition_window.visible, "")
	await _right()
	_expect("한 번 더: 출정 창이 닫힘", not board.expedition_window.visible and not iso.visible, "")
	await _right()
	_expect("또 한 번: 고르기 전에 보던 성으로", iso.visible and iso._city_id == home, "")
	# 창: 설명 → 창 → 화면 순서로
	stage.enter_city(1)
	board.governor_window.open_window()
	board.governor_window._help_button.button_pressed = true
	await _frames(2)
	await _right()
	_expect("창: 먼저 설명을 접음", board.governor_window.visible and not board.governor_window._help.visible, "")
	await _right()
	_expect("창이 닫히고 뒤 화면은 그대로", not board.governor_window.visible and iso.visible, "")
	stage.show_country()


## 세력 탭: 거느린 성을 누르면 전국 지도 가운데로(성 안으로 안 들어감), 천하 세력을 누르면 그 수도로
func _check_realm_tab() -> void:
	var panel: SidePanel = board.side_panel
	panel.tabs.current_tab = SidePanel.Tab.REALM
	board.select_city(Realms.cities_of(world, world.player_realm)[0])
	await _frames(3)
	var sheet := panel.realm_sheet
	stage.enter_city(3)
	await _frames(3)
	var links := sheet._hits.filter(func(h: Dictionary) -> bool: return h.link.is_valid_int())  # 지금 고른 성(3)의 세력이 거느린 성
	var city := int(links[1].link)
	await _press(sheet, links[1].rect.get_center(), MOUSE_BUTTON_LEFT, true)
	await _press(sheet, links[1].rect.get_center(), MOUSE_BUTTON_LEFT, false)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	_expect("거느린 성을 누르면 전국 지도 가운데로", _centered(city) and board.selected_city == city, world.cities[city].name)
	await _snap("realm-city")
	await _right()
	_expect("오른쪽 클릭: 보던 성 안으로", iso.visible and iso._city_id == 3, "")
	for r in world.realms:
		if r.id == world.player_realm or Realms.count_of(world, r.id) == 0:
			continue
		var capital := Realms.capital(world, r.id)
		var rows := sheet._hits.filter(func(h: Dictionary) -> bool: return h.tip == "수도 %s" % world.cities[capital].name)
		_expect("천하 세력 줄에 수도", not rows.is_empty() and int(rows[0].link) == capital and world.cities[capital].realm == r.id, "%s → %s" % [r.name, world.cities[capital].name])
		sheet._on_link(rows[0].link)
		await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
		_expect("누르면 그 수도가 가운데로", _centered(capital), "")
		await _snap("realm-capital")
		break
	_expect("수도는 군주가 사는 성", world.store.city_id[world.realms[world.player_realm].ruler_id] == Realms.capital(world, world.player_realm), "")
	panel.tabs.current_tab = SidePanel.Tab.CITY


## 전국 지도에서 이 성이 가운데인지 (성 안도 격자 화면도 아님)
func _centered(city: int) -> bool:
	return not iso.visible and not view.is_detailed() and view.to_screen(world.cities[city].world_pos).distance_to(view.size / 2.0) < 2.0


## 내 군대·집결하는 병사·수송대·적 군대·적 목격에 커서를 대면 설명, 빈 땅에서는 안 뜸
func _check_movers() -> void:
	var me := world.player_realm
	var base: int = Commandery.bases_of(world, me)[0]
	var target := -1
	for c in world.cities:
		if c.realm != me and target < 0 or (c.realm != me and world.cities[base].world_pos.distance_to(c.world_pos) < world.cities[base].world_pos.distance_to(world.cities[target].world_pos)):
			target = c.id
	var army := Expedition.dispatch(world, base, mini(1500, Commandery.soldiers(world, base)), target)
	stage.center_on_map(base)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	if army.state == Army.State.MUSTER:
		await _mover("집결하는 병사", ArmyPainter.muster_pos(world, army, army.contingents[-1]) , "떠난 성")
		await _snap("mover-muster")
	for i in 60:
		if army.state == Army.State.MARCH and army.progress > 0.0:
			break
		world.war.battles.clear()
		board.game.simulation.step_day()
	army.state = Army.State.MARCH
	army.progress = 0.5
	await _mover("내 행군 대열", army.world_pos(world), "군량")
	await _snap("mover-own")
	army.realm = world.cities[target].realm
	army.progress = 0.02  # 내 성루에서 보이는 자리
	await _mover("적 군대는 보이는 것만", army.world_pos(world), "가는 쪽")
	_expect("적의 군량은 안 나옴", not str(_tip().shown).contains("일분"), "")
	army.realm = me
	var cart := Army.new()
	cart.kind = Army.Kind.CONVOY
	cart.mission = Army.Mission.SUPPLY
	cart.realm = me
	cart.label = "점검 수송대"
	cart.supply_for = army.id
	cart.carts = 12
	cart.cargo = 9000.0
	cart.path = army.path.duplicate()
	cart.target_city = target
	cart.progress = 0.1
	world.war.armies.append(cart)
	await _mover("내 수송대", cart.world_pos(world), "받는 쪽")
	await _snap("mover-convoy")
	world.war.armies.erase(cart)
	var spot := world.cities[base].world_pos + Vector2(9, 9)
	world.war.reports.push_front({"day": world.today, "city": base, "realm": me, "pos": spot, "seen_day": world.today - 2, "foe": world.cities[target].realm,
		"text": "%s 백성의 보고: 남동쪽 반나절 거리에 %s 군사 약 3백" % [world.cities[base].name, Realms.realm_name(world, world.cities[target].realm)]})
	await _mover("적 목격", spot, "본 날")
	await _snap("mover-sighting")
	world.war.reports.pop_front()
	await _hover(view, Vector2(view.size.x / 2.0, 8))
	_expect("빈 땅에서는 안 뜸", not _tip().visible, str(_tip().shown))


func _mover(what: String, at: Vector2, key: String) -> void:
	view.look_at_point(at, 0.5)
	await _frames(2)
	await _hover(view, view.to_screen(at) + Vector2(3, -6))
	_expect("커서 설명: " + what, _tip().visible and str(_tip().shown).contains(key), str(_tip().shown))


func _tip() -> MoverTip:
	return view.find_children("*", "MoverTip", true, false)[0]


## 식량에 커서를 올리면 까닭별 표, 내정 창의 하루 변동
func _check_food() -> void:
	var c := world.cities[Commandery.bases_of(world, world.player_realm)[0]]
	board.select_city(c.id)
	await _frames(3)
	var label: TipLabel = board.time_bar.food_label
	_expect("명패 군량에 하루 변동", label.text.contains("하루"), label.text)
	await _hover(label, label.size / 2.0)
	await _snap("food-realm")
	var sheet: InfoSheet = board.side_panel.brief
	var hits := sheet._hits.filter(func(h: Dictionary) -> bool: return h.tip.contains("병사 밥"))
	_expect("도시 정보의 군량에 내역", hits.size() == 1, "")
	await _hover(sheet, hits[0].rect.get_center())
	await _snap("food-city")
	hits = board.side_panel.city_sheet._hits.filter(func(h: Dictionary) -> bool: return h.tip.contains("백성이 먹음"))
	await _hover(board.side_panel.city_sheet, hits[0].rect.get_center())
	await _snap("food-civil")
	_expect("백성 곡식에도 내역", hits.size() == 1, "")
	board._on_admin_pressed()
	await _frames(3)
	var panel: AdminPanel = board.admin_panel
	var before := panel._food._daily.text
	await _snap("admin-before")
	for i in 5:
		for city in panel._group():
			PopulationPolicy.set_tax(city, city.tax_rate + GameConfig.TAX_STEP)
	panel.refresh()
	_expect("내정 창: 세율을 올리면 하루 변동이 바로 바뀜", panel._food._daily.text != before, "%s → %s" % [before, panel._food._daily.text])
	var sum := func() -> float: return FoodBook.total(FoodBook.sum(world, Commandery.group(world, panel._city)).day)
	var rich: float = sum.call()
	panel._set_role("soldier", 0.10)
	panel.refresh()
	_expect("병사를 늘리면 줄어듦", sum.call() < rich and panel._food._daily.text.ends_with(ReportStyle.signed(sum.call())), panel._food._daily.text)
	await _hover(panel._food._daily, panel._food._daily.size / 2.0)
	await _snap("admin-after")
	await _check_counties(panel)
	await _check_grain(panel)
	await _right()


## 내정 창: 군을 고르면 딸린 현이 펼쳐지고, 현을 고르면 세금은 그 현만·병사 비율은 군 전체
func _check_counties(panel: AdminPanel) -> void:
	var ids := Commandery.group(world, panel._city)
	_expect("군에 딸린 현이 모두 펼쳐짐", panel._counties.size() == ids.size() and ids.size() > 1, "%d곳" % ids.size())
	var c: int = panel._counties.keys()[2]
	var other: int = panel._counties.keys()[3]
	panel._counties[c].button_pressed = true
	panel._counties[c].pressed.emit()
	await _frames(2)
	var away := 0  # 앞에서 떠나보낸 군대에 이 현 병사도 있음: 내정 창은 출정한 병사도 셈
	for id in world.store.people_of([c]):
		away += int(world.store.role[id] == PopulationStore.Role.SOLDIER and world.store.army_id[id] >= 0)
	var home: int = world.cities[c].census.soldiers
	_expect("현 하나의 병사 수", panel._counts[PopulationStore.Role.SOLDIER].text == ReportStyle.comma(home + away), "%s = 성 안 %d + 출정 %d" % [panel._counts[PopulationStore.Role.SOLDIER].text, home, away])
	var mine := world.cities[c].tax_rate
	var theirs := world.cities[other].tax_rate
	for city in panel._group():
		PopulationPolicy.set_tax(city, city.tax_rate - GameConfig.TAX_STEP)
	panel._set_role("soldier", -0.01)
	panel.refresh()
	_expect("세율은 고른 현만, 병사 비율은 군 전체", world.cities[c].tax_rate < mine and world.cities[other].tax_rate == theirs
			and is_equal_approx(world.cities[c].role_targets.soldier, world.cities[other].role_targets.soldier), "")
	await _snap("admin-county")
	panel._cards[panel._city].button_pressed = true
	panel._cards[panel._city].pressed.emit()
	await _frames(2)
	_expect("군 패를 누르면 다시 군 전체", panel._group().size() == ids.size(), "")


## 세율은 1% 막대, 징발·풀기는 하루분 단위 (사용자 요청 2027-01-02)
func _check_grain(panel: AdminPanel) -> void:
	var food := panel._food
	var slider := food._tax_slider
	var list := panel._group()
	slider.value = 17
	_expect("군 전체에서 세율 막대를 놓으면 모든 현이 17%", list.all(func(c: CityData) -> bool: return is_equal_approx(c.tax_rate, 0.17)) and food._tax.text == "17%", food._tax.text)
	food._shift_tax(1)
	_expect("[+]는 1%씩", is_equal_approx(list[0].tax_rate, 0.18) and is_equal_approx(slider.value, 18), food._tax.text)
	# 치소만 5%로 걸려 있어도 화면은 군 평균과 범위를 보임 (사용자 지적 2027-01-02)
	PopulationPolicy.set_tax(list[0], GameConfig.TAX_MIN)
	panel.refresh()
	var text := food._tax.text
	_expect("현마다 세율이 다르면 평균과 범위", text.begins_with("약") and food._fair.text.contains("현 5~18%"), text + food._fair.text)
	await _snap("admin-mixed")
	food._shift_tax(-1)
	_expect("치소가 5%에 걸려도 [−]를 누르면 숫자가 바뀜", food._tax.text != text, "%s → %s" % [text, food._tax.text])
	slider.value = 5
	_expect("모두 5%면 [−]를 못 누름", food._less.disabled and not food._more.disabled, "")
	slider.value = 18
	var from := Vector2(slider.size.x * slider.ratio, slider.size.y / 2.0)
	await _drag(slider, from, Vector2(slider.size.x * 0.2, 0), MOUSE_BUTTON_LEFT)
	_expect("마우스로 끌면 세율이 오르고 창은 그대로", list[0].tax_rate > 0.24 and board.admin_window.visible, food._tax.text)
	slider.value = 12
	food._days_slider.value = 1
	var total := func() -> float: return list.reduce(func(n: float, c: CityData) -> float: return n + c.civil_food, 0.0)
	var lord := func() -> float: return list.reduce(func(n: float, c: CityData) -> float: return n + c.food, 0.0)
	var need: float = list.reduce(func(n: float, c: CityData) -> float: return n + CivilGranary.civil_need(c), 0.0)
	var civil_before: float = total.call()
	var lord_before: float = lord.call()
	food._levy.pressed.emit()
	_expect("하루분만 징발", absf(civil_before - total.call() - need) < 1.0 and absf(lord.call() - lord_before - need) < 1.0, "%d" % int(need))
	food._release.pressed.emit()
	_expect("하루분만 풀면 그대로 돌아옴", absf(total.call() - civil_before) < 1.0, "")
	food._days_slider.value = 20
	await _snap("admin-grain")


## 인재 창: 내 세력 명단, 문관·장수, 정렬, 찾기, 다른 세력, 성으로 가기
func _check_talent() -> void:
	var w: TalentWindow = board.talent_window
	w.open_window()
	await _frames(3)
	var store := world.store
	_expect("내 세력 인재가 나오고 군주가 맨 위", w._table.ids.size() > 3 and w._person == world.realms[world.player_realm].ruler_id, "%s, %s" % [w._count.text, w._name.text])
	await _snap("talent-1")
	w._kinds[TalentRoll.Kind.CIVIL].pressed.emit()
	for key: String in ["admin", "might", "farming", "loyalty", "age"]:
		await _press(w._table.head, w._table.head_spot(key), MOUSE_BUTTON_LEFT, true)
		await _press(w._table.head, w._table.head_spot(key), MOUSE_BUTTON_LEFT, false)
		_expect("열 이름을 누르면 큰 값부터: %s" % key, _in_order(w, key, 1), "")
		await _press(w._table.head, w._table.head_spot(key), MOUSE_BUTTON_LEFT, true)
		await _press(w._table.head, w._table.head_spot(key), MOUSE_BUTTON_LEFT, false)
		_expect("한 번 더 누르면 작은 값부터: %s" % key, _in_order(w, key, -1), "")
	w._table.sort_asked.emit("name")
	var ids := w._table.ids
	_expect("문관만, 이름은 가나다순", ids.size() > 1 and ids.all(func(id: int) -> bool: return store.role[id] == PopulationStore.Role.OFFICIAL) and store.names[ids[0]] <= store.names[ids[-1]], "%d명" % ids.size())
	await _press(w._table.rows, Vector2(300, TalentTable.ROW_HEIGHT * 1.5), MOUSE_BUTTON_LEFT, true)
	await _press(w._table.rows, Vector2(300, TalentTable.ROW_HEIGHT * 1.5), MOUSE_BUTTON_LEFT, false)
	_expect("줄을 누르면 그 사람을 고름", w._person == ids[1] and w._name.text == store.names[ids[1]], w._name.text)
	w._kinds[TalentRoll.Kind.ALL].button_pressed = true
	w._kinds[TalentRoll.Kind.ALL].pressed.emit()
	w._table.sort_asked.emit("leadership")
	await _snap("talent-2")
	w._kinds[0].pressed.emit()
	w._find.text = store.names[ids[0]]
	w._find.text_changed.emit(w._find.text)
	_expect("이름으로 찾음", w._name.text == store.names[ids[0]], w._name.text)
	var mine := TalentRoll.members(world, world.player_realm)
	_expect("모두 내 성 사람", Array(mine).all(func(id: int) -> bool: return world.cities[store.city_id[id]].realm == world.player_realm), "%d명" % mine.size())
	# 옮기기: 같은 성의 두 사람을 가까운 성으로
	w._find.text = ""
	w._find.text_changed.emit("")
	w._table.picked.emit(world.realms[world.player_realm].ruler_id)
	w._move.pressed.emit()
	await _frames(3)
	var m := w.move_window
	_expect("옮기기 창이 인재 창 위에 뜸", PausingWindow.top(self) == m and m._send.disabled, m._summary.text)
	m._people_box.get_child(0).button_pressed = false  # 군주는 빼고
	m._people_box.get_child(1).button_pressed = true
	m._people_box.get_child(2).button_pressed = true
	var goal: int = m._cities.keys()[0]
	m._cities[goal].button_pressed = true
	m._cities[goal].pressed.emit()
	await _snap("talent-move")
	var going: Array = m._people.keys()
	m._send.pressed.emit()
	await _frames(2)
	_expect("보내면 떠난 것으로 나옴", not m.visible and w.visible and going.size() == 2 and world.talent_moves.size() == 1 and w._cell(going[0], "city").begins_with("→"), w._cell(going[0], "city"))
	w._table.picked.emit(going[0])
	_expect("가는 중인 사람은 또 못 보냄", w._move.disabled, w._facts.text)
	await _snap("talent-going")
	w._table.picked.emit(world.realms[world.player_realm].ruler_id)
	var hidden := 0
	for r in world.realms:
		for id in TalentRoll.members(world, r.id):
			hidden += 0 if Intel.knows_city(world, world.player_realm, store.city_id[id]) else 1
	_expect("정보망 밖의 인재는 안 나옴", hidden == 0, "")
	var at := store.city_id[w._person]
	w._go.pressed.emit()
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	_expect("[보기]를 누르면 창이 닫히고 그 성으로", not w.visible and iso.visible and iso._city_id == at, "")


## 표의 이 열이 큰 값부터(1) / 작은 값부터(-1) 늘어섰는지 (충성이 없는 군주의 "-" 는 건너뜀)
func _in_order(w: TalentWindow, key: String, sign_of: int) -> bool:
	var last := INF
	for id in w._table.ids:
		var text := w._cell(id, key)
		if text == "-":
			continue
		if int(text) * sign_of > last:
			return false
		last = int(text) * sign_of
	return w._table.sort_key == key


# ── 도구 ────────────────────────────────────

func _press(on: Control, pos: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = on.get_global_transform_with_canvas() * pos
	e.global_position = e.position
	root.push_input(e)
	await process_frame


func _right() -> void:
	await _press(view, view.size / 2.0, MOUSE_BUTTON_RIGHT, true)
	await _press(view, view.size / 2.0, MOUSE_BUTTON_RIGHT, false)
	await _frames(3)


func _move(on: Control, pos: Vector2, relative: Vector2, mask: int) -> void:
	var e := InputEventMouseMotion.new()
	e.position = on.get_global_transform_with_canvas() * pos
	e.global_position = e.position
	e.relative = relative
	e.button_mask = mask
	root.push_input(e)


func _drag(on: Control, from: Vector2, by: Vector2, button: MouseButton) -> void:
	await _press(on, from, button, true)
	for i in 10:
		_move(on, from + by * (i + 1) / 10.0, by / 10.0, 1 if button == MOUSE_BUTTON_LEFT else 2)
		await process_frame
	await _press(on, from + by, button, false)


func _hover(on: Control, pos: Vector2) -> void:
	for i in 3:
		_move(on, pos + Vector2(i, 0), Vector2(1, 0), 0)
		await process_frame
	await _wait(0.8)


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
