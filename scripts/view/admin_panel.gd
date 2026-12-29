class_name AdminPanel
extends TabContainer
## 내정 창의 내용. 한 화면에 다 늘어놓지 않고 할 일마다 쪽(탭)을 나눴습니다. (설계서 3-A, 새 디자인 2026-12-29)
##
##   병사와 문관 : 병사·문관 비율, 병사 녹봉, 남은 백성
##   세금과 백성 : 세율, 백성 곡식 징발·풀기, 유민 받기·구휼·군량 모으기
##   성벽        : 성벽·성문 상태, 식량으로 관리
##   말과 배     : HorsePanel (Dashboard 가 add_page 로 넣음)
## 줄 = 내 세력의 성. 군을 현으로 나눈 곳은 함께 병사를 모으는 현들을 한 줄로 묶고(Commandery), 버튼은 그 현 모두에 적용
## 버튼은 RoleAllocator·PopulationPolicy·Recruitment·CivilGranary 에 요청만 하고, 실제 계산은 sim 쪽이 합니다.

const KEYS := ["soldier", "official"]
## [−] [+] 한 번에 바뀌는 비율 (문관은 적은 수라 잘게)
const KEY_STEPS := {"soldier": GameConfig.ROLE_RATIO_STEP, "official": GameConfig.OFFICIAL_RATIO_STEP}
## 쪽 크기 (넘치면 스크롤)
const PAGE_SIZE := Vector2(1240, 470)

var game: GameLoop
var _people: GridContainer
var _tax: GridContainer
var _wall: GridContainer
## 도시ID → {칸 이름: Label 또는 CheckBox}
var _cells: Dictionary = {}


func setup(p_game: GameLoop) -> void:
	game = p_game
	_people = add_page("병사와 문관", _grid(5))
	_tax = add_page("세금과 백성", _grid(5))
	_wall = add_page("성벽", _grid(4))


## 쪽 하나 더하기 (스크롤 상자에 담아 창이 화면을 넘지 않게)
func add_page(title: String, content: Control) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.custom_minimum_size = PAGE_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 16)
	scroll.add_child(pad)
	pad.add_child(content)
	add_child(scroll)
	return content


func _grid(columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 36)
	g.add_theme_constant_override("v_separation", 12)
	return g


## 세계가 새로 만들어질 때마다 표를 다시 만듭니다.
func rebuild() -> void:
	for g: GridContainer in [_people, _tax, _wall]:
		for child in g.get_children():
			child.queue_free()
	_cells.clear()
	_headers(_people, ["성", "병사", "문관", "병사 녹봉", "백성"])
	_headers(_tax, ["성", "세율", "백성 곡식", "", "정책"])
	_headers(_wall, ["성", "성벽 · 성문", "어제 돌본 정도", ""])
	for id in Commandery.bases_of(game.world, game.world.player_realm):
		_cells[id] = {}
		for g: GridContainer in [_people, _tax, _wall]:
			var name_label := _label(Commandery.label(game.world, id))
			name_label.add_theme_font_override("font", UiTheme.strong())
			g.add_child(name_label)
		_add_people(id)
		_add_tax(id)
		_add_wall(id)
	refresh()


func _add_people(id: int) -> void:
	for key: String in KEYS:
		_people.add_child(_stepper(id, key, 150, func(way: float) -> void:
			RoleAllocator.set_target(game.world, id, key, game.world.cities[id].role_targets[key] + way * KEY_STEPS[key])))
	_cells[id].soldier.tooltip_text = "병사는 호구 장부에 오른 백성에게서만 새로 뽑습니다. 장부율이 낮으면 정한 비율보다 적게 모입니다"
	_people.add_child(_stepper(id, "pay", 60, func(way: float) -> void:
		Recruitment.set_pay(game.world, id, game.world.cities[id].soldier_pay + way * GameConfig.SOLDIER_PAY_STEP)))
	_cells[id].pay.tooltip_text = "후하게 주면 유민과 장부에 없는 백성도 지원하고 덜 도망갑니다. 대신 날마다 군주 식량이 더 나갑니다"
	_cells[id].farmer = _label("")
	_people.add_child(_cells[id].farmer)


func _add_tax(id: int) -> void:
	_tax.add_child(_stepper(id, "tax", 180, func(way: float) -> void:
		for city in _group(id):
			PopulationPolicy.set_tax(city, city.tax_rate + way * GameConfig.TAX_STEP)))
	_cells[id].tax.tooltip_text = "낮추면 아이와 유민이 늘고 백성 곡식이 쌓입니다. 높이면 비축이 늘지만 백성이 굶고 떠납니다"
	_cells[id].civil = _label("")
	_tax.add_child(_cells[id].civil)
	# 백성 곡식 징발·풀기 (2026-12-22): 백성이 CIVIL_TRANSFER_DAYS 일 먹을 만큼씩
	var move := HBoxContainer.new()
	move.add_child(_button("징발", _on_civil.bind(id, true), "백성 곡식 %d일분을 군주 비축으로. 치안이 떨어집니다" % int(GameConfig.CIVIL_TRANSFER_DAYS)))
	move.add_child(_button("풀기", _on_civil.bind(id, false), "군주 비축에서 백성 %d일분을 내어 줍니다. 치안이 오릅니다" % int(GameConfig.CIVIL_TRANSFER_DAYS)))
	_tax.add_child(move)
	var policies := HBoxContainer.new()
	policies.add_theme_constant_override("separation", 18)
	for key: String in PopulationPolicy.KEYS:
		var check := _check(PopulationPolicy.NAMES[key], PopulationPolicy.TIPS[key], func(on: bool) -> void:
			for c in _group(id):
				c.policy[key] = on)
		policies.add_child(check)
		_cells[id][key] = check
	_tax.add_child(policies)


