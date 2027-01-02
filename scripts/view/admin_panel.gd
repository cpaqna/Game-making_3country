class_name AdminPanel
extends HBoxContainer
## 내정 창의 내용. 왼쪽에서 성을 고르면 오른쪽에 그 성 하나만 크게 보입니다.
## (설계서 3-A, 사용자 의견 2026-12-29 "내용이 줄줄 있는게 좀 보기 싫네" → 성마다 같은 단추를 되풀이하던 표를 없앰)
##
##   사람        : 병사·문관·백성을 색 막대로, 비율과 녹봉 [−] [+]
##   세금과 곡식 : 세율 눈금(먹고살 세율 표시), 군주 비축 ⇄ 백성 곡식(징발·풀기)
##   정책 / 성벽 / 말과 배(HorsePanel)
## 군을 현으로 나눈 곳은 함께 병사를 모으는 현들을 한 패로 묶고(Commandery), 그 패를 고르면 아래에 딸린 현이 펼쳐집니다
## (사용자 요청 2027-01-02: 진류군의 다른 현들이 안 보임). 군 패에서는 버튼이 현 모두에, 현 패에서는 그 현 하나에만 적용됩니다.
## 단 병사·문관 비율과 녹봉은 늘 군 전체가 함께 쓰고(병사는 결산일마다 현에 나뉨), 군량 모으기도 군 단위입니다.
## 버튼은 RoleAllocator·PopulationPolicy·Recruitment·CivilGranary 에 요청만 하고, 실제 계산은 sim 쪽이 합니다.

const S := preload("res://scripts/view/report_style.gd")
const Role := PopulationStore.Role
const LIST_SIZE := Vector2(250, 560)
const RIGHT_WIDTH := 960
const COUNTY_CARD_HEIGHT := 40
const COUNTY_INDENT := 20
## 사람 막대의 색
const SOLDIER_COLOR := Color("c4552a")
const OFFICIAL_COLOR := Color("d0aa62")
const FARMER_COLOR := Color("6f8a4f")
const POLICY_SUBS := {"accept_refugees": "떠도는 백성을 들임", "relief": "식량을 풀어 유민을 부름", "stockpile": "출정할 군량을 미리 쌓음",
	"escort": "적 성 곁을 지날 때 병사를 딸려 보냄", "raid": "지나는 적 수송대를 덮침"}

var game: GameLoop
## 지금 보는 성 (묶음의 집결지)
var _city := -1
## 묶음 가운데 하나만 골라 보는 현 (-1 = 군 전체)
var _one := -1
var _summaries: Array = []
var _cards: Dictionary = {}  # 성 → PickCard
var _counties: Dictionary = {}  # 펼친 현 → PickCard
var _list: VBoxContainer
var _whole: Dictionary = {}  # 군 전체에만 적용되는 줄 → 이름 Label
var _people_bar: Meter
var _counts: Dictionary = {}  # 직업 → 큰 숫자 Label
var _steps: Dictionary = {}  # "soldier"·"official"·"pay"·"tax" → 값 Label
var _tax_bar: Meter
var _stock: Label
var _stock_sub: Label
var _daily: TipLabel
var _civil: Label
var _civil_sub: Label
var _toggles: Dictionary = {}  # 정책 이름·"wall_food" → PickCard
var _walls: Dictionary = {}  # "wall"·"gate"·"upkeep" → Meter
var _horses: HorsePanel


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 22)
	_list = UiTheme.card_list(self, LIST_SIZE.x, LIST_SIZE.y)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = RIGHT_WIDTH
	right.add_theme_constant_override("separation", 16)
	add_child(right)
	var top := _row(right)
	_build_people(UiTheme.block(top, "사람"))
	_build_food(UiTheme.block(top, "세금과 곡식"))
	var bottom := _row(right)
	_build_policy(UiTheme.block(bottom, "정책", 8))
	_build_walls(UiTheme.block(bottom, "성벽", 8))
	_horses = HorsePanel.new()
	_horses.setup(game)
	_horses.spent.connect(refresh)
	UiTheme.block(bottom, "말과 배").add_child(_horses)


