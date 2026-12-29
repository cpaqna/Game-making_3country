class_name UiTheme
extends RefCounted
## 이 파일이 하는 일: 게임 화면 전체의 "옷"(글꼴·색·버튼 모양)을 코드로 만들어 입힙니다.
##
## 정보창 새 디자인 (사용자 요청 2026-12-29 "가독성이 너무 안좋아", "정보창이 다 안 좋아"):
## 한나라 칠기(검은 옻칠 + 붉은 칠)와 종이에 쓴 장부에서 색을 가져왔습니다. 옷은 두 벌입니다.
##   - 옻칠(lacquer): 위쪽 시간 막대와 지도 위에 뜨는 것들. 검은 바탕 + 밝은 글자
##   - 종이(paper)  : 읽는 곳 = 옆 정보창과 모든 창. 밝은 종이 바탕 + 먹 글자 + 주칠(붉은색) 강조
## 붉은색은 "지금 고른 것·눌러야 할 것·위험"에만 씁니다.
## 글꼴: 본문·숫자 = Pretendard, 제목 = 나눔명조 (둘 다 assets/fonts, OFL 라이선스)
## Dashboard 가 apply() 로 옻칠을 입히고, SidePanel·PausingWindow 가 자기 자리에 paper() 를 입힙니다.
## 정보창 글자의 배치는 InfoSheet, 내용 조각은 ReportStyle 이 맡습니다. 게임 데이터는 건드리지 않습니다.

# ── 옻칠 (어두운 바탕) ──
const LACQUER := Color("1b1614")
const LACQUER_RAISED := Color("352b27")
const LACQUER_HOVER := Color("4a3c36")
const LACQUER_TEXT := Color("f3eee4")
const LACQUER_DIM := Color("b3a799")
# ── 종이 (밝은 바탕) ──
const PAPER := Color("ebe7dc")
const PAPER_CARD := Color("f8f6f0")
const PAPER_HOVER := Color("ddd6c6")
const RULE := Color("cdc5b4")
const BORDER := Color("a99e8a")
const INK := Color("211b17")
const INK_DIM := Color("655a4e")
# ── 강조 ──
const RED := Color("a5301d")
const RED_HOVER := Color("bf3d28")
const GOOD := Color("37682f")
const WARN := Color("8a5200")

## 글자 크기
const FONT_BASE := 17
const FONT_SMALL := 14
const FONT_SECTION := 20
const FONT_WINDOW := 28

const RADIUS := 3
const BUTTON_PAD := Vector2(14, 6)
const FONT_DIR := "res://assets/fonts/"

static var _fonts := {}


## 화면 맨 위 Control 에 옻칠 옷을 입히고, 창 뒤 바탕색도 맞춥니다.
static func apply(root: Control) -> void:
	root.theme = lacquer()
	RenderingServer.set_default_clear_color(LACQUER)


# ─────────────────────────────────────────────
# 글꼴
# ─────────────────────────────────────────────

## 본문 글꼴
static func body() -> Font:
	return _font("Pretendard-Regular.otf")


## 숫자·값처럼 눈에 먼저 들어와야 하는 글자
static func strong() -> Font:
	return _font("Pretendard-SemiBold.otf")


## 제목 (성 이름, 묶음 제목, 창 제목). 한자도 이 글꼴에 있음
static func serif() -> Font:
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
		spare.append(serif())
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
# 옷 두 벌
# ─────────────────────────────────────────────

static func lacquer() -> Theme:
	return _build({"bg": LACQUER, "card": LACQUER_RAISED, "button": LACQUER_RAISED, "hover": LACQUER_HOVER, "border": Color("5a4a42"),
		"rule": Color("43372f"), "text": LACQUER_TEXT, "dim": LACQUER_DIM, "input": Color("120e0d")})


static func paper() -> Theme:
	return _build({"bg": PAPER, "card": PAPER_CARD, "button": PAPER_CARD, "hover": PAPER_HOVER, "border": BORDER,
		"rule": RULE, "text": INK, "dim": INK_DIM, "input": Color("fffefa")})


## 그 창에서 가장 중요한 버튼 하나 (출정!, 급제 확정)를 붉게 칠함
static func make_primary(b: Button) -> void:
	b.add_theme_stylebox_override("normal", box(RED, Color.TRANSPARENT, 0, Vector2(18, 9)))
	b.add_theme_stylebox_override("hover", box(RED_HOVER, Color.TRANSPARENT, 0, Vector2(18, 9)))
	b.add_theme_stylebox_override("pressed", box(RED.darkened(0.2), Color.TRANSPARENT, 0, Vector2(18, 9)))
	b.add_theme_font_override("font", strong())
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)


## 둥근 네모 상자 하나 만들기 (bg = 바탕색, border = 테두리색, bw = 테두리 두께)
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


## c = 색 묶음. 두 옷은 색만 다르고 모양은 같음
static func _build(c: Dictionary) -> Theme:
	var t := Theme.new()
	t.default_font = body()
	t.default_font_size = FONT_BASE
	t.set_color("font_color", "Label", c.text)
	_buttons(t, c)
	_panels(t, c)
	_tabs(t, c)
	_inputs(t, c)
	_scrollbars(t, c)
	return t


