class_name SaveWindow
extends PausingWindow
## 저장·불러오기 창 (사용자 요청 2027-01-02)
##
## 왼쪽: 저장 자리 (자동 저장은 쓰인 것만, 그 아래 직접 저장하는 자리들)
## 오른쪽: 고른 자리에 담긴 천하(세력·날짜·성·병사·백성)와 [여기에 저장]·[불러오기]·[지우기]
## 있던 것을 잃는 일(덮어쓰기·불러오기·지우기)은 단추를 한 번 더 눌러야 합니다.
## 실제 저장과 불러오기는 SaveDesk 가 합니다.

signal save_requested(slot: String)
signal load_requested(slot: String)

const HEIGHT := 520
const LIST_WIDTH := 340
const DETAIL_WIDTH := 420

## 시작 화면에서 연 창이면 저장할 세계가 없으므로 불러오기만
var can_save := false
var _list: VBoxContainer
var _slot := ""
var _heads := {}  # 자리 → 머리글 (SaveGame.peek)
var _mark: Label
var _name: Label
var _facts: Label
var _note: Label
var _save: Button
var _load: Button
var _erase: Button
## 한 번 더 누르기를 기다리는 단추
var _armed: Button


func build(time_manager: TimeManager) -> void:
	setup(time_manager, "저장과 불러오기")
	add_text("전투나 포위가 벌어지는 도중에도 저장할 수 있고, 불러오면 그 순간부터 이어집니다. 게임을 업데이트해도 저장한 천하는 남습니다.", "저장")
	add_text("시간이 흐르는 동안 %d분마다, 그리고 창을 닫아 게임을 끌 때 자동으로 저장합니다. 자동 저장은 %d자리를 오래된 것부터 돌아가며 씁니다. 오래 두고 싶은 천하는 번호 자리에 저장하세요." % [
		int(GameConfig.AUTOSAVE_SECONDS / 60.0), GameConfig.SAVE_AUTO_SLOTS], "자동 저장")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	_list = UiTheme.card_list(row, LIST_WIDTH, HEIGHT)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = DETAIL_WIDTH
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)
	var box := UiTheme.block(right, "담긴 천하", 10)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	_mark = _label(head, 44, UiTheme.GOLD, UiTheme.hanja())
	_name = _label(head, 24, UiTheme.TEXT, UiTheme.serif())
	_facts = _label(box, 18, UiTheme.TEXT, UiTheme.body())
	_facts.custom_minimum_size.y = 150
	_save = _button(right, "", func() -> void: save_requested.emit(_slot))
	_load = _button(right, "", func() -> void: load_requested.emit(_slot))
	_erase = _button(right, "", func() -> void:
		SaveGame.erase(_slot)
		refresh())
	_note = _label(right, 16, UiTheme.DIM, UiTheme.body())
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(DETAIL_WIDTH, 44)


func _label(parent: Container, font_size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## 잃는 것이 있으면 한 번 더 눌러야 action 을 하는 단추 (되묻는 글은 meta "ask", 비면 바로)
func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 44
	b.pressed.connect(func() -> void:
		var ask: String = b.get_meta("ask", "")
		if ask != "" and _armed != b:
			_show()
			_armed = b
			_note.text = ""
			b.text = ask
			return
		_armed = null
		action.call())
	parent.add_child(b)
	return b


func open_window() -> void:
	super()
	_note.text = ""
	refresh()


## 자리 목록을 다시 읽음
func refresh() -> void:
	SaveGame.finish()
	_heads = {}
	UiTheme.clear(_list)
	var group := ButtonGroup.new()
	var slots := SaveGame.auto_slots().filter(func(s: String) -> bool: return not SaveGame.peek(s).is_empty())
	slots.append_array(SaveGame.manual_slots())
	for slot: String in slots:
		_heads[slot] = SaveGame.peek(slot)
	if not _heads.has(_slot):
		_slot = SaveGame.latest() if not can_save and SaveGame.latest() != "" else "1"
	for slot: String in slots:
		var head: Dictionary = _heads[slot]
		var title := slot_name(slot)
		var sub := "비어 있음"
		if head.has("broken"):
			sub = head.broken
		elif not head.is_empty():
			title = "%s  %s" % [title, head.date]
			sub = "%s · %s" % [_realm_name(head), _when(head)]
		var card := PickCard.make(title, sub)
		card.button_group = group
		card.button_pressed = slot == _slot
		card.pressed.connect(func() -> void:
			_slot = slot
			_note.text = ""
			_show())
		_list.add_child(card)
	_show()


static func slot_name(slot: String) -> String:
	return "자동" if slot.begins_with("auto") else "%s번" % slot


static func _realm_name(head: Dictionary) -> String:
	return head.realm if head.realm != "" else "관전"


## 저장한 때 (이 컴퓨터의 시각)
static func _when(head: Dictionary) -> String:
	var local := int(head.saved_at) + int(Time.get_time_zone_from_system().bias) * 60
	var t := Time.get_datetime_dict_from_unix_time(local)
	return "%d월 %d일 %d:%02d" % [t.month, t.day, t.hour, t.minute]


func _show() -> void:
	_armed = null
	var head: Dictionary = _heads.get(_slot, {})
	var full := not head.is_empty() and not head.has("broken")
	_mark.visible = full
	if full:
		_mark.text = head.mark
		_name.text = "%s\n%s" % [_realm_name(head), head.date]
		_facts.text = "성 %s곳\n병사 %s명\n천하의 백성 %s명\n\n%s에 저장" % [ReportStyle.comma(int(head.cities)), ReportStyle.comma(int(head.soldiers)),
				ReportStyle.comma(int(head.people)), _when(head)]
	else:
		_name.text = slot_name(_slot)
		_facts.text = head.get("broken", "비어 있는 자리입니다.")
	_save.visible = can_save
	_save.disabled = _slot.begins_with("auto")
	_save.text = "자동 저장 자리에는 저장할 수 없음" if _save.disabled else "여기에 저장"
	_save.set_meta("ask", "" if head.is_empty() else "먼저 있던 저장을 덮어씁니다. 한 번 더 누르세요")
	_load.disabled = not full
	_load.text = "불러오기"
	_load.set_meta("ask", "지금 천하를 떠나 불러옵니다. 한 번 더 누르세요" if can_save else "")
	_erase.disabled = head.is_empty()
	_erase.text = "지우기"
	_erase.set_meta("ask", "지우면 되돌릴 수 없습니다. 한 번 더 누르세요")


## 저장이나 불러오기의 결과 한 줄
func say(text: String, bad := false) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", UiTheme.RED if bad else UiTheme.GOLD)
