extends Control
## 게임의 바탕 화면 (View). 위쪽 버튼으로 세 화면을 오갑니다.
##   - 전국 지도 (WorldScreen, Phase 4): 15개 도시와 세력, 길
##   - 도시 현황 (설계서 Phase 1 의 "대시보드 UI"): 고른 도시 하나의 인구·물자 + 같은 세력 도시 목록
##   - 도시 지도 (MapScreen, Phase 2): 고른 도시의 격자 지도와 건설
## "지금 보는 도시"(selected_city)는 세 화면이 함께 씁니다.
##
## 이 파일은 화면 그리기만 담당합니다. 계산은 모두 sim 폴더 코드가 하고,
## 여기서는 World 와 PopulationStats 의 결과를 "읽어서 글자로 보여주기"만 합니다.
## 지금은 도형·글자만 쓰는 임시 화면이며, 나중에 그림 리소스로 바꾸기 쉽도록
## 화면 요소를 코드 한곳(_build_ui)에서 만듭니다.
##
## 시간은 GameLoop 가 흘려 보내고, 이 화면은 하루가 지날 때마다 숫자를 다시 그립니다.
## 인구 통계 계산은 무거우므로 GameConfig.DASHBOARD_REFRESH_INTERVAL 보다 자주 하지 않고,
## 보이는 화면만 다시 그립니다.

## 같은 숫자면 언제나 같은 사람들이 만들어집니다. [다시 생성] 버튼은 숫자를 하나씩 올립니다.
var world_seed := 190
## 인재 명단에 보여줄 최대 인원
const TALENT_SHOW_COUNT := 40

var game: GameLoop
var world: World
var time_bar: TimeBar
var info_label: Label
var city_label: RichTextLabel
## 도시 현황 오른쪽: 같은 세력 도시 목록 (누르면 그 도시로)
var realm_cities_label: RichTextLabel
var talent_label: RichTextLabel
var world_screen: WorldScreen
## 화면 전환 버튼 [전국 지도] [도시 현황] [도시 지도]
var screen_buttons: Array[Button] = []
## 지금 보는 도시 ID
var selected_city := 0
var admin_window: PausingWindow
var admin_panel: AdminPanel
var arms_panel: ArmsPanel
var cities_row: HBoxContainer
var map_screen: MapScreen
var expedition_window: PausingWindow
var expedition_panel: ExpeditionPanel
var battle_screen: BattleScreen
## 마지막으로 통계를 다시 그린 뒤 흐른 실제 시간(초)
var _since_refresh := 0.0
## 마지막 세계 생성에 걸린 시간(초)
var _generation_seconds := 0.0
## 다시 그려야 할 변화가 있는지
var _needs_refresh := false


func _ready() -> void:
	game = GameLoop.new()
	add_child(game)
	game.world_created.connect(_on_world_created)
	game.days_advanced.connect(_on_days_advanced)
	_build_ui()
	_generate_world()


## 화면 종류 (screen_buttons 순서)
enum Screen { WORLD, CITY, CITY_MAP }
var current_screen := Screen.WORLD


