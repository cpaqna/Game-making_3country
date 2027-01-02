class_name WarPanel
extends VBoxContainer
## 옆 패널의 "전쟁" 탭 (Phase 4-③): 벌어지는 전투, 내 전투의 전령 명령, 움직이는 군대, 최근 소식.
##
## 카드를 누르면 지도가 그 자리로 날아갑니다. 비어 있는 묶음은 보이지 않습니다. (새 디자인 2026-12-29)
## 전령 명령은 내 세력이 낀 전투에서만, 내 편 부대에게 보낼 수 있습니다. (BattleOrders 에 요청만 함)
## 포위 중인 성 (BlockadeReport): 내 포위에는 [강습]·[포위 풀기] (Blockades 에 요청만 함, 2026-12-19)
## 내 군대를 누르면 백인단 표가 펼쳐지고 [영채 세우기]를 할 수 있습니다. (Depots.build 에 요청만 함, Phase 4-⑤)
## 적 군대·수송대·영채·전투는 내 시야 안에 있을 때만 보입니다. (Vision)
## [척후 보내기]를 누르고 지도에서 자리를 고르면 가장 가까운 내 도시가 척후를 보냅니다. (Scouts, Phase 4-⑥)

const _S := preload("res://scripts/view/report_style.gd")

## 지도를 이 자리로 옮겨 달라는 요청
signal fly_requested(world_pos: Vector2)
## 지도에서 척후 보낼 자리를 골라 달라는 요청 (Dashboard 가 WorldView 를 자리 고르기 모드로 바꿈)
signal scout_pick_requested
## 이 군대에 추가 수레대를 보내는 창을 열어 달라는 요청 (SupplyWindow, 2027-01-02)
signal supply_requested(army: Army)

var game: GameLoop
var sheet: InfoSheet
## 전령 명령 묶음 (내 전투가 있을 때만 보임)
var order_box: VBoxContainer
var order_title: Label
var order_buttons: HFlowContainer
## 방금 한 일의 결과 한 줄
var order_label: Label
## 지금 고른 전투 (명령 버튼 대상)
var selected: WarBattle = null
var _buttons_for: WarBattle = null
var _buttons_finished := false
var _buttons_built := false
## 고른 내 군대 (백인단 목록과 영채 세우기)
var selected_army: Army = null


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 6)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, int(InfoSheet.PAD))
	pad.add_theme_constant_override("margin_top", 12)
	add_child(pad)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	pad.add_child(top)
	order_box = VBoxContainer.new()
	order_box.add_theme_constant_override("separation", 8)
	top.add_child(order_box)
	order_title = Label.new()
	order_title.add_theme_font_override("font", UiTheme.strong())
	order_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	order_box.add_child(order_title)
	order_buttons = HFlowContainer.new()
	order_buttons.add_theme_constant_override("h_separation", 6)
	order_buttons.add_theme_constant_override("v_separation", 6)
	order_box.add_child(order_buttons)
	var scout_button := Button.new()
	scout_button.text = "척후 보내기"
	scout_button.tooltip_text = "누른 뒤 지도에서 자리를 고르면, 가장 가까운 내 도시가 병사 %d명을 보내 둘레를 살핍니다. 적 가까이 있으면 잡힐 수 있습니다" % GameConfig.SCOUT_SIZE
	scout_button.focus_mode = Control.FOCUS_NONE
	scout_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	scout_button.pressed.connect(func() -> void:
		_say("지도에서 척후를 보낼 자리를 누르세요.")
		scout_pick_requested.emit())
	top.add_child(scout_button)
	order_label = Label.new()
	order_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	order_label.add_theme_color_override("font_color", UiTheme.RED)
	order_label.visible = false
	top.add_child(order_label)
	sheet = InfoSheet.new()
	sheet.link_clicked.connect(_on_meta)
	add_child(sheet.scrolled())


func _say(text: String) -> void:
	order_label.text = text
	order_label.visible = text != ""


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
	if selected_army != null and (selected_army.state == Army.State.DONE or not war.armies.has(selected_army)):
		selected_army = null
	var out := _group("벌어지는 전투", _battles()) + _group("포위 중인 성", BlockadeReport.cards(world)) + _group("움직이는 군대", _armies()) \
			+ _group("영채", _depots()) + _group("척후", _scouts())
	if out.is_empty():
		out = [_S.note("지금 보이는 싸움이나 군대가 없습니다. 왼쪽 [출정]으로 군대를 보내거나, 척후를 보내 둘레를 살필 수 있습니다.")]
	sheet.set_blocks(out + _group("최근 소식", _news()))


