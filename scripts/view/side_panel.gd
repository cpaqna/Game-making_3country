class_name SidePanel
extends VBoxContainer
## 하나로 이어진 지도 오른쪽의 정보 패널입니다. (Phase 4-②)
##
## 위: [내 세력] 고르기, 고른 도시 짧은 요약, [이 도시로] [전국 보기] 버튼
## 아래 탭: 도시 현황(자세한 인구 통계) / 세력(같은 세력 도시·세력 합계 표) / 인재 / 전쟁(WarPanel) / 외교(DiplomacyPanel)
## 글자는 CityReport·RealmReport 가 만들고 (모양은 ReportStyle), 이 패널은 보여 주기만 합니다.
## 무거운 통계(도시 현황, 인재)는 그 탭이 열려 있을 때만 계산합니다.

## 글자 속 도시 이름을 눌렀을 때
signal city_link_clicked(city_id: int)
## [이 도시로] / [전국 보기]
signal fly_requested(city_id: int)
signal fit_requested
## [입체 보기] (아이소메트릭 성 화면 시험판)
signal iso_requested(city_id: int)
## 전쟁 탭에서 전투·군대를 눌렀을 때 (지도 좌표)
signal point_requested(world_pos: Vector2)
## 내 세력을 바꿨을 때
signal player_realm_changed

enum Tab { CITY, REALM, TALENT, WAR, DIPLOMACY }

var game: GameLoop
var player_pick: OptionButton
var brief_label: RichTextLabel
var tabs: TabContainer
var city_label: RichTextLabel
var realm_label: RichTextLabel
var talent_label: RichTextLabel
var war_panel: WarPanel
var diplomacy_panel: DiplomacyPanel
var selected_city := 0


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 6)

	var pick_row := HBoxContainer.new()
	add_child(pick_row)
	var pick_label := Label.new()
	pick_label.text = "내 세력"
	pick_row.add_child(pick_label)
	player_pick = OptionButton.new()
	player_pick.focus_mode = Control.FOCUS_NONE
	player_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_pick.item_selected.connect(_on_player_picked)
	pick_row.add_child(player_pick)

	brief_label = _text_label()
	brief_label.fit_content = true
	brief_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(brief_label)

	var buttons := HBoxContainer.new()
	add_child(buttons)
	buttons.add_child(_button("이 도시로 (두 번 클릭)", func() -> void: fly_requested.emit(selected_city)))
	buttons.add_child(_button("전국 보기", func() -> void: fit_requested.emit()))
	buttons.add_child(_button("입체 보기 (시험)", func() -> void: iso_requested.emit(selected_city)))

	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(func(_t: int) -> void: refresh())
	add_child(tabs)
	city_label = _text_label()
	city_label.name = "도시 현황"
	city_label.meta_clicked.connect(_on_link)  # 길 목록의 도시 이름
	tabs.add_child(city_label)
	realm_label = _text_label()
	realm_label.name = "세력"
	realm_label.meta_clicked.connect(_on_link)
	tabs.add_child(realm_label)
	talent_label = _text_label()
	talent_label.name = "인재"
	tabs.add_child(talent_label)
	war_panel = WarPanel.new()
	war_panel.name = "전쟁"
	war_panel.setup(game)
	war_panel.fly_requested.connect(func(p: Vector2) -> void: point_requested.emit(p))
	tabs.add_child(war_panel)
	diplomacy_panel = DiplomacyPanel.new()
	diplomacy_panel.name = "외교"
	diplomacy_panel.setup(game)
	tabs.add_child(diplomacy_panel)


func _text_label() -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return l


func _button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b


## 세계가 새로 만들어졌을 때
func rebuild() -> void:
	var world := game.world
	player_pick.clear()
	for r in world.realms:
		player_pick.add_item("%s (%s)" % [r.name, r.ruler_name], r.id)
	player_pick.select(player_pick.get_item_index(world.player_realm))
	selected_city = mini(selected_city, world.cities.size() - 1)
	refresh()


func show_city(city_id: int) -> void:
	selected_city = city_id
	diplomacy_panel.city_id = city_id
	diplomacy_panel.pick_realm(game.world.cities[city_id].realm)  # 다른 세력 도시를 누르면 외교 상대로
	refresh()


## 보이는 부분만 다시 씀
func refresh() -> void:
	var world := game.world
	if world == null:
		return
	brief_label.text = CityReport.city_brief(world, selected_city)
	match tabs.current_tab:
		Tab.CITY:
			# 고른 도시 한 곳만 자세히 셈 (30만 명 전체 통계보다 훨씬 가벼움)
			var summaries := PopulationStats.summarize(world, selected_city)
			city_label.text = CityReport.city_text(world, world.cities[selected_city], summaries[selected_city])
		Tab.REALM:
			realm_label.text = RealmReport.realm_text(world, selected_city)
		Tab.TALENT:
			talent_label.text = RealmReport.talent_text(world, selected_city)
		Tab.WAR:
			war_panel.refresh()
		Tab.DIPLOMACY:
			diplomacy_panel.refresh()


## 전쟁 탭을 열고 이 전투를 고름 (지도에서 전투 표시를 눌렀을 때)
func show_battle(wb: WarBattle) -> void:
	tabs.current_tab = Tab.WAR
	war_panel.select_battle(wb)


## 전투 틱마다: 전쟁 탭이 열려 있을 때만 가볍게 다시 씀
func refresh_war() -> void:
	if tabs.current_tab == Tab.WAR:
		war_panel.refresh()


## 글자 속 [url=도시ID] 를 눌렀을 때
func _on_link(meta: Variant) -> void:
	city_link_clicked.emit(int(str(meta)))


func _on_player_picked(index: int) -> void:
	Realms.set_player_realm(game.world, player_pick.get_item_id(index))
	player_realm_changed.emit()
	refresh()
