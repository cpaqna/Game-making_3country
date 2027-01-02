class_name ExamPanel
extends VBoxContainer
## 과거 창: 내 성의 과거 후보(정원의 2배수) 중에서 최종 급제자를 고름 (사용자 결정 2026-12-13)
##
## 성마다 문과·무과 두 칸. 후보마다 고르는 패(석차, 이름, 나이, 출신지, 아버지). 처음엔 석차 순으로 정원만큼 골라 둠.
## 정원보다 많이는 고를 수 없음. [급제 확정]을 누르면 Talent.confirm_exam 으로 임명하고 그 성 칸이 사라짐.
## 능력치 숫자와 잠재력은 보이지 않음 — 석차와 집안·나이만 보고 고름 (급제 뒤엔 인재 탭에서 능력치가 보임).

signal confirmed

var game: GameLoop
## 도시ID → {"civil": [PickCard], "military": [PickCard], "civil_count": Label, "military_count": Label}
var _boxes := {}

## 후보 목록 칸의 높이 (후보가 많으면 스크롤)
const LIST_HEIGHT := 380
const ROW_HEIGHT := 62
const COLUMN_WIDTH := 430
## 과거 창 전체 높이 (넘치면 스크롤)
const WINDOW_HEIGHT := 620


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 10)


## 기다리는 과거가 있는 내 성이 있는지
static func has_pending(world: World) -> bool:
	for c in world.cities:
		if c.realm == world.player_realm and not c.exam_pending.is_empty():
			return true
	return false


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_boxes.clear()
	var world := game.world
	if world == null:
		return
	# 자동 선발: 켜 두면 다음 과거부터 시험관이 석차순으로 뽑고 이 창이 뜨지 않음
	var auto := CheckBox.new()
	auto.focus_mode = Control.FOCUS_NONE
	auto.text = "다음부터 시험관이 석차순으로 뽑기"
	auto.tooltip_text = "켜 두면 이 창이 뜨지 않습니다. [과거] 버튼으로 언제든 끌 수 있습니다"
	auto.button_pressed = world.realms[world.player_realm].auto_exam
	auto.toggled.connect(func(on: bool) -> void: game.world.realms[game.world.player_realm].auto_exam = on)
	add_child(auto)
	var any := false
	for city in world.cities:
		if city.realm != world.player_realm or city.exam_pending.is_empty():
			continue
		any = true
		_add_city(city)
	if not any:
		var l := Label.new()
		l.text = "기다리는 과거가 없습니다. 과거는 해마다 %d월, 성마다 결산일에 치릅니다." % GameConfig.EXAM_MONTH
		add_child(l)


func _add_city(city: CityData) -> void:
	var e := city.exam_pending
	var title := UiTheme.ribbon_label("%s %d년 과거" % [city.name, int(e.year)])
	add_child(title)
	var left := Label.new()
	left.text = "%d일 안에 고르지 않으면 시험관이 석차순으로 뽑습니다" % maxi(GameConfig.EXAM_DECIDE_DAYS - (game.world.today - int(e.day)), 0)
	left.add_theme_color_override("font_color", UiTheme.DIM)
	add_child(left)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	var entry := {}
	for kind in ["civil", "military"]:
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = COLUMN_WIDTH
		col.visible = not e[kind].is_empty()  # 후보가 없는 과거는 빈 기둥을 두지 않음
		row.add_child(col)
		var count := Label.new()
		UiTheme.head_cell(count)
		col.add_child(count)
		var list := UiTheme.card_list(col, COLUMN_WIDTH, mini(LIST_HEIGHT, ROW_HEIGHT * maxi(e.civil.size(), e.military.size())))
		var ids: PackedInt32Array = e[kind]
		var seats: int = e[kind + "_seats"]
		var boxes := []
		for i in ids.size():
			var cb := _candidate_card(ids[i], i + 1)
			cb.button_pressed = i < seats
			cb.set_meta("id", ids[i])
			cb.toggled.connect(func(_on: bool) -> void: _on_toggled(city.id, kind, cb))
			list.add_child(cb)
			boxes.append(cb)
		entry[kind] = boxes
		entry[kind + "_count"] = count
	_boxes[city.id] = entry
	var buttons := HBoxContainer.new()
	add_child(buttons)
	var confirm := Button.new()
	confirm.text = "%s 급제 확정" % city.name
	UiTheme.make_primary(confirm)
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.pressed.connect(func() -> void: _confirm(city.id))
	buttons.add_child(confirm)
	var auto_now := Button.new()
	auto_now.text = "이번엔 시험관에게 맡기기"
	auto_now.focus_mode = Control.FOCUS_NONE
	auto_now.pressed.connect(func() -> void:
		Talent.auto_confirm(game.world, game.world.cities[city.id])
		rebuild()
		confirmed.emit())
	buttons.add_child(auto_now)
	_update_counts(city.id)


