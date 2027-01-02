extends Control
## 게임의 바탕 화면 (View). Phase 4-② 부터 화면이 하나입니다.
##
##   ┌──────────────────────────────┬──────────┐
##   │ 군주 명패 (TimeBar)           │ 정보창    │
##   │ 명령 단추 줄 (CommandRail)    │ (SidePanel)│
##   │ 지도 자리 (MapStage):         │          │
##   │  멀리 = 전국, 확대 = 입체 화면 │          │
##   └──────────────────────────────┴──────────┘
## 배치는 코에이 삼국지 14편을 참고함 (사용자 요청 2026-12-29): 위쪽 막대 없이 지도가 화면을 채우고 명패와 단추가 그 위에 얹힘
## "지금 보는 도시"(selected_city)는 지도에서 누른 도시이며, 옆 패널과 건설 현황이 이 도시를 보여 줍니다.
## 이 파일은 화면을 엮기만 합니다. 계산은 sim 폴더 코드가 하고, 착공·취소는 ConstructionSystem 에 요청만 합니다.
## 무거운 통계는 GameConfig.DASHBOARD_REFRESH_INTERVAL 보다 자주 다시 그리지 않습니다.

## 같은 숫자면 언제나 같은 사람들이 만들어집니다. [다시 생성] 버튼은 숫자를 하나씩 올립니다.
var world_seed := 190

var game: GameLoop
var world: World
var time_bar: TimeBar
## 지도 왼쪽의 명령 단추 줄
var rail: CommandRail
var _menu: PopupMenu
## 정보창을 접고 펴는 손잡이
var _fold: Button
## 지도 자리: 전국 지도와 입체 성 화면 (2026-12-27: 입체가 도시의 기본 화면)
var stage: MapStage
var world_view: WorldView
var side_panel: SidePanel
var admin_window: PausingWindow
var admin_panel: AdminPanel
var expedition_window: PausingWindow
var expedition_panel: ExpeditionPanel
## 과거 창 (사용자 결정 2026-12-13: 후보 2배수 중 최종 급제자는 플레이어가 고름)
var exam_window: PausingWindow
var exam_panel: ExamPanel
## 태수 창 (사용자 결정 2026-12-23: 태수만 직접 임명)
var governor_window: GovernorWindow
var stock_window: StockWindow
## 인재 창 (사용자 요청 2027-01-02: 세력 인재를 한눈에)
var talent_window: TalentWindow
## 추가 수레대 창 (사용자 결정 2027-01-02)
var supply_window: SupplyWindow
## 물자 수송 창 (사용자 요청 2027-01-02)
var transport_window: TransportWindow
## 마지막으로 저절로 띄운 과거 날 (같은 과거로 창을 다시 띄우지 않음)
var _exam_shown_day := -1
## 지금 보는 도시 ID
var selected_city := 0
## 마지막으로 통계를 다시 그린 뒤 흐른 실제 시간(초)
var _since_refresh := 0.0
## 다시 그려야 할 변화가 있는지
var _needs_refresh := false


func _ready() -> void:
	UiTheme.apply(self)  # 화면 전체 색·버튼 모양 (그래픽 개선 2026-12-15)
	game = GameLoop.new()
	add_child(game)
	game.world_created.connect(_on_world_created)
	game.quarters_advanced.connect(_on_quarters_advanced)
	game.days_advanced.connect(_on_days_advanced)
	game.ticks_advanced.connect(_on_ticks_advanced)
	_build_ui()
	_generate_world()