## 화면 뼈대: 시간 막대 + 정보줄 + 가운데 (전국 지도 | 도시 현황 + 인재 명단 | 도시 지도) + (숨겨진) 내정·출정 창
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	time_bar = TimeBar.new()
	time_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(time_bar)
	time_bar.setup(game.time)
	for title in ["전국 지도", "도시 현황", "도시 지도"]:
		var b := _make_button(title, show_screen.bind(screen_buttons.size()))
		b.toggle_mode = true
		top.add_child(b)
		screen_buttons.append(b)
	top.add_child(_make_button("내정 (창 열면 일시정지)", _on_admin_pressed))
	top.add_child(_make_button("출정", _on_expedition_pressed))
	top.add_child(_make_button("다시 생성", _on_regenerate_pressed))

	info_label = Label.new()
	root.add_child(info_label)

	# 전국 지도 화면 (처음 화면)
	world_screen = WorldScreen.new()
	root.add_child(world_screen)
	world_screen.setup(game)
	world_screen.city_selected.connect(func(c: int) -> void: selected_city = c)
	world_screen.open_dashboard_requested.connect(func(c: int) -> void:
		selected_city = c
		show_screen(Screen.CITY))
	world_screen.open_city_map_requested.connect(func(c: int) -> void:
		selected_city = c
		show_screen(Screen.CITY_MAP))
	world_screen.player_realm_changed.connect(_on_player_realm_changed)

	# 도시 현황 화면: 왼쪽 고른 도시 자세히, 오른쪽 같은 세력 도시 목록, 아래 인재 명단
	cities_row = HBoxContainer.new()
	cities_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cities_row.size_flags_stretch_ratio = 2.0
	root.add_child(cities_row)
	city_label = _make_text_panel()
	city_label.size_flags_stretch_ratio = 1.6
	cities_row.add_child(city_label)
	realm_cities_label = _make_text_panel()
	realm_cities_label.meta_clicked.connect(func(meta: Variant) -> void:
		selected_city = int(str(meta))
		_refresh())
	cities_row.add_child(realm_cities_label)

	talent_label = _make_text_panel()
	root.add_child(talent_label)

	# 지도 화면 (처음엔 숨김. [지도 보기] 버튼으로 대시보드와 번갈아 보여줌)
	map_screen = MapScreen.new()
	map_screen.visible = false
	root.add_child(map_screen)
	map_screen.setup(game)
	map_screen.city_changed.connect(func(c: int) -> void: selected_city = c)

	# 내정 창: 화면 전체를 덮고 가운데에 뜨는 임시 창 (다음 단계에서 내용을 채움)
	admin_window = PausingWindow.new()
	add_child(admin_window)
	admin_window.setup(game.time, "내정")
	admin_window.add_text("내 세력 도시마다 성인 중 병사·역부·상인 비율을 정합니다. 나머지는 농민입니다.\n바뀐 사람은 %d일 동안 적응 기간이라 효율이 절반입니다. 이 창이 열려 있는 동안 시간이 멈춥니다." % GameConfig.ROLE_ADAPT_DAYS)
	admin_panel = AdminPanel.new()
	admin_panel.setup(game)
	admin_window.body.add_child(admin_panel)
	admin_window.add_text("\n병장기: 공방이 매달 1일 군수물자(그달 보유량의 최대 %d%%)로 무기·갑옷을 만듭니다. 상위 등급은 공방 칸 수와 공방 책임자(상인·장인 중 행정력 최고)로 열립니다.\n2급: 공방 %d칸 + 행정 %d, 3급: 공방 %d칸 + 행정 %d. 출정할 때 전열부터 좋은 것을 나눠 주고, 전사하면 잃습니다." % [
		int(GameConfig.ARMS_GOODS_SHARE * 100), GameConfig.ARMS_TIER2_REQ[0], GameConfig.ARMS_TIER2_REQ[1], GameConfig.ARMS_TIER3_REQ[0], GameConfig.ARMS_TIER3_REQ[1]])
	arms_panel = ArmsPanel.new()
	arms_panel.setup(game)
	admin_window.body.add_child(arms_panel)

	# 출정 창과 전투 화면 (Phase 3)
	expedition_window = PausingWindow.new()
	add_child(expedition_window)
	expedition_window.setup(game.time, "출정")
	expedition_panel = ExpeditionPanel.new()
	expedition_panel.setup(game)
	expedition_panel.start_requested.connect(_on_battle_requested)
	expedition_window.body.add_child(expedition_panel)
	battle_screen = BattleScreen.new()
	add_child(battle_screen)
	battle_screen.setup(game)
	battle_screen.closed.connect(_refresh)


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # 스페이스바가 버튼에 먹히지 않도록
	b.pressed.connect(on_pressed)
	return b


func _make_text_panel() -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return label


func _generate_world() -> void:
	var started := Time.get_ticks_msec()
	game.new_world(world_seed)
	_generation_seconds = (Time.get_ticks_msec() - started) / 1000.0
	_refresh()


func _on_world_created() -> void:
	world = game.world
	admin_panel.rebuild()
	arms_panel.rebuild()
	map_screen.rebuild()
	expedition_panel.rebuild()
	selected_city = mini(selected_city, world.cities.size() - 1)
	world_screen.rebuild()
	show_screen(current_screen)


func _on_days_advanced() -> void:
	time_bar.set_date_text(world.date_text())  # 날짜는 매번 바로 바꿈 (가벼움)
	_needs_refresh = true


func _process(delta: float) -> void:
	_since_refresh += delta
	if _needs_refresh and _since_refresh >= GameConfig.DASHBOARD_REFRESH_INTERVAL:
		_refresh()


func _on_admin_pressed() -> void:
	admin_window.toggle_window()
	if admin_window.visible:
		admin_panel.refresh()
		arms_panel.refresh()
	else:
		_refresh()  # 창을 닫으면 바뀐 직업 인원을 대시보드에 바로 반영


func _on_expedition_pressed() -> void:
	expedition_window.toggle_window()
	if expedition_window.visible:
		expedition_panel.refresh()


## 출정 창에서 [출정!] → 창을 닫고 전투 화면을 엶
func _on_battle_requested(attacker: int, count: int, defender: int, siege: bool) -> void:
	expedition_window.close_window()
	if siege:
		battle_screen.start(SiegeBattle.create_siege(world, attacker, count, defender))
		return
	var defenders: int = world.cities[defender].census.soldiers
	battle_screen.start(Battle.create_field(world, attacker, count, defender, defenders))


