class_name ExpeditionPanel
extends VBoxContainer
## 출정 창의 내용: 어느 도시가 어느 도시로, 병사 몇 명을 보낼지 고릅니다. (설계서 4-C 전투 전 편제)
##
## 야전: 목표 도시의 병사 전원이 성 밖 들판으로 나와 맞서 싸움
## 공성전: 목표 도시 지도 위에서, 해자를 메우고 성문을 부숴 성안으로 돌입 (수비측은 성벽 위에서 사격)
## [출정] 을 누르면 start_requested 신호만 보내고, 실제 전투는 대시보드가 BattleScreen 에서 시작합니다.

signal start_requested(attacker: int, count: int, defender: int, siege: bool)

var game: GameLoop
var attacker_pick: OptionButton
var defender_pick: OptionButton
var count_box: SpinBox
var mode_pick: OptionButton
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

	grid.add_child(_label("싸움 방식"))
	mode_pick = OptionButton.new()
	mode_pick.add_item("야전 (들판에서 맞섬)", 0)
	mode_pick.add_item("공성전 (해자 매립 → 성문 공격)", 1)
	mode_pick.item_selected.connect(func(_i: int) -> void: _update_info())
	grid.add_child(mode_pick)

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


## 세계가 새로 만들어졌을 때(또는 내 세력이 바뀌었을 때) 도시 목록을 다시 채움
## 출정할 도시 = 내 세력 도시, 공격 목표 = 다른 세력·공백지 도시
func rebuild() -> void:
	var world := game.world
	attacker_pick.clear()
	defender_pick.clear()
	for city in world.cities:
		if city.realm == world.player_realm:
			attacker_pick.add_item(city.name, city.id)
		else:
			defender_pick.add_item("%s (%s)" % [city.name, Realms.realm_name(world, city.realm)], city.id)
	if attacker_pick.item_count > 0:
		attacker_pick.select(0)
	if defender_pick.item_count > 0:
		defender_pick.select(0)
		# 처음엔 길로 이어진 이웃 적 도시를 목표로
		if attacker_pick.item_count > 0:
			for n in world.cities[attacker_pick.get_selected_id()].neighbors:
				var index := defender_pick.get_item_index(n)
				if index >= 0:
					defender_pick.select(index)
					break
	refresh()
	count_box.value = count_box.max_value  # 처음엔 병사 전원


## 창을 열 때마다 병사 수를 최신으로
func refresh() -> void:
	if attacker_pick.item_count == 0 or defender_pick.item_count == 0:
		go_button.disabled = true
		info_label.text = "출정할 내 도시나 공격할 다른 세력 도시가 없습니다."
		return
	var soldiers := _soldiers(attacker_pick.get_selected_id())
	count_box.max_value = maxi(soldiers, GameConfig.EXPEDITION_STEP)
	if count_box.value > count_box.max_value or count_box.value < GameConfig.EXPEDITION_STEP:
		count_box.value = count_box.max_value
	_update_info()


func _update_info() -> void:
	if attacker_pick.item_count == 0 or defender_pick.item_count == 0:
		return
	var a := attacker_pick.get_selected_id()
	var d := defender_pick.get_selected_id()
	var ok := a != d and _soldiers(a) >= GameConfig.EXPEDITION_STEP and _soldiers(d) > 0
	go_button.disabled = not ok
	var world := game.world
	if a == d:
		info_label.text = "같은 도시끼리는 싸울 수 없습니다."
		return
	var road := "길 %d일 거리" % Realms.travel_days(world, a, d) if Realms.has_road(world, a, d) else "길로 바로 이어지지 않은 먼 도시"
	var how := "성 밖 들판에서 맞섭니다." if mode_pick.selected == 0 else \
			"성안에서 지킵니다. 공격측은 해자를 메우고(군수물자 %d 보유) 성문을 부숴야 합니다. 함락하면 금·군수·식량의 %d%%를 빼앗습니다." % [
				int(world.cities[a].goods), int(GameConfig.PLUNDER_RATIO * 100)]
	info_label.text = ("%s 병사 %d명 중 %d명(백인단 %d개)이 출정합니다. (%s, 지금은 행군 없이 바로 싸움. 행군은 다음 단계)\n%s 병사 %d명 전원이 %s\n" +
			"전사자는 인구에서 영구히 사라지고, 끝까지 전장에 남은 패주병은 일부 포로가 되어 이긴 쪽 농민이 됩니다.") % [
		world.cities[a].name, _soldiers(a), int(count_box.value), ceili(count_box.value / GameConfig.UNIT_SIZE), road,
		world.cities[d].name, _soldiers(d), how]


func _on_go() -> void:
	start_requested.emit(attacker_pick.get_selected_id(), int(count_box.value), defender_pick.get_selected_id(), mode_pick.selected == 1)


func _soldiers(city_id: int) -> int:
	return int(game.world.cities[city_id].census.soldiers)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l