## 화면 뼈대: 지도(그 위에 명패·명령 단추) | 정보창, 그리고 숨겨 둔 내정·태수·출정·과거 창
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	side_panel = SidePanel.new()
	side_panel.setup(game)
	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 0)
	root.add_child(main)

	stage = MapStage.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(stage)
	stage.setup(game)
	world_view = stage.world_view
	# 지도 위에 얹는 것: 군주 명패(날짜·시간), 명령 단추 줄, 정보창 접기
	time_bar = TimeBar.new()
	stage.add_child(time_bar)
	time_bar.setup(game.time)
	time_bar.place_realm_pick(side_panel.player_pick)
	rail = CommandRail.new()
	rail.position = Vector2(0, TimeBar.HEIGHT + 8)
	stage.add_child(rail)
	rail.add_command("내정", "병사와 문관, 세금, 성벽, 말과 배", _on_admin_pressed)
	rail.add_command("태수", "성을 맡을 사람 임명", func() -> void: governor_window.toggle_window())
	rail.add_command("인재", "세력의 문관과 장수", func() -> void: talent_window.toggle_window())
	rail.add_command("비축", "성마다 식량을 며칠분 쌓아 둘지", func() -> void: stock_window.toggle_window())
	rail.add_command("수송", "내 성끼리 식량, 말, 배 보내기", func() -> void: transport_window.toggle_for(selected_city))
	rail.add_command("출정", "군대 보내기", _on_expedition_pressed)
	rail.add_command("과거", "급제자 고르기", _on_exam_pressed)
	rail.add_command("기능", "새 천하 만들기, 조작법", func() -> void:
		_menu.position = Vector2i(rail.get_screen_position() + Vector2(CommandRail.WIDTH, rail.size.y - 200))
		_menu.popup())
	_menu = PopupMenu.new()
	_menu.id_pressed.connect(func(_id: int) -> void: _on_regenerate_pressed())
	add_child(_menu)
	_fold = _make_button("▶", _on_fold_pressed)
	_fold.tooltip_text = "정보창 접기 / 펴기"
	_fold.custom_minimum_size = Vector2(24, 72)
	_fold.add_theme_stylebox_override("normal", BronzeBox.make(BronzeBox.Kind.PLATE, Vector2(3, 4)))
	_fold.add_theme_stylebox_override("hover", BronzeBox.make(BronzeBox.Kind.HOVER, Vector2(3, 4)))
	_fold.add_theme_font_size_override("font_size", 14)
	stage.add_child(_fold)
	_fold.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	stage.city_picked.connect(select_city)
	stage.battle_picked.connect(func(wb: WarBattle) -> void: side_panel.show_battle(wb))
	world_view.point_picked.connect(func(p: Vector2) -> void: side_panel.war_panel.send_scout(p))
	time_bar.build_mode_exit_requested.connect(func() -> void: stage.drop_tools())

	main.add_child(side_panel)
	side_panel.city_link_clicked.connect(func(c: int) -> void:
		select_city(c)
		stage.go_to_city(c))
	side_panel.map_link_clicked.connect(func(c: int) -> void:
		select_city(c)
		stage.center_on_map(c))
	side_panel.fly_requested.connect(func(c: int) -> void: stage.go_to_city(c))
	side_panel.fit_requested.connect(func() -> void: stage.show_country())
	side_panel.point_requested.connect(func(p: Vector2) -> void: stage.go_to_point(p))
	side_panel.player_realm_changed.connect(_on_player_realm_changed)
	side_panel.war_panel.scout_pick_requested.connect(func() -> void: stage.pick_point())

	# 내정 창: 화면 전체를 덮고 가운데에 뜨는 임시 창 (다음 단계에서 내용을 채움)
	admin_window = PausingWindow.new()
	add_child(admin_window)
	admin_window.setup(game.time, "내정")
	admin_window.add_text("성인 가운데 병사와 문관의 비율을 정하면 나머지는 백성입니다. 새로 뽑힌 사람은 %d일 동안 서툴러 절반만 일합니다. 녹봉을 올리면 유민과 장부에 없는 백성도 병사로 지원하지만 날마다 군주 식량이 더 나갑니다." % GameConfig.ROLE_ADAPT_DAYS, "병사와 문관")
	admin_window.add_text("세율은 백성이 거둔 식량 중 군주 비축으로 걷는 몫입니다. 병사의 밥, 봉록, 출정, 말, 배, 성벽 값이 모두 여기서 나갑니다. 균형세율(거둔 곡식에서 백성이 먹을 만큼을 뺀 비율)보다 높이면 백성이 굶고 떠나며, 낮추면 아이가 늘고 유민이 모이고 백성 곡식(치안)이 쌓입니다. 구휼을 켜면 군주 식량으로 유민을 먹여 먼 곳의 유민도 찾아옵니다.", "세금과 백성")
	admin_window.add_text("백성은 휴농기(10~2월)에 노역을 나와 공사를 먼저 하고, 남는 힘으로 성벽을 돌봅니다. 모자라면 성벽이 낡습니다. '식량으로 관리'를 켜면 모자란 만큼 일꾼을 삽니다.", "성벽")
	admin_window.add_text("말은 기병에 쓰며 시장에서 삽니다. 산지(장안·북평)는 한 필에 식량 %d이고 멀수록 비쌉니다(최대 %.0f배, 한 달 %d필까지). 하루 식량 %.0f을 먹고 해마다 조금씩 늙어 빠집니다. 배는 나루터가 있는 강가 성에서 한 척에 식량 %s으로 만들고(나루터 한 칸에 한 달 %d척), 수레보다 훨씬 많이 나릅니다." % [
		int(GameConfig.HORSE_FOOD_COST), GameConfig.HORSE_PRICE_MAX_MULT, GameConfig.HORSE_BUY_PER_MONTH, GameConfig.HORSE_FOOD_PER_DAY,
		ReportStyle.comma(int(GameConfig.BOAT_FOOD_COST)), GameConfig.BOATS_PER_DOCK_PER_MONTH], "말과 배")
	admin_panel = AdminPanel.new()
	admin_panel.setup(game)
	admin_window.body.add_child(admin_panel)

	# 출정 창 (Phase 4-③: 군대가 길을 따라 실시간으로 행군)
	expedition_window = PausingWindow.new()
	add_child(expedition_window)
	expedition_window.setup(game.time, "출정")
	expedition_window.add_text("목표는 가까운 적 성 목록이나 지도에서 고릅니다. 지도에서 내 성을 누르면 병력을 옮깁니다. 성에 닿으면 둘러싸 굶기고, '바로 강습'을 고르면 곧바로 공격합니다. 지키는 병사가 없으면 백성이 민병으로 맞서지만 우리가 압도적이면 항복합니다. 길에서 적군을 만나면 그 자리에서 싸웁니다. 군량은 며칠분을 가져갈지 정할 수 있고, 떨어져 가면 가까운 내 성에서 수송대가 찾아갑니다. 전쟁 탭의 [추가 수레대]로 직접 보낼 수도 있습니다.")
	expedition_panel = ExpeditionPanel.new()
	expedition_panel.setup(game)
	expedition_panel.dispatched.connect(_on_army_dispatched)
	expedition_panel.target_pick.map_requested.connect(_on_target_map)
	expedition_panel.depart_pick.map_requested.connect(_on_depart_map)
	stage.target_picked.connect(_on_target_picked)
	expedition_window.body.add_child(expedition_panel)
	add_child(expedition_panel.gather_window)  # 출정 창 위에 겹쳐 뜸
	add_child(expedition_panel.officer_window)

	governor_window = GovernorWindow.new()
	add_child(governor_window)
	governor_window.build(game)
	stock_window = StockWindow.new()
	add_child(stock_window)
	stock_window.build(game)
	talent_window = TalentWindow.new()
	add_child(talent_window)
	talent_window.build(game)
	add_child(talent_window.move_window)  # 인재 창 위에 겹쳐 뜸
	talent_window.city_requested.connect(func(c: int) -> void:
		select_city(c)
		stage.go_to_city(c))
	supply_window = SupplyWindow.new()
	add_child(supply_window)
	supply_window.build(game)
	supply_window.sent.connect(func(_c: Army) -> void: _refresh_all())
	side_panel.war_panel.supply_requested.connect(supply_window.open_for)
	stage.report_toast.supply_requested.connect(func(id: int) -> void: supply_window.open_for(world.war.find_army(id)))

	transport_window = TransportWindow.new()
	add_child(transport_window)
	transport_window.build(game, stage)
	transport_window.sent.connect(_refresh_all)

	# 과거 창: 3월 과거 날 저절로 뜸 (닫아도 기한 안엔 [과거] 버튼으로 다시 열 수 있음)
	exam_window = PausingWindow.new()
	add_child(exam_window)
	exam_window.setup(game.time, "과거 급제자 선발")
	exam_window.add_text("시험 석차 순으로 정원의 %d배수를 후보로 올렸습니다. 석차와 나이, 출신지, 아버지를 보고 급제자를 고르세요. 능력치는 급제 뒤 인재 탭에서 보입니다. 문과 급제자는 문관, 무과 급제자는 백부장이 됩니다. %d일 안에 고르지 않으면 시험관이 석차순으로 뽑습니다." % [
		GameConfig.EXAM_SHORTLIST_FACTOR, GameConfig.EXAM_DECIDE_DAYS])
	exam_panel = ExamPanel.new()
	exam_panel.setup(game)
	exam_panel.confirmed.connect(func() -> void:
		if not ExamPanel.has_pending(world):
			exam_window.close_window()
		_refresh_all())
	var exam_scroll := ScrollContainer.new()  # 내 성이 많아져도 창이 화면을 넘지 않게
	exam_scroll.custom_minimum_size = Vector2(ExamPanel.COLUMN_WIDTH * 2 + 40, ExamPanel.WINDOW_HEIGHT)
	exam_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	exam_window.body.add_child(exam_scroll)
	exam_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exam_scroll.add_child(exam_panel)


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # 스페이스바가 버튼에 먹히지 않도록
	b.pressed.connect(on_pressed)
	return b


