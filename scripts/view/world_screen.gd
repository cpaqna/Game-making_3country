class_name WorldScreen
extends HBoxContainer
## "전국 지도" 화면: 왼쪽은 지도(WorldMapView), 오른쪽은 고른 도시·세력 정보와 버튼. (Phase 4-①)
##
## - 도시를 한 번 누르면 고르기, 두 번 누르면 그 도시의 현황(대시보드)으로 들어감
## - [도시 현황 보기] [도시 지도 보기] 버튼은 신호만 보내고, 화면 전환은 대시보드가 합니다.
## - [내 세력] 을 바꾸면 Realms.set_player_realm 으로 요청만 합니다. (화면은 데이터를 직접 고치지 않음)

## 도시를 골랐을 때 (대시보드가 "지금 보는 도시"로 기억)
signal city_selected(city_id: int)
## 도시 현황(대시보드) / 도시 지도로 들어가기
signal open_dashboard_requested(city_id: int)
signal open_city_map_requested(city_id: int)
## 플레이어 세력이 바뀌었을 때 (내정·출정 창 다시 만들기)
signal player_realm_changed

var game: GameLoop
var view: WorldMapView
var info_label: RichTextLabel
var realm_label: RichTextLabel
var player_pick: OptionButton
var selected_city := 0


func setup(p_game: GameLoop) -> void:
	game = p_game
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)

	view = WorldMapView.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.size_flags_stretch_ratio = 2.2
	view.city_clicked.connect(select_city)
	view.city_opened.connect(func(c: int) -> void:
		select_city(c)
		open_dashboard_requested.emit(c))
	view.city_hovered.connect(func(c: int) -> void: _show_city_info(c if c >= 0 else selected_city))
	add_child(view)

	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	add_child(side)

	var pick_row := HBoxContainer.new()
	side.add_child(pick_row)
	var pick_label := Label.new()
	pick_label.text = "내 세력"
	pick_row.add_child(pick_label)
	player_pick = OptionButton.new()
	player_pick.focus_mode = Control.FOCUS_NONE
	player_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_pick.item_selected.connect(_on_player_picked)
	pick_row.add_child(player_pick)

	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	side.add_child(info_label)

	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	buttons.add_child(_make_button("도시 현황 보기", func() -> void: open_dashboard_requested.emit(selected_city)))
	buttons.add_child(_make_button("도시 지도 보기", func() -> void: open_city_map_requested.emit(selected_city)))

	realm_label = RichTextLabel.new()
	realm_label.bbcode_enabled = true
	realm_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(realm_label)

	var help := Label.new()
	help.text = "도시를 누르면 정보, 두 번 누르면 도시 현황으로 들어갑니다. 금색 테두리 = 내 세력 도시, 선 위 숫자 = 행군 일수."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(help)
	game.days_advanced.connect(_on_days_advanced)


func _make_button(text: String, on_pressed: Callable) -> Button:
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
	view.show_world(world)
	selected_city = mini(selected_city, world.cities.size() - 1)
	select_city(selected_city)


func select_city(city_id: int) -> void:
	selected_city = city_id
	view.selected_city = city_id
	view.queue_redraw()
	_show_city_info(city_id)
	city_selected.emit(city_id)


func refresh() -> void:
	if game.world == null:
		return
	view.queue_redraw()
	_show_city_info(selected_city)
	realm_label.text = _realm_table()


func _on_days_advanced() -> void:
	if is_visible_in_tree():
		refresh()


func _on_player_picked(index: int) -> void:
	Realms.set_player_realm(game.world, player_pick.get_item_id(index))
	player_realm_changed.emit()
	refresh()


## 오른쪽 위: 도시 하나의 요약 (인구 조사 값이라 가벼움)
func _show_city_info(city_id: int) -> void:
	var world := game.world
	if world == null or city_id < 0:
		return
	var city := world.cities[city_id]
	var color := Realms.realm_color(world, city.realm).to_html(false)
	var t := "[font_size=22][b]%s[/b][/font_size]  [color=#%s]■[/color] %s\n" % [
		city.name, color, Realms.realm_name(world, city.realm)]
	t += "%s\n" % city.description
	if city.historical_population > 0:
		t += "[color=#bbbbbb]실제 %s 인구 %s명 (140년 호구 조사)[/color]\n" % [city.commandery, _comma(city.historical_population)]
	t += "인구 %s · 병사 %s · 성인 %s\n" % [_comma(city.census.population), _comma(city.census.soldiers), _comma(city.census.adults)]
	t += "식량 %s (비축 %d일) · 군수 %s · 금 %s\n" % [_comma(int(city.food)), int(city.food_reserve_days()),
		_comma(int(city.goods)), _comma(int(city.gold))]
	t += "치안 %d · 교화도 %d · 무기 %s\n" % [int(city.security), int(city.education), Arms.stock_text(city.arms.weapon)]
	var roads := PackedStringArray()
	for n in city.neighbors:
		roads.append("%s %d일" % [world.cities[n].name, Realms.travel_days(world, city.id, n)])
	t += "길: " + ", ".join(roads)
	info_label.text = t


## 오른쪽 아래: 세력별 합계 표
func _realm_table() -> String:
	var world := game.world
	var t := "[b]세력 현황[/b]\n[table=5]"
	for h in ["세력 (군주)", "도시", "인구", "병사", "식량"]:
		t += "[cell][b]%s[/b]  [/cell]" % h
	for r in world.realms:
		var s := Realms.totals(world, r.id)
		var mark := " ★" if r.id == world.player_realm else ""
		t += "[cell][color=#%s]■[/color] %s%s  [/cell]" % [r.color.to_html(false), r.name, mark]
		t += "[cell]%d  [/cell][cell]%s  [/cell][cell]%s  [/cell][cell]%s[/cell]" % [
			s.cities, _comma(s.population), _comma(s.soldiers), _comma(int(s.food))]
	t += "[/table]\n"
	var r_id := world.cities[selected_city].realm
	t += "\n[b]%s 군주[/b]: %s" % [Realms.realm_name(world, r_id), Realms.ruler_text(world, r_id)]
	return t


## 12345 → "12,345"
static func _comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
