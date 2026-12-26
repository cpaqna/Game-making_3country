class_name ExpeditionPanel
extends VBoxContainer
## 출정 창의 내용: 내 도시의 병사 몇 명을 어느 도시로 보낼지 고릅니다. (Phase 4-③)
##
## [출정!] 을 누르면 군대가 만들어져 길을 따라 실시간으로 행군합니다. (Expedition.dispatch)
##   - 치중대(소 수레)를 데려가면 군량이 넉넉하지만 수레 속도로 느려짐 (Supply)
##   - 가는 길에 다른 세력 군대와 마주치면 그 자리에서 야전
##   - 목표 도시에 닿으면 성을 둘러싸 포위(Blockades), "바로 강습"을 고르면 그 도시 지도 위에서 공성전
##     (병사가 없으면 싸우지 않고 점령)
##   - 이기면 도시를 차지하고 성안에 주둔, 지면 고향으로 퇴각
## 이 패널은 고르고 요청만 합니다. 계산은 Expedition / WarSystem 이 합니다.

## 군대가 떠났을 때 (대시보드가 창을 닫고 지도를 그쪽으로 옮김)
signal dispatched(army: Army)

var game: GameLoop
var attacker_pick: OptionButton
var target_pick: OptionButton
var count_box: SpinBox
var cavalry_box: SpinBox
var archer_box: SpinBox
var train_check: CheckBox
## 도착하면 바로 강습할지 (끄면 먼저 성을 둘러싸 포위, 2026-12-19)
var assault_check: CheckBox
var raid_pick: OptionButton
## 강을 따라 배로 갈지 (RiverMarch, 2026-12-25)
var boat_check: CheckBox
## 막는 남의 나루를 싸워 차지하며 갈지 (사용자 요청 2026-12-26)
var force_check: CheckBox
var info_label: Label
var go_button: Button


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 10)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	add_child(grid)

	grid.add_child(_label("출정할 내 도시"))
	attacker_pick = OptionButton.new()
	attacker_pick.item_selected.connect(func(_i: int) -> void:
		refresh()
		_recommend())
	grid.add_child(attacker_pick)

	grid.add_child(_label("목표 도시"))
	target_pick = OptionButton.new()
	target_pick.item_selected.connect(func(_i: int) -> void: _recommend())
	grid.add_child(target_pick)

	grid.add_child(_label("보낼 병사 수"))
	count_box = SpinBox.new()
	count_box.step = GameConfig.EXPEDITION_STEP
	count_box.min_value = GameConfig.EXPEDITION_STEP
	count_box.custom_minimum_size.x = 160
	count_box.value_changed.connect(func(_v: float) -> void: _update_info())
	grid.add_child(count_box)

	grid.add_child(_label("그중 기병 (말)"))
	cavalry_box = SpinBox.new()
	cavalry_box.step = GameConfig.UNIT_SIZE  # 백인단 단위로 말을 태움
	cavalry_box.min_value = 0
	cavalry_box.custom_minimum_size.x = 160
	cavalry_box.value_changed.connect(func(_v: float) -> void: _update_info())
	grid.add_child(cavalry_box)

	grid.add_child(_label("그중 궁병"))
	archer_box = SpinBox.new()
	archer_box.step = GameConfig.UNIT_SIZE  # 백인단 단위
	archer_box.min_value = 0
	archer_box.custom_minimum_size.x = 160
	archer_box.value_changed.connect(func(_v: float) -> void: _update_info())
	grid.add_child(archer_box)

	grid.add_child(_label("치중대 (소 수레)"))
	train_check = CheckBox.new()
	train_check.text = "함께 감 (군량 넉넉, 대신 수레 속도로 느림)"
	train_check.button_pressed = true
	train_check.focus_mode = Control.FOCUS_NONE
	train_check.toggled.connect(func(_on: bool) -> void: _update_info())
	grid.add_child(train_check)

	grid.add_child(_label("배"))
	boat_check = CheckBox.new()
	boat_check.text = "강을 따라 배로 감 (내려갈 때 빠름)"
	boat_check.focus_mode = Control.FOCUS_NONE
	boat_check.toggled.connect(func(_on: bool) -> void: _update_info())
	force_check = CheckBox.new()
	force_check.focus_mode = Control.FOCUS_NONE
	force_check.toggled.connect(func(_on: bool) -> void: _update_info())
	var boat_row := HBoxContainer.new()
	boat_row.add_child(boat_check)
	boat_row.add_child(force_check)
	grid.add_child(boat_row)

	grid.add_child(_label("성에 닿으면"))
	assault_check = CheckBox.new()
	assault_check.text = "바로 강습 (끄면 성을 둘러싸 굶김. 포위 중에도 전쟁 탭에서 강습 가능)"
	assault_check.button_pressed = false
	assault_check.focus_mode = Control.FOCUS_NONE
	grid.add_child(assault_check)

	grid.add_child(_label("적 수송대를 만나면"))
	raid_pick = OptionButton.new()
	raid_pick.focus_mode = Control.FOCUS_NONE
	raid_pick.add_item("자동 (치중대가 있으면 수레째, 없으면 일부만)", 0)
	for i in Army.RAID_POLICY_NAMES.size():
		raid_pick.add_item(Army.RAID_POLICY_NAMES[i], i + 1)
	grid.add_child(raid_pick)

	info_label = Label.new()
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.custom_minimum_size.x = 560
	add_child(info_label)

	go_button = Button.new()
	go_button.text = "출정!"
	go_button.focus_mode = Control.FOCUS_NONE
	go_button.pressed.connect(_on_go)
	add_child(go_button)


