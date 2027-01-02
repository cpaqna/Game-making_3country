class_name TransportWindow
extends PausingWindow
## 이 파일이 하는 일: 물자 수송 창. 내 성 하나에서 다른 내 성으로 식량·말·배를 얼마나 보낼지 정합니다. (사용자 요청 2027-01-02)
##
## 왼쪽 두 줄: 보낼 성(여유가 많은 순)과 받을 성(보낼 성에서 가까운 순). 목록에 없는 성은 [지도에서 고르기]
## 오른쪽: 무엇을 보낼지 단추 셋, 두 성의 지금 형편과 보낸 뒤의 형편, 양 막대 하나와 [보내기]
## 셈과 보내기는 모두 Transport 가 합니다.

const LIST_WIDTH := 290
const LIST_HEIGHT := 480
const DETAIL_WIDTH := 480

## 수송대가 떠남 (지도와 전쟁 탭을 새로 그리게)
signal sent

var game: GameLoop
var stage: MapStage
## 지도에서 고르는 칸이 보낼 성인지 (아니면 받을 성)
var _map_from := false
var from := -1
var to := -1
var goods := Transport.Goods.FOOD
var _offer: Dictionary = {"most": 0.0, "why": ""}
var _from_list: VBoxContainer
var _to_list: VBoxContainer
var _kinds: Array[Button] = []
var _from_meter: Meter
var _to_meter: Meter
var _coming: Label
var _big: Label
var _slider: HSlider
var _facts: Label
var _note: Label
var _go: Button


func build(p_game: GameLoop, p_stage: MapStage) -> void:
	game = p_game
	stage = p_stage
	stage.target_picked.connect(_on_picked)
	setup(game.time, "물자 수송")
	add_text("보내는 성의 짐꾼이 수레나 배에 식량을 싣고 길을 걸어갑니다. 오가며 먹을 몫도 보내는 성이 냅니다. 강으로 이어져 있으면 배를 먼저 쓰고, 남은 몫은 수레로 보냅니다.", "식량")
	add_text("말은 짐꾼이 몰고 걸어갑니다. 배는 내 나루에서 내 나루로만 옮길 수 있고, 사공은 걸어서 돌아옵니다.", "말과 배")
	add_text("수송대는 지도에서 실제로 움직입니다. 길 곁의 적 성이나 적군에게 빼앗길 수 있어, 내정 창에서 호위를 켜 두면 병사가 따라갑니다. 받을 성이 그사이 포위되거나 넘어가면 싣고 돌아옵니다. 달마다 저절로 오가는 식량 이송은 그대로 이어지므로, 비축 목표를 넘겨 쌓은 식량은 모자란 다른 성으로 나뉠 수 있습니다. 한 성에 계속 쌓아 두려면 비축 창에서 그 성만 일수를 따로 정하세요.", "길에서 생기는 일")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	_from_list = _column(row, "보낼 성", true)
	_to_list = _column(row, "받을 성", false)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = DETAIL_WIDTH
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	right.add_child(tabs)
	var group := ButtonGroup.new()
	for g in Transport.NAMES.size():
		var b := Button.new()
		b.text = Transport.NAMES[g]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = g == goods
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			goods = g
			refresh())
		tabs.add_child(b)
		_kinds.append(b)
	var state := UiTheme.block(right, "보낸 뒤", 8)
	_from_meter = Meter.new("")
	state.add_child(_from_meter)
	_to_meter = Meter.new("")
	state.add_child(_to_meter)
	_coming = _label(state, 16, UiTheme.DIM, UiTheme.body())
	var load := UiTheme.block(right, "보낼 양", 8)
	_big = _label(load, 30, UiTheme.GOLD, UiTheme.strong())
	_slider = HSlider.new()
	_slider.min_value = 1
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.custom_minimum_size.y = 32
	_slider.tooltip_text = "끝까지 밀면 보낼 성의 짐꾼과 배, 식량이 허락하는 가장 많은 양입니다"
	_slider.value_changed.connect(func(_v: float) -> void: _show_load())
	load.add_child(_slider)
	_facts = _label(load, 17, UiTheme.TEXT, UiTheme.body())
	_note = _label(load, 16, UiTheme.RED, UiTheme.body())
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(DETAIL_WIDTH - 60, 66)
	_go = Button.new()
	_go.text = "보내기"
	_go.focus_mode = Control.FOCUS_NONE
	UiTheme.make_primary(_go)
	_go.pressed.connect(_on_go)
	load.add_child(_go)


