extends Control
## 게임의 바탕 화면 (View). Phase 4-② 부터 화면이 하나입니다.
##
##   ┌ 시간 막대 + [내정] [출정] [다시 생성] ──────────────┐
##   │ 하나로 이어진 지도 (WorldView)        │ 옆 패널      │
##   │  멀리 = 전국, 확대 = 도시 안 격자     │ (SidePanel)  │
##   │ 건설 도구 + 공사 현황 + 마우스 아래 정보 │              │
##   └──────────────────────────────────────────────┘
## "지금 보는 도시"(selected_city)는 지도에서 누른 도시이며, 옆 패널과 건설 현황이 이 도시를 보여 줍니다.
## 이 파일은 화면을 엮기만 합니다. 계산은 sim 폴더 코드가 하고, 착공·취소는 ConstructionSystem 에 요청만 합니다.
## 무거운 통계는 GameConfig.DASHBOARD_REFRESH_INTERVAL 보다 자주 다시 그리지 않습니다.

## 같은 숫자면 언제나 같은 사람들이 만들어집니다. [다시 생성] 버튼은 숫자를 하나씩 올립니다.
var world_seed := 190

var game: GameLoop
var world: World
var time_bar: TimeBar
var info_label: Label
var world_view: WorldView
var side_panel: SidePanel
var palette: BuildPalette
var build_label: Label
var hover_label: Label
var admin_window: PausingWindow
var admin_panel: AdminPanel
var horse_panel: HorsePanel
var expedition_window: PausingWindow
var expedition_panel: ExpeditionPanel
## 과거 창 (사용자 결정 2026-12-13: 후보 2배수 중 최종 급제자는 플레이어가 고름)
var exam_window: PausingWindow
var exam_panel: ExamPanel
## 태수 창 (사용자 결정 2026-12-23: 태수만 직접 임명)
var governor_window: GovernorWindow
## 마지막으로 저절로 띄운 과거 날 (같은 과거로 창을 다시 띄우지 않음)
var _exam_shown_day := -1
## 백성의 보고 팝업 (지도 왼쪽 위)
var report_toast: ReportToast
var iso_view: IsoCityView
## 지금 보는 도시 ID
var selected_city := 0
## 마지막으로 통계를 다시 그린 뒤 흐른 실제 시간(초)
var _since_refresh := 0.0
## 마지막 세계 생성에 걸린 시간(초)
var _generation_seconds := 0.0
## 다시 그려야 할 변화가 있는지
var _needs_refresh := false
## 방금 한 건설 결과 글자
var _build_message := ""


func _ready() -> void:
	UiTheme.apply(self)  # 화면 전체 색·버튼 모양 (그래픽 개선 2026-12-15)
	game = GameLoop.new()
	add_child(game)
	game.world_created.connect(_on_world_created)
	game.days_advanced.connect(_on_days_advanced)
	game.ticks_advanced.connect(_on_ticks_advanced)
	_build_ui()
	_generate_world()


