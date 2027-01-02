class_name HorsePanel
extends VBoxContainer
## 내정 창의 "말과 배" 묶음: 고른 성 하나의 말과 배 (사용자 결정 2026-12-12: 말은 매우 비싸서 따로 셈, 기병에 씀. 2026-12-22: 배도 비싼 자원)
##
## 말은 집결지 성에서 삽니다. 배는 나루터가 있는 현이 여럿이면 어느 나루에서 만들지 고릅니다.
## 버튼은 Horses.buy·Boats.build 만 부르고, 늙음·굶주림은 매달 1일 HorseSystem 이 합니다.

## 말 사기 버튼 한 번에 사는 수
const HORSE_BUY_STEP := 10

## 샀거나 만들어 군주 비축이 줄었을 때 (내정 창이 숫자를 다시 씀)
signal spent

var game: GameLoop
var _city := -1
var _ids: PackedInt32Array
var _horses: Label
var _boats: Label
var _buy: Button
var _build: Button
var _port: OptionButton
var _horse_price: Label  # 말 한 필 값과 이번 달에 더 살 수 있는 수 (사용자 요청 2027-01-02: 값이 늘 보이게)
var _boat_price: Label


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 10)
	_buy = _button(func() -> void: Horses.buy(game.world.cities[_city], HORSE_BUY_STEP))
	_horses = _line("말", _buy)
	_horse_price = _note()
	_build = _button(func() -> void: Boats.build(game.world.cities[_port.get_selected_id()], 1))
	_boats = _line("배", _build)
	_boat_price = _note()
	_port = OptionButton.new()
	_port.focus_mode = Control.FOCUS_NONE
	_port.tooltip_text = "배를 만들 나루"
	_port.item_selected.connect(func(_i: int) -> void: refresh())
	add_child(_port)


## 이 성들(ids: 현 하나 또는 군 전체)의 말과 배를 보임. 말은 city_id 성에서 삼
func show_city(city_id: int, ids: PackedInt32Array) -> void:
	if city_id != _city or ids != _ids:
		_city = city_id
		_ids = ids
		_port.clear()
		for c in ids:
			if Boats.monthly_limit(game.world.cities[c]) > 0:
				_port.add_item("", c)
	refresh()


func refresh() -> void:
	var world := game.world
	if world == null or _city < 0:
		return
	var city := world.cities[_city]
	var horses := 0
	var boats := 0
	for c in _ids:
		horses += world.cities[c].horses
		boats += world.cities[c].boats
	_horses.text = "%d필" % horses
	_buy.text = "%d필 사기" % HORSE_BUY_STEP
	var left := maxi(GameConfig.HORSE_BUY_PER_MONTH - city.horses_bought, 0)
	_horse_price.text = "한 필에 식량 %s · 이달 %d필까지" % [ReportStyle.comma(int(Horses.price(city))), left]
	_buy.tooltip_text = "%d필에 식량 %s. 말 산지의 %.1f배 값" % [HORSE_BUY_STEP, ReportStyle.comma(int(HORSE_BUY_STEP * Horses.price(city))), city.horse_price_mult]
	_buy.disabled = Horses.can_buy(city) < HORSE_BUY_STEP
	_boats.text = "%d척" % boats
	_build.text = "1척 만들기"
	_port.visible = _port.item_count > 0
	if _port.item_count == 0:
		_build.disabled = true
		_boat_price.text = "나루터가 있는 강가 성이 없음" if _ids.size() > 1 else "나루터가 없음"
		return
	for i in _port.item_count:
		var c := world.cities[_port.get_item_id(i)]
		_port.set_item_text(i, "%s 나루 · %d척" % [c.name, c.boats])
	var port := world.cities[_port.get_selected_id()]
	_build.disabled = Boats.can_build(port) < 1
	_boat_price.text = "한 척에 식량 %s · 이달 %d척까지" % [ReportStyle.comma(int(GameConfig.BOAT_FOOD_COST)),
		maxi(Boats.monthly_limit(port) - port.boats_built, 0)]
	_build.tooltip_text = "%s의 군주 식량으로 만듦" % port.name


func _button(action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = 120
	b.pressed.connect(func() -> void:
		action.call()
		spent.emit())
	return b


## 숫자 줄 아래의 작은 글 (값과 이번 달 한도)
func _note() -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", UiTheme.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label


## "말   19필   [10필 사기]" 한 줄. 숫자 글자를 돌려줌
func _line(title: String, button: Button) -> Label:
	var row := HBoxContainer.new()
	add_child(row)
	var name_label := Label.new()
	name_label.text = title
	name_label.add_theme_color_override("font_color", UiTheme.DIM)
	name_label.custom_minimum_size.x = 34
	row.add_child(name_label)
	var number := Label.new()
	number.add_theme_font_size_override("font_size", 24)
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(number)
	row.add_child(button)
	return number