func _generate_world() -> void:
	var cover := await LoadingCover.show_over(self, game)  # 오래 걸리므로 먼저 "만드는 중" 화면을 그림
	game.new_world(world_seed)
	cover.finish()
	_refresh_all()


func _on_world_created() -> void:
	_exam_shown_day = -1
	world = game.world
	expedition_window.close_window()  # 목표를 고르던 중이면 멈춤도 풂
	transport_window.close_window()
	selected_city = mini(selected_city, world.cities.size() - 1)
	admin_panel.rebuild()
	expedition_panel.rebuild()
	stage.show_world(world)
	side_panel.rebuild()
	_rebuild_menu()
	select_city(selected_city)


## 지도에서 도시를 골랐을 때
func select_city(city_id: int) -> void:
	selected_city = city_id
	stage.select_city(city_id)
	side_panel.show_city(city_id)


## 오른쪽 클릭은 어디서나 "이전 화면" (사용자 결정 2027-01-02): 열린 창 → 들고 있는 건설 도구 → 지나온 화면 순
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_RIGHT or world == null:
		return
	get_viewport().set_input_as_handled()
	if not mb.pressed:
		return
	var window := PausingWindow.top(get_tree())
	if window != null:
		window.step_back()
		_refresh_all()
	else:
		stage.back()