## 비어 있는 묶음은 제목도 넣지 않음
func _group(title: String, items: Array) -> Array:
	return [] if items.is_empty() else [_S.section(title)] + items


## 고른 군대의 백인단마다: 병종·지휘관·인원·경험(훈련과 실전)·진 유지력·사기
func _units(army: Army) -> Array:
	var store := game.world.store
	var rows := []
	var regiment_of := {}
	var corps_of := {}
	var chiefs := []
	var groups := BattleCommand.organize(store, army.units)
	var has_general := groups.any(func(g: BattleCommand.Group) -> bool: return g.corps and g.leader >= 0)
	for g in groups:
		for c in g.companies:
			(corps_of if g.corps else regiment_of)[c] = g
		if g.leader < 0:
			if g.needed:
				chiefs.append(_S.row(BattleCommand.title(g), "빈자리", "", {"tone": "warn",
					"tip": "%s 계급을 가진 사람이 없어 자리가 비었습니다. 그만큼 병사들이 약하게 싸웁니다" % BattleCommand.title(g)}))
			continue
		if g.corps or not has_general:  # 작은 군대는 천인장이 으뜸
			chiefs.append(_S.row(BattleCommand.title(g), "%s · 통솔 %d" % [store.names[g.leader], int(store.leadership[g.leader])], "",
				{"tip": "백인단 %d개 병사들의 전투력과 사기 유지·대열 유지·판단력에 미칩니다. 쓰러지면 모두 흔들립니다" % g.companies.size()}))
	for i in army.units.size():
		var u := army.units[i]
		var might := 0.0
		var skill := 0.0
		var heroes := 0
		for k in u.members.size():
			if u.alive[k] == 1:
				might += store.might[u.members[k]]
				skill += store.experience[u.members[k]]
				heroes += 1 if store.might[u.members[k]] >= GameConfig.HERO_MIGHT else 0
		var cid := u.commander_id()
		var tip := "지휘관이 없습니다" if cid < 0 else "%s %s · 통솔 %d" % [PopulationStore.RANK_NAMES[store.rank[cid]], store.names[cid], int(store.leadership[cid])]
		if cid >= 0 and not BattleCommand.can_lead(store, cid, PopulationStore.Rank.CENTURION):
			tip += "\n백부장 계급이 아니라 백부장 자리는 비어 있습니다"
		var regiment: BattleCommand.Group = regiment_of.get(u)
		var lead := BattleCommand.blend(store, u, regiment, corps_of.get(u))
		if regiment != null:
			if regiment.leader >= 0:
				tip += "\n천인장 %s · 통솔 %d" % [store.names[regiment.leader], int(store.leadership[regiment.leader])]
			tip += "\n백부장·천인장·장군을 섞은 지휘력 %d\n평균 무력 %d" % [int(lead), int(might / maxi(u.alive_count, 1))]
		if u.cavalry:
			tip += "\n말 %d필" % u.horses
		if heroes > 0:
			tip += "\n용사 %d명 (백인단 사기를 받침)" % heroes
		rows.append(_S.line(["%d %s" % [i + 1, "기병" if u.cavalry else u.kind_name()],
			["-", "dim"] if cid < 0 else store.names[cid], u.alive_count, int(skill / maxi(u.alive_count, 1)),
			roundi(BattleLine.discipline_with(store, u, regiment, corps_of.get(u)) * 100), [int(u.morale), _S.low(u.morale, 30, 50)]], {"tip": tip}))
	return chiefs + [_S.table(["백인단", "지휘관", "명", "경험", "진 유지", "사기"], rows)]


func _on_build_depot() -> void:
	if selected_army == null:
		return
	var problem := Depots.build(game.world, selected_army)
	_say(problem if problem != "" else "영채를 세웠습니다.")
	refresh()


