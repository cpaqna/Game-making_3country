class_name TaxPanel
extends VBoxContainer
## 이 파일이 하는 일: 내정 창의 "세금과 곡식" 묶음. 고른 현 하나 또는 군 전체의 세율과, 군주 비축 ⇄ 백성 곡식 옮기기
##
## 사용자 요청 2027-01-02: 정해진 폭(5%·30일분)으로만 바뀌어 조절할 수 없었음
##   → 세율은 1% 단위 막대(끌거나 [−] [+]), 징발·풀기는 옮길 양을 하루분 단위 막대로 먼저 고름.
## 군 전체를 볼 때 막대를 끌면 모든 현이 그 세율이 되고, [−] [+] 는 현마다 다른 세율에서 1%씩 움직입니다.
## 값은 PopulationPolicy·CivilGranary 에 요청만 하고, 실제 계산은 sim 쪽이 합니다.

const S := preload("res://scripts/view/report_style.gd")
const TAX_TIP := "낮추면 아이와 유민이 늘고 백성 곡식이 쌓입니다. 높이면 비축이 늘지만 백성이 굶고 떠납니다"
const FAIR_TIP := "백성이 거둔 곡식에서 먹을 만큼을 빼고 남는 비율입니다.\n땅과 농사 솜씨, 인구에 따라 성마다 다르고 해마다 1월에 다시 셉니다"

## 세율을 바꾸거나 곡식을 옮긴 뒤 (내정 창이 숫자를 다시 씀)
signal changed

var game: GameLoop
var _city := -1
var _whole := false
var _ids: PackedInt32Array
var _tax: Label
var _fair: Label
var _tax_slider: MarkSlider
var _less: Button
var _more: Button
var _stock: Label
var _stock_sub: Label
var _daily: TipLabel
var _civil: Label
var _civil_sub: Label
var _levy: Button
var _release: Button
var _days: Label
var _days_slider: HSlider
var _after: Label


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 8)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_tax()
	_build_flow()
	_build_amount()


func _build_tax() -> void:
	var row := HBoxContainer.new()
	row.tooltip_text = TAX_TIP
	add_child(row)
	_label(row, "세율")
	_fair = _label(row, "", 16, UiTheme.DIM)
	_fair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fair.mouse_filter = Control.MOUSE_FILTER_PASS
	_fair.tooltip_text = FAIR_TIP
	_less = _button("−", _shift_tax.bind(-1), TAX_TIP)
	row.add_child(_less)
	_tax = _label(row, "", 21)
	_tax.custom_minimum_size.x = 86
	_tax.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more = _button("+", _shift_tax.bind(1), TAX_TIP)
	row.add_child(_more)
	_tax_slider = MarkSlider.new()
	_tax_slider.min_value = roundi(GameConfig.TAX_MIN * 100.0)
	_tax_slider.max_value = roundi(GameConfig.TAX_MAX * 100.0)
	_tax_slider.tooltip_text = "끌어서 1%씩 정합니다. 흰 눈금이 균형세율입니다. 넘으면 백성이 먹고살기 어렵습니다"
	_tax_slider.value_changed.connect(_on_tax)
	add_child(_tax_slider)


func _build_flow() -> void:
	var flow := HBoxContainer.new()
	flow.add_theme_constant_override("separation", 12)
	flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(flow)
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
	_levy = _button("← 징발", _on_move.bind(true), "백성 곡식을 아래에서 고른 만큼 군주 비축으로. 치안이 떨어집니다")
	_release = _button("풀기 →", _on_move.bind(false), "군주 비축에서 아래에서 고른 만큼 백성에게. 치안이 오릅니다")
	moves.add_child(_levy)
	moves.add_child(_release)
	var civil := UiTheme.big_number(flow, "백성 곡식", UiTheme.TEXT)
	_civil = civil[0]
	_civil_sub = civil[1]


## 한 번에 옮길 양: 백성이 며칠 먹을 만큼
func _build_amount() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	_label(row, "옮길 양")
	_days_slider = HSlider.new()
	_days_slider.min_value = 1
	_days_slider.max_value = GameConfig.CIVIL_TRANSFER_MAX_DAYS
	_days_slider.value = GameConfig.CIVIL_TRANSFER_DAYS
	_days_slider.focus_mode = Control.FOCUS_NONE
	_days_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_days_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_days_slider.tooltip_text = "한 번에 옮길 양을 백성이 먹는 하루분 단위로 고릅니다"
	_days_slider.value_changed.connect(func(_v: float) -> void: _show_amount())
	row.add_child(_days_slider)
	_days = _label(row, "", 21)
	_days.custom_minimum_size.x = 72
	_days.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_after = _label(self, "", 16, UiTheme.DIM)