func _column(row: Container, title: String, is_from: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	row.add_child(box)
	box.add_child(UiTheme.ribbon_label(title))
	var list := UiTheme.card_list(box, LIST_WIDTH, LIST_HEIGHT)
	var on_map := Button.new()
	on_map.text = "지도에서 고르기"
	on_map.focus_mode = Control.FOCUS_NONE
	on_map.pressed.connect(func() -> void: _pick_on_map(is_from))
	box.add_child(on_map)
	return list


func _label(parent: Container, font_size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## 창을 엶. 지금 보는 성이 내 성이면 그 성에서 보내는 것으로 시작
func open_with(selected: int) -> void:
	var world := game.world
	if not _mine(from) or _mine(selected):
		from = selected if _mine(selected) else -1
	if not _mine(to) or to == from:
		to = -1
	if from < 0:
		var mine := _by_spare()
		from = mine[0] if not mine.is_empty() else -1
	if to < 0 and from >= 0:
		var close := _by_distance(world, from)
		to = close[0] if not close.is_empty() else -1
	open_window()
	refresh()


## [수송] 단추: 여닫음. 지도에서 고르던 중이면 그만두고 고르던 창으로 돌아감
func toggle_for(selected: int) -> void:
	if stage.cancel_pick():
		return
	if visible:
		close_window()
	else:
		open_with(selected)


## 창을 감추고(시간은 멈춘 채) 다른 칸의 성 둘레에서 내 성을 누르게 함
func _pick_on_map(for_from: bool) -> void:
	var other := to if for_from else from
	if other < 0:
		return
	_map_from = for_from
	visible = false
	var hint := "%s(으)로 물자를 보낼 내 성을 누르세요" if for_from else "%s에서 보낸 물자를 받을 내 성을 누르세요"
	stage.pick_target(other, PackedInt32Array(_by_distance(game.world, other).slice(0, GameConfig.TARGET_LIST_COUNT)), TargetOverlay.Purpose.SEND, hint % game.world.cities[other].name)


## 성을 고름 (-1 = 취소)
func _on_picked(city_id: int) -> void:
	if stage.target_overlay.purpose != TargetOverlay.Purpose.SEND:
		return  # 출정 창이 고르는 중
	open_window()
	if city_id >= 0:
		choose(_map_from, city_id)


## 지도에서 고른 성을 넣음. 두 성이 같아지면 서로 바꿈
func choose(for_from: bool, city_id: int) -> void:
	if for_from:
		if city_id == to:
			to = from
		from = city_id
	else:
		if city_id == from:
			from = to
		to = city_id
	refresh()


func _mine(c: int) -> bool:
	return c >= 0 and c < game.world.cities.size() and game.world.cities[c].realm == game.world.player_realm


## 보내고도 남는 양: 식량은 비축 목표를 넘는 몫, 말과 배는 가진 것 모두
func _spare(c: int) -> float:
	var city := game.world.cities[c]
	return city.food - StockPolicy.goal(game.world, city) if goods == Transport.Goods.FOOD else Transport.stock(city, goods)


func _by_spare() -> Array[int]:
	var out := Realms.cities_of(game.world, game.world.player_realm).duplicate()
	var key := {}
	for c: int in out:
		key[c] = _spare(c)
	out.sort_custom(func(a: int, b: int) -> bool: return key[a] > key[b] if key[a] != key[b] else a < b)
	return out


## origin 에서 가까운 내 성들 (배를 보낼 때는 나루만)
func _by_distance(world: World, origin: int) -> Array[int]:
	var key := {}
	var out: Array[int] = []
	for c in Realms.cities_of(world, world.player_realm):
		if c == origin or (goods == Transport.Goods.BOATS and Waterways.neighbors(world, c).is_empty()):
			continue
		var d := Realms.route_days(world, origin, c)
		if d >= 0.0:
			key[c] = d
			out.append(c)
	out.sort_custom(func(a: int, b: int) -> bool: return key[a] < key[b] if key[a] != key[b] else a < b)
	return out


func refresh() -> void:
	var world := game.world
	_fill(_from_list, _by_spare(), from, func(c: int) -> void:
		choose(true, c))
	_fill(_to_list, _by_distance(world, from) if from >= 0 else [] as Array[int], to, func(c: int) -> void:
		choose(false, c))
	_offer = Transport.offer(world, goods, from, to)
	var most := int(_offer.most)
	var ok := most >= 1
	_go.disabled = not ok
	_slider.editable = ok
	_slider.max_value = maxi(most, 1)
	_slider.step = 1 if most <= 1000 else 10
	_slider.set_value_no_signal(_suggest(most))
	_coming.text = _coming_text()
	_show_load()


## 처음 눈금: 식량은 받을 성의 비축 목표에 모자란 만큼(보낼 성의 여유 안), 아니면 한도의 절반
func _suggest(most: int) -> int:
	if goods == Transport.Goods.FOOD and to >= 0:
		var city := game.world.cities[to]
		var lack := StockPolicy.goal(game.world, city) - city.food - ReliefConvoys.incoming(game.world, to)
		var n := int(minf(lack, _spare(from)))
		if n >= GameConfig.RELIEF_MIN_AMOUNT:
			return mini(n, most)
	return maxi(most / 2, 1)


## 고른 성이 목록 밖이면(지도에서 고른 먼 성) 맨 위에 넣음
func _fill(box: VBoxContainer, ids: Array[int], picked: int, on_pick: Callable) -> void:
	UiTheme.clear(box)
	var shown := ids.slice(0, GameConfig.TRANSPORT_LIST_COUNT)
	if picked >= 0 and not shown.has(picked):
		shown.push_front(picked)
	var group := ButtonGroup.new()
	for c: int in shown:
		var city := game.world.cities[c]
		var card := PickCard.make(city.name, _state(city), [[Transport.NAMES[goods], _amount_text(Transport.stock(city, goods))]], LIST_WIDTH - 20)
		card.button_group = group
		card.button_pressed = c == picked
		card.pressed.connect(on_pick.bind(c))
		box.add_child(card)


func _state(city: CityData) -> String:
	if goods != Transport.Goods.FOOD:
		return city.commandery if city.commandery != "" else "병사 %s명" % ReportStyle.comma(city.census.soldiers)
	var gap := city.food - StockPolicy.goal(game.world, city)
	return "%s %s" % ["여유" if gap >= 0.0 else "모자람", ReportStyle.short(absf(gap))]


func _amount_text(n: float) -> String:
	return ReportStyle.short(n) if goods == Transport.Goods.FOOD else "%d%s" % [int(n), Transport.UNITS[goods]]


func _coming_text() -> String:
	if to < 0:
		return ""
	var list := Transport.incoming(game.world, to)
	if list.is_empty():
		return "%s: 오고 있는 물자 없음" % game.world.cities[to].name
	var texts := PackedStringArray()
	for a in list.slice(0, 2):
		texts.append("%s %s" % [SupplyReport.load_text(a), SupplyReport.when("", SupplyRequest.days_left(game.world, a)).strip_edges()])
	return "오는 중: %s%s" % [", ".join(texts), " 외 %d" % (list.size() - 2) if list.size() > 2 else ""]


func _show_load() -> void:
	var world := game.world
	_note.add_theme_color_override("font_color", UiTheme.RED)
	if int(_offer.most) < 1:
		_big.text = "보낼 수 없습니다"
		_facts.text = ""
		_note.text = _offer.why
		_meter(_from_meter, from, 0.0)
		_meter(_to_meter, to, 0.0)
		return
	var n := _slider.value
	var use := Transport.load_out(goods, _offer, n)
	_big.text = "%s %s%s" % [Transport.NAMES[goods], ReportStyle.comma(int(n)), Transport.UNITS[goods]]
	var parts := PackedStringArray()
	if use.boats > 0:
		parts.append("배 %d척" % use.boats)
	if use.carts > 0:
		parts.append("수레 %d대" % use.carts)
	parts.append("짐꾼 %d명" % use.crew)
	parts.append("%d일 뒤 도착" % maxi(ceili(use.days), 1))
	_facts.text = " · ".join(parts)
	_meter(_from_meter, from, -use.food if goods == Transport.Goods.FOOD else -n)
	_meter(_to_meter, to, n)
	var notes := PackedStringArray()
	var eaten: float = use.food - (n if goods == Transport.Goods.FOOD else 0.0)
	notes.append("길에서 먹을 식량 %s은 따로 나갑니다." % ReportStyle.comma(int(eaten)))
	if _offer.relay >= 0:
		notes.append("%s에서 %s 갈아 싣습니다." % [world.cities[_offer.relay].name, "수레로" if _offer.boat else "배로"])
	var foes := ConvoyRaids.threats(world, _offer.path, world.player_realm, _offer.boat) if goods != Transport.Goods.BOATS else {}
	if not foes.is_empty():
		notes.append("가는 길 곁에 적 성이 %d곳 있어 습격당할 수 있습니다." % foes.size())
	else:
		_note.add_theme_color_override("font_color", UiTheme.DIM)
	_note.text = " ".join(notes)


## 성 하나의 막대: 식량은 며칠분인지와 비축 목표 눈금, 말과 배는 두 성을 합친 것 가운데 몫
func _meter(m: Meter, c: int, change: float) -> void:
	if c < 0:
		m.label = ""
		m.show_value("", 0.0)
		return
	var world := game.world
	var city := world.cities[c]
	var after := maxf(Transport.stock(city, goods) + change, 0.0)
	m.label = city.name
	m.set_mark(-1.0, "")
	if goods != Transport.Goods.FOOD:
		var both := 1.0
		for id in [from, to]:
			both += Transport.stock(world.cities[id], goods) if id >= 0 else 0.0
		m.show_value("%s → %s" % [_amount_text(Transport.stock(city, goods)), _amount_text(after)], after / both)
		return
	var goal := StockPolicy.goal(world, city)
	var top := maxf(maxf(goal, maxf(city.food, after)), 1.0) * 1.1
	m.show_value("%s → %s" % [_amount_text(city.food), _amount_text(after)], after / top, UiTheme.GOLD if after >= goal else UiTheme.RED)
	m.set_mark(goal / top, "비축 목표")


func _on_go() -> void:
	var n := _slider.value
	var convoys := Transport.send(game.world, goods, from, to, n)
	sent.emit()
	refresh()
	if convoys.is_empty():
		_note.text = "보내지 못했습니다."
		return
	_note.add_theme_color_override("font_color", UiTheme.GOOD)
	_note.text = "%s → %s 수송대가 떠났습니다." % [game.world.cities[from].name, game.world.cities[to].name]
