class_name StockWindow
extends PausingWindow
## 비축 창: 성마다 군주 식량을 며칠분 쌓아 둘지 정합니다 (사용자 결정 2027-01-01).
##
## 왼쪽: 네 가지 정책(국경 현성·안쪽 현성·중성·대성)과 따로 정한 성, 그 아래 [따로 정할 성] 고르기
## 오른쪽: 고른 것의 일수 막대 하나, 그 아래에 나라 식량 셈(가진 것·목표·하루 수입과 지출·지난 한 달 변동)이 막대를 움직이는 대로 바뀜
## 셈은 모두 StockPolicy.outlook 이 하고, 이 창은 일수만 적습니다.

const HEIGHT := 520
const LIST_WIDTH := 300
const DETAIL_WIDTH := 520

var game: GameLoop
var _list: VBoxContainer
var _cards := {}  # "border"… 또는 성 번호 → PickCard
var _seat_pick: OptionButton
var _city_pick: OptionButton
var _name: Label
var _sub: Label
var _big: Label
var _slider: HSlider
var _drop: Button
var _need: Meter
var _flow: Meter
var _verdict: Label
var _facts: Label
## 지금 고른 것: 정책 이름(String) 또는 성 번호(int)
var _on: Variant = "border"


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "비축")
	add_text("성마다 군주 식량을 며칠분 쌓아 둘지 정합니다. 목표보다 많이 모자란 성에는 매달 1일 가까운 넉넉한 성이 수송대를 보냅니다. 국경 현성은 적과 맞닿은 현과 그 바로 뒷줄 현입니다. 국경에 있는 중성과 대성은 두 일수 중 많은 쪽을 따릅니다.", "일수")
	add_text("나라 식량이 모든 목표를 채우기에 모자라면 모든 성의 목표를 같은 비율로 줄여 고르게 나눕니다. 창고 한도를 넘는 식량은 썩으므로 목표에 넣지 않습니다. 지키던 비축을 지킬 수 없게 되면 대사농이 알려 줍니다. 대사농은 군주가 문관 가운데 저절로 뽑습니다.", "모자랄 때")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	_list = UiTheme.card_list(left, LIST_WIDTH, HEIGHT - 110)
	left.add_child(UiTheme.ribbon_label("따로 정할 성"))
	var picks := HBoxContainer.new()
	left.add_child(picks)
	_seat_pick = _option(picks, func(_i: int) -> void: _fill_cities())
	_city_pick = _option(picks, func(_i: int) -> void: _add_exception())
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = DETAIL_WIDTH
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	var pick := UiTheme.block(right, "비축 일수", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	pick.add_child(head)
	_name = _label(head, 26, UiTheme.TEXT, UiTheme.serif())
	_sub = _label(head, 15, UiTheme.DIM, UiTheme.body())
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_big = _label(head, 30, UiTheme.GOLD, UiTheme.strong())
	_slider = HSlider.new()
	_slider.max_value = GameConfig.STOCK_DAYS_MAX
	_slider.step = GameConfig.STOCK_DAYS_STEP
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.custom_minimum_size.y = 32
	_slider.value_changed.connect(_on_slide)
	pick.add_child(_slider)
	_drop = Button.new()
	_drop.text = "예외를 없애고 정책대로"
	_drop.focus_mode = Control.FOCUS_NONE
	_drop.pressed.connect(_on_drop)
	pick.add_child(_drop)
	var land := UiTheme.block(right, "나라 식량", 8)
	_need = Meter.new("목표를 채울 수 있는 만큼")
	land.add_child(_need)
	_flow = Meter.new("하루 들어옴 / 나감")
	land.add_child(_flow)
	_facts = _label(land, 17, UiTheme.TEXT, UiTheme.body())
	_verdict = _label(land, 18, UiTheme.TEXT, UiTheme.body())
	_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verdict.custom_minimum_size = Vector2(DETAIL_WIDTH - 60, 56)


func _option(parent: Container, action: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size.x = LIST_WIDTH / 2.0 - 4
	o.clip_text = true
	o.item_selected.connect(action)
	parent.add_child(o)
	return o


func _label(parent: Container, font_size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func open_window() -> void:
	super()
	_fill_seats()
	refresh()


func _realm() -> RealmData:
	var me := game.world.player_realm
	return game.world.realms[me] if me >= 0 and me < game.world.realms.size() else null


## 왼쪽 패를 다시 만듦 (고른 것은 그대로)
func refresh() -> void:
	var world := game.world
	var realm := _realm()
	if realm == null:
		return
	if _on is int and (world.cities[_on].realm != realm.id or world.cities[_on].stock_days < 0):
		_on = "border"
	UiTheme.clear(_list)
	_cards = {}
	var group := ButtonGroup.new()
	for key: String in StockPolicy.KEYS:
		_put(key, PickCard.make(StockPolicy.NAMES[key]), group)
	for c in Realms.cities_of(world, realm.id):
		if world.cities[c].stock_days >= 0:
			_put(c, PickCard.make(world.cities[c].name), group)
	_show()


func _put(what: Variant, card: PickCard, group: ButtonGroup) -> void:
	card.button_group = group
	card.button_pressed = typeof(what) == typeof(_on) and what == _on
	card.pressed.connect(func() -> void:
		_on = what
		_show())
	_cards[what] = card
	_list.add_child(card)


func _show() -> void:
	var world := game.world
	var realm := _realm()
	var exception := _on is int
	var days: float = world.cities[_on].stock_days if exception else float(realm.stock_days[_on])
	_name.text = world.cities[_on].name if exception else StockPolicy.NAMES[_on]
	_slider.set_value_no_signal(days)
	_big.text = "%d일분" % int(days)
	_drop.visible = exception
	var o := StockPolicy.outlook(world, realm.id)
	_sub.text = "이 성만 따로" if exception else "성 %d곳" % int(o.count[_on])
	for what: Variant in _cards:
		var card: PickCard = _cards[what]
		if what is int:
			var city := world.cities[what]
			card.sub = "따로 정함 · 지금 %d일분" % int(city.food_reserve_days())
			card.set_numbers([["일분", str(int(city.stock_days))]])
		else:
			card.sub = "성 %d곳 · 목표 %s" % [int(o.count[what]), ReportStyle.short(o.sum[what])]
			card.set_numbers([["일분", str(int(realm.stock_days[what]))]])
	_show_land(world, realm, o)


## 나라 식량 셈
func _show_land(world: World, realm: RealmData, o: Dictionary) -> void:
	var gap: float = o.have - o.need
	var ok := gap >= 0.0
	_need.show_value("%d%%" % int(o.fill * 100.0), o.fill, UiTheme.GOLD if ok else UiTheme.RED, UiTheme.TEXT if ok else UiTheme.RED)
	var most := maxf(maxf(o.income, o.spend), 1.0)
	_flow.show_value("+%s / −%s" % [ReportStyle.short(o.income), ReportStyle.short(o.spend)], o.income / most,
			UiTheme.GOLD if o.income >= o.spend else UiTheme.RED)
	_flow.set_mark(o.spend / most, "")
	_flow.tooltip_text = "막대는 세금으로 들어오는 식량, 흰 눈금은 병사와 문관, 말이 쓰는 식량"
	var month := "아직 기록 없음" if not o.known else "%s%s" % ["+" if o.month >= 0.0 else "−", ReportStyle.short(absf(o.month))]
	_facts.text = "전체 식량 %s     목표 합계 %s     지난 한 달 변동 %s" % [ReportStyle.short(o.have), ReportStyle.short(o.need), month]
	var left := StockPolicy.months_left(o)
	if not ok:
		_verdict.text = "%s이 모자랍니다. 모든 성을 목표의 %d%%까지만 채웁니다." % [ReportStyle.short(-gap), int(o.fill * 100.0)]
	elif left < INF and left <= 120.0:
		_verdict.text = "목표를 채우고 %s이 남지만, 이대로 줄면 약 %d달 뒤 모자라게 됩니다." % [ReportStyle.short(gap), maxi(ceili(left), 1)]
	else:
		_verdict.text = "목표를 모두 채우고 %s이 남습니다." % ReportStyle.short(gap)
	_verdict.add_theme_color_override("font_color", UiTheme.TEXT if ok else UiTheme.RED)


func _on_slide(v: float) -> void:
	var realm := _realm()
	if _on is int:
		game.world.cities[_on].stock_days = v
	else:
		realm.stock_days[_on] = v
	StockPolicy.changed(game.world, realm.id)
	_show()


func _on_drop() -> void:
	game.world.cities[_on].stock_days = -1.0
	StockPolicy.changed(game.world, game.world.player_realm)
	_on = "border"
	_fill_cities()
	refresh()


## 군 고르기 → 그 군의 내 성 고르기 (성이 수백 곳이어도 찾기 쉽게)
func _fill_seats() -> void:
	_seat_pick.clear()
	var world := game.world
	var seen := {}
	for c in Realms.cities_of(world, world.player_realm):
		var city := world.cities[c]
		var seat := city.seat if city.seat >= 0 else c
		if not seen.has(seat):
			seen[seat] = true
			_seat_pick.add_item(city.commandery if city.seat >= 0 else city.name, seat)
	_fill_cities()


func _fill_cities() -> void:
	_city_pick.clear()
	if _seat_pick.selected < 0:
		return
	var world := game.world
	var seat := _seat_pick.get_selected_id()
	for c in Realms.cities_of(world, world.player_realm):
		var city := world.cities[c]
		if (city.seat == seat or c == seat) and city.stock_days < 0:
			_city_pick.add_item(city.name, c)
	_city_pick.select(-1)
	_city_pick.text = "성 고르기"


## 고른 성을 예외로: 지금 따르던 일수에서 시작
func _add_exception() -> void:
	var world := game.world
	var id := _city_pick.get_selected_id()
	if id < 0:
		return
	world.cities[id].stock_days = StockPolicy.days_of(world, world.cities[id])
	StockPolicy.changed(world, world.player_realm)
	_on = id
	_fill_cities()
	refresh()
