class_name TalentMoveWindow
extends PausingWindow
## 이 파일이 하는 일: 인재를 다른 내 성으로 옮기는 창입니다. (사용자 요청 2027-01-02: "인재 이동도 할 수 있게 만들어줘")
##
## 인재 창의 [다른 성으로 옮기기]로 엽니다. 왼쪽 = 같은 성에 있는 인재(누를 때마다 함께 갈지 바뀜), 오른쪽 = 갈 성(가까운 순, 이름 찾기).
## 성마다 지금 문관 수와 자리 수, 병사 수, 태수를 보여 주어 어디에 사람이 모자라는지 알 수 있습니다. 옮기는 규칙은 TalentMoves 가 정합니다.

const S := preload("res://scripts/view/report_style.gd")
const LIST_HEIGHT := 430.0
const PEOPLE_WIDTH := 400.0
const CITY_WIDTH := 480.0

## 사람들이 떠남 (인재 창이 표를 다시 씀)
signal moved

var game: GameLoop
var _from := -1
var _to := -1
var _people := {}  # 함께 갈 사람 ID → true
var _summary: Label
var _note: Label
var _find: LineEdit
var _people_box: VBoxContainer
var _city_box: VBoxContainer
var _cities := {}  # 성 번호 → PickCard
var _send: Button


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "인재 이동")
	_summary = Label.new()
	_summary.add_theme_font_override("font", UiTheme.strong())
	_summary.add_theme_font_size_override("font_size", 20)
	body.add_child(_summary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	_people_box = _list(row, "함께 갈 사람", PEOPLE_WIDTH)
	_city_box = _list(row, "갈 성", CITY_WIDTH)
	_find = LineEdit.new()
	_find.placeholder_text = "성 이름 찾기"
	_find.context_menu_enabled = false
	_find.text_changed.connect(func(text: String) -> void:
		for c: int in _cities:
			_cities[c].visible = text.strip_edges() == "" or game.world.cities[c].name.contains(text.strip_edges()))
	var column := _city_box.get_parent().get_parent()
	column.add_child(_find)
	column.move_child(_find, 1)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	body.add_child(foot)
	_note = Label.new()
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.clip_text = true
	foot.add_child(_note)
	_send = Button.new()
	_send.text = "보내기"
	_send.focus_mode = Control.FOCUS_NONE
	_send.custom_minimum_size.x = 170
	UiTheme.make_primary(_send)
	_send.pressed.connect(_on_send)
	foot.add_child(_send)


## 제목과 스크롤되는 패 목록 한 벌
func _list(parent: Node, title: String, width: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(width, LIST_HEIGHT)
	parent.add_child(column)
	var head := Label.new()
	head.text = title
	head.add_theme_color_override("font_color", UiTheme.GOLD)
	head.add_theme_font_override("font", UiTheme.serif())
	column.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	return box


## 이 사람이 있는 성에서 시작. 이 사람은 이미 골라 둠
func open_for(person: int) -> void:
	_from = game.world.store.city_id[person]
	_to = -1
	_people = {person: true}
	_find.text = ""
	_fill_people(person)
	_fill_cities()
	_tell()
	open_window()


func _fill_people(first: int) -> void:
	var world := game.world
	var store := world.store
	for old in _people_box.get_children():
		old.queue_free()
	var governors := Governors.all_ids(world)
	var here := PackedInt32Array()
	for id in TalentRoll.members(world, world.player_realm):
		if store.city_id[id] == _from and id != first and TalentMoves.problem(world, world.player_realm, id) == "":
			here.append(id)
	var list := TalentRoll.pick(world, here, TalentRoll.Kind.ALL, "grade")
	list.push_front(first)
	for id in list:
		var card := PickCard.make(store.names[id], TalentRoll.post(world, id, governors),
				[["통솔", str(int(store.leadership[id]))], ["무력", str(int(store.might[id]))], ["모사", str(int(store.politics[id]))], ["행정", str(int(store.admin[id]))]])
		card.button_pressed = _people.has(id)
		card.toggled.connect(func(on: bool) -> void:
			if on:
				_people[id] = true
			else:
				_people.erase(id)
			_tell())
		_people_box.add_child(card)


func _fill_cities() -> void:
	var world := game.world
	for old in _city_box.get_children():
		old.queue_free()
	_cities = {}
	var near: Array[Vector2i] = []  # (걷는 날, 성)
	for c in Realms.cities_of(world, world.player_realm):
		if TalentMoves.road_problem(world, _from, c) == "":
			near.append(Vector2i(Governors.travel_days(world, _from, c), c))
	near.sort()
	var group := ButtonGroup.new()
	for n in near:
		var city := world.cities[n.y]
		var head := Governors.head(world, city)
		var rule := "%s %s" % [Governors.title(city), world.store.names[head]] if head >= 0 else "%s 없음" % Governors.title(city)
		var card := PickCard.make(city.name, "%d일 · %s" % [n.x, rule],
				[["문관", "%d/%d" % [int(city.census.get("officials", 0)), int(city.registry.posts)]], ["병사", S.comma(int(city.census.soldiers))]])
		card.tooltip_text = "문관은 지금 있는 사람 / 장부 일에 필요한 자리"
		card.button_group = group
		card.pressed.connect(func() -> void:
			_to = city.id
			_tell())
		_city_box.add_child(card)
		_cities[city.id] = card


## 위 한 줄(누가 어디서 어디로)과 아래 주의할 점
func _tell() -> void:
	var world := game.world
	var from := world.cities[_from]
	var goal := "갈 성을 고르세요" if _to < 0 else "%s, %d일 뒤 도착" % [world.cities[_to].name, Governors.travel_days(world, _from, _to)]
	_summary.text = "%s에서 %d명 → %s" % [from.name, _people.size(), goal]
	var notes := PackedStringArray()
	if _people.has(from.governor):
		notes.append("%s %s 자리가 빕니다" % [from.name, Governors.title(from)])
	if _people.has(TalentRoll.ruler_of(world, world.player_realm)):
		notes.append("군주가 옮기면 수도도 옮겨집니다")
	if _cities.is_empty():
		notes.append("옮길 수 있는 다른 성이 없습니다")
	_note.text = " · ".join(notes)
	_note.add_theme_color_override("font_color", UiTheme.WARN)
	_send.disabled = _to < 0 or _people.is_empty()


func _on_send() -> void:
	var why := TalentMoves.send(game.world, PackedInt32Array(_people.keys()), _to)
	if why != "":
		_note.text = why
		return
	close_window()
	moved.emit()
