class_name MapScreen
extends VBoxContainer
## "지도" 화면: 도시 고르기 버튼 + 건설 도구 + 공사 현황 + 탑뷰 지도 + 범례.
## 화면은 지도 데이터를 직접 바꾸지 않고, 착공·취소는 ConstructionSystem 에 요청만 합니다.

var game: GameLoop
var city_buttons: Array[Button] = []
var info_label: Label
var summary_label: Label
var view: MapView
var palette: BuildPalette
var build_label: Label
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

	palette = BuildPalette.new()
	add_child(palette)
	palette.setup(game.time)
	palette.tool_changed.connect(func(_t: int) -> void: _update_build_label(""))
	build_label = Label.new()
	add_child(build_label)
	game.days_advanced.connect(_on_days_advanced)

	view = MapView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.tile_hovered.connect(_on_tile_hovered)
	view.tile_clicked.connect(_on_tile_clicked)
	view.resized.connect(func() -> void:
		view.center_view()
		view.queue_redraw())
	add_child(view)

	var legend := Label.new()
	legend.text = "조작: 마우스 휠 확대/축소, 오른쪽 버튼 끌기 이동, 왼쪽 클릭 착공   |   반투명 칸 = 공사 중 (아래 초록 막대 = 진행도)   |   글자: 태=태수부 병=병영 창=군창 공=공방 주=이방(주거) 학=학당 문=성문 시=관시 나=나루터 오=오벽   |   노란 칸=농경지, 갈색 테두리=판축성벽, 파란 고리=해자"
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
	_update_build_label("")


## 지도 위 구조물 칸 수 요약
func _summary_text(city: CityData) -> String:
	var counts := city.map.count_structures()
	var parts := PackedStringArray()
	for s in [CityMap.Structure.WALL, CityMap.Structure.MOAT, CityMap.Structure.HOUSING,
			CityMap.Structure.BARRACKS, CityMap.Structure.WORKSHOP, CityMap.Structure.SCHOOL,
			CityMap.Structure.MARKET, CityMap.Structure.FARMLAND, CityMap.Structure.DOCK, CityMap.Structure.MANOR]:
		parts.append("%s %d" % [CityMap.STRUCTURE_NAMES[s], counts.get(s, 0)])
	parts.append("올해 완공 %d칸" % city.this_year.built)
	var text := "%s 지도 (%d×%d칸, 내성 %d×%d)   " % [city.name, city.map.width, city.map.height,
			city.map.wall_radius * 2 - 1, city.map.wall_radius * 2 - 1] + "  ".join(parts)
	# 둘째 줄: 건물 효과와 모자란 건물 경고
	text += "\n" + FacilityText.summary(city) + "\n" + FacilityText.summary2(city)
	var warns := FacilityText.warnings(city)
	if not warns.is_empty():
		text += "   ⚠ " + " / ".join(warns)
	return text


func _on_tile_hovered(x: int, y: int) -> void:
	var m := view.map
	if m == null or not m.in_bounds(x, y):
		info_label.text = ""
		return
	var where := "성안" if m.is_inside_wall(x, y) else "성 밖"
	info_label.text = "(%d, %d)  %s · 지형 %s · %s" % [x, y, where,
			CityMap.TERRAIN_NAMES[m.get_terrain(x, y)], CityMap.STRUCTURE_NAMES[m.get_structure(x, y)]]



## 하루가 지나면 공사 진행 막대와 현황 글자를 갱신
func _on_days_advanced() -> void:
	if not is_visible_in_tree():
		return
	view.queue_redraw()
	summary_label.text = _summary_text(game.world.cities[current_city])
	_update_build_label("")


## 지도 칸을 누르면: 건설 도구면 착공, 취소 도구면 공사 취소
func _on_tile_clicked(x: int, y: int) -> void:
	var tool := palette.tool
	if tool == BuildPalette.NO_TOOL:
		return
	var message := ""
	if tool == BuildPalette.CANCEL_TOOL:
		var ok := ConstructionSystem.cancel(game.world, current_city, x, y)
		message = "공사를 취소했습니다 (비용 절반 반환)." if ok else "공사 중인 칸이 아닙니다."
	elif tool == BuildPalette.DEMOLISH_TOOL:
		var name: String = CityMap.STRUCTURE_NAMES[view.map.get_structure(x, y)] if view.map.in_bounds(x, y) else ""
		var problem := ConstructionSystem.demolish(game.world, current_city, x, y)
		message = problem if problem != "" else "%s 철거." % name
		summary_label.text = _summary_text(game.world.cities[current_city])
	else:
		var problem := ConstructionSystem.order(game.world, current_city, x, y, tool)
		message = problem if problem != "" else "%s 착공!" % BuildingCatalog.info(tool).name
	view.queue_redraw()
	_update_build_label(message)


## 공사 현황 한 줄: 현장 수, 하루 작업력, 예상 일수, 남은 금·군수 (+ 방금 한 일의 결과)
func _update_build_label(message: String) -> void:
	var city := game.world.cities[current_city]
	var days := ConstructionSystem.estimated_days(city)
	var text := "공사 현장 %d곳 · 역부 %d명 · 하루 작업력 %.0f · 모두 끝나기까지 약 %s · 금 %d · 군수 %d" % [
		city.map.site_queue.size(), city.census.laborers, city.census.labor_power * GameConfig.WORK_PER_LABOR_POINT,
		("%d일" % days) if days >= 0 else "?", int(city.gold), int(city.goods)]
	if palette.tool == BuildPalette.NO_TOOL:
		text += "   |   건물 버튼을 고른 뒤 지도 칸을 누르면 착공 (건설 모드 동안 일시정지)"
	if message != "":
		text += "   |   " + message
	build_label.text = text


## 지도 화면을 떠날 때 건설 모드를 끝냄 (일시정지 해제)
func leave() -> void:
	palette.select_tool(BuildPalette.NO_TOOL)
