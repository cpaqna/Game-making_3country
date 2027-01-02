class_name UiTheme
extends RefCounted
## 이 파일이 하는 일: 게임 화면 전체의 "옷"(글꼴·색·단추 모양)을 코드로 만들어 입힙니다.
##
## 코에이 삼국지 14편의 화면을 참고한 새 디자인 (사용자 요청 2026-12-29 "너무 AI스런 디자인인데. 코에이껄 좀 따라해도 될듯"):
##   바탕은 금테 두른 검은 창, 제목은 붉은 옻칠 띠, 누르는 것은 상아 패, 고른 것은 달군 구리, 이름은 검은 칸 + 값은 상아 글자
## 틀 그림은 BronzeBox 가 도형으로 그리고, 여기서는 그 틀을 Godot 의 단추·탭·목록에 붙입니다.
## 글꼴: 제목·단추 = 송명, 본문·숫자 = 고운바탕, 한자 = 나눔명조 (모두 assets/fonts, OFL 라이선스)
## 정보창 글자의 배치는 InfoSheet, 내용 조각은 ReportStyle 이 맡습니다. 게임 데이터는 건드리지 않습니다.

const B := preload("res://scripts/view/bronze_box.gd")

## 바탕·글자
const BG := Color("1d1611")
const TEXT := Color("f4ebd3")
const DIM := Color("bfae8a")
const RULE := Color("4d3e29")
const GOLD := Color("d0aa62")
## 상아 패 위의 글자
const PLATE_INK := Color("35200f")
## 뜻이 있는 색: 나쁨 / 조심 / 좋음 (코에이처럼 늘어나는 값은 하늘색)
const RED := Color("ff8f6b")
const WARN := Color("f5c95e")
const GOOD := Color("86d3ee")

## 글자 크기
const FONT_BASE := 17
const FONT_SMALL := 14
const FONT_SECTION := 20
const FONT_WINDOW := 28

const RADIUS := 0
const BUTTON_PAD := Vector2(14, 5)
const FONT_DIR := "res://assets/fonts/"

static var _fonts := {}


## 화면 맨 위 Control 에 옷을 입히고, 창 뒤 바탕색도 맞춥니다.
static func apply(root: Control) -> void:
	root.theme = _build()
	RenderingServer.set_default_clear_color(BG)


# ─────────────────────────────────────────────
# 글꼴
# ─────────────────────────────────────────────

## 본문 글꼴
static func body() -> Font:
	return _font("GowunBatang-Bold.ttf")


## 숫자·값처럼 눈에 먼저 들어와야 하는 글자
static func strong() -> Font:
	return _font("GowunBatang-Bold.ttf")


## 제목과 단추 (붓으로 쓴 현판 느낌)
static func serif() -> Font:
	return _font("SongMyung-Regular.ttf")


## 깃발·명패의 한자
static func hanja() -> Font:
	return _font("NanumMyeongjo-ExtraBold.ttf")


## 글꼴 파일을 한 번만 읽어 둠. 에디터가 아직 들여오지(import) 않은 첫 실행이어도 되도록 파일을 바로 읽습니다.
## 글꼴에 없는 글자(한자·⚔ 같은 기호)는 나눔명조 → Godot 기본 글꼴 → 운영체제 글꼴 순으로 빌려 씀
static func _font(file: String) -> Font:
	if _fonts.has(file):
		return _fonts[file]
	var f := FontFile.new()
	if FileAccess.file_exists(FONT_DIR + file):
		f.load_dynamic_font(FONT_DIR + file)
	else:  # 내보낸(export) 게임에는 원본 파일이 없고 들여온 것만 있음
		f = (load(FONT_DIR + file) as FontFile).duplicate()
	var spare: Array[Font] = []
	if file != "NanumMyeongjo-ExtraBold.ttf":
		spare.append(hanja())
	spare.append(ThemeDB.fallback_font)
	f.fallbacks = spare
	_fonts[file] = f
	return f


## 글자 너비 (픽셀)
static func text_w(text: String, font: Font, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## 너비에 들어갈 때까지 글자를 줄인 크기
static func fit_size(text: String, font: Font, font_size: int, width: float) -> int:
	while font_size > 14 and text_w(text, font, font_size) > width:
		font_size -= 1
	return font_size


## 너비를 넘으면 "…" 로 자름
static func cut_text(text: String, font: Font, font_size: int, width: float) -> String:
	if text_w(text, font, font_size) <= width:
		return text
	while text.length() > 1 and text_w(text + "…", font, font_size) > width:
		text = text.left(-1)
	return text + "…"


# ─────────────────────────────────────────────
# 옷
# ─────────────────────────────────────────────

## 그 창에서 가장 중요한 단추 하나 (출정!, 급제 확정): 달군 구리색 + 큰 글자
static func make_primary(b: Button) -> void:
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, B.make(B.Kind.ON, Vector2(22, 8)))
	b.add_theme_font_size_override("font_size", 21)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("fff3d0"))