## 영채 카드: 내 영채는 창고·수비대, 적 영채는 시야에 들어온 것만
func _depots() -> Array:
	var world := game.world
	var out := []
	for d in world.war.depots:
		if not Vision.sees_depot(world, world.player_realm, d):
			continue
		var g := d.guard(world)
		var color := Realms.realm_color(world, d.realm)
		var opt := {"link": "d%d" % d.id}
		if d.realm != world.player_realm:
			out.append(_S.card(color, d.label, "", ["척후가 발견 · 수비대 %s" % ("있음" if g != null else "없음")], opt))
			continue
		var line := "창고 식량 %s · 수비대 %s" % [_S.comma(int(d.food)), ("%d명" % g.alive_count()) if g != null else "없음"]
		if world.today - d.built_day >= GameConfig.DUNTIAN_START_DAYS and g != null:
			line += " · 둔전 중"
		out.append(_S.card(color, d.label, "%d일분" % int(d.food / Depots.consumption(world, d)), [line], opt))
	return out


## 지도에서 고른 자리로 척후를 보냄 (Dashboard 가 부름)
func send_scout(pos: Vector2) -> void:
	var problem := Scouts.send(game.world, game.world.player_realm, pos)
	_say(problem if problem != "" else "척후를 보냈습니다.")
	refresh()


## 내 척후 카드: 상태·남은 군량, [불러들이기]
func _scouts() -> Array:
	var world := game.world
	var out := []
	for s in world.war.scouts:
		if s.realm != world.player_realm:
			continue
		var people := s.alive_count(world.store)
		var opt := {"link": "s%d" % s.id}
		if s.state != Scout.State.BACK:
			opt["actions"] = [{"t": "불러들이기", "link": "r%d" % s.id}]
		out.append(_S.card(Realms.realm_color(world, s.realm), s.label, "%d명" % people,
			["%s · 군량 %d일분" % [Scout.STATE_NAMES[s.state], int(s.food / maxf(people, 1))]], opt))
	return out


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
	order_box.visible = selected != null and side >= 0
	if not order_box.visible:
		return
	if finished:
		order_title.text = "%s: 끝난 싸움입니다" % selected.title(world)
		return
	order_title.text = "%s: 전령 보내기" % selected.title(world)
	for o in BattleOrders.available(selected.battle, side):
		var text: String = BattleOrders.ORDER_NAMES[o]
		var b := Button.new()
		if o == BattleOrders.Order.BURN:
			b.tooltip_text = "성 밖 건물이 영구히 사라집니다"
		b.text = text
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_send_order.bind(o))
		order_buttons.add_child(b)


func _send_order(order: int) -> void:
	if selected == null or selected.battle.finished:
		return
	var side := selected.side_of(game.world, game.world.player_realm)
	var n := BattleOrders.dispatch(selected.battle, side, order)
	_say("%s 전령 %d명 출발" % [BattleOrders.ORDER_NAMES[order], n] if n > 0 else "보낼 곳이 없습니다.")


func _battles() -> Array:
	var world := game.world
	var out := []
	for i in world.war.battles.size():
		var wb := world.war.battles[i]
		if not Vision.sees_battle(world, world.player_realm, wb):
			continue
		var b := wb.battle
		var lines: Array = []
		var value := "끝"
		if b.finished:
			for part in b.summary().split(" | "):
				lines.append(part)
		else:
			var alive := [0, 0]
			for u in b.units:
				if u.is_on_field():
					alive[u.side] += u.alive_count
			value = "%d 대 %d" % alive
			lines.append("전사 %d 대 %d · %s · %d틱째" % [b.killed[0], b.killed[1], Weather.NAMES[b.weather], b.tick])
			if b is SiegeBattle:
				lines.append((b as SiegeBattle).fronts_text())  # 북문·남문·동문·서문 매립·성문·사다리
		out.append(_S.card(Realms.realm_color(world, wb.armies[0].realm) if not wb.armies.is_empty() else UiTheme.RED,
			wb.title(world), value, lines, {"link": "b%d" % i, "on": wb == selected, "mark": "" if wb.armies.is_empty() else Realms.realm_mark(world, wb.armies[0].realm)}))
	return out


