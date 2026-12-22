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
var info_label: RichTextLabel
var result_label: Label
var table_label: RichTextLabel
var _picked_realm := -1


func setup(p_game: GameLoop) -> void:
	game = p_game
	add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	add_child(row)
	var l := Label.new()
	l.text = "상대 세력"
	row.add_child(l)
	target_pick = OptionButton.new()
	target_pick.focus_mode = Control.FOCUS_NONE
	target_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_pick.item_selected.connect(func(i: int) -> void:
		_picked_realm = target_pick.get_item_id(i)
		refresh())
	row.add_child(target_pick)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	add_child(info_label)

	var buttons := HFlowContainer.new()
	add_child(buttons)
	buttons.add_child(_button("동맹 제안", func() -> void: _act(Alliances.propose(game.world, _me(), _picked_realm))))
	buttons.add_child(_button("동맹 파기 (신의 -%d)" % int(GameConfig.TRUST_BREAK_LOSS), _on_break))
	buttons.add_child(_button("포로 맞교환", func() -> void: _act(Prisoners.swap(game.world, _me(), _picked_realm))))
	buttons.add_child(_button("몸값 받고 풀어 주기", func() -> void: _act(Prisoners.ransom_out(game.world, _me(), _picked_realm))))
	buttons.add_child(_button("몸값 내고 데려오기", func() -> void: _act(Prisoners.ransom_in(game.world, _me(), _picked_realm))))
	# 포로 처분 (PrisonerFate): 풀어 주기·편입·처형
	buttons.add_child(_button("그냥 풀어 주기 (신의 +%d)" % int(GameConfig.PRISONER_RELEASE_TRUST), func() -> void: _act(PrisonerFate.release(game.world, _me(), _picked_realm))))
	buttons.add_child(_button("우리 병사로 편입", func() -> void: _act(PrisonerFate.enlist(game.world, _me(), _picked_realm))))
	buttons.add_child(_button("처형 (신의 -%d, 원한)" % int(GameConfig.PRISONER_EXECUTE_TRUST), func() -> void: _act(PrisonerFate.execute(game.world, _me(), _picked_realm))))

	result_label = Label.new()
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	add_child(result_label)
	table_label = RichTextLabel.new()
	table_label.bbcode_enabled = true
	table_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(table_label)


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
	info_label.text = _info_text(world, me, _picked_realm)
	table_label.text = _table_text(world, me)


func _info_text(world: World, me: int, other: int) -> String:
	var d := world.diplomacy
	var pairs := [
		["내 신의", "%d / 100" % int(world.realms[me].trust)],
		["관계", _relation(world, me, other)],
	]
	if not d.allied(me, other):
		pairs.append(["동맹 제안", str(AiDiplomacy.ally_offer(world, me, other).text)])
	var theirs := Prisoners.held(world, me, other)
	var mine := Prisoners.held(world, other, me)
	pairs.append(["우리가 잡은 포로", "%d명 %s" % [theirs.size(), _S.dim("(몸값 약 식량 %d)" % int(Prisoners.value(theirs) * GameConfig.RANSOM_SHARE))]])
	pairs.append(["잡혀 간 우리 사람", "%d명 %s" % [mine.size(), _S.dim("(데려오기 식량 %d)" % int(Prisoners.ransom_in_price(world, me, other)))]])
	return _S.kv(pairs, 1) + _S.dim("신의: 배신하면 -%d, 동맹을 끝까지 지키면 +%d" % [
		int(GameConfig.TRUST_BETRAYAL_LOSS), int(GameConfig.TRUST_KEPT_BONUS)])


func _relation(world: World, me: int, other: int) -> String:
	var d := world.diplomacy
	if d.allied(me, other):
		return "[color=%s]동맹[/color] (%d일 남음)" % [_S.GOOD, Alliances.days_left(world, me, other)]
	if d.has_grudge(other, me):
		return "[color=#ff7777]원한[/color] (배신당함, 동맹·거래 거절)"
	if AiDiplomacy.at_war(world, me, other):
		return "[color=orange]교전 중[/color]"
	return "없음"


## 모든 세력과의 관계 한눈에
func _table_text(world: World, me: int) -> String:
	var rows := []
	for r in world.realms:
		if r.id == me:
			continue
		rows.append(["[color=%s]■[/color] %s" % [_S.hex(r.color), r.name], _relation(world, me, r.id), int(r.trust),
			"%d / %d" % [Prisoners.held(world, me, r.id).size(), Prisoners.held(world, r.id, me).size()]])
	return _S.section("세력별 관계", true) + _S.table(["세력", "관계", "신의", "포로 (우리가 / 그들이)"], rows)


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


func _button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
