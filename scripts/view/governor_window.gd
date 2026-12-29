class_name GovernorWindow
extends PausingWindow
## 태수 창: 내 성마다 태수를 임명합니다 (사용자 결정 2026-12-23: 태수만 직접 임명, 나머지 문관은 저절로 일함).
##
## 위: 내 성 표 (태수, 행정·용인, 장부율, 문관 자리, 걷힌 세금). 성의 [고르기]를 누르면
## 아래: 그 성에 보낼 수 있는 사람 (재주 순, 다른 성 사람은 부임까지 걸리는 날) 과 [임명] 버튼.
## 아첨은 아무도 모르므로 보여 주지 않습니다. 대신 "걷힌 세금"이 장부율보다 많이 낮으면 누군가 빼돌리는 것입니다.
## 임명 규칙은 Governors 에 있고, 이 창은 Governors.appoint 만 부릅니다.

const WIDTH := 1000
## 성 표는 줄 수만큼만, 많아도 이 높이까지
const CITY_LIST_HEIGHT := 220
const ROW_HEIGHT := 44
const PEOPLE_LIST_HEIGHT := 300

var game: GameLoop
var _city_grid: GridContainer
var _people_title: Label
var _people_grid: GridContainer
var _auto: CheckBox
## 지금 태수를 고르는 성
var _city_id := -1


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "태수")
	add_text("태수의 용인술은 성 안 요직에 앉히는 사람, 과거 석차, 천거를 정합니다. 높으면 유능한 사람을, 낮으면 아첨꾼을 씁니다. 문관이 모자라거나 서툴면 백성이 호구 장부에서 빠져 세금과 징병이 줄어듭니다. 태수가 없는 성에 군주가 살면 군주가 직접 다스립니다. 군에 딸린 현의 현령은 저절로 임명됩니다.")
	_auto = CheckBox.new()
	_auto.text = "빈 태수 자리를 저절로 채우기"
	_auto.tooltip_text = "매달 1일, 군주의 용인술대로 고릅니다"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.toggled.connect(func(on: bool) -> void: game.world.realms[game.world.player_realm].auto_governor = on)
	body.add_child(_auto)
	_city_grid = _scroll_grid(8, CITY_LIST_HEIGHT)
	_people_title = Label.new()
	_people_title.add_theme_font_size_override("font_size", UiTheme.FONT_SECTION)
	_people_title.add_theme_font_override("font", UiTheme.serif())
	body.add_child(_people_title)
	_people_grid = _scroll_grid(8, PEOPLE_LIST_HEIGHT)


func open_window() -> void:
	super()
	refresh()


## 두 표를 지금 데이터로 다시 만듦
func refresh() -> void:
	var world := game.world
	if world.player_realm < 0 or world.player_realm >= world.realms.size():
		return
	_auto.set_pressed_no_signal(world.realms[world.player_realm].auto_governor)
	# 딸린 현의 현령은 저절로 채워지므로 군치소(와 나누지 않은 성)만 보임 (Governors.is_auto_city, 2026-12-23)
	var mine := Realms.cities_of(world, world.player_realm).filter(func(c: int) -> bool: return not Governors.is_county(world.cities[c]))
	if not mine.has(_city_id):
		_city_id = mine[0] if not mine.is_empty() else -1
	_fill(_city_grid, ["성", "태수", "행정", "용인", "장부율", "문관 자리", "걷힌 세금", ""])
	for id in mine:
		_add_city(world.cities[id])
	(_city_grid.get_parent() as Control).custom_minimum_size.y = mini(CITY_LIST_HEIGHT, ROW_HEIGHT * (mine.size() + 1))
	_fill(_people_grid, ["이름", "나이", "지금", "행정", "용인", "모사", "충성", ""])
	if _city_id < 0:
		_people_title.text = "내 성이 없습니다"
		return
	var city := world.cities[_city_id]
	var ids := Governors.candidates(world, city)
	_people_title.text = "%s에 보낼 수 있는 사람" % city.name
	_people_title.tooltip_text = "충성 %d 이상, 행정과 용인이 높은 순" % GameConfig.LOYALTY_COUNCIL_MIN
	_people_title.mouse_filter = Control.MOUSE_FILTER_PASS
	var governors := Governors.all_ids(world)
	for id in ids:
		_add_person(city, id, governors)
	if ids.is_empty():
		_people_title.text = "%s에 보낼 수 있는 사람이 없습니다" % city.name


