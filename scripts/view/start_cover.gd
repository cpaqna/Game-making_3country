class_name StartCover
extends ColorRect
## 이 파일이 하는 일: 저장한 천하가 있을 때 게임을 켜면 처음 보이는 화면. [이어하기]·[불러오기]·[새 천하] (2027-01-02)
## 저장한 것이 없으면 이 화면 없이 바로 새 천하를 만듭니다. 세계를 만드는 데 수십 초가 걸리므로 먼저 묻습니다.

signal continue_requested(slot: String)
signal list_requested
signal new_requested


func _init() -> void:
	color = UiTheme.BG
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


func build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", BronzeBox.make(BronzeBox.Kind.PANEL, Vector2(60, 44)))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var title := Label.new()
	title.text = "三國"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UiTheme.hanja())
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	box.add_child(title)
	var slot := SaveGame.latest()
	var head := SaveGame.peek(slot)
	var go := _button(box, "이어하기", func() -> void: continue_requested.emit(slot))
	UiTheme.make_primary(go)
	var what := Label.new()
	what.text = "%s · %s" % [SaveWindow._realm_name(head), head.date]
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	what.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(what)
	_button(box, "불러오기", func() -> void: list_requested.emit())
	_button(box, "새 천하", func() -> void: new_requested.emit())


func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(320, 52)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
