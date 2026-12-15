class_name UiTheme
extends RefCounted
## 이 파일이 하는 일: 게임 화면 전체의 "옷"(Theme)을 코드로 만들어 입힙니다.
##
## 그림 파일 없이 색과 둥근 모서리만으로 꾸밉니다.
##   - 바탕: 먹색(검푸른 남색)  - 글자: 한지 빛 미색  - 강조: 금빛 테두리
##   - 버튼: 옻칠한 나무 느낌의 짙은 갈색, 마우스를 올리면 밝아지고 누르면 금빛 테두리
##   - 탭·목록·스크롤 막대·입력 칸도 같은 색 계열로 맞춤
## Dashboard 가 처음 한 번 apply() 를 부르면 그 아래 모든 창·패널이 이 옷을 물려받습니다.
## (각 파일에서 따로 add_theme_*_override 로 바꾼 것은 그쪽이 이깁니다)
## 화면만 바꾸고 게임 데이터는 건드리지 않습니다.

## 색 묶음 (나중에 색만 바꾸고 싶으면 여기만 고치면 됩니다)
const BG := Color(0.10, 0.11, 0.14)            # 가장 바깥 바탕 (먹색)
const PANEL := Color(0.14, 0.15, 0.19)         # 패널 바탕
const PANEL_BORDER := Color(0.42, 0.34, 0.20)  # 패널 테두리 (빛바랜 금색)
const BUTTON := Color(0.27, 0.18, 0.13)        # 버튼 (옻칠 나무)
const BUTTON_HOVER := Color(0.38, 0.25, 0.16)
const BUTTON_PRESSED := Color(0.20, 0.13, 0.09)
const BUTTON_DISABLED := Color(0.20, 0.19, 0.19)
const GOLD := Color(0.86, 0.68, 0.32)           # 강조 금빛
const TEXT := Color(0.94, 0.90, 0.80)           # 글자 (한지 빛)
const TEXT_DIM := Color(0.62, 0.59, 0.53)
const TEXT_ACCENT := Color(1.0, 0.86, 0.52)
const INPUT := Color(0.09, 0.10, 0.12)

## 모서리 둥글기·여백 (픽셀)
const RADIUS := 4
const BUTTON_PAD := Vector2(10, 4)


## 화면 맨 위 Control 에 옷을 입히고, 창 뒤 바탕색도 먹색으로 바꿉니다.
static func apply(root: Control) -> void:
	root.theme = build()
	RenderingServer.set_default_clear_color(BG)


## Theme 을 새로 만들어 돌려줍니다.
static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	_buttons(t)
	_panels(t)
	_tabs(t)
	_inputs(t)
	_scrollbars(t)
	_labels(t)
	return t


## 둥근 네모 상자 하나 만들기 (bg = 바탕색, border = 테두리색, bw = 테두리 두께)
static func box(bg: Color, border: Color = Color.TRANSPARENT, bw: int = 0, pad := Vector2(6, 4)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(RADIUS)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	s.anti_aliasing = true
	return s


static func _buttons(t: Theme) -> void:
	var normal := box(BUTTON, PANEL_BORDER, 1, BUTTON_PAD)
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 2
	normal.shadow_offset = Vector2(0, 1)
	var hover := box(BUTTON_HOVER, GOLD, 1, BUTTON_PAD)
	var pressed := box(BUTTON_PRESSED, GOLD, 2, BUTTON_PAD)
	var disabled := box(BUTTON_DISABLED, Color(0.3, 0.3, 0.3), 1, BUTTON_PAD)
	var focus := box(Color.TRANSPARENT, Color(GOLD, 0.6), 1, BUTTON_PAD)
	for kind in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", kind, normal)
		t.set_stylebox("hover", kind, hover)
		t.set_stylebox("pressed", kind, pressed)
		t.set_stylebox("hover_pressed", kind, pressed)
		t.set_stylebox("disabled", kind, disabled)
		t.set_stylebox("focus", kind, focus)
		t.set_color("font_color", kind, TEXT)
		t.set_color("font_hover_color", kind, TEXT_ACCENT)
		t.set_color("font_pressed_color", kind, GOLD)
		t.set_color("font_hover_pressed_color", kind, GOLD)
		t.set_color("font_focus_color", kind, TEXT)
		t.set_color("font_disabled_color", kind, TEXT_DIM)
	# 체크 상자는 바탕 없이 글자만 (네모 버튼처럼 보이면 헷갈림)
	var flat := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(st, "CheckBox", flat)
		t.set_stylebox(st, "CheckButton", flat)


static func _panels(t: Theme) -> void:
	var panel := box(PANEL, PANEL_BORDER, 1, Vector2(8, 6))
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	# 떠 있는 목록(옵션 버튼을 눌렀을 때 뜨는 메뉴)
	var popup := box(Color(0.12, 0.12, 0.15), GOLD, 1, Vector2(6, 6))
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", box(BUTTON_HOVER))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", TEXT_ACCENT)
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.08, 0.08, 0.1, 0.95), GOLD, 1))
	t.set_color("font_color", "TooltipLabel", TEXT)
	# 구분선
	var sep := StyleBoxLine.new()
	sep.color = Color(PANEL_BORDER, 0.7)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = Color(PANEL_BORDER, 0.7)
	vsep.thickness = 1
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)


