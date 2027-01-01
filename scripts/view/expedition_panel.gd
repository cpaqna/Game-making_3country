class_name ExpeditionPanel
extends HBoxContainer
## 출정 창의 내용: 내 도시의 병사 몇 명을 어느 도시로 보낼지 고릅니다. (Phase 4-③)
##
## [출정!] 을 누르면 군대가 만들어져 길을 따라 실시간으로 행군합니다. (Expedition.dispatch)
##   - 치중대(소 수레)를 데려가면 군량이 넉넉하지만 수레 속도로 느려짐 (Supply)
##   - 가는 길에 다른 세력 군대와 마주치면 그 자리에서 야전
##   - 목표 도시에 닿으면 성을 둘러싸 포위(Blockades), "바로 강습"을 고르면 그 도시 지도 위에서 공성전
##     (병사가 없으면 싸우지 않고 점령)
##   - 이기면 도시를 차지하고 성안에 주둔, 지면 고향으로 퇴각
## 이 패널은 고르고 요청만 합니다. 계산은 Expedition / WarSystem 이 합니다.

const S := preload("res://scripts/view/report_style.gd")

## 군대가 떠났을 때 (대시보드가 창을 닫고 지도를 그쪽으로 옮김)
signal dispatched(army: Army)

var game: GameLoop
var attacker_pick: OptionButton
var target_pick: OptionButton
var count_box: SpinBox
var cavalry_box: SpinBox
## 군을 이끌 장군 (BattleCommand.candidates, 첫 줄 = 알아서)
var general_pick: OptionButton
var archer_box: SpinBox
var train_check: CheckBox
## 도착하면 바로 강습할지 (끄면 먼저 성을 둘러싸 포위, 2026-12-19)
var assault_check: CheckBox
var raid_pick: OptionButton
## 강을 따라 배로 갈지 (RiverMarch, 2026-12-25)
var boat_check: CheckBox
## 막는 남의 나루를 싸워 차지하며 갈지 (사용자 요청 2026-12-26)
var force_check: CheckBox
var sheet: InfoSheet
var go_button: Button


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 28)
	# 왼쪽 = 고르는 칸, 오른쪽 = 고른 대로 보냈을 때 어떻게 되는지 (새 디자인 2026-12-29)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 20)
	add_child(left)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	left.add_child(grid)

	grid.add_child(_label("떠나는 성"))
	attacker_pick = OptionButton.new()
	attacker_pick.item_selected.connect(func(_i: int) -> void:
		refresh()
		_recommend())
	grid.add_child(attacker_pick)

	grid.add_child(_label("목표"))
	target_pick = OptionButton.new()
	target_pick.item_selected.connect(func(_i: int) -> void: _recommend())
	grid.add_child(target_pick)

	grid.add_child(_label("병사"))
	count_box = SpinBox.new()
	count_box.step = GameConfig.EXPEDITION_STEP
	count_box.min_value = GameConfig.EXPEDITION_STEP
	count_box.custom_minimum_size.x = 160
	count_box.value_changed.connect(func(_v: float) -> void: _update_info())
	grid.add_child(count_box)

	grid.add_child(_label("총지휘"))
	general_pick = OptionButton.new()
	general_pick.focus_mode = Control.FOCUS_NONE
	general_pick.tooltip_text = "데려갈 장군이나 천인장을 고릅니다. 장군은 최대 5천 명, 천인장은 1천 명의 전투력·사기·대열에 통솔이 미칩니다.\n장군 계급이 아니면 장군 자리는 맡지 못하고 천인장으로 지휘합니다. 쓰러지면 거느린 부대가 모두 흔들립니다"
	grid.add_child(general_pick)

	grid.add_child(_label("그중 기병"))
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

	grid.add_child(_label("치중대"))
	train_check = CheckBox.new()
	train_check.text = "수레와 함께 감"
	train_check.tooltip_text = "군량이 넉넉해지지만 수레 속도로 느려집니다"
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
	var boat_row := VBoxContainer.new()
	boat_row.add_child(boat_check)
	boat_row.add_child(force_check)
	grid.add_child(boat_row)

	grid.add_child(_label("성에 닿으면"))
	assault_check = CheckBox.new()
	assault_check.text = "바로 강습"
	assault_check.tooltip_text = "끄면 성을 둘러싸 굶깁니다. 포위 중에도 전쟁 탭에서 강습할 수 있습니다"
	assault_check.button_pressed = false
	assault_check.focus_mode = Control.FOCUS_NONE
	grid.add_child(assault_check)

	grid.add_child(_label("적 수송대"))
	raid_pick = OptionButton.new()
	raid_pick.focus_mode = Control.FOCUS_NONE
	raid_pick.add_item("알아서 (수레가 있으면 통째로)", 0)
	for i in Army.RAID_POLICY_NAMES.size():
		raid_pick.add_item(Army.RAID_POLICY_NAMES[i], i + 1)
	grid.add_child(raid_pick)

	go_button = Button.new()
	go_button.text = "출정!"
	UiTheme.make_primary(go_button)
	go_button.focus_mode = Control.FOCUS_NONE
	go_button.pressed.connect(_on_go)
	left.add_child(go_button)
	sheet = InfoSheet.new()
	var scroll := sheet.scrolled()
	scroll.custom_minimum_size = Vector2(560, 520)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)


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
		sheet.set_blocks([S.alert("출정할 내 성이 없습니다", false)])
		return
	_fill_generals(attacker_pick.get_selected_id())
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
func _supply_row(world: World, a: int, t: int, count: int) -> Dictionary:
	var now := Supply.flow_soldiers(world, a, t)
	var open := Supply.open_flow(world, a, t)
	var sub := ""
	if not open.blocks.is_empty() and open.fed > maxf(now, 0.0):
		var names := PackedStringArray()
		for c in open.blocks:
			names.append(world.cities[c].name)
		sub = "나루 %s을(를) 차지하면 뱃길로 약 %s명까지%s" % [", ".join(names), S.comma(int(open.fed)), " (추천)" if _open_better(now, open) else ""]
	return S.row("보급로", "너무 멀어 닿지 못함" if now < 0.0 else "약 %s명" % S.comma(int(now)), sub, {"tone": "bad" if now < count else "", "tip": "수송대가 도착한 뒤에도 계속 먹일 수 있는 병사"})


