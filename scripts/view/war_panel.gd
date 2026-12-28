class_name WarPanel
extends VBoxContainer
## 옆 패널의 "전쟁" 탭 (Phase 4-③): 벌어지는 전투, 내 전투의 전령 명령, 움직이는 군대, 최근 소식.
##
## 전투·군대 이름을 누르면 지도가 그 자리로 날아갑니다.
## 전령 명령은 내 세력이 낀 전투에서만, 내 편 부대에게 보낼 수 있습니다. (BattleOrders 에 요청만 함)
## 포위 중인 성 (BlockadeReport): 내 포위에는 [강습]·[포위 풀기] (Blockades 에 요청만 함, 2026-12-19)
## 내 군대 이름을 누르면 그 군대를 고르고 [영채 세우기]를 할 수 있습니다. (Depots.build 에 요청만 함, Phase 4-⑤)
## 적 군대·수송대·영채·전투는 내 시야 안에 있을 때만 보입니다. (Vision)
## [척후 보내기]를 누르고 지도에서 자리를 고르면 가장 가까운 내 도시가 척후를 보냅니다. (Scouts, Phase 4-⑥)

## 지도를 이 자리로 옮겨 달라는 요청
## 상태창 글자 모양 (제목·흐린 글자, 2026-12-16 가독성 정리)
const _S := preload("res://scripts/view/report_style.gd")

signal fly_requested(world_pos: Vector2)
## 지도에서 척후 보낼 자리를 골라 달라는 요청 (Dashboard 가 WorldView 를 자리 고르기 모드로 바꿈)
signal scout_pick_requested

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
## 고른 내 군대 (영채 세우기 대상)
var selected_army: Army = null
var army_row: HBoxContainer
var army_label: Label
var depot_button: Button
var scout_button: Button


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 4)
	order_title = Label.new()
	add_child(order_title)
	order_buttons = HFlowContainer.new()
	add_child(order_buttons)
	order_label = Label.new()
	add_child(order_label)
	army_row = HBoxContainer.new()
	add_child(army_row)
	army_label = Label.new()
	army_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	army_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	army_row.add_child(army_label)
	depot_button = Button.new()
	depot_button.text = "영채 세우기"
	depot_button.tooltip_text = "그 자리에 군량 기지를 세움: 백인단 일부를 수비대로 남기고, 남는 군량은 창고에, 치중대는 고향으로"
	depot_button.focus_mode = Control.FOCUS_NONE
	depot_button.pressed.connect(_on_build_depot)
	army_row.add_child(depot_button)
	scout_button = Button.new()
	scout_button.text = "척후 보내기 (누른 뒤 지도에서 자리 클릭)"
	scout_button.tooltip_text = "가장 가까운 내 도시가 병사 %d명을 보내 그 자리 둘레를 살핌. 적 가까이 있으면 잡힐 수 있음" % GameConfig.SCOUT_SIZE
	scout_button.focus_mode = Control.FOCUS_NONE
	scout_button.pressed.connect(func() -> void:
		order_label.text = "지도에서 척후를 보낼 자리를 누르세요."
		scout_pick_requested.emit())
	add_child(scout_button)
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
	_refresh_army_row()
	text_label.text = "\n".join([_battles_text(), BlockadeReport.text(world), _armies_text(), _depots_text(), _scouts_text(), _log_text()])


## 고른 내 군대 한 줄과 [영채 세우기] 버튼
func _refresh_army_row() -> void:
	if selected_army != null and (selected_army.state == Army.State.DONE or not game.world.war.armies.has(selected_army)):
		selected_army = null
	army_row.visible = selected_army != null
	if selected_army == null:
		return
	army_label.text = "고른 군대: %s (%d명, 군량 %d일분, 사기 %d)" % [selected_army.label, selected_army.alive_count(),
		int(selected_army.food_days()), int(selected_army.avg_morale())] + _units_text(selected_army)
	depot_button.disabled = selected_army.mission != Army.Mission.ATTACK or not selected_army.is_on_road() \
			or selected_army.state == Army.State.BATTLE