## ids: 현 하나 또는 군 전체(whole). city_id 는 그 묶음의 집결지
func show_city(city_id: int, ids: PackedInt32Array, whole: bool) -> void:
	_city = city_id
	_ids = ids
	_whole = whole
	var list := _list()
	# 군 전체를 볼 때는 현마다 다른 값을 사람 수로 고르게 봄
	var tax := mean(list, func(c: CityData) -> float: return c.tax_rate)
	var fair := mean(list, func(c: CityData) -> float: return c.subsistence_tax)
	# 치소 세율만 보이면 [−]를 눌러도 숫자는 5% 그대로인데 다른 현이 깎여 적자가 됨 (사용자 지적 2027-01-02) → 평균과 범위를 보임
	var rates := list.map(func(c: CityData) -> int: return roundi(c.tax_rate * 100))
	var low: int = rates.min()
	var high: int = rates.max()
	var mixed := low != high
	_tax.text = ("약 %d%%" if mixed else "%d%%") % roundi(tax * 100)
	_tax.add_theme_color_override("font_color", UiTheme.RED if tax > fair + 0.005 else UiTheme.TEXT)
	_fair.text = "  균형세율 %d%%" % roundi(fair * 100) + (" · 현 %d~%d%%" % [low, high] if mixed else "")
	_less.disabled = high <= int(_tax_slider.min_value)
	_more.disabled = low >= int(_tax_slider.max_value)
	_tax_slider.set_value_no_signal(roundi(tax * 100))
	_tax_slider.set_mark(fair * 100.0)
	_show_stock()
	_civil.text = "%d일분" % int(mean(list, CivilGranary.days))
	_civil_sub.text = "백성 곡식 · 치안 %d" % roundi(mean(list, func(c: CityData) -> float: return c.security))
	_show_amount()


## 군주 비축과 하루 변동. 줄고 있으면 며칠 뒤 바닥나는지
func _show_stock() -> void:
	var world := game.world
	var have := Commandery.food(world, _city) if _whole else maxf(world.cities[_ids[0]].food, 0.0)
	var net := FoodBook.total(FoodBook.sum(world, _ids).day)
	_stock.text = S.short(have)
	_stock_sub.text = "군주 비축 · %d일 뒤 바닥" % int(have / -net) if net <= -1.0 else "군주 비축"
	_daily.text = "하루 " + S.signed(net)
	_daily.add_theme_color_override("font_color", UiTheme.RED if net <= -0.5 else UiTheme.GOOD)
	for l: Label in [_stock, _stock_sub, _daily]:
		l.tooltip_text = FoodTip.group(world, _city) if _whole else FoodTip.city(world, world.cities[_ids[0]])


## 고른 양이 식량으로 얼마이고, 옮기면 치안이 어떻게 되는지
func _show_amount() -> void:
	var days := int(_days_slider.value)
	var list := _list()
	_days.text = "%d일분" % days
	var levy := 0.0
	var release := 0.0
	for c in list:
		levy += CivilGranary.levy_amount(c, days)
		release += CivilGranary.release_amount(c, days)
	_levy.disabled = levy < 1.0
	_release.disabled = release < 1.0
	var down := mean(list, func(c: CityData) -> float: return CivilGranary.security_with(c, -CivilGranary.levy_amount(c, days)))
	var up := mean(list, func(c: CityData) -> float: return CivilGranary.security_with(c, CivilGranary.release_amount(c, days)))
	_after.text = "징발 %s → 치안 %d   ·   풀기 %s → 치안 %d" % [S.short(levy), roundi(down), S.short(release), roundi(up)]


## 막대를 끌면 보고 있는 모든 현이 그 세율로
func _on_tax(percent: float) -> void:
	for c in _list():
		PopulationPolicy.set_tax(c, percent / 100.0)
	changed.emit()


func _shift_tax(way: int) -> void:
	for c in _list():
		PopulationPolicy.set_tax(c, c.tax_rate + way * 0.01)
	changed.emit()


## 백성 곡식 징발(levy = true) 또는 비축 풀기
func _on_move(levy: bool) -> void:
	var days := int(_days_slider.value)
	for c in _list():
		if levy:
			CivilGranary.levy(c, CivilGranary.levy_amount(c, days))
		else:
			CivilGranary.release(c, CivilGranary.release_amount(c, days))
		CivilGranary.update_security(c)
	changed.emit()


func _list() -> Array[CityData]:
	return game.world.pick_cities(_ids)


## 성들의 값을 사람 수로 고르게 본 평균
static func mean(list: Array[CityData], value: Callable) -> float:
	var sum := 0.0
	var people := 0.0
	for c in list:
		var w := maxf(float(c.census.population), 1.0)
		sum += float(value.call(c)) * w
		people += w
	return sum / people


func _label(parent: Container, text: String, font_size := 0, color := UiTheme.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	if font_size > 0:
		l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _button(text: String, on_pressed: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size.x = 42
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