## 후보 패: 석차 동그라미, 이름, 출신지와 아버지, 나이 (사용자 결정 2026-12-13: 이것만 보고 고름)
## 석차는 시험 점수순 (후보 명단 순서). 능력치 숫자는 보이지 않음
func _candidate_card(id: int, place: int) -> PickCard:
	var s := game.world.store
	var world := game.world
	var father := s.father_id[id]
	var father_text := "아버지 모름"
	if father != PopulationStore.NO_ID:
		var status: String = "작고" if s.alive[father] == 0 else (PopulationStore.RANK_NAMES[s.rank[father]]
				if s.rank[father] != PopulationStore.Rank.COMMONER else PopulationStore.ROLE_NAMES[s.role[father]])
		father_text = "아버지 %s(%s)" % [s.names[father], status]
	var card := PickCard.make(s.names[id], "%s 출신 · %s" % [world.cities[s.home_city[id]].name, father_text],
			[["나이", str(s.get_age(id, world.today))]])
	card.badge = str(place)
	return card


## 정원보다 많이 고르면 방금 누른 것을 되돌림
func _on_toggled(city_id: int, kind: String, cb: PickCard) -> void:
	var seats: int = game.world.cities[city_id].exam_pending.get(kind + "_seats", 0)
	if cb.button_pressed and _chosen(city_id, kind).size() > seats:
		cb.set_pressed_no_signal(false)
		cb.queue_redraw()
	_update_counts(city_id)


func _chosen(city_id: int, kind: String) -> Array:
	var out := []
	for cb in _boxes[city_id][kind]:
		if cb.button_pressed:
			out.append(int(cb.get_meta("id")))
	return out


func _update_counts(city_id: int) -> void:
	var e := game.world.cities[city_id].exam_pending
	var entry: Dictionary = _boxes[city_id]
	entry.civil_count.text = "문과 %d / %d명" % [_chosen(city_id, "civil").size(), int(e.civil_seats)]
	entry.military_count.text = "무과 %d / %d명" % [_chosen(city_id, "military").size(), int(e.military_seats)]


func _confirm(city_id: int) -> void:
	var city := game.world.cities[city_id]
	Talent.confirm_exam(game.world, city, _chosen(city_id, "civil"), _chosen(city_id, "military"))
	FoodRelief.alert(game.world, city, "exam", ExamSeats.exam_text(game.world, city), 0)
	rebuild()
	confirmed.emit()


## 과거 창에 [설명] 글과 함께 넣음
func put_in(window: PausingWindow) -> void:
	window.add_text("시험 석차 순으로 정원의 %d배수를 후보로 올렸습니다. 석차와 나이, 출신지, 아버지를 보고 급제자를 고르세요. 능력치는 급제 뒤 인재 탭에서 보입니다. 문과 급제자는 문관, 무과 급제자는 백부장이 됩니다. %d일 안에 고르지 않으면 시험관이 석차순으로 뽑습니다." % [
		GameConfig.EXAM_SHORTLIST_FACTOR, GameConfig.EXAM_DECIDE_DAYS])
	var scroll := ScrollContainer.new()  # 내 성이 많아져도 창이 화면을 넘지 않게
	scroll.custom_minimum_size = Vector2(COLUMN_WIDTH * 2 + 40, WINDOW_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	window.body.add_child(scroll)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(self)
