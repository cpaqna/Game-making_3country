class_name GovernorWindow
extends PausingWindow
## 태수 창: 내 성마다 태수를 임명합니다 (사용자 결정 2026-12-23: 태수만 직접 임명, 나머지 문관은 저절로 일함).
##
## 왼쪽: 내 성 / 가운데: 그 성에 보낼 수 있는 사람 (재주 순) / 오른쪽: 고른 사람과 지금 태수의 견주기 + [임명] 버튼 하나
## (사용자 의견 2026-12-29: 줄마다 단추가 달린 표가 줄줄 늘어선 것이 보기 싫음 → 고르는 패와 막대로)
## 아첨은 아무도 모르므로 보여 주지 않습니다. 대신 "걷힌 세금"이 장부율보다 많이 낮으면 누군가 빼돌리는 것입니다.
## 임명 규칙은 Governors 에 있고, 이 창은 Governors.appoint 만 부릅니다.

const HEIGHT := 630
const CITY_WIDTH := 230
const PEOPLE_WIDTH := 400
const DETAIL_WIDTH := 400

var game: GameLoop
var _auto: CheckBox
var _cities: VBoxContainer
var _people_title: Label
var _people: VBoxContainer
var _state: Dictionary = {}  # "registered"·"posts"·"tax" → Meter
var _picked_name: Label
var _picked_sub: Label
var _stats: Dictionary = {}  # "admin"·"judgment"·"politics"·"loyalty" → Meter
var _go: Button
## 지금 태수를 고르는 성과 고른 사람
var _city_id := -1
var _person := -1


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "태수")
	add_text("성 안 요직에 앉히는 사람, 과거 석차, 천거와 천인장·장군 승진은 태수와 군주의 용인술을 합쳐 정합니다 (태수의 몫이 더 큽니다). 높으면 유능한 사람을, 낮으면 아첨꾼을 씁니다. 문관이 모자라거나 서툴면 백성이 호구 장부에서 빠져 세금과 징병이 줄어듭니다. 태수가 없는 성에 군주가 살면 군주가 직접 다스립니다. 군에 딸린 현의 현령은 저절로 임명됩니다.")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	_cities = UiTheme.card_list(row, CITY_WIDTH, HEIGHT)
	var middle := VBoxContainer.new()
	row.add_child(middle)
	_people_title = UiTheme.ribbon_label("")
	middle.add_child(_people_title)
	_people = UiTheme.card_list(middle, PEOPLE_WIDTH, HEIGHT - 44)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = DETAIL_WIDTH
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	var pick := UiTheme.block(right, "고른 사람", 6)
	_picked_name = Label.new()
	_picked_name.add_theme_font_override("font", UiTheme.serif())
	_picked_name.add_theme_font_size_override("font_size", 28)
	var who := HBoxContainer.new()  # 이름과 나이·자리를 한 줄에
	who.add_theme_constant_override("separation", 14)
	pick.add_child(who)
	who.add_child(_picked_name)
	_picked_sub = Label.new()
	_picked_sub.add_theme_color_override("font_color", UiTheme.DIM)
	who.add_child(_picked_sub)
	for item: Array in [["admin", "행정"], ["judgment", "용인"], ["politics", "모사"], ["loyalty", "충성"]]:
		_stats[item[0]] = Meter.new(item[1])
		_stats[item[0]].tooltip_text = "흰 눈금은 지금 다스리는 사람"
		pick.add_child(_stats[item[0]])
	_go = Button.new()
	_go.focus_mode = Control.FOCUS_NONE
	UiTheme.make_primary(_go)
	_go.pressed.connect(_on_go)
	pick.add_child(_go)
	var state := UiTheme.block(right, "지금 이 성", 4)
	for item: Array in [["registered", "호구 장부"], ["posts", "문관 자리"], ["tax", "걷힌 세금"]]:
		_state[item[0]] = Meter.new(item[1])
		_state[item[0]].custom_minimum_size.y = 44
		state.add_child(_state[item[0]])
	_auto = CheckBox.new()
	_auto.text = "빈 태수 자리를 저절로 채우기"
	_auto.tooltip_text = "매달 1일, 군주의 용인술대로 고릅니다"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.toggled.connect(func(on: bool) -> void: game.world.realms[game.world.player_realm].auto_governor = on)
	body.add_child(_auto)


func open_window() -> void:
	super()
	refresh()