func _add_wall(id: int) -> void:
	for key in ["wall", "upkeep"]:
		_cells[id][key] = _label("")
		_wall.add_child(_cells[id][key])
	_cells[id].wall_food = _check("식량으로 관리", "노역이 모자라거나 공사 중일 때, 모자란 만큼 일꾼을 사서 군주 식량으로 품삯을 줍니다", func(on: bool) -> void:
		for c in _group(id):
			c.wall_upkeep_food = on)
	_wall.add_child(_cells[id].wall_food)


## 표의 숫자를 최신 상태로 고칩니다.
func refresh() -> void:
	var world := game.world
	if world == null or _cells.is_empty():
		return
	var summaries := PopulationStats.summarize(world)
	for id: int in _cells:
		var city := world.cities[id]
		var cell: Dictionary = _cells[id]
		var counts := {"corvee": 0}
		for role in PopulationStore.Role.values():
			counts[role] = 0
		for c in _group(id):
			for role in PopulationStore.Role.values():
				counts[role] += int(summaries[c.id].roles[role])
			counts["corvee"] += int(c.census.get("corvee", 0))
		for key: String in KEYS:
			cell[key].text = "%.1f%% · %s명" % [city.role_targets[key] * 100.0, ReportStyle.comma(counts[RoleAllocator.RULES[key].role])]
		cell.pay.text = "%.1f배" % city.soldier_pay
		cell.farmer.text = "%s명 (노역 %s명)" % [ReportStyle.comma(counts[PopulationStore.Role.FARMER]), ReportStyle.comma(counts["corvee"])]
		cell.tax.text = "%d%% (먹고살 %d%%)" % [roundi(city.tax_rate * 100), roundi(city.subsistence_tax * 100)]
		cell.tax.add_theme_color_override("font_color", UiTheme.RED if city.tax_rate > city.subsistence_tax + 0.005 else UiTheme.INK)
		cell.civil.text = "%d일분" % int(CivilGranary.days(city))
		cell.relief.set_pressed_no_signal(PopulationPolicy.is_on(city, "relief"))
		cell.accept_refugees.set_pressed_no_signal(PopulationPolicy.accepts_refugees(city))
		cell.wall.text = "%d%% · %d%%" % [int(city.wall_condition), int(city.gate_condition)]
		cell.upkeep.text = "%d%%" % int(float(city.daily.get("upkeep", 1.0)) * 100)
		cell.wall_food.set_pressed_no_signal(city.wall_upkeep_food)


## 백성 곡식 징발(levy = true) 또는 비축 풀기
func _on_civil(id: int, levy: bool) -> void:
	for city in _group(id):
		var amount := CivilGranary.step_amount(city)
		if levy:
			CivilGranary.levy(city, amount)
		else:
			CivilGranary.release(city, amount)
		CivilGranary.update_security(city)
	refresh()


## 이 줄이 맡는 성들 (함께 병사를 모으는 현들, 나누지 않은 성은 그 성 하나)
func _group(id: int) -> Array[CityData]:
	return game.world.pick_cities(Commandery.group(game.world, id))


# ─────────────────────────────────────────────
# 칸 만들기
# ─────────────────────────────────────────────

## [−] 값 [+]. change(-1 또는 +1) 를 부른 뒤 표를 다시 씀. 값 글자는 _cells[id][key]
func _stepper(id: int, key: String, width: int, change: Callable) -> HBoxContainer:
	var box := HBoxContainer.new()
	var value := _label("")
	value.custom_minimum_size.x = width
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.add_theme_font_override("font", UiTheme.strong())
	value.mouse_filter = Control.MOUSE_FILTER_PASS
	for way: float in [-1.0, 1.0]:
		box.add_child(_button("−" if way < 0 else "+", func() -> void:
			change.call(way)
			refresh()))
		if way < 0:
			box.add_child(value)
	_cells[id][key] = value
	return box


func _headers(g: GridContainer, names: Array) -> void:
	for n: String in names:
		var l := _label(n)
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", UiTheme.INK_DIM)
		g.add_child(l)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _check(text: String, tip: String, on_toggled: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tip
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(on_toggled)
	return c


func _button(text: String, on_pressed: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size.x = 38
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
