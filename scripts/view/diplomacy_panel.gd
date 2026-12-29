class_name DiplomacyPanel
extends VBoxContainer
## 옆 패널의 "외교" 탭 (Phase 4-⑥ 2부): 동맹, 포로 교환·처분(풀어 주기·편입·처형). 물자 교환은 없앰 (2026-12-22: 말은 세력끼리 사고팔지 않고, 식량은 동맹 예물·몸값으로만 오감)
##
## 위에서 상대 세력을 고르면(지도에서 그 세력 도시를 눌러도 됨) 관계·포로·예상 값이 보이고,
## 버튼으로 제안합니다. 상대가 받아들일지는 AiDiplomacy 가 이해관계로 판단하고, 실행은 Alliances·Prisoners 가 합니다.
## 이 패널은 요청만 하고 값을 직접 바꾸지 않습니다.

## 상태창 글자 모양 (제목·표, 2026-12-16 가독성 정리)
const _S := preload("res://scripts/view/report_style.gd")

var game: GameLoop
## 옆 패널에서 고른 도시 (SidePanel 이 넣음)
var city_id := 0
var target_pick: OptionButton
var result_label: Label
var info: InfoSheet
var table: InfoSheet
var _picked_realm := -1
## 잡은 포로·잡혀 간 우리 사람이 있을 때만 보이는 버튼들
var _their_buttons: HFlowContainer
var _our_buttons: HFlowContainer
var _ally: Button
var _break: Button


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 6)
	target_pick = OptionButton.new()
	target_pick.focus_mode = Control.FOCUS_NONE
	target_pick.item_selected.connect(func(i: int) -> void:
		_picked_realm = target_pick.get_item_id(i)
		refresh())
	_padded(target_pick, 12)
	info = InfoSheet.new()
	add_child(info)

	var alliance := _flow()
	_ally = _button("동맹 제안", func() -> void: _act(Alliances.propose(game.world, _me(), _picked_realm)))
	alliance.add_child(_ally)
	_break = _button("동맹 파기", _on_break, "신의 -%d" % int(GameConfig.TRUST_BREAK_LOSS))
	alliance.add_child(_break)
	# 포로 처분 (PrisonerFate): 풀어 주기·편입·처형
	_their_buttons = _flow()
	_their_buttons.add_child(_button("몸값 받기", func() -> void: _act(Prisoners.ransom_out(game.world, _me(), _picked_realm)), "식량을 받고 풀어 줍니다"))
	_their_buttons.add_child(_button("그냥 풀어 주기", func() -> void: _act(PrisonerFate.release(game.world, _me(), _picked_realm)), "신의 +%d" % int(GameConfig.PRISONER_RELEASE_TRUST)))
	_their_buttons.add_child(_button("우리 병사로", func() -> void: _act(PrisonerFate.enlist(game.world, _me(), _picked_realm)), "붙잡힌 도시의 병사로 편입합니다"))
	_their_buttons.add_child(_button("처형", func() -> void: _act(PrisonerFate.execute(game.world, _me(), _picked_realm)), "신의 -%d, 그 세력의 원한을 삽니다" % int(GameConfig.PRISONER_EXECUTE_TRUST)))
	_our_buttons = _flow()
	_our_buttons.add_child(_button("몸값 내고 데려오기", func() -> void: _act(Prisoners.ransom_in(game.world, _me(), _picked_realm))))
	_our_buttons.add_child(_button("포로 맞교환", func() -> void: _act(Prisoners.swap(game.world, _me(), _picked_realm))))

	result_label = Label.new()
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.add_theme_color_override("font_color", UiTheme.RED)
	_padded(result_label, 0)
	table = InfoSheet.new()
	table.link_clicked.connect(func(key: String) -> void:
		_picked_realm = int(key)
		refresh())
	add_child(table.scrolled())


## 정보창 여백에 맞춰 넣기
func _padded(c: Control, top: int) -> void:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", int(InfoSheet.PAD))
	m.add_theme_constant_override("margin_right", int(InfoSheet.PAD))
	m.add_theme_constant_override("margin_top", top)
	add_child(m)
	m.add_child(c)


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	_padded(f, 0)
	return f