## 창 속 표의 머리글 칸 (검은 칸 + 흐린 글자)
static func head_cell(l: Label) -> void:
	l.add_theme_stylebox_override("normal", B.make(B.Kind.CELL, Vector2(12, 4)))
	l.add_theme_color_override("font_color", DIM)
	l.add_theme_font_size_override("font_size", 15)


## 붉은 띠 제목 한 줄
static func ribbon_label(text: String, font_size := FONT_SECTION) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", serif())
	l.add_theme_font_size_override("font_size", font_size)
	var band := B.make(B.Kind.RIBBON, Vector2(28, 4))
	band.content_margin_top = 4.0 + font_size * 0.16  # 송명은 글자가 칸 위쪽으로 붙어 보여 조금 내림
	band.content_margin_bottom = 2.0
	l.add_theme_stylebox_override("normal", band)
	return l


## 창 안의 한 묶음: 붉은 띠 제목 + 옅은 바탕. 돌려받은 상자에 내용을 넣음
static func block(parent: Container, title: String, gap := 12) -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(outer)
	outer.add_child(ribbon_label(title))
	var back := PanelContainer.new()
	back.size_flags_vertical = Control.SIZE_EXPAND_FILL
	back.add_theme_stylebox_override("panel", B.make(B.Kind.FIELD, Vector2(18, 14)))
	outer.add_child(back)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", gap)
	back.add_child(inside)
	return inside


