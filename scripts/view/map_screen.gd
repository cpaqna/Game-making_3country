class_name MapScreen
extends VBoxContainer
## "지도" 화면: 도시 고르기 버튼 + 칸 정보 + 탑뷰 지도 + 범례.
## 화면만 담당하며 지도 데이터를 바꾸지 않습니다.

var game: GameLoop
var city_buttons: Array[Button] = []
var info_label: Label
var summary_label: Label
var view: MapView
var current_city := 0


func setup(p_game: GameLoop) -> void:
	game = p_game
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)

	var top := HBoxContainer.new()
	add_child(top)
	for i in 3:
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(select_city.bind(i))
		top.add_child(b)
		city_buttons.append(b)
	var center_button := Button.new()
	center_button.text = "성 가운데로"
	center_button.focus_mode = Control.FOCUS_NONE
	center_button.pressed.connect(func() -> void:
		view.center_view()
		view.queue_redraw())
	top.add_child(center_button)
	info_label = Label.new()
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info_label)

	summary_label = Label.new()
	add_child(summary_label)

	view = MapView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.tile_hovered.connect(_on_tile_hovered)
	view.resized.connect(func() -> void:
		view.center_view()
		view.queue_redraw())
	add_child(view)

	var legend := Label.new()
	legend.text = "조작: 마우스 휠 확대/축소, 오른쪽 버튼 끌기 이동   |   글자: 태=태수부 병=병영 창=군창 공=공방 주=이방(주거) 학=학당 문=성문 시=관시 나=나루터 오=오벽   |   노란 칸=농경지, 갈색 테두리=판축성벽, 파란 고리=해자"
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(legend)


## 세계가 새로 만들어졌을 때 호출
func rebuild() -> void:
	for i in city_buttons.size():
		city_buttons[i].visible = i < game.world.cities.size()
		if city_buttons[i].visible:
			city_buttons[i].text = game.world.cities[i].name
	select_city(mini(current_city, game.world.cities.size() - 1))


func select_city(i: int) -> void:
	current_city = i
	for j in city_buttons.size():
		city_buttons[j].button_pressed = j == i
	var city := game.world.cities[i]
	view.show_map(city.map)
	summary_label.text = _summary_text(city)
	info_label.text = ""


## 지도 위 구조물 칸 수 요약
func _summary_text(city: CityData) -> String:
	var counts := city.map.count_structures()
	var parts := PackedStringArray()
	for s in [CityMap.Structure.WALL, CityMap.Structure.MOAT, CityMap.Structure.HOUSING,
			CityMap.Structure.BARRACKS, CityMap.Structure.WORKSHOP, CityMap.Structure.SCHOOL,
			CityMap.Structure.MARKET, CityMap.Structure.FARMLAND, CityMap.Structure.DOCK, CityMap.Structure.MANOR]:
		parts.append("%s %d" % [CityMap.STRUCTURE_NAMES[s], counts.get(s, 0)])
	return "%s 지도 (%d×%d칸, 내성 %d×%d)   " % [city.name, city.map.width, city.map.height,
			city.map.wall_radius * 2 - 1, city.map.wall_radius * 2 - 1] + "  ".join(parts)


func _on_tile_hovered(x: int, y: int) -> void:
	var m := view.map
	if m == null or not m.in_bounds(x, y):
		info_label.text = ""
		return
	var where := "성안" if m.is_inside_wall(x, y) else "성 밖"
	info_label.text = "(%d, %d)  %s · 지형 %s · %s" % [x, y, where,
			CityMap.TERRAIN_NAMES[m.get_terrain(x, y)], CityMap.STRUCTURE_NAMES[m.get_structure(x, y)]]
