class_name AdminPanel
extends HBoxContainer
## 내정 창의 내용. 왼쪽에서 성을 고르면 오른쪽에 그 성 하나만 크게 보입니다.
## (설계서 3-A, 사용자 의견 2026-12-29 "내용이 줄줄 있는게 좀 보기 싫네" → 성마다 같은 단추를 되풀이하던 표를 없앰)
##
##   사람        : 병사·문관·백성을 색 막대로, 비율과 녹봉 [−] [+]
##   세금과 곡식 : 세율 눈금(먹고살 세율 표시), 군주 비축 ⇄ 백성 곡식(징발·풀기)
##   정책 / 성벽 / 말과 배(HorsePanel)
## 군을 현으로 나눈 곳은 함께 병사를 모으는 현들을 한 성으로 묶고(Commandery), 버튼은 그 현 모두에 적용됩니다.
## 버튼은 RoleAllocator·PopulationPolicy·Recruitment·CivilGranary 에 요청만 하고, 실제 계산은 sim 쪽이 합니다.

const S := preload("res://scripts/view/report_style.gd")
const Role := PopulationStore.Role
const LIST_SIZE := Vector2(230, 560)
const RIGHT_WIDTH := 960
## 사람 막대의 색
const SOLDIER_COLOR := Color("c4552a")
const OFFICIAL_COLOR := Color("d0aa62")
const FARMER_COLOR := Color("6f8a4f")
const POLICY_SUBS := {"accept_refugees": "떠도는 백성을 들임", "relief": "식량을 풀어 유민을 부름", "stockpile": "출정할 군량을 미리 쌓음",
	"escort": "적 성 곁을 지날 때 병사를 딸려 보냄", "raid": "지나는 적 수송대를 덮침"}

var game: GameLoop
## 지금 보는 성 (묶음의 집결지)
var _city := -1
var _summaries: Array = []
var _cards: Dictionary = {}  # 성 → PickCard
var _list: VBoxContainer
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
		_counts[item[0]] = _big_number(numbers, item[1], (item[2] as Color).lightened(0.25))[0]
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
	var lord := _big_number(flow, "군주 비축", UiTheme.TEXT)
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
	var civil := _big_number(flow, "백성 곡식", UiTheme.TEXT)
	_civil = civil[0]
	_civil_sub = civil[1]