static func _buttons(t: Theme, c: Dictionary) -> void:
	for kind in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", kind, box(c.button, c.border, 1, BUTTON_PAD))
		t.set_stylebox("hover", kind, box(c.hover, c.border, 1, BUTTON_PAD))
		t.set_stylebox("pressed", kind, box(RED, RED, 1, BUTTON_PAD))
		t.set_stylebox("hover_pressed", kind, box(RED_HOVER, RED, 1, BUTTON_PAD))
		t.set_stylebox("disabled", kind, box(Color(c.button, 0.35), Color(c.border, 0.4), 1, BUTTON_PAD))
		t.set_stylebox("focus", kind, box(Color.TRANSPARENT, RED, 2, BUTTON_PAD))
		t.set_color("font_pressed_color", kind, Color.WHITE)
		t.set_color("font_hover_pressed_color", kind, Color.WHITE)
	# 체크 상자는 바탕 없이 글자만 (네모 버튼처럼 보이면 헷갈림). 네모는 켜짐·꺼짐이 또렷한 그림으로
	for kind in ["CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(st, kind, StyleBoxEmpty.new())
		t.set_color("font_pressed_color", kind, c.text)
		t.set_color("font_hover_pressed_color", kind, c.text)
		t.set_constant("h_separation", kind, 8)
	t.set_icon("checked", "CheckBox", _svg("<rect x='1' y='1' width='18' height='18' rx='3' fill='#%s'/><path d='M5 10.5l3.5 3.5L15 6.5' fill='none' stroke='#fff' stroke-width='2.4'/>" % RED.to_html(false)))
	t.set_icon("unchecked", "CheckBox", _svg("<rect x='2' y='2' width='16' height='16' rx='2.5' fill='#%s' stroke='#%s' stroke-width='1.8'/>" % [c.input.to_html(false), c.dim.to_html(false)]))
	t.set_icon("arrow", "OptionButton", _svg("<path d='M5 8l5 5 5-5' fill='none' stroke='#%s' stroke-width='2'/>" % c.dim.to_html(false)))
	t.set_constant("arrow_margin", "OptionButton", 8)
	for kind in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		t.set_color("font_color", kind, c.text)
		t.set_color("font_hover_color", kind, c.text)
		t.set_color("font_focus_color", kind, c.text)
		t.set_color("font_disabled_color", kind, Color(c.dim, 0.75))


static func _panels(t: Theme, c: Dictionary) -> void:
	t.set_stylebox("panel", "PanelContainer", box(c.bg, Color.TRANSPARENT, 0, Vector2(0, 0)))
	t.set_stylebox("panel", "Panel", box(c.bg))
	# 떠 있는 목록(옵션 버튼을 눌렀을 때 뜨는 메뉴)과 마우스를 올렸을 때의 설명
	t.set_stylebox("panel", "PopupMenu", box(c.card, c.border, 1, Vector2(6, 6)))
	t.set_stylebox("hover", "PopupMenu", box(c.hover))
	t.set_color("font_color", "PopupMenu", c.text)
	t.set_color("font_hover_color", "PopupMenu", c.text)
	t.set_color("font_disabled_color", "PopupMenu", c.dim)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", box(LACQUER, Color.TRANSPARENT, 0, Vector2(12, 8)))
	t.set_color("font_color", "TooltipLabel", LACQUER_TEXT)
	t.set_font_size("font_size", "TooltipLabel", 15)
	for kind in ["HSeparator", "VSeparator"]:
		var sep := StyleBoxLine.new()
		sep.color = c.rule
		sep.thickness = 1
		sep.vertical = kind == "VSeparator"
		t.set_stylebox("separator", kind, sep)


## 탭: 고른 탭은 붉은 밑줄 + 진한 글자, 안 고른 탭은 흐린 글자만
static func _tabs(t: Theme, c: Dictionary) -> void:
	var selected := box(Color.TRANSPARENT, RED, 0, Vector2(18, 8))
	selected.border_width_bottom = 3
	selected.set_corner_radius_all(0)
	var plain := box(Color.TRANSPARENT, c.rule, 0, Vector2(18, 8))
	plain.border_width_bottom = 1
	plain.set_corner_radius_all(0)
	var hovered := plain.duplicate() as StyleBoxFlat
	hovered.bg_color = c.hover
	for kind in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", kind, selected)
		t.set_stylebox("tab_unselected", kind, plain)
		t.set_stylebox("tab_hovered", kind, hovered)
		t.set_stylebox("tab_focus", kind, StyleBoxEmpty.new())
		t.set_color("font_selected_color", kind, c.text)
		t.set_color("font_unselected_color", kind, c.dim)
		t.set_color("font_hovered_color", kind, c.text)
		t.set_font("font", kind, strong())
		t.set_font_size("font_size", kind, 18)
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	t.set_constant("side_margin", "TabContainer", 0)


static func _inputs(t: Theme, c: Dictionary) -> void:
	t.set_stylebox("normal", "LineEdit", box(c.input, c.border, 1, Vector2(10, 6)))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, RED, 2, Vector2(10, 6)))
	t.set_color("font_color", "LineEdit", c.text)
	t.set_color("caret_color", "LineEdit", c.text)
	t.set_icon("updown", "SpinBox", _svg("<path d='M5 8l5-5 5 5M5 12l5 5 5-5' fill='none' stroke='#%s' stroke-width='2'/>" % c.dim.to_html(false)))


static func _scrollbars(t: Theme, c: Dictionary) -> void:
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, box(Color.TRANSPARENT, Color.TRANSPARENT, 0, Vector2(4, 4)))
		t.set_stylebox("grabber", kind, box(Color(c.dim, 0.45)))
		t.set_stylebox("grabber_highlight", kind, box(Color(c.dim, 0.7)))
		t.set_stylebox("grabber_pressed", kind, box(c.dim))


## 작은 그림 (20×20 자리에 SVG 도형)
static func _svg(shape: String) -> ImageTexture:
	var img := Image.new()
	img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20'>%s</svg>" % shape, 1.0)
	return ImageTexture.create_from_image(img)