## 6시간마다: 날짜와 때, 지도 위의 군대, 새 알림 (가벼운 것만)
func _on_quarters_advanced() -> void:
	time_bar.set_date_text(world.time_text())
	time_bar.set_battle_mode(game.in_battle_time())
	world_view.queue_redraw()
	stage.report_toast.check(world)  # 백성의 보고 (Phase 4-⑥)


func _on_days_advanced() -> void:
	_check_exam()
	_needs_refresh = true


func _process(delta: float) -> void:
	_since_refresh += delta
	if _needs_refresh and _since_refresh >= GameConfig.DASHBOARD_REFRESH_INTERVAL:
		_refresh_all()


func _on_admin_pressed() -> void:
	admin_window.toggle_window()
	if admin_window.visible:
		admin_panel.refresh()
	else:
		_refresh_all()  # 창을 닫으면 바뀐 직업 인원을 바로 반영


func _on_exam_pressed() -> void:
	exam_window.toggle_window()
	if exam_window.visible:
		exam_panel.rebuild()


## 새 과거 후보 명단이 생기면 과거 창을 한 번 저절로 띄움
func _check_exam() -> void:
	if exam_window.visible:
		return
	var newest := -1
	for c in world.cities:
		if c.realm == world.player_realm and not c.exam_pending.is_empty():
			newest = maxi(newest, int(c.exam_pending.day))
	if newest > _exam_shown_day:
		_exam_shown_day = newest
		exam_panel.rebuild()
		exam_window.open_window()


func _on_expedition_pressed() -> void:
	if stage.cancel_pick():  # 목표를 고르던 중이면 출정 창으로 돌아감
		return
	expedition_window.toggle_window()
	if expedition_window.visible:
		expedition_panel.open_with(selected_city)


