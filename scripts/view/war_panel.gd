class_name WarPanel
extends VBoxContainer
## 옆 패널의 "전쟁" 탭 (Phase 4-③): 벌어지는 전투, 내 전투의 전령 명령, 움직이는 군대, 최근 소식.
##
## 전투·군대 이름을 누르면 지도가 그 자리로 날아갑니다.
## 전령 명령은 내 세력이 낀 전투에서만, 내 편 부대에게 보낼 수 있습니다. (BattleOrders 에 요청만 함)

## 지도를 이 자리로 옮겨 달라는 요청
signal fly_requested(world_pos: Vector2)

var game: GameLoop
var text_label: RichTextLabel
var order_title: Label
var order_buttons: HFlowContainer
var order_label: Label
## 지금 고른 전투 (명령 버튼 대상)
var selected: WarBattle = null
var _buttons_for: WarBattle = null
var _buttons_finished := false
var _buttons_built := false


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 4)
	order_title = Label.new()
	add_child(order_title)
	order_buttons = HFlowContainer.new()
	add_child(order_buttons)
	order_label = Label.new()
	add_child(order_label)
	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_label.meta_clicked.connect(_on_meta)
	add_child(text_label)


func select_battle(wb: WarBattle) -> void:
	selected = wb
	refresh()


func refresh() -> void:
	var world := game.world
	if world == null:
		return
	var war := world.war
	# 고른 전투가 끝나 사라졌으면, 내 전투 중 첫 번째를 고름
	if selected != null and not war.battles.has(selected):
		selected = null
	if selected == null:
		for wb in war.battles:
			if wb.involves_realm(world, world.player_realm):
				selected = wb
				break
	_rebuild_buttons()
	text_label.text = _battles_text() + "\n" + _armies_text() + "\n" + _log_text()


## 명령 버튼: 고른 전투에 내 편이 있을 때만
func _rebuild_buttons() -> void:
	var finished := selected != null and selected.battle.finished
	if _buttons_built and _buttons_for == selected and _buttons_finished == finished:
		return
	_buttons_built = true
	_buttons_for = selected
	_buttons_finished = finished
	for c in order_buttons.get_children():
		c.queue_free()
	var world := game.world
	var side := selected.side_of(world, world.player_realm) if selected != null else -1
	if selected == null or side < 0:
		order_title.text = "전령 명령: 내 세력이 싸우는 전투가 없습니다."
		return
	if finished:
		order_title.text = "전령 명령: %s 은(는) 끝났습니다." % selected.title(world)
		return
	order_title.text = "전령 명령 → %s (내 편 부대에게)" % selected.title(world)
	for o in BattleOrders.available(selected.battle, side):
		var text: String = BattleOrders.ORDER_NAMES[o]
		if o == BattleOrders.Order.BURN:
			text += " (성 밖 건물 영구 소실)"
		var b := Button.new()
		b.text = text
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_send_order.bind(o))
		order_buttons.add_child(b)


func _send_order(order: int) -> void:
	if selected == null or selected.battle.finished:
		return
	var side := selected.side_of(game.world, game.world.player_realm)
	var n := BattleOrders.dispatch(selected.battle, side, order)
	order_label.text = "%s 전령 %d명 출발" % [BattleOrders.ORDER_NAMES[order], n] if n > 0 else "보낼 곳이 없습니다."


func _battles_text() -> String:
	var world := game.world
	var t := "[b]벌어지는 전투[/b] (이름을 누르면 그 자리로)\n"
	if world.war.battles.is_empty():
		return t + "  없음\n"
	for i in world.war.battles.size():
		var wb := world.war.battles[i]
		var mark := "▶ " if wb == selected else "　"
		t += "%s[url=b%d]%s[/url]  %s\n" % [mark, i, wb.title(world), _battle_status(wb)]
	return t


## 전투 진행 한 줄: 틱, 양쪽 전장 인원·전사, 공성전이면 매립·성문
func _battle_status(wb: WarBattle) -> String:
	var b := wb.battle
	if b.finished:
		return "끝 — " + b.summary()
	var alive := [0, 0]
	for u in b.units:
		if u.is_on_field():
			alive[u.side] += u.alive_count
	var t := "%d틱 · 전장 %d 대 %d명 · 전사 %d 대 %d" % [b.tick, alive[0], alive[1], b.killed[0], b.killed[1]]
	if b is SiegeBattle:
		var sb := b as SiegeBattle
		var m := sb.siege.map
		var fill: float = sb.siege.moat_fill.get(m.index(sb.moat_tile.x, sb.moat_tile.y), 0.0) / GameConfig.MOAT_FILL_WORK
		var hp: float = sb.siege.gate_hp.get(m.index(sb.gate_tile.x, sb.gate_tile.y), 0.0) / GameConfig.GATE_HP
		t += " · 해자 매립 %d%% · 성문 %d%%%s" % [int(minf(fill, 1.0) * 100), int(hp * 100), " (돌파!)" if sb.breached else ""]
	return t


func _armies_text() -> String:
	var world := game.world
	var t := "[b]움직이는 군대[/b]\n"
	if world.war.armies.is_empty():
		return t + "  없음\n"
	for a in world.war.armies:
		var mark := "[color=#%s]■[/color]" % Realms.realm_color(world, a.realm).to_html(false)
		if a.is_convoy():
			var to := world.war.find_army(a.supply_for)
			t += "　%s [url=a%d]%s[/url]  수레 %d · 수송인 %d · %s → %s · 싣고 가는 군량 %d\n" % [mark, a.id, a.label, a.carts,
				a.crew.size(), Army.MISSION_NAMES[a.mission], to.label if to != null and a.mission == Army.Mission.SUPPLY
				else world.cities[a.target_city].name, int(a.cargo)]
			continue
		var carts := "수레 %d" % a.carts + (" + 약탈 수레 %d" % a.hauled_carts if a.hauled_carts > 0 else "")
		t += "　%s [url=a%d]%s[/url]  %d명 · %s · %s · %s → %s · 군량 %d일\n" % [mark, a.id, a.label, a.alive_count(), carts,
			Army.STATE_NAMES[a.state], Army.MISSION_NAMES[a.mission], world.cities[a.target_city].name, int(a.food_days())]
	return t


func _log_text() -> String:
	var world := game.world
	var t := "[b]최근 소식[/b]\n"
	for line in world.war.log:
		t += "  %s\n" % line
	return t


func _on_meta(meta: Variant) -> void:
	var key := str(meta)
	var world := game.world
	if key.begins_with("b"):
		var i := int(key.substr(1))
		if i < world.war.battles.size():
			selected = world.war.battles[i]
			fly_requested.emit(selected.world_pos)
			refresh()
	elif key.begins_with("a"):
		var a := world.war.find_army(int(key.substr(1)))
		if a != null:
			fly_requested.emit(a.world_pos(world))