## 백인단마다: 기병 여부·지휘관·인원·훈련도(평균 무력)·사기
func _units_text(army: Army) -> String:
	var store := game.world.store
	var t := ""
	for i in army.units.size():
		var u := army.units[i]
		var might := 0.0
		for k in u.members.size():
			if u.alive[k] == 1:
				might += store.might[u.members[k]]
		var cid := u.commander_id()
		var heroes := 0
		for k in u.members.size():
			if u.alive[k] == 1 and store.might[u.members[k]] >= GameConfig.HERO_MIGHT:
				heroes += 1
		# 지휘관 통솔 = 명령 따르는 속도·사기·부대 지능, 진 유지력 = 통솔과 훈련도로 정해지는 대열 지키는 힘, 용사 = 무력 HERO_MIGHT 이상 (그 백인단 사기를 받침)
		t += "\n  %d백인단 %s (%s) %d명 · 훈련도 %d · 진 유지력 %d · 사기 %d%s" % [i + 1, ("[기병 말 %d]" % u.horses) if u.cavalry else "[%s]" % u.kind_name(),
			("%s 통솔 %d" % [store.names[cid], int(store.leadership[cid])]) if cid >= 0 else "지휘관 없음", u.alive_count,
			int(might / maxi(u.alive_count, 1)), roundi(BattleLine.discipline(store, u) * 100), int(u.morale), (" · 용사 %d" % heroes) if heroes > 0 else ""]
	return t


func _on_build_depot() -> void:
	if selected_army == null:
		return
	var problem := Depots.build(game.world, selected_army)
	order_label.text = problem if problem != "" else "영채를 세웠습니다."
	refresh()


## 영채 목록: 내 영채는 창고·수비대, 적 영채는 시야에 들어온 것만
func _depots_text() -> String:
	var world := game.world
	var t := _S.section("영채", true)
	var any := false
	for d in world.war.depots:
		if not Vision.sees_depot(world, world.player_realm, d):
			continue
		any = true
		var g := d.guard(world)
		var mark := "[color=#%s]■[/color]" % Realms.realm_color(world, d.realm).to_html(false)
		if d.realm == world.player_realm:
			var farm := " · 둔전 중" if world.today - d.built_day >= GameConfig.DUNTIAN_START_DAYS and g != null else ""
			t += "　%s [url=d%d]%s[/url]  창고 %d (약 %d일분) · 수비대 %s%s\n" % [mark, d.id, d.label, int(d.food),
				int(d.food / Depots.consumption(world, d)), ("%d명" % g.alive_count()) if g != null else "없음", farm]
		else:
			t += "　%s [url=d%d]%s[/url]  (척후가 발견) 수비대 %s\n" % [mark, d.id, d.label, "있음" if g != null else "없음"]
	return t if any else t + _S.dim("없음") + "\n"


## 지도에서 고른 자리로 척후를 보냄 (Dashboard 가 부름)
func send_scout(pos: Vector2) -> void:
	var problem := Scouts.send(game.world, game.world.player_realm, pos)
	order_label.text = problem if problem != "" else "척후를 보냈습니다."
	refresh()


## 내 척후 목록: 상태·남은 군량, [불러들이기]
func _scouts_text() -> String:
	var world := game.world
	var t := _S.section("척후", true)
	var any := false
	for s in world.war.scouts:
		if s.realm != world.player_realm:
			continue
		any = true
		var people := s.alive_count(world.store)
		t += "　[url=s%d]%s[/url]  %d명 · %s · 군량 %d일" % [s.id, s.label, people, Scout.STATE_NAMES[s.state],
			int(s.food / maxf(people, 1))]
		if s.state != Scout.State.BACK:
			t += "  [url=r%d][불러들이기][/url]" % s.id
		t += "\n"
	return t if any else t + _S.dim("없음") + "\n"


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
	var t := _S.section("벌어지는 전투  " + _S.dim("(이름을 누르면 그 자리로)"), true)
	if world.war.battles.is_empty():
		return t + _S.dim("없음") + "\n"
	for i in world.war.battles.size():
		var wb := world.war.battles[i]
		if not Vision.sees_battle(world, world.player_realm, wb):
			continue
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
	var t := "%d틱 · %s · 전장 %d 대 %d명 · 전사 %d 대 %d" % [b.tick, Weather.NAMES[b.weather], alive[0], alive[1], b.killed[0], b.killed[1]]
	if b is SiegeBattle:
		var sb := b as SiegeBattle
		t += " · " + sb.fronts_text()  # 북문·남문·동문·서문 매립·성문·사다리
	return t


