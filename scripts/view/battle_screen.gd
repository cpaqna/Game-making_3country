class_name BattleScreen
extends Control
## 전투 관전 화면: 화면 전체를 덮고, 전투가 끝날 때까지 달력 시간을 멈춥니다. (설계서 4-B, 4-C)
##
## 전투는 자기 시계(틱)로 진행합니다. 1배속 = 1초에 BATTLE_TICKS_PER_SECOND 틱.
## 스페이스바 = 전투 일시정지, 1·2·3 = 배속. (이 화면이 떠 있는 동안은 달력 시간 조작 대신 전투 조작)
## 전투가 끝나면 결과를 보여 주고 [돌아가기] 를 누르면 닫힙니다.
## 이 화면은 Battle.step() 을 부르고 결과를 읽기만 합니다. 계산은 모두 scripts/battle/ 에 있습니다.

signal closed

const PAUSE_REASON := "전투"

var game: GameLoop
var battle: Battle
var view: BattleView
var title_label: Label
var pause_button: Button
var speed_buttons: Array[Button] = []
var status_label: Label
var unit_label: Label
var totals_label: Label
var order_row: HBoxContainer
var order_side_pick: OptionButton
var order_buttons: HBoxContainer
var order_label: Label
var result_box: VBoxContainer
var result_label: Label
var paused := false
var speed := 1
var _accum := 0.0


func setup(p_game: GameLoop) -> void:
	game = p_game
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.15)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 20)
	top.add_child(title_label)
	pause_button = _button("", _toggle_pause)
	pause_button.custom_minimum_size.x = 110
	top.add_child(pause_button)
	for s in GameConfig.SPEED_LEVELS:
		var b := _button("%d배속" % s, _set_speed.bind(s))
		b.toggle_mode = true
		top.add_child(b)
		speed_buttons.append(b)
	status_label = Label.new()
	top.add_child(status_label)

	totals_label = Label.new()
	root.add_child(totals_label)

	# 전령 파견 줄 (설계서 4-C): 어느 편에 명령할지 고르고 명령 버튼을 누름
	order_row = HBoxContainer.new()
	order_row.add_theme_constant_override("separation", 8)
	root.add_child(order_row)
	var ol := Label.new()
	ol.text = "전령 파견:"
	order_row.add_child(ol)
	order_side_pick = OptionButton.new()
	order_side_pick.focus_mode = Control.FOCUS_NONE
	order_side_pick.item_selected.connect(func(_i: int) -> void: _rebuild_order_buttons())
	order_row.add_child(order_side_pick)
	order_buttons = HBoxContainer.new()
	order_row.add_child(order_buttons)
	order_label = Label.new()
	order_row.add_child(order_label)

	view = BattleView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.unit_hovered.connect(_on_unit_hovered)
	root.add_child(view)

	unit_label = Label.new()
	unit_label.text = "백인단 위에 마우스를 올리면 정보가 나옵니다."
	root.add_child(unit_label)
	var legend := Label.new()
	legend.text = "빨강 = 공격측, 파랑 = 방어측 · 진한 테두리 쪽이 바라보는 방향 · 옅은 색 = 질서 후퇴, 회색 = 패주 · 막대 = 사기 · 노란 점 = 지휘관 · 흰 점 = 달려가는 전령 · (공성전) 해자 위 노란 막대 = 매립 진행, 성문 위 빨간 막대 = 성문 내구도"
	root.add_child(legend)

	# 결과 상자 (전투가 끝나면 나타남)
	result_box = VBoxContainer.new()
	result_box.visible = false
	root.add_child(result_box)
	result_label = Label.new()
	result_label.add_theme_font_size_override("font_size", 18)
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_box.add_child(result_label)
	result_box.add_child(_button("돌아가기", close_screen))


## 전투를 받아서 화면을 열고 달력 시간을 멈춤
func start(b: Battle) -> void:
	battle = b
	paused = false
	_accum = 0.0
	result_box.visible = false
	var names := [game.world.cities[b.side_city[0]].name, game.world.cities[b.side_city[1]].name]
	title_label.text = "전투: %s → %s (%s)" % [names[0], names[1], "공성전" if b is SiegeBattle else "야전"]
	view.show_battle(b)
	order_side_pick.clear()
	order_side_pick.add_item("%s (공격측)" % names[0], 0)
	order_side_pick.add_item("%s (수비측)" % names[1], 1)
	order_side_pick.select(0)
	_rebuild_order_buttons()
	visible = true
	game.time.request_pause(PAUSE_REASON)
	_refresh_controls()
	_refresh_texts()


func close_screen() -> void:
	visible = false
	game.time.release_pause(PAUSE_REASON)
	# 전사·포로로 병사 수가 바뀌었으니 인구 조사를 바로 다시 함 (다음 날 생산 계산에 반영)
	EconomySystem.take_census(game.world)
	closed.emit()