## [지도에서 고르기]: 창을 잠깐 감추고(시간은 멈춘 채) 전국 지도에서 목표를 누르게 함 (사용자 요청 2027-01-02)
func _on_target_map() -> void:
	expedition_window.visible = false
	stage.pick_target(expedition_panel.rally_pick.get_selected_id(), expedition_panel.target_pick.listed())


## [떠나는 성]의 [지도에서 고르기]: 지금 떠나는 성 둘레에서 내 성을 누르게 함 (사용자 요청 2027-01-02)
func _on_depart_map() -> void:
	var now := expedition_panel.rally_pick.get_selected_id()
	if now < 0:
		return
	var goal := expedition_panel.target_pick.city()
	expedition_window.visible = false
	stage.pick_target(goal, expedition_panel.depart_pick.near(world), TargetOverlay.Purpose.DEPART, "군대가 떠날 내 성을 지도에서 누르세요", now)


## 목표나 떠나는 성을 고름 (-1 = 취소): 고른 것을 들고 출정 창으로 돌아옴
func _on_target_picked(city_id: int) -> void:
	var purpose := stage.target_overlay.purpose
	if purpose == TargetOverlay.Purpose.SEND:
		return  # 수송 창이 고르는 중 (TransportWindow 가 받음)
	expedition_window.open_window()
	if city_id >= 0 and purpose == TargetOverlay.Purpose.DEPART:
		expedition_panel.pick_source(city_id)
	elif city_id >= 0:
		expedition_panel.pick_target(city_id)


## 출정 창에서 [출정!] → 창을 닫고, 떠나는 군대가 보이도록 고향 도시 쪽으로 지도를 옮김
func _on_army_dispatched(army: Army) -> void:
	expedition_window.close_window()
	side_panel.tabs.current_tab = SidePanel.Tab.WAR
	stage.go_to_point(army.world_pos(world))
	_refresh_all()


## 내 전투 중 (세상이 느려진 동안): 전투 그림과 전쟁 탭만 자주 다시 그림
func _on_ticks_advanced() -> void:
	world_view.queue_redraw()
	side_panel.refresh_war()
	time_bar.set_battle_mode(game.in_battle_time())


## 내 세력이 바뀌면 내정·말·출정 창의 도시 목록을 다시 만듦
func _on_player_realm_changed() -> void:
	stage.target_overlay.stop()
	expedition_window.close_window()
	transport_window.close_window()
	admin_panel.rebuild()
	expedition_panel.rebuild()
	world_view.queue_redraw()


## 정보창을 접으면 지도가 화면을 다 씀
func _on_fold_pressed() -> void:
	side_panel.visible = not side_panel.visible
	_fold.text = "▶" if side_panel.visible else "◀"


## [기능]: 다시 만들기 + 조작법 (전에는 화면 위에 늘 떠 있던 긴 안내 줄)
func _rebuild_menu() -> void:
	var popup := _menu
	popup.clear()
	popup.add_item("새 천하 만들기")
	popup.add_separator("조작법")
	for line in ["스페이스바: 멈춤 / 계속", "1 ~ 5: 빠르기", "휠: 확대 / 축소", "왼쪽 버튼 끌기: 화면 옮기기",
			"오른쪽 클릭: 이전 화면, 창 닫기",
			"성 두 번 누르기: 성 안 보기", "Esc: 전국 지도로"]:
		popup.add_item(line)
		popup.set_item_disabled(popup.item_count - 1, true)
	popup.add_separator("이번 천하: %d번 · %s명" % [world_seed, ReportStyle.comma(world.store.alive_count)])


func _on_regenerate_pressed() -> void:
	world_seed += 1
	_generate_world()


## 명패·정보창·건설 현황을 최신 데이터로 다시 씀
func _refresh_all() -> void:
	_needs_refresh = false
	_since_refresh = 0.0
	time_bar.set_date_text(world.time_text())
	time_bar.show_realm(world)
	rail.set_alert("과거", ExamPanel.has_pending(world))
	rail.set_alert("비축", world.player_realm >= 0 and world.realms[world.player_realm].stock_warned >= 0.0)
	side_panel.refresh()
	world_view.queue_redraw()
	stage.update_build_label()
