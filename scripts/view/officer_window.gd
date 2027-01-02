class_name OfficerWindow
extends PausingWindow
## 이 파일이 하는 일: 지휘관 창. 출정할 때 총지휘·천인장과 부대마다 백부장을 고릅니다. (사용자 요청 2027-01-02)
##
## "백인장, 천인장은 내가 고를 수 있게 해줘."
##
## 출정 창의 [지휘관] 단추로 엽니다. 왼쪽에서 자리를 고르면 오른쪽에 그 자리를 맡을 수 있는 사람이 패(PickCard)로 놓입니다.
## 비워 둔 자리는 [알아서]: 병력에 맞는 계급의 사람이 저절로 따라갑니다 (ArmyPicker).
## 계급이 모자라면 그 직을 맡을 수 없어(사용자 결정 2027-01-01) 천인장 자리에는 천인장 이상만 나옵니다.
## 이 창은 명단(OfficerPlan)을 만들기만 합니다. 편성은 ArmyBuilder, 지휘는 BattleCommand 가 합니다.

const S := preload("res://scripts/view/report_style.gd")
const Post := OfficerPlan.Post
const Rank := PopulationStore.Rank

## 고른 사람이 바뀜
signal changed

var game: GameLoop
var plan := OfficerPlan.new()
var from := -1
## 부대마다 병종과 인원 (ArmyBuilder 와 같은 차례)
var kinds := PackedStringArray()
var sizes := PackedInt32Array()
## 지금 고르는 자리: [Post, 번호]
var at := [Post.CAPTAIN, 0]
var _posts: VBoxContainer
var _title: Label
var _note: Label
var _list: VBoxContainer
var _cards := {}  # 사람 ID (-1 = 알아서) → PickCard
var _post_cards: Array = []  # [PickCard, Post, 번호]


