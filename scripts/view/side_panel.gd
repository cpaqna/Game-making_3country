class_name SidePanel
extends PanelContainer
## 하나로 이어진 지도 오른쪽의 정보창입니다. (Phase 4-②, 새 디자인 2026-12-29)
##
## 위: 고른 도시 요약 (이름·세력, 큰 숫자 넷, 경고) 과 [성 안 보기]·[전국 지도] 버튼
## 아래 탭: 도시(다스림·군사·곡식·인구) / 세력(거느린 성·세력 비교) / 인재 / 전쟁(WarPanel) / 외교(DiplomacyPanel)
## 내용 조각은 CityReport·RealmReport 가 만들고 InfoSheet 가 그립니다. 이 창은 보여 주기만 합니다.
## 내 세력 고르기(player_pick)는 여기서 만들지만 Dashboard 가 군주 명패(TimeBar)에 놓습니다.
## 무거운 통계(도시, 인재)는 그 탭이 열려 있을 때만 계산합니다.

## 도시 이름을 눌렀을 때
signal city_link_clicked(city_id: int)
## 세력 탭에서 성이나 세력(수도)을 눌렀을 때: 성 안이 아니라 전국 지도에서 그 성을 가운데로 (사용자 요청 2027-01-02)
signal map_link_clicked(city_id: int)
## [성 안 보기] / [전국 지도]
signal fly_requested(city_id: int)
signal fit_requested
## 전쟁 탭에서 전투·군대를 눌렀을 때 (지도 좌표)
signal point_requested(world_pos: Vector2)
## 내 세력을 바꿨을 때
signal player_realm_changed

enum Tab { CITY, REALM, TALENT, WAR, DIPLOMACY }

## 정보창 너비 (픽셀). 표의 숫자 칸이 붙지 않을 만큼
const WIDTH := 500

var game: GameLoop
var player_pick: OptionButton
var brief: InfoSheet
var tabs: TabContainer
var city_sheet: InfoSheet
var realm_sheet: InfoSheet
var talent_sheet: InfoSheet
var war_panel: WarPanel
var diplomacy_panel: DiplomacyPanel
var selected_city := 0


func setup(p_game: GameLoop) -> void:
	game = p_game
	custom_minimum_size.x = WIDTH
	var edge := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 6)
	add_child(edge)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	edge.add_child(box)
	player_pick = OptionButton.new()
	player_pick.focus_mode = Control.FOCUS_NONE
	player_pick.tooltip_text = "내가 다스릴 세력"
	player_pick.item_selected.connect(_on_player_picked)

	brief = InfoSheet.new()
	box.add_child(brief)
	# 버튼은 도시 이름 오른쪽 빈 자리에 겹쳐 놓음
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	buttons.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	buttons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	buttons.offset_right = -InfoSheet.PAD
	buttons.offset_top = 18
	brief.add_child(buttons)
	buttons.add_child(_button("성 안 보기", func() -> void: fly_requested.emit(selected_city)))
	buttons.add_child(_button("전국 지도", func() -> void: fit_requested.emit()))

	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(func(_t: int) -> void: refresh())
	box.add_child(tabs)
	city_sheet = _add_sheet("도시", city_link_clicked)
	realm_sheet = _add_sheet("세력", map_link_clicked)
	talent_sheet = _add_sheet("인재", city_link_clicked)
	war_panel = WarPanel.new()
	war_panel.name = "전쟁"
	war_panel.setup(game)
	war_panel.fly_requested.connect(func(p: Vector2) -> void: point_requested.emit(p))
	tabs.add_child(war_panel)
	diplomacy_panel = DiplomacyPanel.new()
	diplomacy_panel.name = "외교"
	diplomacy_panel.setup(game)
	tabs.add_child(diplomacy_panel)


## 종이 한 장짜리 탭
func _add_sheet(tab_name: String, on_link: Signal) -> InfoSheet:
	var sheet := InfoSheet.new()
	sheet.link_clicked.connect(func(key: String) -> void: on_link.emit(int(key)))
	var scroll := sheet.scrolled()
	scroll.name = tab_name
	tabs.add_child(scroll)
	return sheet


func _button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(on_pressed)
	return b


## 세계가 새로 만들어졌을 때
func rebuild() -> void:
	var world := game.world
	player_pick.clear()
	for r in world.realms:
		player_pick.add_item(r.name, r.id)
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
	brief.set_blocks(CityReport.city_brief(world, selected_city))
	match tabs.current_tab:
		Tab.CITY:
			# 고른 도시 한 곳만 자세히 셈 (30만 명 전체 통계보다 훨씬 가벼움)
			var summaries := PopulationStats.summarize(world, selected_city)
			city_sheet.set_blocks(CityReport.city_text(world, world.cities[selected_city], summaries[selected_city]))
		Tab.REALM:
			realm_sheet.set_blocks(RealmReport.realm_text(world, selected_city))
		Tab.TALENT:
			talent_sheet.set_blocks(RealmReport.talent_text(world, selected_city))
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


func _on_player_picked(index: int) -> void:
	Realms.set_player_realm(game.world, player_pick.get_item_id(index))
	player_realm_changed.emit()
	refresh()