## 세계가 새로 만들어졌을 때(또는 내 세력이 바뀌었을 때) 도시 목록을 다시 채움
## 출정할 도시 = 내 세력 도시, 목표 = 그 밖의 모든 도시 (내 도시면 병력 이동)
func rebuild() -> void:
	var world := game.world
	attacker_pick.clear()
	target_pick.clear()
	for city in world.cities:
		if city.realm == world.player_realm:
			# 군을 현으로 나눈 곳은 집결지 하나로 (흩어진 현 병사를 모아 보냄, Muster)
			if Commandery.base(world, city.id) == city.id:
				attacker_pick.add_item(Commandery.label(world, city.id), city.id)
	for city in world.cities:
		var place := city.name if city.seat < 0 else "%s %s" % [city.commandery, city.name]
		target_pick.add_item("%s (%s)" % [place, Realms.realm_name(world, city.realm)], city.id)
	if attacker_pick.item_count > 0:
		attacker_pick.select(0)
		# 처음엔 길로 이어진 이웃 다른 세력 도시를 목표로
		for c in Commandery.group(world, attacker_pick.get_selected_id()):
			for n in world.cities[c].neighbors:
				if world.cities[n].realm != world.player_realm:
					target_pick.select(target_pick.get_item_index(n))
	refresh()
	count_box.value = count_box.max_value  # 처음엔 병사 전원
	_recommend()


## 창을 열 때마다 병사 수를 최신으로
func refresh() -> void:
	if attacker_pick.item_count == 0:
		go_button.disabled = true
		info_label.text = "출정할 내 도시가 없습니다."
		return
	var soldiers := _soldiers(attacker_pick.get_selected_id())
	count_box.max_value = maxi(soldiers, GameConfig.EXPEDITION_STEP)
	if count_box.value > count_box.max_value or count_box.value < GameConfig.EXPEDITION_STEP:
		count_box.value = count_box.max_value
	_update_info()


## 목표를 고르면 두 보급로(지금 / 막는 나루를 차지했을 때)를 견주어 나은 쪽을 미리 골라 둠 (사용자 요청 2026-12-26)
func _recommend() -> void:
	if attacker_pick.item_count == 0:
		return
	var world := game.world
	var a := attacker_pick.get_selected_id()
	var t := target_pick.get_selected_id()
	var better := a != t and _open_better(Supply.flow_soldiers(world, a, t), Supply.open_flow(world, a, t))
	force_check.set_pressed_no_signal(better)
	boat_check.set_pressed_no_signal(better and RiverMarch.problem(world, a, t, int(count_box.value),
			mini(int(cavalry_box.value), int(count_box.value)), train_check.button_pressed, true) == "")
	_update_info()


func _open_better(now: float, open: Dictionary) -> bool:
	return not open.blocks.is_empty() and open.fed >= maxf(now, 1.0) * GameConfig.OPEN_ROUTE_GAIN


## 도착한 뒤 계속 먹일 수 있는 병사 수: 지금 보급로와, 막는 나루를 차지했을 때
func _supply_text(world: World, a: int, t: int) -> String:
	var now := Supply.flow_soldiers(world, a, t)
	var open := Supply.open_flow(world, a, t)
	var text := "보급로: 수송대가 %s." % ("너무 멀어 닿지 못함" if now < 0.0 else "병사 약 %d명을 계속 먹일 수 있음" % int(now))
	if not open.blocks.is_empty() and open.fed > maxf(now, 0.0):
		var names := PackedStringArray()
		for c in open.blocks:
			names.append(world.cities[c].name)
		text += " 나루 %s을(를) 차지하면 뱃길로 약 %d명까지%s." % [", ".join(names), int(open.fed), " (추천)" if _open_better(now, open) else ""]
	return text