func build(p_game: GameLoop) -> void:
	game = p_game
	setup(game.time, "지휘관")
	add_text("부대마다 백부장 한 사람이 이끌고, 천인장은 최대 열 부대, 총지휘는 군 전체를 지휘합니다. 병사의 힘과 사기에는 백부장의 통솔이 가장 크게 미치고 천인장, 장군 순입니다. 총지휘와 천인장도 부대 하나를 직접 이끌며, 따로 정하지 않으면 비어 있는 앞 부대를 맡습니다. 열 부대가 넘는 군의 장군 자리는 장군 계급이라야 맡을 수 있습니다. 다른 현에 사는 사람은 떠나는 성까지 걸어온 뒤 함께 떠납니다. 비워 둔 자리는 알아서 채워집니다.")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	body.add_child(row)
	_posts = UiTheme.card_list(row, 330, 470)
	var right := UiTheme.block(row, "맡길 사람")
	_title = Label.new()
	_title.add_theme_font_override("font", UiTheme.strong())
	_title.add_theme_font_size_override("font_size", 20)
	right.add_child(_title)
	_note = Label.new()
	_note.add_theme_color_override("font_color", UiTheme.DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 500
	right.add_child(_note)
	_list = UiTheme.card_list(right, 500, 350)


## 출정 창의 성·병력·병종에 맞춤 (그 값이 바뀔 때마다 부름). 떠날 수 없게 된 사람과 없어진 부대는 명단에서 빠짐
func fit(p_from: int, count: int, cavalry: int, archers: int) -> void:
	from = p_from
	var before := kinds
	kinds = ArmyBuilder.unit_kinds(count, cavalry, archers)
	sizes = ArmyBuilder.unit_sizes(count, cavalry, archers)
	plan.refit(before, kinds, chiliarch_slots())
	if not plan.people().is_empty():
		plan.drop_missing(BattleCommand.candidates(game.world, from, 1 << 30))


## 고를 수 있는 천인장 자리 수. 작은 군대도 한 사람은 둘 수 있음 (부대가 하나면 백부장이 전부를 이끎)
func chiliarch_slots() -> int:
	return 0 if kinds.size() < 2 else ceili(float(kinds.size()) / GameConfig.COMMAND_REGIMENT_COMPANIES)


## 출정 창 단추에 적을 한마디
func summary() -> String:
	if BattleCommand.candidates(game.world, from, 1).is_empty():
		return "백부장이 없어 십인장이 이끎"
	var store := game.world.store
	var parts := PackedStringArray()
	if plan.general >= 0:
		parts.append("총지휘 %s" % store.names[plan.general])
	for item: Array in [["천인장", plan.chiliarchs], ["백부장", plan.captains]]:
		if item[1].size() == 1:
			parts.append("%s %s" % [item[0], store.names[item[1].values()[0]]])
		elif item[1].size() > 1:
			parts.append("%s %d명" % [item[0], item[1].size()])
	return "알아서" if parts.is_empty() else " · ".join(parts)


## 고른 사람들이 떠나는 성까지 걸어오는 날 (가장 먼 사람)
func walk_days() -> int:
	var most := 0
	for id in plan.people():
		most = maxi(most, Muster.walk_days(game.world, game.world.store.city_id[id], from))
	return most


func show_posts() -> void:
	UiTheme.clear(_posts)
	_post_cards = []
	if kinds.size() > 1:
		_add_post("총지휘", Post.GENERAL, 0)
		for s in chiliarch_slots():
			_add_post("천인장" if chiliarch_slots() == 1 else "천인장 %d" % (s + 1), Post.CHILIARCH, s)
	for u in kinds.size():
		_add_post("%d대 백부장" % (u + 1), Post.CAPTAIN, u)
	if not _post_cards.is_empty():
		_select(_post_cards[0][1], _post_cards[0][2])
	open_window()


func _add_post(text: String, post: Post, slot: int) -> void:
	var numbers := [[kinds[slot], "%d명" % sizes[slot]]] if post == Post.CAPTAIN else []
	var card := PickCard.make(text, "", numbers, 310)
	card.pressed.connect(_select.bind(post, slot))
	_posts.add_child(card)
	_post_cards.append([card, post, slot])


## 이 자리를 고름 → 오른쪽에 맡길 수 있는 사람들
func _select(post: Post, slot: int) -> void:
	at = [post, slot]
	var store := game.world.store
	UiTheme.clear(_list)
	_cards = {}
	_add_person(-1, "알아서", [])
	for id in BattleCommand.candidates(game.world, from, 1 << 30):
		if _cards.size() > GameConfig.OFFICER_LIST_COUNT:
			break
		if post == Post.CHILIARCH and store.rank[id] < Rank.CHILIARCH:
			continue
		_add_person(id, store.names[id], [["통솔", str(int(store.leadership[id]))], ["무력", str(int(store.might[id]))],
				["경험", str(int(store.experience[id]))]])
	match post:
		Post.GENERAL:
			_title.text = "총지휘"
			_note.text = "군 전체를 이끕니다. " + ("부대가 %d개라 장군 계급이라야 장군 자리를 맡습니다." % kinds.size() if kinds.size() > GameConfig.COMMAND_CORPS_NEEDS \
					else "이만한 군대는 백부장도 이끌 수 있습니다.")
		Post.CHILIARCH:
			_title.text = "천인장"
			_note.text = "최대 %d개 부대를 거느립니다. " % GameConfig.COMMAND_REGIMENT_COMPANIES + ("이 군에 천인장 계급이 없습니다. 비워 두면 백부장들만으로 싸웁니다." if _cards.size() == 1 \
					else ("부대가 %d개 이하면 없어도 됩니다." % GameConfig.COMMAND_REGIMENT_NEEDS if kinds.size() <= GameConfig.COMMAND_REGIMENT_NEEDS else "비면 지휘력이 깎입니다."))
		Post.CAPTAIN:
			_title.text = "%d대 백부장 · %s %d명" % [slot + 1, kinds[slot], sizes[slot]]
			_note.text = "이 부대 병사의 힘과 사기에 통솔이 가장 크게 미칩니다." if _cards.size() > 1 else "이 군에 백부장이 없어 십인장이 이끕니다."
	_mark()


func _add_person(id: int, text: String, numbers: Array) -> void:
	var card := PickCard.make(text, "", numbers, 480)
	card.pressed.connect(_pick.bind(id))
	_list.add_child(card)
	_cards[id] = card


func _pick(id: int) -> void:
	plan.set_post(at[0], at[1], id, kinds.size())
	_mark()
	changed.emit()


## 패마다 고른 모습과 아래 한마디를 명단에 맞춤
func _mark() -> void:
	var store := game.world.store
	var seats := plan.seats(kinds.size())
	for item: Array in _post_cards:
		var card: PickCard = item[0]
		var id := plan.at_post(item[1], item[2])
		if id < 0 and item[1] == Post.CAPTAIN and seats.has(item[2]):
			id = seats[item[2]]
			card.sub = "%s (%s가 직접 이끎)" % [store.names[id], "총지휘" if id == plan.general else "천인장"]
		else:
			card.sub = store.names[id] if id >= 0 else "알아서"
		card.set_pressed_no_signal(item[1] == at[0] and item[2] == at[1])
		card.queue_redraw()
	var now := plan.at_post(at[0], at[1])
	for id: int in _cards:
		var card: PickCard = _cards[id]
		card.sub = _about(id, seats) if id >= 0 else "병력에 맞는 계급의 사람이 저절로 따라갑니다"
		card.set_pressed_no_signal(id == now)
		card.queue_redraw()


## 사람 아래 한마디: 계급 · 사는 성 · 태수인지 · 이미 맡은 자리
func _about(id: int, seats: Dictionary) -> String:
	var world := game.world
	var city := world.cities[world.store.city_id[id]]
	var out := PackedStringArray([PopulationStore.RANK_NAMES[world.store.rank[id]],
			city.name if city.id == from else "%s에서 걸어서 %d일" % [city.name, Muster.walk_days(world, city.id, from)]])
	if city.governor == id:
		out.append(Governors.title(city))
	if plan.general == id:
		out.append("총지휘")
	elif plan.chiliarchs.values().has(id):
		out.append("천인장 자리")
	if seats.values().has(id):
		out.append("%d대" % (int(seats.find_key(id)) + 1))
	return " · ".join(out)