## 길면 스크롤되는 고르는 패(PickCard) 기둥
static func card_list(parent: Container, width: float, height: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(width, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 8)
	scroll.add_child(pad)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	pad.add_child(list)
	return list


## 큰 숫자와 그 아래 이름. [숫자 Label, 이름 Label]
static func big_number(parent: Container, title: String, color: Color) -> Array[Label]:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var out: Array[Label] = []
	for item: Array in [["", 28, color], [title, 15, DIM]]:
		var l := TipLabel.new()
		l.text = item[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", item[1])
		l.add_theme_color_override("font_color", item[2])
		box.add_child(l)
		out.append(l)
	return out


## 상자를 바로 비움 (같은 틀에서 다시 채울 수 있게)
static func clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


## 네모 상자 하나 만들기 (bg = 바탕색, border = 테두리색, bw = 테두리 두께)
static func box(bg: Color, border: Color = Color.TRANSPARENT, bw: int = 0, pad := Vector2(8, 5)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(RADIUS)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


## 지도 위에 뜨는 글 뒤의 반투명 검은 바탕
static func float_box(pad := Vector2(12, 7)) -> StyleBoxFlat:
	var s := box(Color(0.07, 0.05, 0.035, 0.86), Color(GOLD, 0.35), 0, pad)
	s.border_width_top = 1
	s.border_width_bottom = 1
	return s


static func _build() -> Theme:
	var t := Theme.new()
	t.default_font = body()
	t.default_font_size = FONT_BASE
	t.set_color("font_color", "Label", TEXT)
	_buttons(t)
	_panels(t)
	_tabs(t)
	_inputs(t)
	_scrollbars(t)
	return t


static func _buttons(t: Theme) -> void:
	var kinds := {"normal": B.Kind.PLATE, "hover": B.Kind.HOVER, "pressed": B.Kind.ON, "hover_pressed": B.Kind.ON, "disabled": B.Kind.OFF}
	for kind in ["Button", "OptionButton", "MenuButton"]:
		for st: String in kinds:
			t.set_stylebox(st, kind, B.make(kinds[st], BUTTON_PAD))
		t.set_stylebox("focus", kind, box(Color.TRANSPARENT, GOLD, 1, BUTTON_PAD))
		for c in ["font_color", "font_hover_color", "font_focus_color"]:
			t.set_color(c, kind, PLATE_INK)
		for c in ["font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(c, kind, Color("fff3d0"))
		t.set_color("font_disabled_color", kind, Color("7d6f5a"))
		t.set_font("font", kind, serif())
		t.set_font_size("font_size", kind, 18)
	# 체크 상자는 바탕 없이 글자만. 네모는 켜짐·꺼짐이 또렷한 그림으로
	for kind in ["CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(st, kind, StyleBoxEmpty.new())
		for c in ["font_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(c, kind, TEXT)
		for c in ["font_hover_color", "font_hover_pressed_color"]:
			t.set_color(c, kind, Color.WHITE)
		t.set_color("font_disabled_color", kind, Color(DIM, 0.6))
		t.set_constant("h_separation", kind, 8)
	t.set_icon("checked", "CheckBox", _svg("<rect x='1' y='1' width='18' height='18' fill='#b4551a' stroke='#f2c56c' stroke-width='1.5'/><path d='M5 10.5l3.5 3.5L15 6' fill='none' stroke='#fff3d0' stroke-width='2.6'/>"))
	t.set_icon("unchecked", "CheckBox", _svg("<rect x='1.5' y='1.5' width='17' height='17' fill='#0d0906' stroke='#8a6f45' stroke-width='1.5'/>"))
	t.set_icon("arrow", "OptionButton", _svg("<path d='M4 7h12l-6 7z' fill='#6b4a22'/>"))
	t.set_constant("arrow_margin", "OptionButton", 8)


static func _panels(t: Theme) -> void:
	t.set_stylebox("panel", "PanelContainer", B.make(B.Kind.PANEL, Vector2(0, 0)))
	t.set_stylebox("panel", "Panel", B.make(B.Kind.PANEL))
	# 떠 있는 목록(옵션 단추를 눌렀을 때 뜨는 메뉴)과 마우스를 올렸을 때의 설명
	t.set_stylebox("panel", "PopupMenu", B.make(B.Kind.PANEL, Vector2(10, 10)))
	t.set_stylebox("hover", "PopupMenu", B.make(B.Kind.ON))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color("fff3d0"))
	t.set_color("font_disabled_color", "PopupMenu", DIM)
	t.set_color("font_separator_color", "PopupMenu", GOLD)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", box(Color("0f0b08"), GOLD, 1, Vector2(12, 8)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 15)
	for kind in ["HSeparator", "VSeparator"]:
		var sep := StyleBoxLine.new()
		sep.color = RULE
		sep.thickness = 1
		sep.vertical = kind == "VSeparator"
		t.set_stylebox("separator", kind, sep)


## 탭: 고른 탭은 달군 구리, 안 고른 탭은 검은 패
static func _tabs(t: Theme) -> void:
	for kind in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", kind, B.make(B.Kind.ON, Vector2(21, 6)))
		t.set_stylebox("tab_unselected", kind, B.make(B.Kind.OFF, Vector2(21, 6)))
		t.set_stylebox("tab_hovered", kind, B.make(B.Kind.CELL, Vector2(21, 6)))
		t.set_stylebox("tab_focus", kind, StyleBoxEmpty.new())
		t.set_color("font_selected_color", kind, Color("fff3d0"))
		t.set_color("font_unselected_color", kind, DIM)
		t.set_color("font_hovered_color", kind, TEXT)
		t.set_font("font", kind, serif())
		t.set_font_size("font_size", kind, 18)
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	t.set_constant("side_margin", "TabContainer", 0)


static func _inputs(t: Theme) -> void:
	t.set_stylebox("normal", "LineEdit", box(Color("0d0906"), Color("7d6238"), 1, Vector2(10, 5)))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, GOLD, 1, Vector2(10, 5)))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", TEXT)
	t.set_icon("updown", "SpinBox", _svg("<path d='M4 8.5l6-6.5 6 6.5zM4 11.5l6 6.5 6-6.5z' fill='#d0aa62'/>"))


static func _scrollbars(t: Theme) -> void:
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, box(Color("0d0906"), Color.TRANSPARENT, 0, Vector2(4, 4)))
		t.set_stylebox("grabber", kind, box(Color(GOLD, 0.6)))
		t.set_stylebox("grabber_highlight", kind, box(GOLD))
		t.set_stylebox("grabber_pressed", kind, box(GOLD))
	# 끄는 막대 (세율·옮길 양·비축 일수·수레 수): 검은 홈에 금빛, 손잡이는 상아 패
	t.set_stylebox("slider", "HSlider", box(Color("0b0806"), Color(GOLD, 0.45), 1, Vector2(0, 5)))
	t.set_stylebox("grabber_area", "HSlider", box(Color(GOLD, 0.75), Color.TRANSPARENT, 0, Vector2(0, 5)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color.TRANSPARENT, 0, Vector2(0, 5)))
	for state in ["grabber", "grabber_highlight"]:
		t.set_icon(state, "HSlider", _svg("<path d='M4 1h12v18h-12z' fill='%s' stroke='#3a2410' stroke-width='1.5'/><path d='M8 6v8M12 6v8' stroke='#8a6a3a' stroke-width='1.5'/>" % ("#efe3c0" if state == "grabber" else "#fff6da")))


## 작은 그림 (20×20 자리에 SVG 도형)
static func _svg(shape: String) -> ImageTexture:
	var img := Image.new()
	img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20'>%s</svg>" % shape, 1.0)
	return ImageTexture.create_from_image(img)