## 화면 전환: 전국 지도 / 도시 현황 / 도시 지도 중 하나만 보여 줌
func show_screen(screen: int) -> void:
	if current_screen == Screen.CITY_MAP and screen != Screen.CITY_MAP:
		map_screen.leave()  # 건설 모드 끝내기 (일시정지 해제)
	current_screen = screen
	world_screen.visible = screen == Screen.WORLD
	cities_row.visible = screen == Screen.CITY
	talent_label.visible = screen == Screen.CITY
	map_screen.visible = screen == Screen.CITY_MAP
	for i in screen_buttons.size():
		screen_buttons[i].set_pressed_no_signal(i == screen)
	if screen == Screen.WORLD:
		world_screen.select_city(selected_city)
	elif screen == Screen.CITY_MAP:
		map_screen.select_city(selected_city)
	_refresh()


## 내 세력이 바뀌면 내정·병장기·출정 창의 도시 목록을 다시 만듦
func _on_player_realm_changed() -> void:
	admin_panel.rebuild()
	arms_panel.rebuild()
	expedition_panel.rebuild()


func _on_regenerate_pressed() -> void:
	world_seed += 1
	_generate_world()


## 화면의 모든 글자를 최신 데이터로 다시 씁니다.
func _refresh() -> void:
	_needs_refresh = false
	_since_refresh = 0.0
	time_bar.set_date_text(world.date_text())
	info_label.text = "총 인구 %s명   |   생성 시간 %.1f초   |   seed %d   |   키보드: 스페이스바 일시정지, 1·2·3 배속" % [
		_comma(world.store.alive_count), _generation_seconds, world_seed]
	if current_screen == Screen.WORLD:
		world_screen.refresh()
	elif current_screen == Screen.CITY:
		# 고른 도시 한 곳만 자세히 셈 (30만 명 전체 통계보다 훨씬 가벼움)
		var summaries := PopulationStats.summarize(world, selected_city)
		city_label.text = _city_text(world.cities[selected_city], summaries[selected_city])
		realm_cities_label.text = _realm_cities_text()
		talent_label.text = _talent_text()


func _city_text(city: CityData, s: Dictionary) -> String:
	var t := "[font_size=20][b]%s[/b][/font_size]  [color=#%s]■[/color] %s  (%s)\n" % [city.name,
		Realms.realm_color(world, city.realm).to_html(false), Realms.realm_name(world, city.realm), city.description]
	t += "인구 %s명  (남 %s / 여 %s)\n" % [_comma(s.total), _comma(s.male), _comma(s.female)]
	t += "기혼 %s명 (%s쌍)\n" % [_comma(s.married), _comma(s.married / 2)]
	t += "올해  출생 %s / 사망 %s / 결혼 %s쌍 / 성인 %s\n" % _yearly_values(city.this_year)
	t += "작년  출생 %s / 사망 %s / 결혼 %s쌍 / 성인 %s\n" % _yearly_values(city.last_year)
	t += "유민  올해 떠남 %s / 들어옴 %s / 정착 %s   (작년 %s / %s / %s)\n" % [
		_comma(city.this_year.fled), _comma(city.this_year.arrived), _comma(city.this_year.settled),
		_comma(city.last_year.fled), _comma(city.last_year.arrived), _comma(city.last_year.settled)]
	if city.this_year.killed > 0 or city.last_year.killed > 0:
		t += "[color=salmon]전사  올해 %s명 (작년 %s명)[/color]\n" % [_comma(city.this_year.killed), _comma(city.last_year.killed)]
	var d := city.daily
	t += "[b]식량[/b] %s (비축 %d일)   하루 +%s / −%s\n" % [
		_comma(int(city.food)), int(city.food_reserve_days()), _comma(int(d.food_in)), _comma(int(d.food_out))]
	t += "[b]군수[/b] %s (하루 +%s)   [b]금[/b] %s (하루 +%s / −%s)\n" % [
		_comma(int(city.goods)), _comma(int(d.goods_in)), _comma(int(city.gold)), _comma(int(d.gold_in)), _comma(int(d.gold_out))]
	t += "[b]건물[/b] " + FacilityText.summary(city) + "\n"
	t += "　　 " + FacilityText.summary2(city) + "\n"
	for w in FacilityText.warnings(city):
		t += "[color=orange]⚠ %s[/color]\n" % w
	t += "[b]병장기[/b] 무기 %s / 갑옷 %s\n" % [Arms.stock_text(city.arms.weapon), Arms.stock_text(city.arms.armor)]
	t += "치안 %d / 교화도 %d" % [int(city.security), int(city.education)]
	if city.starving_days > 0:
		t += "   [color=red]이번 달 굶은 날 %d일[/color]" % city.starving_days
	if city.last_year.starved > 0:
		t += "   [color=orange]작년 굶어 죽음 %s명[/color]" % _comma(city.last_year.starved)
	t += "\n\n"

	t += "[b]연령 구간[/b]\n"
	for i in PopulationStats.AGE_BAND_NAMES.size():
		t += "  %s: %s명 (%d%%)\n" % [PopulationStats.AGE_BAND_NAMES[i], _comma(s.age_bands[i]), _pct(s.age_bands[i], s.total)]

	t += "\n[b]직업[/b]\n"
	for i in PopulationStore.ROLE_NAMES.size():
		t += "  %s: %s명\n" % [PopulationStore.ROLE_NAMES[i], _comma(s.roles[i])]

	t += "\n[b]지휘관[/b]  십인장 %d / 백부장 %d / 천인장 %d / 문관 %d\n" % [
		s.ranks[PopulationStore.Rank.SQUAD_LEADER], s.ranks[PopulationStore.Rank.CENTURION],
		s.ranks[PopulationStore.Rank.CHILIARCH], s.ranks[PopulationStore.Rank.OFFICIAL]]

	t += "[b]성인 평균 능력치[/b]\n  "
	for i in PopulationStore.STAT_NAMES.size():
		t += "%s %.1f  " % [PopulationStore.STAT_NAMES[i], s.avg_stats[i]]

	return t