## 수송대가 지날 길 곁의 적 성: 지나치면 그 성 병사가 수송대를 덮침 (ConvoyRaids, 2027-01-01). 없으면 빈 배열
func _raid_rows(world: World, a: int, t: int) -> Array:
	var route := SupplyRoute.plan(world, t, world.player_realm)
	var from := -1
	for c in Commandery.group(world, a):
		if c != t and route.best_mode(c) >= 0 and (from < 0 or route.best_days(c) < route.best_days(from)):
			from = c
	if from < 0:
		return []
	var leg := route.leg(from, route.best_mode(from))
	var foes := ConvoyRaids.threats(world, leg.path, world.player_realm, leg.boat)
	foes.erase(t)  # 목표 성은 둘러싸여 나오지 못함
	if foes.is_empty():
		return []
	var names := PackedStringArray()
	var total := 0
	for c: int in foes:
		total += foes[c]
		if names.size() < 4:
			names.append(world.cities[c].name)
	return [S.row("보급로 곁의 적 성", "%d곳" % foes.size(), "%s%s · 병사 약 %s명" % [", ".join(names), " 등" if foes.size() > names.size() else "", S.comma(total)],
		{"tone": "warn", "tip": "그냥 지나치면 성안 병사가 나와 수송대를 덮칩니다.\n먼저 빼앗거나, 군대를 보내 에워싸거나, 내정 창의 [수송대 호위]로 병사를 딸려 보내세요"})]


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
		sheet.set_blocks([S.alert(problem, false)])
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
	var food_days := int(food / maxf(daily, 1.0))
	var target := world.cities[t]
	var mine := target.realm == world.player_realm
	var out := [S.stats([
		S.stat("떠나는 병사", S.comma(count), "모두 %s명 중" % S.comma(_soldiers(a))),
		S.stat("걸리는 날", "%d일" % days, "모이는 날 빼고" if members.size() > 1 else ""),
		S.stat("군량", "%d일분" % food_days, "떠날 때 %s" % S.comma(int(food)), {"tone": "bad" if food_days < days else ""}),
		S.stat("비용", S.short(Expedition.cost_at(world, a, count, cav, arc)), "비축 %s에서" % S.short(stock)),
	])]
	if food_days < days:
		out.append(S.alert("닿기 전에 군량이 떨어집니다"))
	if mine:
		out.append(S.row("목표", "내 성으로 병력 이동"))
	else:
		out.append(S.row("%s의 수비" % target.name, "병사 약 %s명" % S.comma(roundi(Intel.believed_soldiers(world, world.player_realm, t))),
			"", {"tip": "병사가 모자라면 백성이 민병으로 맞서고, 우리가 압도적이면 항복합니다"}))
	if by_boat and force:
		out.append(_blocks_row(world, blocks))
	out.append(S.row("길", " → ".join(names)))
	if members.size() > 1:  # 흩어진 현 병사를 모으는 데 걸리는 날과, 그동안 현에 남는 병사
		out.append(S.row("모이는 데", "약 %d일" % Muster.days(world, a, members), "", {"tip": "현 %d곳에서 %s로 모이고, 현에는 모두 합쳐 %s명만 남습니다" % [
			members.size(), src.name, S.comma(maxi(_soldiers(a) - count, 0))]}))
	out.append(_supply_row(world, a, t, count))
	out.append_array(_raid_rows(world, a, t))
	out.append(_transport_row(world, river, need, carts, porters, by_boat))
	out.append(S.row("병종", "창병 %d · 궁병 %d · 기병 %d" % [count - cav - arc, arc, cav], "", {"tip":
		"창병: 기병 돌격을 정면에서 막습니다\n궁병: 뒷줄에서 약 %dm 안의 적을 쏘고, 붙으면 약합니다\n기병: 들판에서 빠르고 돌격 피해가 %.1f배입니다. 공성전에서는 보병과 같습니다" % [
			int(GameConfig.ARCHER_RANGE * 87), GameConfig.CAVALRY_CHARGE_MULT]}))
	sheet.set_blocks(out)


