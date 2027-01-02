class_name SupplyWindow
extends PausingWindow
## 추가 수레대 창: 길 위의 내 군대 하나에게 어느 성에서 군량을 얼마나 보낼지 정합니다. (사용자 결정 2027-01-02)
##
## 왼쪽: 보낼 수 있는 성 (빨리 닿는 순, 비축 목표보다 식량이 남는 성은 "여유")
## 오른쪽: 이 군대의 남은 군량과 오고 있는 수레대 / 고른 성에서 보낼 양 막대 하나와 [수레대 보내기]
## 셈과 보내기는 모두 SupplyRequest 가 합니다.

const HEIGHT := 500
const LIST_WIDTH := 330
const DETAIL_WIDTH := 500

## 수레대가 떠났을 때 (지도와 전쟁 탭을 새로 그리게)
signal sent(convoy: Army)

var game: GameLoop
var _army: Army = null
var _options: Array[Dictionary] = []
var _at := -1
var _list: VBoxContainer
var _name: Label
var _food: Meter
var _coming: Label
var _from: Label
var _big: Label
var _slider: HSlider
var _facts: Label
var _warn: Label
var _go: Button
var _auto: CheckBox


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "추가 수레대")
	add_text("고른 성의 짐꾼이 수레(강이 이어져 있으면 배)에 군주 식량을 싣고 군대를 찾아갑니다. 지도에서 길을 따라 움직이고, 짐을 건네면 빈 수레로 돌아옵니다. 짐꾼이 오가며 먹으므로 먼 성일수록 한 대가 건네는 양이 줄어듭니다. 길에서 적을 만나면 빼앗길 수 있습니다.", "수레대")
	add_text("한 성은 비축 식량의 절반까지 보낼 수 있습니다. '여유'는 비축 창에서 정한 목표보다 더 가진 식량입니다.", "성")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	var left := VBoxContainer.new()
	row.add_child(left)
	left.add_child(UiTheme.ribbon_label("보낼 성"))
	_list = UiTheme.card_list(left, LIST_WIDTH, HEIGHT - 44)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = DETAIL_WIDTH
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	var who := UiTheme.block(right, "받을 군대", 8)
	_name = _label(who, 24, UiTheme.TEXT, UiTheme.serif())
	_food = Meter.new("남은 군량")
	who.add_child(_food)
	_coming = _label(who, 16, UiTheme.DIM, UiTheme.body())
	_auto = CheckBox.new()
	_auto.text = "군량이 떨어져 가면 저절로 수송대 부르기"
	_auto.tooltip_text = "끄면 이 군대에는 직접 보낸 수레대만 갑니다"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.toggled.connect(func(on: bool) -> void: _army.auto_supply = on)
	who.add_child(_auto)
	var load := UiTheme.block(right, "보낼 군량", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	load.add_child(head)
	_from = _label(head, 24, UiTheme.TEXT, UiTheme.serif())
	_from.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_big = _label(head, 28, UiTheme.GOLD, UiTheme.strong())
	_slider = HSlider.new()
	_slider.min_value = 1
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.custom_minimum_size.y = 32
	_slider.value_changed.connect(func(_v: float) -> void: _show_load())
	load.add_child(_slider)
	_facts = _label(load, 17, UiTheme.TEXT, UiTheme.body())
	_warn = _label(load, 16, UiTheme.RED, UiTheme.body())
	_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warn.custom_minimum_size = Vector2(DETAIL_WIDTH - 60, 44)
	_go = Button.new()
	_go.text = "수레대 보내기"
	_go.focus_mode = Control.FOCUS_NONE
	UiTheme.make_primary(_go)
	_go.pressed.connect(_on_go)
	load.add_child(_go)


func _label(parent: Container, font_size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func open_for(army: Army) -> void:
	if army == null or not SupplyRequest.can_receive(army):
		return
	_army = army
	_at = -1
	open_window()
	refresh()


func refresh() -> void:
	var world := game.world
	var left := _army.food_days()
	_name.text = "%s · %s명" % [_army.label, ReportStyle.comma(_army.alive_count())]
	_food.show_value("%d일분" % int(left), left / GameConfig.SUPPLY_CONVOY_DAYS, UiTheme.RED if left < GameConfig.SUPPLY_LOW_DAYS else UiTheme.GOLD)
	_coming.text = SupplyReport.coming_text(world, _army)
	if _coming.text == "":
		_coming.text = "오고 있는 수레대 없음"
	_auto.set_pressed_no_signal(_army.auto_supply)
	var before: int = _options[_at].src if _at >= 0 and _at < _options.size() else -1
	_options = SupplyRequest.options(world, _army)
	_at = _best()
	for i in _options.size():  # 고르던 성이 아직 보낼 수 있으면 그대로
		if _options[i].src == before:
			_at = i
	UiTheme.clear(_list)
	var group := ButtonGroup.new()
	for i in _options.size():
		var o := _options[i]
		var card := PickCard.make(world.cities[o.src].name,
				"%s %d%s · %s" % ["배" if o.boat else "수레", o.units, "척" if o.boat else "대", "여유 %s" % ReportStyle.short(o.spare) if o.spare >= o.load.cap else "여유 없음"],
				[["닿는 날", "%d일" % maxi(ceili(o.days), 1)]], LIST_WIDTH - 20)
		card.button_group = group
		card.button_pressed = i == _at
		card.pressed.connect(func() -> void:
			_at = i
			_pick())
		_list.add_child(card)
	_pick()


## 처음 고를 성: 한 달 치를 여유 식량으로 보낼 수 있는 가장 가까운 성, 없으면 가장 가까운 성
func _best() -> int:
	var want := GameConfig.SUPPLY_CONVOY_DAYS * _army.daily_food()
	for i in _options.size():
		if minf(_options[i].spare, _options[i].most) >= want:
			return i
	return 0


func _pick() -> void:
	var none := _options.is_empty()
	_go.disabled = none
	_slider.editable = not none
	if none:
		_from.text = "보낼 수 있는 성이 없습니다"
		_big.text = ""
		_facts.text = ""
		_warn.text = "내 땅으로 이어진 길에 짐꾼과 식량이 있는 성이 없습니다."
		return
	var most := maxi(int(_options[_at].most / _army.daily_food()), 1)
	_slider.max_value = most
	_slider.set_value_no_signal(mini(GameConfig.SUPPLY_CONVOY_DAYS, most))
	_show_load()


func _amount() -> float:
	return minf(_slider.value * _army.daily_food(), _options[_at].most)


func _show_load() -> void:
	var world := game.world
	var o := _options[_at]
	var city := world.cities[o.src]
	var n := SupplyRequest.units_for(o, _amount())
	_from.text = city.name
	_big.text = "%d일분" % int(_slider.value)
	_facts.text = "%s %d%s · 짐꾼 %d명     싣는 식량 %s     성에 남는 식량 %s" % ["배" if o.boat else "수레", n, "척" if o.boat else "대",
			n * (GameConfig.BOAT_CREW if o.boat else GameConfig.CART_CREW), ReportStyle.short(n * o.load.cap), ReportStyle.short(city.food - n * o.load.cap)]
	var notes := PackedStringArray()
	if o.days > _army.food_days():
		notes.append("군량이 떨어지고 %d일 뒤에야 닿습니다." % maxi(ceili(o.days - _army.food_days()), 1))
	var foes := ConvoyRaids.threats(world, o.path, _army.realm, o.boat)
	foes.erase(_army.target_city)
	if not foes.is_empty():
		notes.append("가는 길 곁에 적 성이 %d곳 있어 습격당할 수 있습니다." % foes.size())
	if o.relay:
		notes.append("%s에서 %s 갈아 싣습니다." % [world.cities[o.path[-1]].name, "수레로" if o.boat else "배로"])
	_warn.add_theme_color_override("font_color", UiTheme.RED)
	_warn.text = " ".join(notes)


func _on_go() -> void:
	var convoy := SupplyRequest.send(game.world, _army, _options[_at].src, _amount())
	if convoy == null:
		_warn.text = "보내지 못했습니다."
		return
	sent.emit(convoy)
	refresh()
	_warn.add_theme_color_override("font_color", UiTheme.GOOD)
	_warn.text = "%s에서 수레대가 떠났습니다." % game.world.cities[convoy.home_city].name
