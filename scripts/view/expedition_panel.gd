class_name ExpeditionPanel
extends VBoxContainer
## 출정 창의 내용: 어느 도시가 어느 도시로, 병사 몇 명을 보낼지 고릅니다. (설계서 4-C 전투 전 편제)
##
## 지금(3-②)은 야전만 있습니다. 목표 도시의 병사 전원이 성 밖으로 나와 맞서 싸웁니다.
## [출정] 을 누르면 start_requested 신호만 보내고, 실제 전투는 대시보드가 BattleScreen 에서 시작합니다.

signal start_requested(attacker: int, count: int, defender: int)

var game: GameLoop
var attacker_pick: OptionButton
var defender_pick: OptionButton
var count_box: SpinBox
var info_label: Label
var go_button: Button


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 10)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	add_child(grid)

	grid.add_child(_label("출정할 도시"))
	attacker_pick = OptionButton.new()
	attacker_pick.item_selected.connect(func(_i: int) -> void: refresh())
	grid.add_child(attacker_pick)

	grid.add_child(_label("공격 목표"))
	defender_pick = OptionButton.new()
	defender_pick.item_selected.connect(func(_i: int) -> void: refresh())
	grid.add_child(defender_pick)

	grid.add_child(_label("보낼 병사 수"))
	count_box = SpinBox.new()
	count_box.step = GameConfig.EXPEDITION_STEP
	count_box.min_value = GameConfig.EXPEDITION_STEP
	count_box.custom_minimum_size.x = 160
	count_box.value_changed.connect(func(_v: float) -> void: _update_info())
	grid.add_child(count_box)

	info_label = Label.new()
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.custom_minimum_size.x = 520
	add_child(info_label)

	go_button = Button.new()
	go_button.text = "출정!"
	go_button.focus_mode = Control.FOCUS_NONE
	go_button.pressed.connect(_on_go)
	add_child(go_button)


## 세계가 새로 만들어졌을 때 도시 목록을 다시 채움
func rebuild() -> void:
	attacker_pick.clear()
	defender_pick.clear()
	for city in game.world.cities:
		attacker_pick.add_item(city.name, city.id)
		defender_pick.add_item(city.name, city.id)
	attacker_pick.select(0)
	defender_pick.select(mini(1, game.world.cities.size() - 1))
	refresh()
	count_box.value = count_box.max_value  # 처음엔 병사 전원


## 창을 열 때마다 병사 수를 최신으로
func refresh() -> void:
	var soldiers := _soldiers(attacker_pick.get_selected_id())
	count_box.max_value = maxi(soldiers, GameConfig.EXPEDITION_STEP)
	if count_box.value > count_box.max_value or count_box.value < GameConfig.EXPEDITION_STEP:
		count_box.value = count_box.max_value
	_update_info()


func _update_info() -> void:
	var a := attacker_pick.get_selected_id()
	var d := defender_pick.get_selected_id()
	var ok := a != d and _soldiers(a) >= GameConfig.EXPEDITION_STEP and _soldiers(d) > 0
	go_button.disabled = not ok
	var world := game.world
	if a == d:
		info_label.text = "같은 도시끼리는 싸울 수 없습니다."
		return
	info_label.text = ("%s 병사 %d명 중 %d명(백인단 %d개)이 출정합니다.\n%s 병사 %d명 전원이 성 밖 들판에서 맞섭니다. (공성전은 다음 단계)\n" +
			"전사자는 인구에서 영구히 사라지고, 끝까지 전장에 남은 패주병은 일부 포로가 되어 이긴 쪽 농민이 됩니다.") % [
		world.cities[a].name, _soldiers(a), int(count_box.value), ceili(count_box.value / GameConfig.UNIT_SIZE),
		world.cities[d].name, _soldiers(d)]


func _on_go() -> void:
	start_requested.emit(attacker_pick.get_selected_id(), int(count_box.value), defender_pick.get_selected_id())


func _soldiers(city_id: int) -> int:
	return int(game.world.cities[city_id].census.soldiers)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l