func _update_info() -> void:
	if attacker_pick.item_count == 0:
		return
	var world := game.world
	var a := attacker_pick.get_selected_id()
	var t := target_pick.get_selected_id()
	var count := int(count_box.value)
	var problem := Expedition.problem(world, a, count, t, int(cavalry_box.value), int(archer_box.value))
	if problem == "" and _soldiers(a) < count:
		problem = "%s의 병사는 %d명뿐입니다." % [world.cities[a].name, _soldiers(a)]
	# 막는 나루가 있을 때만 "싸워 차지" 를 고를 수 있음
	var forced := RiverMarch.plan(world, a, t, train_check.button_pressed, true)
	var blocks: Array = forced.get("blocks", [])
	force_check.visible = not blocks.is_empty()
	force_check.text = "막는 나루 %d곳을 싸워 차지하며 감" % blocks.size()
	var force := force_check.visible and force_check.button_pressed
	var river := forced if force else RiverMarch.plan(world, a, t, train_check.button_pressed)
	boat_check.disabled = river.is_empty()
	if river.is_empty():
		boat_check.set_pressed_no_signal(false)
	boat_check.text = "강을 따라 배로 감 " + (("(남의 나루에 막힘)" if force_check.visible else "(이어진 뱃길이나 배 없음)") if river.is_empty() else "(쓸 수 있는 배 %d척)" % river.boats)
	var by_boat := boat_check.button_pressed
	if problem == "" and by_boat:
		problem = RiverMarch.problem(world, a, t, count, mini(int(cavalry_box.value), count), train_check.button_pressed, force)
	go_button.disabled = problem != ""
	if problem != "":
		info_label.text = problem
		return
	var path: Array[int] = river.path if by_boat else Realms.find_path(world, a, t)
	var src := world.cities[a]
	var members := Commandery.group(world, a)
	var horses := 0
	for c in members:
		horses += world.cities[c].horses
	var stock := Commandery.food(world, a)
	var porters := Commandery.porter_carts(world, a)
	cavalry_box.max_value = mini(horses, count)
	var cav := mini(int(cavalry_box.value), mini(horses, count))
	archer_box.max_value = maxi(count - cav, 0)
	var arc := mini(int(archer_box.value), count - cav)
	var need := RiverMarch.needs(river, count, cav, train_check.button_pressed) if by_boat else {}
	var want_carts: int = need.carts if by_boat else (Supply.carts_needed(count, Supply.train_days_for(path, world)) if train_check.button_pressed else 0)
	var carts := mini(want_carts, porters)
	var speed := GameConfig.CART_SPEED_FACTOR if carts > 0 else (GameConfig.CAVALRY_MARCH_FACTOR if cav >= count else 1.0)
	var days := ceili(Realms.path_days(world, path) / speed)
	if by_boat:
		days = ceili(river.days + RiverMarch.waves(need.boats, river.fleet))
	var names := PackedStringArray()
	for i in path.size():
		names.append(("(배) " if by_boat and i > 0 and river.sail[i - 1] == 1 else "") + world.cities[path[i]].name)
	var food_boats: int = need.food_boats if by_boat else 0
	var food := Supply.starting_food(count, carts + roundi(food_boats * GameConfig.BOAT_CAPACITY / GameConfig.CART_CAPACITY), stock)
	var crew: int = carts * GameConfig.CART_CREW + (need.boats * GameConfig.BOAT_CREW if by_boat else 0)
	var daily := GameConfig.FOOD_PER_PERSON_PER_DAY * (count * GameConfig.MARCH_FOOD_MULTIPLIER + crew * GameConfig.CREW_FOOD_MULTIPLIER) \
			+ cav * GameConfig.HORSE_FOOD_PER_DAY
	var horse := ("기병 %d명 (%s 말 %d필 중). 들판에서 빠르고 처음 부딪칠 때 돌격 피해 ×%.1f, 공성전에서는 보병과 같음.%s" % [cav, src.name,
			horses, GameConfig.CAVALRY_CHARGE_MULT, " 모두 기병이라 행군이 빠름." if cav >= count and carts == 0 else ""]) \
			if cav > 0 else "기병 없음 (%s 말 %d필)." % [src.name, horses]
	horse += "\n창병 %d명. 창병은 기병 돌격을 정면에서 막음." % (count - cav) if arc == 0 else "\n궁병 %d명 · 창병 %d명. 궁병은 뒷줄에서 약 %d m 안의 적에게 %d번 일제 사격(화살값 1명당 식량 %.0f), 붙으면 약함. 창병은 기병 돌격을 정면에서 막음." % [
			arc, count - cav - arc, int(GameConfig.ARCHER_RANGE * 87), GameConfig.ARCHER_VOLLEYS, GameConfig.ARCHER_FOOD_EXTRA]
	var target := world.cities[t]
	var what := "내 도시로 병력을 옮깁니다." if target.realm == world.player_realm else \
			"%s 병사 약 %d명이 지킵니다. 병사가 없거나 모자라면 백성이 민병으로 맞서고, 우리가 압도적이면 항복합니다." % [
				target.name, roundi(Intel.believed_soldiers(world, world.player_realm, t))]
	var train := "치중대: 수레 %d대 · 수송인 %d명 (%s 짐꾼으로 꾸릴 수 있는 수레 %d대 중). 병사 휴대 %d일분 + 수레 %d일분." % [carts,
			carts * GameConfig.CART_CREW, src.name, porters, GameConfig.SOLDIER_CARRY_DAYS, GameConfig.TRAIN_DAYS] if carts > 0 else \
			"치중대 없이 빠르게 갑니다. 병사가 들고 가는 %d일분뿐이라 오래 버티지 못합니다." % GameConfig.SOLDIER_CARRY_DAYS
	if by_boat:
		train = "배 %d척 · 사공 %d명: %s 나루에서 탐. 배가 모이는 데 약 %d일.%s%s" % [need.boats, need.boats * GameConfig.BOAT_CREW,
				world.cities[river.port].name, ceili(RiverMarch.gather_days(river, world, need.boats)),
				" 군량은 그중 %d척에 싣습니다." % food_boats if food_boats > 0 else (" 수레 %d대를 싣고 가서 내린 뒤 끌고 갑니다." % carts if carts > 0 else ""),
				" 물러날 때도 배가 빠르면 배로 돌아옵니다." if river.all_boat else " 내린 뒤에는 배가 돌아가므로 물러날 때는 걸어옵니다."]
		if force:
			train += _blocks_text(world, blocks)
	info_label.text = ("%s 병사 %d명 중 %d명(백인단 %d개) 출정. 비용 식량 %d (%s 군주 식량 %d).\n길: %s (약 %d일)\n%s\n%s\n군량 %d (약 %d일분). 군량이 %d일분 아래로 줄면 가까운 내 도시에서 수송대가 찾아옵니다.\n%s\n" +
			"가는 길에 다른 세력 군대와 마주치면 그 자리에서 야전. 이기면 도시를 차지하고 주둔, 지면 고향으로 퇴각합니다.") % [
		src.name, _soldiers(a), count, ceili(count / float(GameConfig.UNIT_SIZE)),
		int(Expedition.cost_at(world, a, count, cav, arc)), src.name, int(stock), " → ".join(names), days,
		horse, _muster_text(world, a, count) + train, int(food), int(food / maxf(daily, 1.0)), GameConfig.SUPPLY_REORDER_DAYS, _supply_text(world, a, t) + "\n" + what]


