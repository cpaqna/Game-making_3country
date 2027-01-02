class_name GatherWindow
extends PausingWindow
## 이 파일이 하는 일: 집결 창. 출정할 때 병사를 함께 징발할 현성을 고릅니다. (사용자 요청 2027-01-02)
##
## "기본적으로는 출정하는 성 병력만 출정하는 걸로 하고, 집결 버튼을 만들어서 징발대상 현성을 고를 수 있게하자"
##
## 출정 창의 [집결] 단추로 엽니다. 떠나는 성과 같은 묶음(Commandery.group)의 현성이 가까운 순서로 패(PickCard)로 놓이고,
## 누를 때마다 징발할지 말지가 바뀝니다. 고른 현성의 병사는 떠나는 성까지 걸어와 모인 뒤 함께 떠납니다 (Muster).
## 국경 현과 요충지 나루는 수비대를 빼고 몇 명을 데려올 수 있는지 함께 보여 줍니다.
## 이 창은 고르기만 합니다. 계산은 Muster / Expedition 이 합니다.

const S := preload("res://scripts/view/report_style.gd")
const COLUMNS := 3

## 고른 현성이 바뀜 (출정 창이 병사 수를 다시 셈)
signal changed

var game: GameLoop
var rally := -1  # 떠나는 성
## 함께 징발할 현성 (떠나는 성은 넣지 않음): 성 번호 → true
var picked := {}
var _summary: Label
var _grid: GridContainer
var _cards := {}  # 성 번호 → PickCard


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "집결")
	add_text("고른 현성의 병사가 떠나는 성까지 걸어와 모인 뒤 함께 떠납니다. 가장 먼 현성의 병사가 닿을 때까지 기다리므로, 급하면 가까운 곳만 고르세요. 국경 현과 요충지 나루는 수비대를 남기고, 출정 창에서 병사를 그보다 많이 고를 때만 수비대까지 데려갑니다.")
	_summary = Label.new()
	_summary.add_theme_font_override("font", UiTheme.strong())
	_summary.add_theme_font_size_override("font_size", 20)
	body.add_child(_summary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for item: Array in [["모두", func(_c: int) -> bool: return true],
			["국경 현 빼고", func(c: int) -> bool: return Muster.kept(game.world, c) == 0],
			["떠나는 성만", func(_c: int) -> bool: return false]]:
		var b := Button.new()
		b.text = item[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick_all.bind(item[1]))
		row.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(880, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)


## 떠나는 성이 바뀌면 고른 것을 비움 (기본 = 떠나는 성의 병사만)
func set_rally(city_id: int) -> void:
	if rally != city_id:
		rally = city_id
		picked = {}


## 징발하는 성 모두 (떠나는 성이 맨 앞). 그사이 잃었거나 끊긴 성은 뺌
func cities() -> PackedInt32Array:
	var out := PackedInt32Array([rally])
	for c in Commandery.group(game.world, rally):
		if c != rally and picked.has(c):
			out.append(c)
	return out


func show_cards() -> void:
	var world := game.world
	for old in _grid.get_children():
		old.queue_free()
	_cards = {}
	var days := world.routes.days_within(world, rally, world.cities[rally].realm)
	for c in Muster.by_distance(world, Commandery.group(world, rally), rally):
		var have := int(world.cities[c].census.soldiers)
		var kept := Muster.kept(world, c)
		var sub := "떠나는 성" if c == rally else "걸어서 %s" % S.days(float(days[c]) / RouteFinder.PER_DAY) + "일"
		if kept > 0:
			sub += " · 수비대 %d" % kept
		var card := PickCard.make(world.cities[c].name, sub, [["병사", S.comma(have)]], 270)
		card.button_pressed = c == rally or picked.has(c)
		card.disabled = c == rally or have == 0
		card.toggled.connect(_on_card.bind(c))
		_grid.add_child(card)
		_cards[c] = card
	_tell()
	open_window()


func _on_card(on: bool, city_id: int) -> void:
	if on:
		picked[city_id] = true
	else:
		picked.erase(city_id)
	_tell()
	changed.emit()


func _pick_all(rule: Callable) -> void:
	picked = {}
	for c: int in _cards:
		if c == rally:
			continue
		var on: bool = not _cards[c].disabled and rule.call(c)
		if on:
			picked[c] = true
		_cards[c].set_pressed_no_signal(on)
		_cards[c].queue_redraw()
	_tell()
	changed.emit()


func _tell() -> void:
	var world := game.world
	var list := cities()
	var gather := Muster.days(world, rally, list)
	_summary.text = "현성 %d곳 · 병사 %s명 (수비대를 빼면 %s명) · %s" % [list.size(), S.comma(Muster.soldiers(world, list)),
		S.comma(Muster.soldiers(world, list) - Muster.kept_in(world, list)), "모이는 데 %d일" % gather if gather > 0 else "바로 떠남"]
