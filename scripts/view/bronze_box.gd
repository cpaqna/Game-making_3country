class_name BronzeBox
extends StyleBox
## 이 파일이 하는 일: 단추·창·표 칸의 "틀"을 도형으로 직접 그립니다. 그림 파일을 쓰지 않으므로 화면을 키워도 또렷합니다. (화면 전용)
##
## 코에이 삼국지 14편의 화면 느낌을 참고했습니다 (사용자 요청 2026-12-29: "코에이껄 좀 따라해도 될듯"). 그림은 모두 여기서 새로 그린 것입니다.
##   PLATE 상아 패(누르는 단추) · ON 고른 단추(달군 구리) · OFF 못 누르는 단추 · PANEL 금테 두른 검은 창
##   RIBBON 붉은 옻칠 띠(제목) · CELL 이름 칸 · FIELD 값 칸 · ROUND 둥근 단추
## 회문(뇌문) 무늬와 색이 바뀌는 네모 그리기 도우미는 다른 화면 파일도 함께 씁니다.

enum Kind { PLATE, HOVER, ON, OFF, PANEL, RIBBON, CELL, FIELD, ROUND }

const IVORY_TOP := Color("e9e6dc")
const IVORY_BOTTOM := Color("efe2b0")
const COPPER_TOP := Color("7a2f10")
const COPPER_BOTTOM := Color("c8641f")
const GOLD := Color("d0aa62")
const GOLD_DARK := Color("7d6238")
const MAROON := Color("641a14")
const MAROON_DEEP := Color("300c0a")
const PANEL_TOP := Color("2a2019")
const PANEL_BOTTOM := Color("17110d")

var kind := Kind.PLATE


static func make(p_kind: Kind, pad := Vector2(14, 6)) -> BronzeBox:
	var b := BronzeBox.new()
	b.kind = p_kind
	b.content_margin_left = pad.x
	b.content_margin_right = pad.x
	b.content_margin_top = pad.y
	b.content_margin_bottom = pad.y
	return b


func _draw(ci: RID, r: Rect2) -> void:
	paint(ci, r, kind)


## 틀 하나 그리기 (_draw 를 가진 다른 화면도 get_canvas_item() 을 넘겨 씀)
static func paint(ci: RID, r: Rect2, k: Kind) -> void:
	match k:
		Kind.PLATE:
			_plate(ci, r, IVORY_TOP, IVORY_BOTTOM, Color("5b4527"))
		Kind.HOVER:
			_plate(ci, r, Color("fffdf4"), Color("ffeeb0"), Color("e09a3c"))
		Kind.ON:
			_plate(ci, r, COPPER_TOP, COPPER_BOTTOM, Color("f2c56c"))
		Kind.OFF:
			_plate(ci, r, Color("15110e"), Color("221b16"), Color("4a3c2a"))
		Kind.PANEL:
			fade_v(ci, r, PANEL_TOP, PANEL_BOTTOM)
			frame(ci, r.grow(-0.5), GOLD_DARK)
			frame(ci, r.grow(-4.5), Color(GOLD, 0.28))
			_corners(ci, r)
		Kind.RIBBON:
			ribbon(ci, r)
		Kind.CELL:
			fade_v(ci, r, Color("0b0806"), Color("15100c"))
			line(ci, r.position + Vector2(0, r.size.y), r.end, Color(GOLD_DARK, 0.7))
		Kind.FIELD:
			RenderingServer.canvas_item_add_rect(ci, r, Color(0, 0, 0, 0.22))
			line(ci, r.position + Vector2(0, r.size.y), r.end, Color(GOLD_DARK, 0.45))
		Kind.ROUND:
			medal(ci, r.get_center(), minf(r.size.x, r.size.y) / 2.0, IVORY_BOTTOM)


static func _plate(ci: RID, r: Rect2, top: Color, bottom: Color, edge: Color) -> void:
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.position + Vector2(1, 2), r.size), Color(0, 0, 0, 0.35))
	fade_v(ci, r, top, bottom)
	line(ci, r.position + Vector2(1, 1.5), r.position + Vector2(r.size.x - 1, 1.5), Color(1, 1, 1, 0.35))
	frame(ci, r.grow(-0.5), edge)


## 붉은 옻칠 띠: 왼쪽은 진하고 오른쪽으로 옅어짐. 위아래 금선 + 왼쪽 끝 회문
static func ribbon(ci: RID, r: Rect2) -> void:
	var half := Rect2(r.position, Vector2(r.size.x * 0.45, r.size.y))
	fade_h(ci, half, MAROON, MAROON)
	fade_h(ci, Rect2(half.position + Vector2(half.size.x, 0), Vector2(r.size.x - half.size.x, r.size.y)), MAROON, Color(MAROON_DEEP, 0.25))
	for y: float in [r.position.y, r.end.y - 1.0]:
		fade_h(ci, Rect2(r.position.x, y, r.size.x, 1.0), GOLD, Color(GOLD, 0.12))
	meander(ci, r.position + Vector2(5.0, r.size.y / 2.0 - 7.0), 14.0, 1, Color(GOLD, 0.8))