## "만총 (행정 60·용인 55)" / 군주가 직접 / 없음. 상태창도 같이 씀
static func governor_text(world: World, city: CityData) -> String:
	var store := world.store
	var head := Governors.head(world, city)
	if city.governor >= 0:
		var t := "%s (행정 %d·용인 %d)" % [store.names[city.governor], int(store.admin[city.governor]), int(store.judgment[city.governor])]
		if head < 0:
			t += " " + _absence(world, city)
		return t
	if head >= 0:
		return "군주 %s 직접 (행정 %d·용인 %d)" % [store.names[head], int(store.admin[head]), int(store.judgment[head])]
	return "없음"


## 자리를 비운 까닭
static func _absence(world: World, city: CityData) -> String:
	if world.today < city.governor_from:
		return "%d일 뒤 부임" % (city.governor_from - world.today)
	return "출정 중"


func _add_city(city: CityData) -> void:
	var world := game.world
	var store := world.store
	var head := Governors.head(world, city)
	var who := head if city.governor < 0 else city.governor
	var name := "없음"
	if who >= 0:
		name = store.names[who]
		if city.governor < 0:
			name += " (군주가 직접)"
		elif head < 0:
			name += " (%s)" % _absence(world, city)
	_cell(_city_grid, ("▶ " if city.id == _city_id else "") + city.name)
	_cell(_city_grid, name)
	_cell(_city_grid, str(int(store.admin[who])) if who >= 0 else "-")
	_cell(_city_grid, str(int(store.judgment[who])) if who >= 0 else "-")
	var target: float = city.registry.target
	var trend := " ▲" if target > city.registered + 0.005 else (" ▼" if target < city.registered - 0.005 else "")
	_cell(_city_grid, "%d%%%s" % [roundi(city.registered * 100), trend])
	_cell(_city_grid, "%d / %d" % [int(city.registry.filled), int(city.registry.posts)])
	_cell(_city_grid, "%d%%" % roundi(Registry.collected_share(city) * 100))
	_button(_city_grid, "고르기", func() -> void:
		_city_id = city.id
		refresh())


func _add_person(city: CityData, id: int, governors: Dictionary) -> void:
	var world := game.world
	var store := world.store
	var where := world.cities[store.city_id[id]]
	var job := "%s %s" % [where.name, Governors.title(where)] if governors.has(id) else "%s %s" % [where.name, PopulationStore.RANK_NAMES[store.rank[id]]]
	_cell(_people_grid, store.names[id])
	_cell(_people_grid, str(store.get_age(id, world.today)))
	_cell(_people_grid, job)
	for v in [store.admin[id], store.judgment[id], store.politics[id], store.loyalty[id]]:
		_cell(_people_grid, str(int(v)))
	var days := Governors.travel_days(world, where.id, city.id)
	_button(_people_grid, "임명" if days == 0 else "임명 (%d일 뒤 부임)" % days, func() -> void:
		var why := Governors.appoint(world, city, id)
		refresh()
		if why != "":
			_people_title.text = why)


## 스크롤되는 표 하나를 창에 붙임
func _scroll_grid(columns: int, height: int) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(WIDTH, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	return grid


## 표를 비우고 머리글을 씀
func _fill(grid: GridContainer, headers: Array) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for h in headers:
		var label := _cell(grid, h)
		label.add_theme_color_override("font_color", UiTheme.INK_DIM)
		label.add_theme_font_size_override("font_size", 15)


func _cell(grid: GridContainer, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	return label


func _button(grid: GridContainer, text: String, on_pressed: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	grid.add_child(b)