## 같은 너비로 나란히 놓는 줄
func _row(parent: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	return row


func _build_people(box: VBoxContainer) -> void:
	var numbers := HBoxContainer.new()
	box.add_child(numbers)
	for item: Array in [[Role.SOLDIER, "병사", SOLDIER_COLOR], [Role.OFFICIAL, "문관", OFFICIAL_COLOR], [Role.FARMER, "백성", FARMER_COLOR]]:
		_counts[item[0]] = UiTheme.big_number(numbers, item[1], (item[2] as Color).lightened(0.25))[0]
	_people_bar = Meter.new()
	_people_bar.custom_minimum_size.y = 22
	box.add_child(_people_bar)
	_stepper(box, "soldier", "병사 비율", "병사는 호구 장부에 오른 백성에게서만 새로 뽑습니다. 장부율이 낮으면 정한 비율보다 적게 모입니다", func(way: float) -> void:
		_set_role("soldier", way * GameConfig.ROLE_RATIO_STEP))
	_stepper(box, "official", "문관 비율", "문관이 모자라면 백성이 호구 장부에서 빠져 세금과 징병이 줄어듭니다", func(way: float) -> void:
		_set_role("official", way * GameConfig.OFFICIAL_RATIO_STEP))
	_stepper(box, "pay", "병사 녹봉", "후하게 주면 유민과 장부에 없는 백성도 지원하고 덜 도망갑니다. 대신 날마다 군주 식량이 더 나갑니다", func(way: float) -> void:
		Recruitment.set_pay(game.world, _city, game.world.cities[_city].soldier_pay + way * GameConfig.SOLDIER_PAY_STEP))


func _build_food(box: VBoxContainer) -> void:
	_stepper(box, "tax", "세율", "낮추면 아이와 유민이 늘고 백성 곡식이 쌓입니다. 높이면 비축이 늘지만 백성이 굶고 떠납니다", func(way: float) -> void:
		for c in _group():
			PopulationPolicy.set_tax(c, c.tax_rate + way * GameConfig.TAX_STEP))
	_tax_bar = Meter.new()
	_tax_bar.tooltip_text = "흰 눈금을 넘으면 백성이 먹고살기 어렵습니다"
	box.add_child(_tax_bar)
	# 군주 비축 ⇄ 백성 곡식. 한 번에 백성이 CIVIL_TRANSFER_DAYS 일 먹을 만큼 옮김 (2026-12-22)
	var flow := HBoxContainer.new()
	flow.add_theme_constant_override("separation", 12)
	flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(flow)
	var lord := UiTheme.big_number(flow, "군주 비축", UiTheme.TEXT)
	_stock = lord[0]
	_stock_sub = lord[1]
	_daily = TipLabel.new()  # 하루 변동: 세율·병사·녹봉·말을 바꾸면 바로 달라짐 (사용자 요청 2027-01-02)
	_daily.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_daily.add_theme_font_size_override("font_size", 21)
	_stock.get_parent().add_child(_daily)
	for l: Label in [_stock, _stock_sub, _daily]:
		l.mouse_filter = Control.MOUSE_FILTER_PASS
	var moves := VBoxContainer.new()
	moves.alignment = BoxContainer.ALIGNMENT_CENTER
	flow.add_child(moves)
	var days := int(GameConfig.CIVIL_TRANSFER_DAYS)
	moves.add_child(_button("← 징발", _on_civil.bind(true), "백성 곡식 %d일분을 군주 비축으로. 치안이 떨어집니다" % days))
	moves.add_child(_button("풀기 →", _on_civil.bind(false), "군주 비축에서 백성 %d일분을 내어 줍니다. 치안이 오릅니다" % days))
	var civil := UiTheme.big_number(flow, "백성 곡식", UiTheme.TEXT)
	_civil = civil[0]
	_civil_sub = civil[1]


func _build_policy(box: VBoxContainer) -> void:
	for key: String in PopulationPolicy.KEYS:
		_toggle(box, key, PopulationPolicy.NAMES[key], POLICY_SUBS[key], PopulationPolicy.TIPS[key], func(on: bool) -> void:
			for c in _group() if key != "stockpile" else game.world.pick_cities(Commandery.group(game.world, _city)):
				c.policy[key] = on)


func _build_walls(box: VBoxContainer) -> void:
	for item: Array in [["wall", "성벽"], ["gate", "성문"], ["upkeep", "어제 돌본 정도"]]:
		_walls[item[0]] = Meter.new(item[1])
		box.add_child(_walls[item[0]])
	_toggle(box, "wall_food", "일꾼 사서 돌보기", "", "노역이 모자라거나 공사 중일 때, 모자란 만큼 일꾼을 사서 군주 식량으로 품삯을 줍니다", func(on: bool) -> void:
		for c in _group():
			c.wall_upkeep_food = on)
	_toggles.wall_food.custom_minimum_size.y = 40


# ─────────────────────────────────────────────
# 채우기
# ─────────────────────────────────────────────

## 세계가 새로 만들어지거나 내 성이 바뀌면 성 목록을 다시 만듭니다. 고른 군 아래에는 딸린 현을 펼칩니다.
func rebuild() -> void:
	UiTheme.clear(_list)
	_cards.clear()
	_counties.clear()
	var world := game.world
	var ids := Commandery.bases_of(world, world.player_realm)
	if not ids.has(_city):
		_city = ids[0] if not ids.is_empty() else -1
		_one = -1
	if _city >= 0 and not _inside().has(_one):
		_one = -1
	var group := ButtonGroup.new()
	for id in ids:
		var n := Commandery.group(world, id).size()
		var city := world.cities[id]
		_cards[id] = _card(group, id, -1, city.commandery if n > 1 and id == city.seat else city.name,
				"현 %d곳" % n if n > 1 else (city.commandery if city.seat >= 0 else ""))
		if id == _city:
			for c in _inside():
				_counties[c] = _card(group, id, c, world.cities[c].name, "")
	refresh()


## 펼쳐 보일 현들: 집결지 먼저, 나머지는 사람 많은 순. 현이 하나뿐이면 펼치지 않음
func _inside() -> Array:
	var world := game.world
	var list := Array(Commandery.group(world, _city))
	if list.size() < 2:
		return []
	list.sort_custom(func(a: int, b: int) -> bool:
		if (a == _city) != (b == _city):
			return a == _city
		var pa: int = world.cities[a].census.population
		var pb: int = world.cities[b].census.population
		return pa > pb if pa != pb else a < b)
	return list


## 목록의 패 하나. one = -1 이면 군 전체, 아니면 그 현 (들여 쓴 낮은 패)
func _card(group: ButtonGroup, id: int, one: int, title: String, sub: String) -> PickCard:
	var card := PickCard.make(title, sub)
	card.button_group = group
	card.button_pressed = id == _city and one == _one
	card.pressed.connect(func() -> void:
		var same := id == _city
		_city = id
		_one = one
		if same:
			_show()
		else:
			rebuild.call_deferred())  # 펼친 현을 바꿈 (누른 패를 지우므로 다음에)
	if one < 0:
		_list.add_child(card)
		return card
	card.custom_minimum_size = Vector2(0, COUNTY_CARD_HEIGHT)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", COUNTY_INDENT)
	pad.add_child(card)
	_list.add_child(pad)
	return card


## 창을 열 때와 값을 바꾼 뒤: 사람 수를 다시 세고 화면에 씀
func refresh() -> void:
	if game.world == null:
		return
	var world := game.world
	if Commandery.bases_of(world, world.player_realm) != Array(_cards.keys(), TYPE_INT, "", null) \
			or (_city >= 0 and not _same_counties()):
		rebuild()  # 성을 얻거나 잃음 (rebuild 가 다시 refresh 를 부름)
		return
	_summaries = PopulationStats.summarize(world)
	for id: int in _cards:
		var ids := Commandery.group(world, id)
		_cards[id].set_numbers([["병사", S.comma(_count(ids, Role.SOLDIER))], ["하루", S.signed(FoodBook.total(FoodBook.sum(world, ids).day))]])
	for c: int in _counties:
		_counties[c].set_numbers([["", S.comma(_count([c], Role.SOLDIER))]])
		_counties[c].tooltip_text = "%s %s\n병사 %s · 군주 식량 %s (하루 %s)" % [world.cities[c].commandery, world.cities[c].name,
			S.comma(_count([c], Role.SOLDIER)), S.comma(int(world.cities[c].food)), S.signed(FoodBook.total(FoodBook.pace(world.cities[c])))]
	_show()


## 펼친 현이 지금 묶음과 같은지 (차례는 사람 수로 바뀔 수 있으니 안 봄)
func _same_counties() -> bool:
	var now := _inside()
	return now.size() == _counties.size() and now.all(func(c: int) -> bool: return _counties.has(c))


## 고른 성 하나를 화면에 씀
func _show() -> void:
	get_child(1).visible = _city >= 0
	if _city < 0:
		return
	var list := _group()
	var ids := _scope()
	var city := list[0]
	for key: String in _whole:
		_whole[key][0].text = _whole[key][1] + ("" if _one < 0 else " (군 전체)")
	var total := 0
	for role: int in _counts:
		total += _count(ids, role)
	_people_bar.parts = []
	for item: Array in [[Role.SOLDIER, SOLDIER_COLOR], [Role.OFFICIAL, OFFICIAL_COLOR], [Role.FARMER, FARMER_COLOR]]:
		var n := _count(ids, item[0])
		_counts[item[0]].text = S.comma(n)
		_people_bar.parts.append([float(n) / maxf(total, 1.0), item[1]])
	_people_bar.queue_redraw()
	_steps.soldier.text = "%.1f%%" % (city.role_targets.soldier * 100.0)
	_steps.official.text = "%.1f%%" % (city.role_targets.official * 100.0)
	_steps.pay.text = "%.1f배" % city.soldier_pay
	# 군 전체를 볼 때는 현마다 다른 값을 사람 수(세율)나 먹는 양(곡식)으로 고르게 봄
	var tax := _mean(list, func(c: CityData) -> float: return c.tax_rate)
	var fair := _mean(list, func(c: CityData) -> float: return c.subsistence_tax)
	var heavy := tax > fair + 0.005
	var mixed := list.any(func(c: CityData) -> bool: return not is_equal_approx(c.tax_rate, city.tax_rate))
	_steps.tax.text = ("약 %d%%" if mixed else "%d%%") % roundi(tax * 100)
	_steps.tax.add_theme_color_override("font_color", UiTheme.RED if heavy else UiTheme.TEXT)
	_tax_bar.label = "백성이 먹고살 수 있는 세율"
	_tax_bar.show_value("%d%%" % roundi(fair * 100), tax / GameConfig.TAX_MAX, UiTheme.RED if heavy else UiTheme.GOLD)
	_tax_bar.set_mark(fair / GameConfig.TAX_MAX, "")
	_show_stock()
	_civil.text = "%d일분" % int(_mean(list, CivilGranary.days))
	_civil_sub.text = "백성 곡식 · 치안 %d" % int(_mean(list, func(c: CityData) -> float: return c.security))
	for key: String in PopulationPolicy.KEYS:
		_set_toggle(key, list.all(func(c: CityData) -> bool: return PopulationPolicy.is_on(c, key)))
	_set_toggle("wall_food", list.all(func(c: CityData) -> bool: return c.wall_upkeep_food))
	for item: Array in [["wall", func(c: CityData) -> float: return c.wall_condition / 100.0], ["gate", func(c: CityData) -> float: return c.gate_condition / 100.0],
			["upkeep", func(c: CityData) -> float: return float(c.daily.get("upkeep", 1.0))]]:
		var v := _mean(list, item[1])
		_walls[item[0]].show_value("%d%%" % int(v * 100.0 + 0.001), v, UiTheme.RED if v < 0.5 else UiTheme.GOLD)
	_horses.show_city(city.id, ids)


## 성들의 값을 사람 수로 고르게 본 평균
func _mean(list: Array[CityData], value: Callable) -> float:
	var sum := 0.0
	var people := 0.0
	for c in list:
		var w := maxf(float(c.census.population), 1.0)
		sum += float(value.call(c)) * w
		people += w
	return sum / people


## 군주 비축과 하루 변동 (고른 현 또는 군 전체). 줄고 있으면 며칠 뒤 바닥나는지
func _show_stock() -> void:
	var world := game.world
	var have := Commandery.food(world, _city) if _one < 0 else maxf(world.cities[_one].food, 0.0)
	var day: PackedFloat64Array = FoodBook.sum(world, _scope()).day
	var net := FoodBook.total(day)
	_stock.text = S.short(have)
	_stock_sub.text = "군주 비축 · %d일 뒤 바닥" % int(have / -net) if net <= -1.0 else "군주 비축"
	_daily.text = "하루 " + S.signed(net)
	_daily.add_theme_color_override("font_color", UiTheme.RED if net <= -0.5 else UiTheme.GOOD)
	for l: Label in [_stock, _stock_sub, _daily]:
		l.tooltip_text = FoodTip.group(world, _city) if _one < 0 else FoodTip.city(world, world.cities[_one])


## 이 성들의 이 직업 사람 수
func _count(ids: Variant, role: int) -> int:
	var n := 0
	for c: int in ids:
		n += int(_summaries[c].roles[role])
	return n


## 지금 보고 바꾸는 성 번호: 고른 현 하나, 아니면 군 전체 (집결지가 맨 앞)
func _scope() -> PackedInt32Array:
	if _one >= 0:
		return PackedInt32Array([_one])
	var ids := PackedInt32Array([_city])
	for c in Commandery.group(game.world, _city):
		if c != _city:
			ids.append(c)
	return ids


func _group() -> Array[CityData]:
	return game.world.pick_cities(_scope())


func _set_role(key: String, change: float) -> void:
	RoleAllocator.set_target(game.world, _city, key, game.world.cities[_city].role_targets[key] + change)


## 백성 곡식 징발(levy = true) 또는 비축 풀기
func _on_civil(levy: bool) -> void:
	for city in _group():
		var amount := CivilGranary.step_amount(city)
		if levy:
			CivilGranary.levy(city, amount)
		else:
			CivilGranary.release(city, amount)
		CivilGranary.update_security(city)
	refresh()


func _set_toggle(key: String, on: bool) -> void:
	_toggles[key].set_pressed_no_signal(on)
	_toggles[key].queue_redraw()


# ─────────────────────────────────────────────
# 조각 만들기
# ─────────────────────────────────────────────

## 이름 ......... [−] 값 [+]. change(-1 또는 +1) 를 부른 뒤 다시 씀. 값 글자는 _steps[key]
func _stepper(parent: Container, key: String, title: String, tip: String, change: Callable) -> void:
	var row := HBoxContainer.new()
	row.tooltip_text = tip
	parent.add_child(row)
	var name_label := Label.new()
	name_label.text = title
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	if key != "tax":
		_whole[key] = [name_label, title]
	var value := Label.new()
	value.custom_minimum_size.x = 86
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.add_theme_font_size_override("font_size", 21)
	for way: float in [-1.0, 1.0]:
		row.add_child(_button("−" if way < 0 else "+", func() -> void:
			change.call(way)
			refresh(), tip))
		if way < 0:
			row.add_child(value)
	_steps[key] = value


func _toggle(parent: Container, key: String, title: String, sub: String, tip: String, on_toggled: Callable) -> void:
	var card := PickCard.make(title, sub)
	card.tooltip_text = tip
	card.toggled.connect(on_toggled)
	parent.add_child(card)
	_toggles[key] = card


func _button(text: String, on_pressed: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size.x = 42
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