## 성·사람 목록을 지금 데이터로 다시 만듦
func refresh() -> void:
	var world := game.world
	if world.player_realm < 0 or world.player_realm >= world.realms.size():
		return
	_auto.set_pressed_no_signal(world.realms[world.player_realm].auto_governor)
	# 딸린 현의 현령은 저절로 채워지므로 군치소(와 나누지 않은 성)만 보임 (Governors.is_auto_city, 2026-12-23)
	var mine := Realms.cities_of(world, world.player_realm).filter(func(c: int) -> bool: return not Governors.is_county(world.cities[c]))
	if not mine.has(_city_id):
		_city_id = mine[0] if not mine.is_empty() else -1
		_person = -1
	UiTheme.clear(_cities)
	UiTheme.clear(_people)
	var city_group := ButtonGroup.new()
	for id: int in mine:
		var card := PickCard.make(world.cities[id].name, _who_text(world.cities[id]))
		_put(card, _cities, city_group, id == _city_id, func() -> void:
			_city_id = id
			_person = -1
			refresh())
	if _city_id < 0:
		_people_title.text = "내 성이 없습니다"
		_go.disabled = true
		return
	var city := world.cities[_city_id]
	var ids := Governors.candidates(world, city)
	_people_title.text = "보낼 수 있는 사람" if not ids.is_empty() else "보낼 수 있는 사람이 없습니다"
	_people_title.tooltip_text = "충성 %d 이상, 행정과 용인이 높은 순" % GameConfig.LOYALTY_COUNCIL_MIN
	_people_title.mouse_filter = Control.MOUSE_FILTER_PASS
	if not ids.has(_person):
		_person = ids[0] if not ids.is_empty() else -1
	var governors := Governors.all_ids(world)
	var people_group := ButtonGroup.new()
	for id in ids:
		var card := PickCard.make(world.store.names[id], _job_text(id, governors),
				[["행정", str(int(world.store.admin[id]))], ["용인", str(int(world.store.judgment[id]))]])
		_put(card, _people, people_group, id == _person, func() -> void:
			_person = id
			_show_detail())
	_show_detail()


func _put(card: PickCard, list: VBoxContainer, group: ButtonGroup, on: bool, action: Callable) -> void:
	card.button_group = group
	card.button_pressed = on
	card.pressed.connect(action)
	list.add_child(card)


## 오른쪽: 고른 사람의 능력을 지금 다스리는 사람(흰 눈금)과 견주고, 아래에 성의 형편
func _show_detail() -> void:
	var world := game.world
	var store := world.store
	var city := world.cities[_city_id]
	var now := Governors.head(world, city) if city.governor < 0 else city.governor
	var values := {"admin": store.admin, "judgment": store.judgment, "politics": store.politics, "loyalty": store.loyalty}
	for key: String in _stats:
		var v := float(values[key][_person]) if _person >= 0 else 0.0
		_stats[key].show_value(str(int(v)) if _person >= 0 else "-", v / 100.0)
		_stats[key].set_mark(float(values[key][now]) / 100.0 if now >= 0 else -1.0, "")
	_go.disabled = _person < 0
	_picked_name.text = store.names[_person] if _person >= 0 else "없음"
	_picked_sub.text = ""
	_go.text = "임명"
	if _person >= 0:
		var days := Governors.travel_days(world, store.city_id[_person], _city_id)
		_picked_sub.text = "%d세 · %s" % [store.get_age(_person, world.today), _job_text(_person, Governors.all_ids(world))]
		_go.text = "%s 태수로 임명%s" % [city.name, " · %d일 뒤 부임" % days if days > 0 else ""]
	var target: float = city.registry.target
	var trend := " ▲" if target > city.registered + 0.005 else (" ▼" if target < city.registered - 0.005 else "")
	_state.registered.show_value("%d%%%s" % [roundi(city.registered * 100), trend], city.registered)
	_state.posts.show_value("%d / %d" % [int(city.registry.filled), int(city.registry.posts)], float(city.registry.filled) / maxf(city.registry.posts, 1.0))
	_state.tax.show_value("%d%%" % roundi(Registry.collected_share(city) * 100), Registry.collected_share(city))


func _on_go() -> void:
	var why := Governors.appoint(game.world, game.world.cities[_city_id], _person)
	_person = -1
	refresh()
	if why != "":
		_picked_sub.text = why


## "태수 만총" / "군주 조조 직접" / "태수 없음"
func _who_text(city: CityData) -> String:
	var world := game.world
	var head := Governors.head(world, city)
	if city.governor < 0:
		return "군주 %s 직접" % world.store.names[head] if head >= 0 else "태수 없음"
	return "태수 %s%s" % [world.store.names[city.governor], " (%s)" % _absence(world, city) if head < 0 else ""]


## "진류 문관", "외황 현령"
func _job_text(id: int, governors: Dictionary) -> String:
	var store := game.world.store
	var where := game.world.cities[store.city_id[id]]
	return "%s %s" % [where.name, Governors.title(where) if governors.has(id) else PopulationStore.RANK_NAMES[store.rank[id]]]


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