func _process(delta: float) -> void:
	if not visible or battle == null or battle.finished or paused:
		return
	_accum += delta * GameConfig.BATTLE_TICKS_PER_SECOND * speed
	var steps := mini(int(_accum), 20)
	if steps == 0:
		return
	_accum -= steps
	for i in steps:
		battle.step()
		if battle.finished:
			_show_result()
			break
	view.queue_redraw()
	_refresh_texts()


## 고른 편이 쓸 수 있는 명령 버튼을 다시 만듦
func _rebuild_order_buttons() -> void:
	for c in order_buttons.get_children():
		c.queue_free()
	var side := order_side_pick.get_selected_id()
	for o in BattleOrders.available(battle, side):
		var text: String = BattleOrders.ORDER_NAMES[o]
		if o == BattleOrders.Order.BURN:
			text += " (성 밖 건물 영구 소실)"
		order_buttons.add_child(_button(text, _send_order.bind(o)))


func _send_order(order: int) -> void:
	if battle == null or battle.finished:
		return
	var side := order_side_pick.get_selected_id()
	var n := BattleOrders.dispatch(battle, side, order)
	order_label.text = "%s 전령 %d명 출발" % [BattleOrders.ORDER_NAMES[order], n] if n > 0 else "보낼 곳이 없습니다."
	view.queue_redraw()


func _show_result() -> void:
	result_box.visible = true
	result_label.text = "전투 종료 — " + battle.summary()
	_refresh_controls()


func _refresh_texts() -> void:
	var t := ["", ""]
	for side in 2:
		var alive := 0
		var units := 0
		var fighting := 0
		for u in battle.units:
			if u.side == side:
				alive += u.alive_count if u.is_on_field() else 0
				units += 1
				fighting += 1 if u.is_fighting() else 0
		t[side] = "%s: 전장에 %d명 · 싸우는 백인단 %d/%d · 전사 %d" % [
			game.world.cities[battle.side_city[side]].name, alive, fighting, units, battle.killed[side]]
	totals_label.text = "%d틱   |   %s   |   %s   |   길 위의 전령 %d명" % [battle.tick, t[0], t[1], battle.messengers.size()]
	if battle is SiegeBattle:
		var sb := battle as SiegeBattle
		var m := sb.siege.map
		var fill: float = sb.siege.moat_fill.get(m.index(sb.moat_tile.x, sb.moat_tile.y), 0.0) / GameConfig.MOAT_FILL_WORK
		var hp: float = sb.siege.gate_hp.get(m.index(sb.gate_tile.x, sb.gate_tile.y), 0.0) / GameConfig.GATE_HP
		totals_label.text += "   |   해자 매립 %d%% · 성문 내구도 %d%%%s · 매립에 쓴 군수 %d" % [
			int(minf(fill, 1.0) * 100), int(hp * 100), " (돌파!)" if sb.breached else "", int(sb.goods_used)]


func _on_unit_hovered(u: BattleUnit) -> void:
	if u == null:
		unit_label.text = ""
		return
	var store := game.world.store
	var cmd := "없음"
	if u.commander >= 0:
		var cid := u.commander_id()
		cmd = "%s (통솔 %d · 무력 %d)" % [store.names[cid], int(store.leadership[cid]), int(store.might[cid])]
	var w := 0.0
	var a := 0.0
	for i in u.members.size():
		w += u.weapon[i]
		a += u.armor[i]
	unit_label.text = "%s · %s · %d/%d명 · 사기 %d · 평균 체력 %d · 지휘관 %s · 받은 명령: %s · 평균 무기 %.1f급 · 갑옷 %.1f급" % [
		u.label, BattleUnit.STATE_NAMES[u.state], u.alive_count, u.start_count, int(u.morale), int(u.average_hp()), cmd,
		BattleOrders.ORDER_NAMES[u.order], w / maxi(u.members.size(), 1), a / maxi(u.members.size(), 1)]


func _toggle_pause() -> void:
	paused = not paused
	_refresh_controls()


func _set_speed(s: int) -> void:
	speed = s
	_refresh_controls()


func _refresh_controls() -> void:
	pause_button.text = "▶ 계속" if paused else "⏸ 일시정지"
	for i in speed_buttons.size():
		speed_buttons[i].button_pressed = GameConfig.SPEED_LEVELS[i] == speed
	if battle != null and battle.finished:
		status_label.text = "전투가 끝났습니다."
	else:
		status_label.text = "전투 일시정지 (스페이스바: 계속)" if paused else "전투 중 (달력 시간은 멈춤)"


## 이 화면이 떠 있는 동안 스페이스바·숫자키는 전투 조작으로 씀 (달력 시간 조작보다 먼저 받음)
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			_toggle_pause()
		KEY_1:
			_set_speed(GameConfig.SPEED_LEVELS[0])
		KEY_2:
			_set_speed(GameConfig.SPEED_LEVELS[1])
		KEY_3:
			_set_speed(GameConfig.SPEED_LEVELS[2])
		_:
			return
	get_viewport().set_input_as_handled()


func _button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