## 탭: 고른 탭은 패널과 이어지게(위만 둥글게 + 금빛 윗줄), 안 고른 탭은 어둡게
static func _tabs(t: Theme) -> void:
	var selected := box(PANEL, GOLD, 0, Vector2(12, 5))
	selected.border_width_top = 2
	selected.corner_radius_bottom_left = 0
	selected.corner_radius_bottom_right = 0
	var unselected := box(Color(0.11, 0.11, 0.14), Color.TRANSPARENT, 0, Vector2(12, 5))
	unselected.corner_radius_bottom_left = 0
	unselected.corner_radius_bottom_right = 0
	var hovered := unselected.duplicate() as StyleBoxFlat
	hovered.bg_color = Color(0.2, 0.17, 0.14)
	for kind in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", kind, selected)
		t.set_stylebox("tab_unselected", kind, unselected)
		t.set_stylebox("tab_hovered", kind, hovered)
		t.set_color("font_selected_color", kind, TEXT_ACCENT)
		t.set_color("font_unselected_color", kind, TEXT_DIM)
		t.set_color("font_hovered_color", kind, TEXT)
	t.set_stylebox("panel", "TabContainer", box(PANEL, PANEL_BORDER, 1, Vector2(8, 6)))


static func _inputs(t: Theme) -> void:
	var field := box(INPUT, PANEL_BORDER, 1, Vector2(6, 3))
	var field_focus := box(INPUT, GOLD, 1, Vector2(6, 3))
	for kind in ["LineEdit", "SpinBox", "TextEdit"]:
		t.set_stylebox("normal", kind, field)
		t.set_stylebox("focus", kind, field_focus)
		t.set_color("font_color", kind, TEXT)
	t.set_stylebox("panel", "ItemList", box(INPUT, PANEL_BORDER, 1))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_stylebox("panel", "Tree", box(INPUT, PANEL_BORDER, 1))
	t.set_color("font_color", "Tree", TEXT)
	# 진행 막대: 어두운 홈 + 금빛 채움
	t.set_stylebox("background", "ProgressBar", box(INPUT, PANEL_BORDER, 1, Vector2.ZERO))
	t.set_stylebox("fill", "ProgressBar", box(GOLD.darkened(0.15), Color.TRANSPARENT, 0, Vector2.ZERO))
	t.set_color("font_color", "ProgressBar", TEXT)
	# 밀대(슬라이더): 가는 홈 + 금빛 채움
	var slider := box(INPUT, PANEL_BORDER, 1, Vector2(0, 3))
	t.set_stylebox("slider", "HSlider", slider)
	t.set_stylebox("grabber_area", "HSlider", box(GOLD.darkened(0.2), Color.TRANSPARENT, 0, Vector2(0, 3)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color.TRANSPARENT, 0, Vector2(0, 3)))


static func _scrollbars(t: Theme) -> void:
	var track := box(Color(0, 0, 0, 0.25), Color.TRANSPARENT, 0, Vector2(4, 4))
	var grab := box(Color(0.42, 0.36, 0.28), Color.TRANSPARENT, 0, Vector2(4, 4))
	var grab_hi := box(Color(0.6, 0.5, 0.32), Color.TRANSPARENT, 0, Vector2(4, 4))
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, track)
		t.set_stylebox("grabber", kind, grab)
		t.set_stylebox("grabber_highlight", kind, grab_hi)
		t.set_stylebox("grabber_pressed", kind, grab_hi)


static func _labels(t: Theme) -> void:
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_color("font_color", "CheckBox", TEXT)