## 화면 뼈대: 시간 막대 + 정보줄 + (지도 + 건설 줄 | 옆 패널) + (숨겨진) 내정·출정 창
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	time_bar = TimeBar.new()
	time_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(time_bar)
	time_bar.setup(game.time)
	top.add_child(_make_button("내정 (창 열면 일시정지)", _on_admin_pressed))
	top.add_child(_make_button("태수", func() -> void: governor_window.toggle_window()))
	top.add_child(_make_button("출정", _on_expedition_pressed))
	top.add_child(_make_button("과거", _on_exam_pressed))
	top.add_child(_make_button("다시 생성", _on_regenerate_pressed))

	info_label = Label.new()
	root.add_child(info_label)

	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(main)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 2.4
	main.add_child(left)
	world_view = WorldView.new()
	world_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_view.city_clicked.connect(select_city)
	world_view.tile_clicked.connect(_on_tile_clicked)
	world_view.hover_changed.connect(_on_hover_changed)
	world_view.field_hovered.connect(_on_field_hovered)
	world_view.battle_clicked.connect(func(wb: WarBattle) -> void: side_panel.show_battle(wb))
	world_view.point_picked.connect(func(p: Vector2) -> void: side_panel.war_panel.send_scout(p))
	left.add_child(world_view)
	report_toast = ReportToast.new()
	report_toast.fly_requested.connect(func(p: Vector2) -> void: world_view.fly_to_point(p))
	world_view.add_child(report_toast)
	palette = BuildPalette.new()
	left.add_child(palette)
	palette.setup(game.time)
	palette.tool_changed.connect(func(_t: int) -> void: _update_build_label())
	time_bar.build_mode_exit_requested.connect(func() -> void: palette.select_tool(BuildPalette.NO_TOOL))
	# 범례: 칸 색깔이 무슨 건물인지 (이방·농경지 등 저절로 생기는 건물 포함)
	left.add_child(MapLegend.new())
	# 공사 현황은 한 줄만 (넘치면 잘리고, 마우스를 올리면 전체 글이 뜸). 줄이 늘어 아래 글자가 화면 밖으로 밀리지 않게
	build_label = Label.new()
	build_label.clip_text = true
	build_label.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(build_label)
	# 마우스 아래 칸 정보는 지도 왼쪽 아래 구석에 겹쳐 띄움 (화면 크기와 상관없이 늘 보이게)
	hover_label = Label.new()
	hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hover_bg := StyleBoxFlat.new()
	hover_bg.bg_color = Color(0, 0, 0, 0.65)
	hover_bg.set_content_margin_all(4)
	hover_label.add_theme_stylebox_override("normal", hover_bg)
	hover_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hover_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hover_label.visible = false
	world_view.add_child(hover_label)

	side_panel = SidePanel.new()
	side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(side_panel)
	side_panel.setup(game)
	side_panel.city_link_clicked.connect(func(c: int) -> void:
		select_city(c)
		world_view.fly_to(c))
	side_panel.fly_requested.connect(func(c: int) -> void: world_view.fly_to(c))
	side_panel.fit_requested.connect(func() -> void: world_view.fit_all())
	side_panel.point_requested.connect(func(p: Vector2) -> void: world_view.fly_to_point(p))
	side_panel.player_realm_changed.connect(_on_player_realm_changed)
	side_panel.war_panel.scout_pick_requested.connect(func() -> void: world_view.pick_point_mode = true)
	iso_view = IsoCityView.new()  # 입체(아이소메트릭) 성 화면 시험판: 화면 전체를 덮는 창
	add_child(iso_view)
	iso_view.setup(game.time)
	iso_view.tile_clicked.connect(_on_iso_tile_clicked)
	time_bar.build_mode_exit_requested.connect(func() -> void: iso_view.palette.select_tool(BuildPalette.NO_TOOL))
	side_panel.iso_requested.connect(func(c: int) -> void:
		palette.select_tool(BuildPalette.NO_TOOL)  # 위에서 본 지도의 건설 도구는 내려놓음
		iso_view.open(game.world, c))

	# 내정 창: 화면 전체를 덮고 가운데에 뜨는 임시 창 (다음 단계에서 내용을 채움)
	admin_window = PausingWindow.new()
	add_child(admin_window)
	admin_window.setup(game.time, "내정")
	admin_window.add_text("내 세력 도시마다 성인 중 병사·문관 비율을 정합니다. 나머지는 백성입니다. 백성은 농사짓고, 휴농기(10~2월)엔 노역에 나갑니다. 노역은 방어건물 공사에 먼저 쓰고, 남으면 성벽을 관리합니다. 공사 중이거나 노역이 모자라면 성벽이 서서히 낡습니다(성문은 거의 안 낡음). [식량으로 관리]를 켜면 모자란 만큼 일꾼을 사서 군주 식량으로 품삯을 줍니다. 성벽 칸의 괄호 = 어제 관리된 비율.\n세율: 백성이 거둔 식량 중 성 비축(군주 식량)으로 걷는 몫입니다. 병사·문관의 식량과 봉록, 출정·말·배·성벽 값도 모두 군주 식량으로 냅니다. 괄호의 [먹고살] 세율보다 높으면 백성이 덜 먹어 치안·생산이 떨어지고 떠나며, 낮추면 출산이 늘고 유민이 몰려오며 백성 곡식(치안)이 쌓여 학당이 잘 생깁니다. [징발]은 백성 곡식을 군주 비축으로 가져오고 [풀기]는 비축을 백성에게 풉니다. [유민 받기]를 끄면 유민이 오지 않습니다.\n쌓인 곡식 쓰기: [구휼]을 켜면 군주 식량으로 유민을 먹이고 정착할 밑천을 주어, 소문을 듣고 먼 곳의 유민도 찾아옵니다. [병사 녹봉]을 올리면 유민과 장부에 없는 백성도 병사로 지원하지만 날마다 군주 식량이 더 나갑니다.\n바뀐 사람은 %d일 동안 적응 기간이라 효율이 절반입니다. 이 창이 열려 있는 동안 시간이 멈춥니다." % GameConfig.ROLE_ADAPT_DAYS)
	admin_panel = AdminPanel.new()
	admin_panel.setup(game)
	admin_window.body.add_child(admin_panel)
	admin_window.add_text("\n말: 기병에 씁니다. 군주의 말은 새끼를 치지 않고 시장에서 사며, 산 말은 바로 그 성에 들어옵니다. 말 산지(장안·북평)는 한 필 식량 %d이고 산지에서 멀수록 비쌉니다 (최대 %.0f배, 한 달 %d필까지). 말은 하루 식량 %.0f을 먹고, 해마다 조금씩 늙어 빠집니다. 북쪽 성에서는 땅 없는 백성이 목축지에서 가축을 쳐 백성 곡식을 얻습니다.\n배: 강가 성(나루터)만 한 척에 식량 %d으로 만듭니다 (나루터 한 칸당 한 달 %d척). 물길 수송이 수레보다 훨씬 많이 빠르게 나릅니다." % [
		int(GameConfig.HORSE_FOOD_COST), GameConfig.HORSE_PRICE_MAX_MULT, GameConfig.HORSE_BUY_PER_MONTH, GameConfig.HORSE_FOOD_PER_DAY,
		int(GameConfig.BOAT_FOOD_COST), GameConfig.BOATS_PER_DOCK_PER_MONTH])
	horse_panel = HorsePanel.new()
	horse_panel.setup(game)
	admin_window.body.add_child(horse_panel)

	# 출정 창 (Phase 4-③: 군대가 길을 따라 실시간으로 행군)
	expedition_window = PausingWindow.new()
	add_child(expedition_window)
	expedition_window.setup(game.time, "출정")
	expedition_panel = ExpeditionPanel.new()
	expedition_panel.setup(game)
	expedition_panel.dispatched.connect(_on_army_dispatched)
	expedition_window.body.add_child(expedition_panel)

	governor_window = GovernorWindow.new()
	add_child(governor_window)
	governor_window.build(game)

	# 과거 창: 3월 과거 날 저절로 뜸 (닫아도 기한 안엔 [과거] 버튼으로 다시 열 수 있음)
	exam_window = PausingWindow.new()
	add_child(exam_window)
	exam_window.setup(game.time, "과거 급제자 선발")
	exam_window.add_text("시험 석차 순으로 정원의 %d배수를 후보로 올렸습니다. 석차와 나이·출신지·아버지를 보고 급제자를 고르세요 (능력치는 급제 뒤 인재 탭에서 보입니다). 문과 급제자는 문관, 무과 급제자는 백부장이 됩니다. %d일 안에 고르지 않으면 시험관이 석차순으로 뽑습니다." % [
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
	var started := Time.get_ticks_msec()
	game.new_world(world_seed)
	_generation_seconds = (Time.get_ticks_msec() - started) / 1000.0
	cover.finish()
	_refresh_all()


func _on_world_created() -> void:
	_exam_shown_day = -1
	world = game.world
	selected_city = mini(selected_city, world.cities.size() - 1)
	admin_panel.rebuild()
	horse_panel.rebuild()
	expedition_panel.rebuild()
	world_view.show_world(world)
	report_toast.reset(world)
	side_panel.rebuild()
	select_city(selected_city)


## 지도에서 도시를 골랐을 때
func select_city(city_id: int) -> void:
	selected_city = city_id
	world_view.selected_city = city_id
	world_view.queue_redraw()
	side_panel.show_city(city_id)
	_update_build_label()


func _on_days_advanced() -> void:
	time_bar.set_date_text(world.date_text())  # 날짜는 매번 바로 바꿈 (가벼움)
	time_bar.set_battle_mode(game.in_battle_time())
	world_view.queue_redraw()  # 공사 진행 막대·인구 숫자
	report_toast.check(world)  # 백성의 보고 (Phase 4-⑥)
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
		horse_panel.refresh()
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
	expedition_window.toggle_window()
	if expedition_window.visible:
		expedition_panel.refresh()


## 출정 창에서 [출정!] → 창을 닫고, 떠나는 군대가 보이도록 고향 도시 쪽으로 지도를 옮김
func _on_army_dispatched(army: Army) -> void:
	expedition_window.close_window()
	side_panel.tabs.current_tab = SidePanel.Tab.WAR
	world_view.fly_to_point(army.world_pos(world))
	_refresh_all()


## 내 전투 중 (세상이 느려진 동안): 전투 그림과 전쟁 탭만 자주 다시 그림
func _on_ticks_advanced() -> void:
	world_view.queue_redraw()
	side_panel.refresh_war()
	time_bar.set_battle_mode(game.in_battle_time())


## 내 세력이 바뀌면 내정·말·출정 창의 도시 목록을 다시 만듦
func _on_player_realm_changed() -> void:
	admin_panel.rebuild()
	horse_panel.rebuild()
	expedition_panel.rebuild()
	world_view.queue_redraw()


func _on_regenerate_pressed() -> void:
	world_seed += 1
	_generate_world()


## 정보줄·옆 패널·건설 현황을 최신 데이터로 다시 씀
func _refresh_all() -> void:
	_needs_refresh = false
	_since_refresh = 0.0
	time_bar.set_date_text(world.date_text())
	info_label.text = "총 인구 %s명   |   생성 시간 %.1f초   |   seed %d   |   키보드: 스페이스바 일시정지, 1·2·3 배속   |   지도: 휠 확대/축소, 오른쪽 버튼 끌기 이동, 두 번 클릭 = 도시로" % [
		CityReport.comma(world.store.alive_count), _generation_seconds, world_seed]
	side_panel.refresh()
	world_view.queue_redraw()
	_update_build_label()


# ─────────────────────────────────────────────
# 건설 (확대된 도시 칸을 눌러 착공·취소·철거)
# ─────────────────────────────────────────────

func _on_tile_clicked(city_id: int, x: int, y: int) -> void:
	if palette.tool == BuildPalette.NO_TOOL:
		return
	if world_view.tile_px() < GameConfig.BUILD_MIN_TILE_PX:
		_build_message = "칸이 너무 작습니다. 조금 더 확대한 뒤 눌러 주세요."
	else:
		_build_message = BuildActions.apply(world, city_id, x, y, palette.tool)
	world_view.queue_redraw()
	_update_build_label()


## 입체 성 화면에서 칸을 눌렀을 때 (입체 화면 자체 건설 도구 사용)
func _on_iso_tile_clicked(city_id: int, x: int, y: int) -> void:
	iso_view.show_build_message(BuildActions.apply(world, city_id, x, y, iso_view.palette.tool))
	world_view.queue_redraw()
	_update_build_label()


## 공사 현황 한 줄 (BuildActions.status_text)
func _update_build_label() -> void:
	if world == null:
		return
	var text := BuildActions.status_text(world.cities[selected_city], palette.tool, _build_message,
			"건물 버튼을 고른 뒤 확대한 내 도시 칸을 누르면 착공 (건설 모드 동안 일시정지)")
	build_label.text = text
	build_label.tooltip_text = text


## 들판 위: 지형 칸 정보 한 줄 (사용자 결정 2026-12-13: 전국 1.4km 지형 칸)
func _on_field_hovered(cell: Vector2i) -> void:
	var wb := world_view.field_battle_at(world_view.hover_world)
	if wb != null:
		var t := world_view.field_battle_tile(world_view.hover_world)
		var fm := wb.battle.field_map
		var pos := Vector2(t) + Vector2(0.5, 0.5)
		var k := fm.kind_at(pos)
		_set_hover("%s 전장 (%d, %d) · %s%s · 이동 %d%% · 받는 피해 %d%%%s" % [wb.title(world), t.x, t.y,
			WorldTerrain.NAMES[k], " (길)" if fm.is_road(pos) else "", roundi(fm.speed_mult(pos, false) * 100),
			roundi(GameConfig.FIELD_TILE_DEFENSE[k] * 100), "" if fm.cavalry_ground(pos) else " · 기병 돌격 불가"])
		return
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	if cell.x < 0 or cell.y < 0 or cell.x >= WorldTerrain.WIDTH or cell.y >= WorldTerrain.HEIGHT:
		_set_hover("")
		return
	var k := WorldTerrain.at(p)
	_set_hover("들판 (%d, %d) · 지형 %s · 길 행군 속도 %d%% · 들판 이동 %d%% · 숨기 %s" % [cell.x, cell.y, WorldTerrain.NAMES[k],
		roundi(GameConfig.TERRAIN_ROAD_SPEED[k] * 100), roundi(GameConfig.TERRAIN_FIELD_SPEED[k] * 100),
		"좋음" if GameConfig.TERRAIN_HIDE[k] <= 0.6 else ("조금" if GameConfig.TERRAIN_HIDE[k] < 1.0 else "없음")])


## 마우스 아래 정보 한 줄
func _on_hover_changed(city_id: int, x: int, y: int) -> void:
	if city_id < 0:
		_set_hover("")
		return
	var city := world.cities[city_id]
	if x < 0:
		_set_hover("%s (%s)" % [city.name, Realms.realm_name(world, city.realm)])
		return
	_set_hover(BuildActions.tile_text(world, city_id, x, y))


## 지도 구석의 칸 정보 글자를 바꿈 (빈 글이면 숨김)
func _set_hover(text: String) -> void:
	hover_label.text = text
	hover_label.visible = text != ""
	# 글 길이가 바뀌면 크기를 다시 맞추고 지도 왼쪽 아래 구석에 붙임
	hover_label.reset_size()
	hover_label.position = Vector2(0, world_view.size.y - hover_label.size.y)