## 고른 도시가 속한 세력의 도시 목록. 도시 이름을 누르면 그 도시로 바뀜
func _realm_cities_text() -> String:
	var city := world.cities[selected_city]
	var t := "[b]%s 도시[/b]   (이름을 누르면 그 도시를 봅니다)\n" % Realms.realm_name(world, city.realm)
	t += "군주: %s\n\n" % Realms.ruler_text(world, city.realm)
	for id in Realms.cities_of(world, city.realm):
		var c := world.cities[id]
		var mark := "▶ " if id == selected_city else "　"
		t += "%s[url=%d]%s[/url]  인구 %s · 병사 %s · 식량 %d일 · 금 %s\n" % [mark, id, c.name,
			_comma(c.census.population), _comma(c.census.soldiers), int(c.food_reserve_days()), _comma(int(c.gold))]
	var s := Realms.totals(world, city.realm)
	t += "\n[b]합계[/b] 도시 %d · 인구 %s · 병사 %s\n" % [s.cities, _comma(s.population), _comma(s.soldiers)]
	t += "\n길로 이어진 도시: "
	var parts := PackedStringArray()
	for n in city.neighbors:
		parts.append("[url=%d]%s[/url](%s, %d일)" % [n, world.cities[n].name, Realms.realm_name(world, world.cities[n].realm),
			Realms.travel_days(world, city.id, n)])
	t += ", ".join(parts)
	return t


## 고른 도시의 잠재력 85 이상 인재 명단 (역사 인물 + 무명 인재)
func _talent_text() -> String:
	var store := world.store
	var ids := PackedInt32Array()
	for id in FamousPeopleLoader.find_talents(world, 85):
		if store.city_id[id] == selected_city:
			ids.append(id)
	# 잠재력 높은 순으로 정렬해서 상위 TALENT_SHOW_COUNT 명만 보여줍니다.
	var sorted: Array[Vector2i] = []
	for id in ids:
		sorted.append(Vector2i(store.potential[id], id))
	sorted.sort()
	sorted.reverse()
	var t := "[b]%s 인재 명단 (잠재력 85 이상 %d명 중 상위 %d명)[/b]   이름(도시, 나이, 직업/계급) 잠재력 · 현재 통솔/무력/모사/행정\n" % [
		world.cities[selected_city].name, ids.size(), mini(ids.size(), TALENT_SHOW_COUNT)]
	var parts := PackedStringArray()
	for entry in sorted.slice(0, TALENT_SHOW_COUNT):
		var id: int = entry.y
		parts.append("%s(%s,%d세,%s/%s) 잠재력 %d · %d/%d/%d/%d" % [
			store.names[id], world.cities[store.city_id[id]].name, store.get_age(id, world.today),
			PopulationStore.ROLE_NAMES[store.role[id]], PopulationStore.RANK_NAMES[store.rank[id]],
			store.potential[id], store.leadership[id], store.might[id], store.politics[id], store.admin[id]])
	t += "   ".join(parts)
	return t


## 연간 집계 사전 → 화면용 숫자 4개 (출생, 사망, 결혼, 성인 발현)
func _yearly_values(counts: Dictionary) -> Array:
	return [_comma(counts.births), _comma(counts.deaths), _comma(counts.marriages), _comma(counts.adults)]


func _pct(part: int, whole: int) -> int:
	return 0 if whole == 0 else part * 100 / whole


## 12345 → "12,345"
func _comma(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