func _on_go() -> void:
	var army := Expedition.dispatch(game.world, attacker_pick.get_selected_id(), int(count_box.value), target_pick.get_selected_id(),
			train_check.button_pressed, raid_pick.get_selected_id() - 1, int(cavalry_box.value), int(archer_box.value),
			assault_check.button_pressed, boat_check.button_pressed, force_check.visible and force_check.button_pressed)
	if army != null:
		dispatched.emit(army)
	else:
		info_label.text = "출정하지 못했습니다."


## 싸워 차지할 나루 목록과 지키는 병사 어림
func _blocks_text(world: World, blocks: Array) -> String:
	var parts := PackedStringArray()
	for c in blocks:
		var believed := Intel.believed_soldiers(world, world.player_realm, c)
		parts.append("%s(약 %d명)" % [world.cities[c].name, roundi(believed + Militia.believed_extra(world.cities[c], believed))])
	return "\n막는 나루: %s. 닿는 대로 %s해 차지하고, 저마다 수비대를 남긴 뒤 계속 갑니다. 싸우는 날은 위 일수에 안 들어 있습니다." % [", ".join(parts),
			"강습" if assault_check.button_pressed else "포위"]


func _soldiers(city_id: int) -> int:
	return Commandery.soldiers(game.world, city_id)


## 흩어진 현 병사를 모으는 데 걸리는 날과, 그동안 현에 남는 병사 (한 성이면 빈 글자)
func _muster_text(world: World, base_id: int, count: int) -> String:
	var members := Commandery.group(world, base_id)
	if members.size() < 2:
		return ""
	return "집결: 병사가 현 %d곳에 흩어져 있어 %s에 모이는 데 약 %d일 걸립니다. 떠나면 현들에 모두 합쳐 %d명만 남습니다.\n" % [
			members.size(), world.cities[base_id].name, Muster.days(world, base_id, members), maxi(_soldiers(base_id) - count, 0)]


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l