## 지도에서 다른 세력 도시를 골랐을 때: 그 세력을 상대로 고름
func pick_realm(realm: int) -> void:
	if game.world != null and realm >= 0 and realm != game.world.player_realm:
		_picked_realm = realm


func refresh() -> void:
	var world := game.world
	if world == null:
		return
	var me := _me()
	if _picked_realm < 0 or _picked_realm == me or _picked_realm >= world.realms.size():
		_picked_realm = 0 if me != 0 else 1
	target_pick.clear()
	for r in world.realms:
		if r.id != me:
			target_pick.add_item(r.name, r.id)
	target_pick.select(target_pick.get_item_index(_picked_realm))
	info.set_blocks(_info(world, me, _picked_realm))
	table.set_blocks(_relations(world, me))
	var allied := world.diplomacy.allied(me, _picked_realm)
	_ally.visible = not allied
	_break.visible = allied
	_their_buttons.get_parent().visible = not Prisoners.held(world, me, _picked_realm).is_empty()
	_our_buttons.get_parent().visible = not Prisoners.held(world, _picked_realm, me).is_empty()
	result_label.get_parent().visible = result_label.text != ""


func _info(world: World, me: int, other: int) -> Array:
	var rel := _relation(world, me, other)
	var out := [
		_S.row("관계", rel[0], rel[2], {"tone": rel[1]}),
		_S.row("내 신의", "%d / 100" % int(world.realms[me].trust), "", {"tip": "배신하면 -%d, 동맹을 끝까지 지키면 +%d" % [
			int(GameConfig.TRUST_BETRAYAL_LOSS), int(GameConfig.TRUST_KEPT_BONUS)]}),
	]
	if not world.diplomacy.allied(me, other):
		out.append(_S.note("동맹을 제안하면: %s" % AiDiplomacy.ally_offer(world, me, other).text))
	var theirs := Prisoners.held(world, me, other)
	if not theirs.is_empty():
		out.append(_S.row("우리가 잡은 포로", "%d명" % theirs.size(), "몸값으로 식량 약 %s" % _S.comma(int(Prisoners.value(theirs) * GameConfig.RANSOM_SHARE))))
	var mine := Prisoners.held(world, other, me)
	if not mine.is_empty():
		out.append(_S.row("잡혀 간 우리 사람", "%d명" % mine.size(), "데려오는 데 식량 %s" % _S.comma(int(Prisoners.ransom_in_price(world, me, other)))))
	return out


## [관계, 색, 설명]
func _relation(world: World, me: int, other: int) -> Array:
	var d := world.diplomacy
	if d.allied(me, other):
		return ["동맹", "good", "%d일 남음" % Alliances.days_left(world, me, other)]
	if d.has_grudge(other, me):
		return ["원한", "bad", "우리에게 배신당해 동맹과 거래를 거절합니다"]
	if AiDiplomacy.at_war(world, me, other):
		return ["교전 중", "warn", ""]
	return ["없음", "dim", ""]


## 모든 세력과의 관계 한눈에 (줄을 누르면 그 세력을 상대로)
func _relations(world: World, me: int) -> Array:
	var rows := []
	for r in world.realms:
		if r.id == me:
			continue
		var rel := _relation(world, me, r.id)
		rows.append(_S.line([r.name, [rel[0], rel[1]], int(r.trust), Prisoners.held(world, me, r.id).size(),
			Prisoners.held(world, r.id, me).size()], {"chip": r.color, "mark": r.mark, "link": str(r.id), "on": r.id == _picked_realm}))
	return [_S.section("세력별 관계", false, "누르면 상대로 고름"), _S.table(["세력", "관계", "신의", "잡은 포로", "잡혀 감"], rows)]


func _on_break() -> void:
	if not game.world.diplomacy.allied(_me(), _picked_realm):
		_act("동맹이 아닙니다.")
		return
	Alliances.break_alliance(game.world, _me(), _picked_realm)
	_act("동맹을 파기했습니다.")


func _act(text: String) -> void:
	result_label.text = text
	refresh()


func _me() -> int:
	return game.world.player_realm


func _button(text: String, on_pressed: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