## 짐을 무엇으로 나르는지: 배 / 수레 / 병사가 들고 감
func _transport_row(world: World, river: Dictionary, need: Dictionary, carts: int, porters: int, by_boat: bool) -> Dictionary:
	if by_boat:
		var sub := "%s 나루에서 타고, 배가 모이는 데 약 %d일. " % [world.cities[river.port].name, ceili(RiverMarch.gather_days(river, world, need.boats))]
		if need.food_boats > 0:
			sub += "그중 %d척에 군량을 싣습니다. " % need.food_boats
		elif carts > 0:
			sub += "수레 %d대를 싣고 가 내린 뒤 끕니다. " % carts
		sub += "물러날 때도 배가 빠르면 배로 옵니다" if river.all_boat else "내리면 배가 돌아가 물러날 때는 걸어옵니다"
		return S.row("배", "%d척 · 사공 %d명" % [need.boats, need.boats * GameConfig.BOAT_CREW], sub)
	if carts > 0:
		return S.row("치중대", "수레 %d대 · 수송인 %d명" % [carts, carts * GameConfig.CART_CREW], "", {"tip": "짐꾼으로 꾸릴 수 있는 수레는 %d대" % porters})
	return S.row("치중대", "없음", "병사가 들고 가는 %d일분뿐이라 오래 버티지 못합니다" % GameConfig.SOLDIER_CARRY_DAYS, {"tone": "warn"})


func _on_go() -> void:
	var army := Expedition.dispatch(game.world, attacker_pick.get_selected_id(), int(count_box.value), target_pick.get_selected_id(),
			train_check.button_pressed, raid_pick.get_selected_id() - 1, int(cavalry_box.value), int(archer_box.value),
			assault_check.button_pressed, boat_check.button_pressed, force_check.visible and force_check.button_pressed,
			general_pick.get_selected_id() - 1)
	if army != null:
		dispatched.emit(army)
	else:
		sheet.set_blocks([S.alert("출정하지 못했습니다")])


## 장군 후보를 채움 (고르던 사람이 아직 있으면 그대로). 항목 번호 = 사람 ID + 1, 0 = 알아서
func _fill_generals(city_id: int) -> void:
	var store := game.world.store
	var before := general_pick.get_selected_id()
	general_pick.clear()
	general_pick.add_item("알아서 (계급 높은 순)" if not BattleCommand.candidates(game.world, city_id, 1).is_empty() else "천인장 이상이 없음", 0)
	for id in BattleCommand.candidates(game.world, city_id, GameConfig.GENERAL_LIST_COUNT):
		general_pick.add_item("%s · 통솔 %d · %s" % [store.names[id], int(store.leadership[id]), PopulationStore.RANK_NAMES[store.rank[id]]], id + 1)
	general_pick.select(maxi(general_pick.get_item_index(before), 0))


## 싸워 차지할 나루 목록과 지키는 병사 어림
func _blocks_row(world: World, blocks: Array) -> Dictionary:
	var parts := PackedStringArray()
	for c in blocks:
		var believed := Intel.believed_soldiers(world, world.player_realm, c)
		parts.append("%s 약 %d명" % [world.cities[c].name, roundi(believed + Militia.believed_extra(world.cities[c], believed))])
	return S.row("막는 나루", ", ".join(parts), "닿는 대로 %s해 차지하고 수비대를 남긴 뒤 계속 갑니다. 싸우는 날은 걸리는 날에 안 들어 있습니다" % (
			"강습" if assault_check.button_pressed else "포위"), {"tone": "warn"})


func _soldiers(city_id: int) -> int:
	return Commandery.soldiers(game.world, city_id)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l
