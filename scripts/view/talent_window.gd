class_name TalentWindow
extends PausingWindow
## 인재 창: 한 세력의 문관과 장수를 한자리에서 봅니다 (사용자 요청 2027-01-02: 세력 인재를 볼 수 있는 창).
##
## 왼쪽: 세력·정렬·이름 찾기와 사람 패 / 오른쪽: 고른 사람의 능력치 막대와 이력, [있는 성 보기]
## 명부는 TalentRoll 이 뽑고, 이 창은 보여 주기만 합니다. 옆 정보창의 [인재] 탭은 고른 성 하나만 보여 줍니다.

## 있는 성으로 가 달라는 요청
signal city_requested(city_id: int)

const HEIGHT := 540
const LIST_WIDTH := 560
const DETAIL_WIDTH := 430
## 한 번에 늘어놓는 사람 수 (넘으면 정렬이나 이름으로 좁힘)
const SHOW_MAX := 120
const METERS := [["leadership", "통솔"], ["might", "무력"], ["politics", "모사"], ["admin", "행정"], ["judgment", "용인"], ["loyalty", "충성"]]

var game: GameLoop
var _realm_pick: OptionButton
var _sort_pick: OptionButton
var _find: LineEdit
var _kinds: Array[Button] = []
var _people: VBoxContainer
var _count: Label
var _name: Label
var _sub: Label
var _meters := {}
var _facts: Label
var _go: Button
var _kind := TalentRoll.Kind.ALL
var _realm := -1
var _person := -1
var _ids := PackedInt32Array()


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "인재")
	add_text("문관과 백부장 이상 장수가 나옵니다. 재주가 있어도 아직 벼슬하지 않은 사람은 과거(3월)나 천거로 나와야 보입니다. 다른 세력은 정보망 안에 있는 성의 사람만 알 수 있습니다.")
	add_text("통솔은 부대의 대열과 사기, 무력은 싸움, 모사는 세력의 계책, 행정은 호구 장부와 세금, 용인은 사람을 알아보는 눈입니다. 충성이 %d보다 낮으면 계책을 내지 않고 태수도 맡길 수 없습니다." % GameConfig.LOYALTY_COUNCIL_MIN, "능력치")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = LIST_WIDTH
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 8)
	left.add_child(picks)
	_realm_pick = _option(picks, func(_i: int) -> void:
		_realm = _realm_pick.get_selected_id()
		_reload())
	_sort_pick = _option(picks, func(_i: int) -> void: _fill())
	for s: String in TalentRoll.SORT_NAMES:
		_sort_pick.add_item(s)
	_find = LineEdit.new()
	_find.placeholder_text = "이름 찾기"
	_find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_find.context_menu_enabled = false
	_find.text_changed.connect(func(_t: String) -> void: _fill())
	picks.add_child(_find)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 8)
	left.add_child(kinds)
	var group := ButtonGroup.new()
	for k: int in TalentRoll.Kind.values():
		var b := Button.new()
		b.text = ["모두", "문관", "장수"][k]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = k == _kind
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.x = 92
		b.pressed.connect(func() -> void:
			_kind = k as TalentRoll.Kind
			_fill())
		kinds.add_child(b)
		_kinds.append(b)
	_count = Label.new()
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.add_theme_color_override("font_color", UiTheme.DIM)
	kinds.add_child(_count)
	_people = UiTheme.card_list(left, LIST_WIDTH, HEIGHT - 90)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = DETAIL_WIDTH
	row.add_child(right)
	_build_detail(UiTheme.block(right, "고른 사람", 6))


func _build_detail(box: VBoxContainer) -> void:
	_name = Label.new()
	_name.add_theme_font_override("font", UiTheme.serif())
	_name.add_theme_font_size_override("font_size", 28)
	box.add_child(_name)
	_sub = Label.new()
	_sub.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(_sub)
	for m: Array in METERS:
		_meters[m[0]] = Meter.new(m[1])
		box.add_child(_meters[m[0]])
	_facts = Label.new()
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts.custom_minimum_size = Vector2(DETAIL_WIDTH - 50, 62)
	_facts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_facts)
	_go = Button.new()
	_go.focus_mode = Control.FOCUS_NONE
	UiTheme.make_primary(_go)
	_go.pressed.connect(func() -> void:
		var at := game.world.store.city_id[_person]
		close_window()
		city_requested.emit(at))
	box.add_child(_go)