func _armies() -> Array:
	var world := game.world
	var mine := []
	var others := []
	for a in world.war.armies:
		if not Vision.sees_army(world, world.player_realm, a):
			continue
		var own := a.realm == world.player_realm
		var opt := {"link": "a%d" % a.id, "on": a == selected_army}
		var goal := "%s: %s" % [Army.MISSION_NAMES[a.mission], world.cities[a.target_city].name]
		var value := "%s명" % _S.comma(a.alive_count())
		var lines: Array = []
		if a.is_convoy():
			var to := world.war.find_army(a.supply_for)
			if to != null and a.mission == Army.Mission.SUPPLY:
				goal = "%s: %s" % [Army.MISSION_NAMES[a.mission], to.label]
				if own:
					goal += " · " + SupplyReport.when("도착", SupplyRequest.eta(world, a, to))
			elif a.supply_city >= 0 and a.mission == Army.Mission.SUPPLY:
				goal = "%s: %s" % [Army.MISSION_NAMES[a.mission], world.cities[a.supply_city].name]
				if own:
					goal += " · " + SupplyReport.when("도착" if not a.relay else "갈아 싣기", SupplyRequest.days_left(world, a))
			value = SupplyReport.load_text(a) if a.has_load() else "빈 수레"
			lines = [goal, "%s · 수송인 %d명%s" % [("배 %d척" % a.boats) if a.boats > 0 else ("수레 %d대" % a.carts), a.crew.size(),
				" · 호위 %d명" % a.alive_count() if a.alive_count() > 0 else ""]]
		else:
			var gear := PackedStringArray()
			if a.carts > 0:
				gear.append("수레 %d대" % a.carts)
			if a.hauled_carts > 0:
				gear.append("약탈한 수레 %d대" % a.hauled_carts)
			if a.boats > 0:
				gear.append("배 %d척%s" % [a.boats, " (강 위)" if a.sails() and a.aboard else ""])
			var state := "사기 %d · 군량 %d일분" % [int(a.avg_morale()), int(a.food_days())]
			lines = ["%s · %s" % [Army.STATE_NAMES[a.state], goal],
				[state, _S.low(a.food_days(), 3, 7) if own else ""]]
			if not gear.is_empty():
				lines.append(" · ".join(gear))
		if own and SupplyRequest.can_receive(a):
			var coming := SupplyReport.coming_text(world, a)
			if coming != "":
				lines.append(coming)
			opt["actions"] = [{"t": "추가 수레대", "link": "v%d" % a.id, "tip": "가까운 성에서 군량을 더 보냅니다"}]
		if own and a == selected_army and a.mission == Army.Mission.ATTACK and a.is_on_road() and a.state != Army.State.BATTLE:
			opt["actions"] = opt.get("actions", []) + [{"t": "영채 세우기", "link": "u",
				"tip": "그 자리에 군량 기지를 세웁니다. 백인단 일부가 수비대로 남고, 치중대는 고향으로 돌아갑니다"}]
		(mine if own else others).append(_S.card(Realms.realm_color(world, a.realm), a.label, value, lines, opt.merged({"mark": Realms.realm_mark(world, a.realm)})))
		if own and a == selected_army:
			mine.append_array(_units(a))
	return mine + others  # 내 군대 먼저


func _news() -> Array:
	var out := []
	for line in game.world.war.log:
		out.append(_S.note(line))
	return out


func _on_meta(key: String) -> void:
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
			_say("포위군이 야전 중입니다. 싸움이 끝난 뒤에 명령하세요.")
		elif b != null and b.realm == world.player_realm:
			if key.begins_with("k"):
				_say("강습 명령: 성벽에 붙습니다." if Blockades.assault(world, b) != null else "강습할 군대가 없습니다.")
			else:
				Blockades.lift(world, b)
				_say("포위를 풀고 물러납니다.")
			refresh()
	elif key.begins_with("o"):
		# 출격: 포위당한 내 성의 병사가 나가 포위군과 야전 (BlockadeBattles 에 요청만 함)
		var ob := world.war.blockade_at(int(key.substr(1)))
		if ob != null and world.cities[ob.city].realm == world.player_realm:
			var why := BlockadeBattles.sally_problem(world, ob)
			_say("출격! 성문을 열고 나가 싸웁니다." if BlockadeBattles.sally(world, ob) != null else "출격 못 함: " + why)
			refresh()
	elif key.begins_with("v"):
		supply_requested.emit(world.war.find_army(int(key.substr(1))))
	elif key == "u":
		_on_build_depot()
	elif key.begins_with("c"):
		fly_requested.emit(world.cities[int(key.substr(1))].world_pos)
	elif key.begins_with("d"):
		var d := world.war.find_depot(int(key.substr(1)))
		if d != null:
			fly_requested.emit(d.world_pos(world))