## 회문(뇌문) 무늬: 한 변 s 짜리 네모난 소용돌이를 가로로 n 개
static func meander(ci: RID, pos: Vector2, s: float, n: int, color: Color, vertical := false) -> void:
	var u := s / 6.0
	for i in n:
		var o := pos + (Vector2(0, i * s * 1.18) if vertical else Vector2(i * s * 1.18, 0))
		var pts := PackedVector2Array()
		for q: Vector2 in [Vector2(0, 6), Vector2(0, 0), Vector2(6, 0), Vector2(6, 6), Vector2(2, 6), Vector2(2, 2.2), Vector2(4, 2.2), Vector2(4, 4)]:
			pts.append(o + q * u)
		RenderingServer.canvas_item_add_polyline(ci, pts, PackedColorArray([color]), maxf(u * 0.55, 1.0), true)


## 금테 두른 둥근 패: 옻칠 고리(잔 눈금) + 안쪽 원판
static func medal(ci: RID, c: Vector2, radius: float, face: Color) -> void:
	RenderingServer.canvas_item_add_circle(ci, c + Vector2(1, 3), radius, Color(0, 0, 0, 0.45), true)
	RenderingServer.canvas_item_add_circle(ci, c, radius, GOLD, true)
	RenderingServer.canvas_item_add_circle(ci, c, radius - 1.6, MAROON_DEEP, true)
	RenderingServer.canvas_item_add_circle(ci, c, radius * 0.93 - 1.6, MAROON, true)
	for i in 24:  # 고리의 눈금 무늬
		var d := Vector2.from_angle(TAU * i / 24.0)
		line(ci, c + d * radius * 0.84, c + d * radius * 0.92, Color(GOLD, 0.75), 1.5)
	RenderingServer.canvas_item_add_circle(ci, c, radius * 0.80, GOLD, true)
	RenderingServer.canvas_item_add_circle(ci, c, radius * 0.80 - 1.6, face.darkened(0.12), true)
	RenderingServer.canvas_item_add_circle(ci, c + Vector2(0, radius * 0.05), radius * 0.72, face, true)


## 방패 모양 깃발 문장. c = 가운데, h = 높이. mark 는 부르는 쪽에서 글자로 씀
static func shield(ci: RID, c: Vector2, h: float, face: Color, edge: Color) -> void:
	var w := h * 0.42
	var pts := PackedVector2Array([c + Vector2(-w, -h / 2.0), c + Vector2(w, -h / 2.0), c + Vector2(w, h * 0.26),
		c + Vector2(0, h / 2.0), c + Vector2(-w, h * 0.26)])
	var under := PackedVector2Array()
	for p in pts:
		under.append(p + Vector2(1, 2))
	RenderingServer.canvas_item_add_polygon(ci, under, PackedColorArray([Color(0, 0, 0, 0.45)]))
	var top := face.lightened(0.18)
	var low := face.darkened(0.22)
	RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([top, top, low, low, low]))
	pts.append(pts[0])
	RenderingServer.canvas_item_add_polyline(ci, pts, PackedColorArray([edge]), 1.0 if h < 16.0 else 1.8, true)


## 문장 위 글자색: 바탕이 밝으면 먹색
static func on_color(face: Color) -> Color:
	return Color("1c130d") if face.get_luminance() > 0.45 else Color("fbf3dc")


## 창 네 귀퉁이의 금 꺾쇠
static func _corners(ci: RID, r: Rect2) -> void:
	var L := 18.0
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var p := r.position + r.size * corner
		var d := Vector2(1.0 - corner.x * 2.0, 1.0 - corner.y * 2.0)
		p += d
		var pts := PackedVector2Array([p + Vector2(d.x * L, 0), p, p + Vector2(0, d.y * L)])
		RenderingServer.canvas_item_add_polyline(ci, pts, PackedColorArray([GOLD]), 2.0, true)
		var k := p + d * 4.0
		var knot := PackedVector2Array([k + Vector2(d.x * 7, 0), k, k + Vector2(0, d.y * 7), k + d * 7.0, k + Vector2(d.x * 7, 0)])
		RenderingServer.canvas_item_add_polyline(ci, knot, PackedColorArray([Color(GOLD, 0.8)]), 1.0, true)


## 위 → 아래로 색이 바뀌는 네모
static func fade_v(ci: RID, r: Rect2, a: Color, b: Color) -> void:
	RenderingServer.canvas_item_add_polygon(ci, _quad(r), PackedColorArray([a, a, b, b]))


## 왼쪽 → 오른쪽으로 색이 바뀌는 네모
static func fade_h(ci: RID, r: Rect2, a: Color, b: Color) -> void:
	RenderingServer.canvas_item_add_polygon(ci, _quad(r), PackedColorArray([a, b, b, a]))


static func _quad(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func frame(ci: RID, r: Rect2, color: Color) -> void:
	var pts := _quad(r)
	pts.append(r.position)
	RenderingServer.canvas_item_add_polyline(ci, pts, PackedColorArray([color]), 1.0)


static func line(ci: RID, a: Vector2, b: Vector2, color: Color, width := 1.0) -> void:
	RenderingServer.canvas_item_add_line(ci, a, b, color, width)