func _build_policy(box: VBoxContainer) -> void:
	for key: String in PopulationPolicy.KEYS:
		_toggle(box, key, PopulationPolicy.NAMES[key], POLICY_SUBS[key], PopulationPolicy.TIPS[key], func(on: bool) -> void:
			for c in _group():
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

## 세계가 새로 만들어지거나 내 성이 바뀌면 성 목록을 다시 만듭니다.
func rebuild() -> void:
	UiTheme.clear(_list)
	_cards.clear()
	var ids := Commandery.bases_of(game.world, game.world.player_realm)
	if not ids.has(_city):
		_city = ids[0] if not ids.is_empty() else -1
	var group := ButtonGroup.new()
	for id in ids:
		var n := Commandery.group(game.world, id).size()
		var city := game.world.cities[id]
		var card := PickCard.make(city.name, "%s%s" % [city.commandery, " · 현 %d곳" % n if n > 1 else ""] if city.seat >= 0 else "")
		card.button_group = group
		card.button_pressed = id == _city
		card.pressed.connect(func() -> void:
			_city = id
			_show())
		_list.add_child(card)
		_cards[id] = card
	refresh()


## 창을 열 때와 값을 바꾼 뒤: 사람 수를 다시 세고 화면에 씀
func refresh() -> void:
	if game.world == null:
		return
	if Commandery.bases_of(game.world, game.world.player_realm) != Array(_cards.keys(), TYPE_INT, "", null):
		rebuild()  # 성을 얻거나 잃음 (rebuild 가 다시 refresh 를 부름)
		return
	_summaries = PopulationStats.summarize(game.world)
	for id: int in _cards:
		_cards[id].set_numbers([["병사", S.comma(_count(id, Role.SOLDIER))],
			["하루", S.signed(FoodBook.total(FoodBook.sum(game.world, Commandery.group(game.world, id)).day))]])
	_show()


## 고른 성 하나를 화면에 씀
func _show() -> void:
	get_child(1).visible = _city >= 0
	if _city < 0:
		return
	var city := game.world.cities[_city]
	var total := 0
	for role: int in _counts:
		total += _count(_city, role)
	_people_bar.parts = []
	for item: Array in [[Role.SOLDIER, SOLDIER_COLOR], [Role.OFFICIAL, OFFICIAL_COLOR], [Role.FARMER, FARMER_COLOR]]:
		var n := _count(_city, item[0])
		_counts[item[0]].text = S.comma(n)
		_people_bar.parts.append([float(n) / maxf(total, 1.0), item[1]])
	_people_bar.queue_redraw()
	_steps.soldier.text = "%.1f%%" % (city.role_targets.soldier * 100.0)
	_steps.official.text = "%.1f%%" % (city.role_targets.official * 100.0)
	_steps.pay.text = "%.1f배" % city.soldier_pay
	var heavy := city.tax_rate > city.subsistence_tax + 0.005
	_steps.tax.text = "%d%%" % roundi(city.tax_rate * 100)
	_steps.tax.add_theme_color_override("font_color", UiTheme.RED if heavy else UiTheme.TEXT)
	_tax_bar.label = "백성이 먹고살 수 있는 세율"
	_tax_bar.show_value("%d%%" % roundi(city.subsistence_tax * 100), city.tax_rate / GameConfig.TAX_MAX, UiTheme.RED if heavy else UiTheme.GOLD)
	_tax_bar.set_mark(city.subsistence_tax / GameConfig.TAX_MAX, "")
	_show_stock()
	_civil.text = "%d일분" % int(CivilGranary.days(city))
	_civil_sub.text = "백성 곡식 · 치안 %d" % int(city.security)
	for key: String in PopulationPolicy.KEYS:
		_set_toggle(key, PopulationPolicy.is_on(city, key))
	_set_toggle("wall_food", city.wall_upkeep_food)
	for item: Array in [["wall", city.wall_condition / 100.0], ["gate", city.gate_condition / 100.0], ["upkeep", float(city.daily.get("upkeep", 1.0))]]:
		_walls[item[0]].show_value("%d%%" % int(item[1] * 100.0 + 0.001), item[1], UiTheme.RED if item[1] < 0.5 else UiTheme.GOLD)
	_horses.show_city(_city)


## 군주 비축과 하루 변동 (묶음 전체). 줄고 있으면 며칠 뒤 바닥나는지
func _show_stock() -> void:
	var world := game.world
	var have := Commandery.food(world, _city)
	var day: PackedFloat64Array = FoodBook.sum(world, Commandery.group(world, _city)).day
	var net := FoodBook.total(day)
	_stock.text = S.short(have)
	_stock_sub.text = "군주 비축 · %d일 뒤 바닥" % int(have / -net) if net <= -1.0 else "군주 비축"
	_daily.text = "하루 " + S.signed(net)
	_daily.add_theme_color_override("font_color", UiTheme.RED if net <= -0.5 else UiTheme.GOOD)
	for l: Label in [_stock, _stock_sub, _daily]:
		l.tooltip_text = FoodTip.group(world, _city)


## 묶음 전체의 이 직업 사람 수
func _count(id: int, role: int) -> int:
	var n := 0
	for c in Commandery.group(game.world, id):
		n += int(_summaries[c].roles[role])
	return n


## 이 성의 결정을 함께 따르는 성 (군을 현으로 나눈 곳은 함께 모이는 현들, 나누지 않은 성은 그 성 하나)
func _group() -> Array[CityData]:
	return game.world.pick_cities(Commandery.group(game.world, _city))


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


## 큰 숫자와 그 아래 이름. [숫자 Label, 이름 Label]
func _big_number(parent: Container, title: String, color: Color) -> Array[Label]:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var out: Array[Label] = []
	for item: Array in [["", 28, color], [title, 15, UiTheme.DIM]]:
		var l := TipLabel.new()
		l.text = item[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", item[1])
		l.add_theme_color_override("font_color", item[2])
		box.add_child(l)
		out.append(l)
	return out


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