func _armies_text() -> String:
	var world := game.world
	var t := _S.section("움직이는 군대", true)
	if world.war.armies.is_empty():
		return t + _S.dim("없음") + "\n"
	for a in world.war.armies:
		if not Vision.sees_army(world, world.player_realm, a):
			continue
		var mark := "[color=#%s]■[/color]" % Realms.realm_color(world, a.realm).to_html(false)
		if a.is_convoy():
			var to := world.war.find_army(a.supply_for)
			t += "　%s [url=a%d]%s[/url]  %s · 수송인 %d · %s → %s · 싣고 가는 군량 %d\n" % [mark, a.id, a.label,
				("배 %d척" % a.boats) if a.boats > 0 else ("수레 %d" % a.carts),
				a.crew.size(), Army.MISSION_NAMES[a.mission], to.label if to != null and a.mission == Army.Mission.SUPPLY
				else world.cities[a.target_city].name, int(a.cargo)]
			continue
		var carts := "수레 %d" % a.carts + (" + 약탈 수레 %d" % a.hauled_carts if a.hauled_carts > 0 else "")
		if a.boats > 0:
			carts += " · 배 %d척%s" % [a.boats, " (강 위)" if a.sails() and a.aboard else ""]
		t += "　%s [url=a%d]%s[/url]  %d명 · 사기 %d · %s · %s · %s → %s · 군량 %d일\n" % [mark, a.id, a.label, a.alive_count(),
			int(a.avg_morale()), carts, Army.STATE_NAMES[a.state], Army.MISSION_NAMES[a.mission], world.cities[a.target_city].name, int(a.food_days())]
	return t


func _log_text() -> String:
	var world := game.world
	var t := _S.section("최근 소식", true)
	for line in world.war.log:
		t += "· %s\n" % line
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
			if a.realm == world.player_realm and not a.is_convoy():
				selected_army = a
				refresh()
	elif key.begins_with("s") or key.begins_with("r"):
		for sc in world.war.scouts:
			if sc.id == int(key.substr(1)):
				if key.begins_with("r"):
					Scouts.recall(world, sc)
					refresh()
				else:
					fly_requested.emit(sc.pos)
	elif key.begins_with("k") or key.begins_with("l"):
		# 포위 명령: k = 강습, l = 포위 풀기 (Blockades 에 요청만 함, 2026-12-19)
		var b := world.war.blockade_at(int(key.substr(1)))
		if b != null and b.realm == world.player_realm and b.fighting():
			order_label.text = "포위군이 야전 중입니다. 싸움이 끝난 뒤에 명령하세요."
		elif b != null and b.realm == world.player_realm:
			if key.begins_with("k"):
				order_label.text = "강습 명령: 성벽에 붙습니다." if Blockades.assault(world, b) != null else "강습할 군대가 없습니다."
			else:
				Blockades.lift(world, b)
				order_label.text = "포위를 풀고 물러납니다."
			refresh()
	elif key.begins_with("o"):
		# 출격: 포위당한 내 성의 병사가 나가 포위군과 야전 (BlockadeBattles 에 요청만 함)
		var ob := world.war.blockade_at(int(key.substr(1)))
		if ob != null and world.cities[ob.city].realm == world.player_realm:
			order_label.text = "출격! 성문을 열고 나가 싸웁니다." if BlockadeBattles.sally(world, ob) != null else "지금은 출격할 수 없습니다."
			refresh()
	elif key.begins_with("d"):
		var d := world.war.find_depot(int(key.substr(1)))
		if d != null:
			fly_requested.emit(d.world_pos(world))