func _option(parent: Container, action: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size.x = 176
	o.item_selected.connect(action)
	parent.add_child(o)
	return o


func open_window() -> void:
	super()
	var world := game.world
	_realm_pick.clear()
	for r in world.realms:
		var ids := Realms.cities_of(world, r.id)
		if ids.any(func(c: int) -> bool: return Intel.knows_city(world, world.player_realm, c)):
			_realm_pick.add_item(r.name + (" (나)" if r.id == world.player_realm else ""), r.id)
	_realm = world.player_realm  # 열 때는 늘 내 세력부터
	_realm_pick.select(_realm_pick.get_item_index(_realm))
	_find.text = ""
	_reload()


## 세력이 바뀜: 명부를 다시 뽑음
func _reload() -> void:
	_ids = TalentRoll.members(game.world, _realm) if _realm >= 0 else PackedInt32Array()
	_fill()


## 고르고 정렬해 패를 늘어놓음
func _fill() -> void:
	var world := game.world
	var store := world.store
	var sort: String = TalentRoll.SORTS[_sort_pick.selected]
	var list := TalentRoll.pick(world, _ids, _kind, sort, _find.text.strip_edges())
	_count.text = "%s명" % ReportStyle.comma(list.size()) if list.size() <= SHOW_MAX else "%s명 중 앞의 %d명" % [ReportStyle.comma(list.size()), SHOW_MAX]
	if not list.slice(0, SHOW_MAX).has(_person):
		_person = list[0] if not list.is_empty() else -1
	UiTheme.clear(_people)
	(_people.get_parent().get_parent() as ScrollContainer).scroll_vertical = 0
	var group := ButtonGroup.new()
	var governors := Governors.all_ids(world)
	for id: int in list.slice(0, SHOW_MAX):
		var military := not TalentRoll.is_civil(store, id)
		var numbers := [["통솔", _whole(store.leadership[id])], ["무력", _whole(store.might[id])]] if military \
				else [["모사", _whole(store.politics[id])], ["행정", _whole(store.admin[id])]]
		if sort != "grade" and not numbers.any(func(n: Array) -> bool: return _sort_pick.text.begins_with(n[0])):
			numbers.append([_sort_pick.text.get_slice(" ", 0), _whole(float(store.get(sort)[id]))])
		var post := TalentRoll.post(world, id, governors)
		var where := world.cities[store.city_id[id]].name
		var card := PickCard.make(store.names[id], post if post.begins_with(where) else "%s %s" % [where, post], numbers)
		card.button_group = group
		card.button_pressed = id == _person
		card.pressed.connect(func() -> void:
			_person = id
			_show())
		_people.add_child(card)
	_show()


static func _whole(v: float) -> String:
	return str(int(v))


## 오른쪽: 고른 사람
func _show() -> void:
	var world := game.world
	var store := world.store
	var id := _person
	_go.visible = id >= 0
	_name.text = store.names[id] if id >= 0 else "아무도 없습니다"
	_sub.text = ""
	_facts.text = ""
	for key: String in _meters:
		_meters[key].visible = id >= 0
	if id < 0:
		return
	var post := TalentRoll.post(world, id, Governors.all_ids(world))
	var city := world.cities[store.city_id[id]]
	_sub.text = "%d세 · %s" % [store.get_age(id, world.today), post]
	for m: Array in METERS:
		var v := float(store.get(m[0])[id])
		var low: bool = m[0] == "loyalty" and v < GameConfig.LOYALTY_COUNCIL_MIN
		_meters[m[0]].show_value(_whole(v), v / 100.0, UiTheme.RED if low else UiTheme.GOLD, UiTheme.GOOD if v >= 75.0 else (UiTheme.RED if low else UiTheme.TEXT))
	_meters.loyalty.visible = post != "군주"
	var facts := PackedStringArray(["%s에 %s" % [city.name, "적을 둔 채 출정 중" if store.army_id[id] >= 0 else "있음"]])
	if store.origin[id] != PopulationStore.Origin.NONE:
		facts.append("%s 출신" % PopulationStore.ORIGIN_NAMES[store.origin[id]])
	if store.father_id[id] >= 0:
		facts.append("아버지 %s" % store.names[store.father_id[id]])
	facts.append("공적 %d" % store.merits[id])
	if TalentRoll.is_military(store, id):
		facts.append("전투 경험 %d" % int(store.experience[id]))
	_facts.text = " · ".join(facts)
	_go.text = "%s 보기" % city.name
