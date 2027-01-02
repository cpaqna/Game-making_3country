class_name TalentWindow
extends PausingWindow
## 인재 창: 한 세력의 문관과 장수를 한자리에서 봅니다 (사용자 요청 2027-01-02: 세력 인재를 볼 수 있는 창).
##
## 위: 세력·문관/장수·이름 찾기 / 가운데: 능력치마다 열이 있는 표 (TalentTable, 열 이름을 누르면 정렬, 한 번 더 누르면 거꾸로)
## 아래: 고른 사람의 이력과 [다른 성으로 옮기기](TalentMoveWindow, 내 세력만)·[있는 성 보기]
## 명부는 TalentRoll 이 뽑고, 옮기는 일은 TalentMoves 가 합니다. 옆 정보창의 [인재] 탭은 고른 성 하나만 보여 줍니다.

## 있는 성으로 가 달라는 요청
signal city_requested(city_id: int)

const TABLE_HEIGHT := 500.0

var game: GameLoop
var _realm_pick: OptionButton
var _find: LineEdit
var _kinds: Array[Button] = []
var _table: TalentTable
var _count: Label
var _name: Label
var _facts: Label
var _go: Button
var _move: Button
var move_window: TalentMoveWindow
var _sort := "grade"
var _up := false
var _governors := {}
var _kind := TalentRoll.Kind.ALL
var _realm := -1
var _person := -1
var _ids := PackedInt32Array()


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "인재")
	add_text("문관과 백부장 이상 장수가 나옵니다. 재주가 있어도 아직 벼슬하지 않은 사람은 과거(3월)나 천거로 나와야 보입니다. 다른 세력은 정보망 안에 있는 성의 사람만 알 수 있습니다.")
	add_text("통솔은 부대의 대열과 사기, 무력은 싸움, 모사는 세력의 계책, 행정은 호구 장부와 세금, 용인은 사람을 알아보는 눈입니다. 충성이 %d보다 낮으면 계책을 내지 않고 태수도 맡길 수 없습니다." % GameConfig.LOYALTY_COUNCIL_MIN, "능력치")
	add_text("표의 열 이름을 누르면 그 열로 정렬하고, 한 번 더 누르면 차례가 뒤집힙니다.", "정렬")
	add_text("고른 사람을 다른 내 성으로 옮깁니다. 같은 성의 여러 사람을 함께 보낼 수 있습니다. 길을 걷는 동안은 일하지 못하고, 태수가 떠나면 그 자리는 빕니다. 둘러싸인 성은 드나들지 못합니다. 군주가 옮기면 그 성이 수도가 됩니다.", "옮기기")
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 8)
	body.add_child(picks)
	_realm_pick = _option(picks, func(_i: int) -> void:
		_realm = _realm_pick.get_selected_id()
		_reload())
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
		picks.add_child(b)
		_kinds.append(b)
	_find = LineEdit.new()
	_find.placeholder_text = "이름 찾기"
	_find.custom_minimum_size.x = 200
	_find.context_menu_enabled = false
	_find.text_changed.connect(func(_t: String) -> void: _fill())
	picks.add_child(_find)
	_count = Label.new()
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.add_theme_color_override("font_color", UiTheme.DIM)
	picks.add_child(_count)
	_table = TalentTable.new()
	_table.cell = _cell
	_table.build(TABLE_HEIGHT)
	_table.sort_asked.connect(_on_sort)
	_table.picked.connect(func(id: int) -> void:
		_person = id
		_show())
	body.add_child(_table)
	_build_detail()


## 표 아래 한 줄: 고른 사람
func _build_detail() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	_name = Label.new()
	_name.add_theme_font_override("font", UiTheme.serif())
	_name.add_theme_font_size_override("font_size", 26)
	row.add_child(_name)
	_facts = Label.new()
	_facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facts.clip_text = true
	_facts.add_theme_color_override("font_color", UiTheme.DIM)
	row.add_child(_facts)
	_move = Button.new()
	_move.text = "다른 성으로 옮기기"
	_move.focus_mode = Control.FOCUS_NONE
	_move.custom_minimum_size.x = 190
	_move.pressed.connect(func() -> void: move_window.open_for(_person))
	row.add_child(_move)
	move_window = TalentMoveWindow.new()
	move_window.build(game)
	move_window.moved.connect(_fill)
	_go = Button.new()
	_go.focus_mode = Control.FOCUS_NONE
	_go.custom_minimum_size.x = 190
	UiTheme.make_primary(_go)
	_go.pressed.connect(func() -> void:
		var at := game.world.store.city_id[_person]
		close_window()
		city_requested.emit(at))
	row.add_child(_go)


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
	_sort = "grade"
	_up = false
	_reload()


## 세력이 바뀜: 명부를 다시 뽑음
func _reload() -> void:
	_ids = TalentRoll.members(game.world, _realm) if _realm >= 0 else PackedInt32Array()
	_fill()


## 열 이름을 누름: 새 열이면 그 열로, 같은 열이면 차례를 뒤집음
func _on_sort(key: String) -> void:
	_up = not _up if key == _sort else TalentRoll.SORT_UP.has(key)
	_sort = key
	_fill()


## 고르고 정렬해 표를 채움
func _fill() -> void:
	var world := game.world
	_governors = Governors.all_ids(world)
	var list := TalentRoll.pick(world, _ids, _kind, _sort, _find.text.strip_edges(), _up)
	_count.text = "%s명" % ReportStyle.comma(list.size())
	if not list.has(_person):
		_person = list[0] if not list.is_empty() else -1
	_table.show_people(list, _person, _sort, _up)
	_show()


## 표 한 칸의 글
func _cell(id: int, key: String) -> String:
	var world := game.world
	var store := world.store
	match key:
		"name":
			return store.names[id]
		"grade":
			return TalentRoll.post(world, id, _governors)
		"city":
			var going := TalentMoves.find(world, id) if store.army_id[id] >= 0 else {}
			if not going.is_empty():
				return "→ " + world.cities[going.to].name
			return world.cities[store.city_id[id]].name
		"age":
			return str(store.get_age(id, world.today))
		"loyalty":
			if TalentRoll.ruler_of(world, _realm) == id:
				return "-"
	return str(int(store.get(key)[id]))


## 아래 줄: 고른 사람
func _show() -> void:
	var world := game.world
	var store := world.store
	var id := _person
	_go.visible = id >= 0
	_move.visible = id >= 0 and _realm == world.player_realm
	_name.text = store.names[id] if id >= 0 else "아무도 없습니다"
	_facts.text = ""
	if id < 0:
		return
	var city := world.cities[store.city_id[id]]
	var facts := PackedStringArray([TalentRoll.post(world, id, _governors), "%s에 %s" % [city.name, "적을 둔 채 출정 중" if store.army_id[id] >= 0 else "있음"]])
	var going := TalentMoves.find(world, id)
	if not going.is_empty():
		facts[1] = "%s에서 떠나 %s에 %d일 뒤 도착" % [city.name, world.cities[going.to].name, maxi(int(going.arrive) - world.today, 1)]
	var why := TalentMoves.problem(world, _realm, id)
	_move.disabled = why != ""
	_move.tooltip_text = why
	if store.origin[id] != PopulationStore.Origin.NONE:
		facts.append("%s 출신" % PopulationStore.ORIGIN_NAMES[store.origin[id]])
	if store.father_id[id] >= 0:
		facts.append("아버지 %s" % store.names[store.father_id[id]])
	_facts.text = " · ".join(facts)
	_go.text = "%s 보기" % city.name
