class_name IsoDraw
extends RefCounted
## 이 파일이 하는 일: 비스듬히 내려다보는(아이소메트릭) 그림을 그릴 때 쓰는 도형 도우미입니다. (입체 성 화면 시험판 2026-12-16)
##
## 칸 하나는 화면에서 가로 W × 세로 H 의 마름모입니다. 칸 안 위치는 (u, v) 두 비율(0~1)로 적습니다.
##   u 가 커지면 화면 오른쪽 아래로, v 가 커지면 왼쪽 아래로 갑니다. (지도 x → u, 지도 y → v)
##   z 는 땅에서 위로 올라간 높이(픽셀)입니다.
## 빛은 왼쪽 위에서 비춘다고 보고, 윗면은 밝게, 왼쪽 아래 면은 조금 어둡게, 오른쪽 아래 면은 더 어둡게 칠합니다.
## 그리기만 하고 데이터는 바꾸지 않습니다.

## 마름모 칸의 가로·세로 (픽셀). 2:1 이 보통의 아이소메트릭 비율
const W := 128.0
const H := 64.0
## 그림 칸(아틀라스 한 칸)의 세로. 마름모 위로 건물이 솟을 자리
const CELL_H := 192.0
## 그림 칸 안에서 마름모 가운데 자리 (아래쪽에 마름모, 위쪽은 건물 높이)
const GROUND_CENTER := Vector2(64.0, 160.0)

## 면 밝기: 윗면·왼쪽 아래 면·오른쪽 아래 면 (빛이 왼쪽 위)
const SHADE_TOP := 1.0
const SHADE_LEFT := 0.80
const SHADE_RIGHT := 0.60
## 그림자 색 (건물 오른쪽 아래 땅에 드리움)
const SHADOW := Color(0, 0, 0, 0.28)


## 칸 안 (u, v, 높이 z) → 그림 좌표. o = 이 그림 칸의 마름모 가운데
static func p(o: Vector2, u: float, v: float, z: float = 0.0) -> Vector2:
	return o + Vector2((u - v) * W * 0.5, (u + v - 1.0) * H * 0.5 - z)


## 색을 밝기 배율 f 로 (1 = 그대로)
static func shade(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, c.a)


## 점 여러 개로 다각형 칠하기
static func poly(ci: CanvasItem, pts: Array, color: Color) -> void:
	var arr := PackedVector2Array(pts)
	# 아주 납작하거나 꼬인 면(뒤에 가려진 지붕면 등)은 나눌 수 없으니 건너뜀 (그림은 한 번만 그리므로 검사 비용은 작음)
	if Geometry2D.triangulate_polygon(arr).is_empty():
		return
	ci.draw_colored_polygon(arr, color)


## 땅 마름모 한 칸 (u0~u1, v0~v1 네모 땅). grow 는 이웃 칸과 틈이 안 보이게 조금 키우는 픽셀
static func ground(ci: CanvasItem, o: Vector2, color: Color, grow: float = 1.5) -> void:
	var top := p(o, 0, 0) + Vector2(0, -grow)
	var right := p(o, 1, 0) + Vector2(grow * 2.0, 0)
	var bottom := p(o, 1, 1) + Vector2(0, grow)
	var left := p(o, 0, 1) + Vector2(-grow * 2.0, 0)
	poly(ci, [top, right, bottom, left], color)


## 땅 위 네모 판 (높이 z)
static func flat(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float, z: float, color: Color) -> void:
	poly(ci, [p(o, u0, v0, z), p(o, u1, v0, z), p(o, u1, v1, z), p(o, u0, v1, z)], color)


## 직육면체 (바닥 높이 z0 ~ 윗면 z1). 보이는 세 면만 그림
static func box(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float,
		z0: float, z1: float, color: Color, top_color: Variant = null) -> void:
	# 왼쪽 아래 면 (v = v1)
	poly(ci, [p(o, u0, v1, z0), p(o, u1, v1, z0), p(o, u1, v1, z1), p(o, u0, v1, z1)], shade(color, SHADE_LEFT))
	# 오른쪽 아래 면 (u = u1)
	poly(ci, [p(o, u1, v0, z0), p(o, u1, v1, z0), p(o, u1, v1, z1), p(o, u1, v0, z1)], shade(color, SHADE_RIGHT))
	# 윗면
	flat(ci, o, u0, v0, u1, v1, z1, color if top_color == null else top_color)


## 건물 그림자: 바닥 네모를 오른쪽 아래로 밀어 땅에 깔음
static func shadow(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float, length: float) -> void:
	var d := length
	poly(ci, [p(o, u0, v0), p(o, u1 + d, v0), p(o, u1 + d, v1 + d * 0.4), p(o, u0, v1 + d * 0.4)], SHADOW)


## 우진각 지붕 (네 면이 모두 기운 기와지붕). 바닥 네모에서 처마를 over 만큼 내밀고, 용마루 높이 h.
## along_u = true 면 용마루가 u 방향(오른쪽 아래)으로 뻗음
static func hip_roof(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float,
		zb: float, h: float, color: Color, along_u: bool, over: float = 0.06) -> void:
	u0 -= over; v0 -= over; u1 += over; v1 += over
	var r1: Vector2
	var r2: Vector2
	if along_u:
		var inset := (v1 - v0) * 0.45
		var vm := (v0 + v1) * 0.5
		r1 = p(o, u0 + inset, vm, zb + h)
		r2 = p(o, u1 - inset, vm, zb + h)
	else:
		var inset := (u1 - u0) * 0.45
		var um := (u0 + u1) * 0.5
		r1 = p(o, um, v0 + inset, zb + h)
		r2 = p(o, um, v1 - inset, zb + h)
	var a := p(o, u0, v0, zb)
	var b := p(o, u1, v0, zb)
	var c := p(o, u1, v1, zb)
	var d := p(o, u0, v1, zb)
	var lit := shade(color, 1.05)
	var dark := shade(color, 0.70)
	if along_u:
		poly(ci, [a, b, r2, r1], dark)          # 뒤 (가려짐)
		poly(ci, [a, d, r1], dark)              # 왼쪽 끝 (가려짐)
		poly(ci, [d, c, r2, r1], lit)           # 앞 (밝음)
		poly(ci, [b, c, r2], dark)              # 오른쪽 끝 (어두움)
		_tile_lines(ci, d, c, r1, r2, color)
	else:
		poly(ci, [a, d, r2, r1], dark)          # 왼쪽 (가려짐)
		poly(ci, [a, b, r1], dark)              # 뒤 끝 (가려짐)
		poly(ci, [b, c, r2, r1], shade(color, 0.80))  # 오른쪽 (조금 어두움)
		poly(ci, [d, c, r2], lit)               # 앞 끝 (밝음)
		_tile_lines(ci, b, c, r1, r2, color)
	# 용마루와 처마 끝선
	ci.draw_line(r1, r2, shade(color, 0.45), 2.0, true)
	ci.draw_polyline(PackedVector2Array([d, c, b]), shade(color, 0.50), 1.2, true)
	# 처마 끝이 살짝 들린 모양 (한나라 지붕보다는 조금 과장)
	ci.draw_line(d, d + Vector2(-3, -3), shade(color, 0.5), 1.5, true)
	ci.draw_line(b, b + Vector2(3, -3), shade(color, 0.5), 1.5, true)


## 맞배·초가 지붕 (두 면만 기운 지붕). 초가처럼 둥글게 보이려면 색만 바꿔 씀
static func gable_roof(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float,
		zb: float, h: float, color: Color, along_u: bool, over: float = 0.05) -> void:
	u0 -= over; v0 -= over; u1 += over; v1 += over
	if along_u:
		var vm := (v0 + v1) * 0.5
		var r1 := p(o, u0, vm, zb + h)
		var r2 := p(o, u1, vm, zb + h)
		# 앞면 (v1 쪽) + 오른쪽 박공(삼각형 벽)
		poly(ci, [p(o, u0, v1, zb), p(o, u1, v1, zb), r2, r1], shade(color, 1.0))
		poly(ci, [p(o, u1, v0, zb), p(o, u1, v1, zb), r2], shade(color, 0.62))
		_tile_lines(ci, p(o, u0, v1, zb), p(o, u1, v1, zb), r1, r2, color)
		ci.draw_line(r1, r2, shade(color, 0.5), 1.6, true)
	else:
		var um := (u0 + u1) * 0.5
		var r1 := p(o, um, v0, zb + h)
		var r2 := p(o, um, v1, zb + h)
		poly(ci, [p(o, u1, v0, zb), p(o, u1, v1, zb), r2, r1], shade(color, 0.78))
		poly(ci, [p(o, u0, v1, zb), p(o, u1, v1, zb), r2], shade(color, 1.0))
		_tile_lines(ci, p(o, u1, v0, zb), p(o, u1, v1, zb), r1, r2, color)
		ci.draw_line(r1, r2, shade(color, 0.5), 1.6, true)


## 지붕 면에 기와 골(처마에서 용마루로 가는 줄) 몇 가닥
static func _tile_lines(ci: CanvasItem, e0: Vector2, e1: Vector2, r1: Vector2, r2: Vector2, color: Color) -> void:
	var n := clampi(int(e0.distance_to(e1) / 5.0), 3, 14)
	var line := shade(color, 0.78)
	line.a = 0.55
	for i in range(1, n):
		var t := float(i) / n
		ci.draw_line(e0.lerp(e1, t), r1.lerp(r2, t), line, 1.0, true)


## 둥근 기둥 (곡식 창고 등). 가운데 (u, v), 반지름 rad(가로 픽셀), 높이 z0~z1
static func cylinder(ci: CanvasItem, o: Vector2, u: float, v: float, rad: float, z0: float, z1: float, color: Color) -> void:
	var c0 := p(o, u, v, z0)
	var c1 := p(o, u, v, z1)
	var ry := rad * 0.5
	# 몸통: 왼쪽 반은 밝게, 오른쪽 반은 어둡게
	poly(ci, [c0 + Vector2(-rad, 0), c0, c1, c1 + Vector2(-rad, 0)], shade(color, SHADE_LEFT))
	poly(ci, [c0, c0 + Vector2(rad, 0), c1 + Vector2(rad, 0), c1], shade(color, SHADE_RIGHT))
	ellipse(ci, c0, rad, ry, shade(color, 0.7), true)
	ellipse(ci, c1, rad, ry, color)


## 원뿔 지붕
static func cone(ci: CanvasItem, base: Vector2, rad: float, h: float, color: Color) -> void:
	var tip := base + Vector2(0, -h)
	ellipse(ci, base, rad, rad * 0.5, shade(color, 0.55))
	poly(ci, [base + Vector2(-rad, 0), base + Vector2(0, rad * 0.5), tip], shade(color, 1.0))
	poly(ci, [base + Vector2(0, rad * 0.5), base + Vector2(rad, 0), tip], shade(color, 0.68))


## 타원. lower_half = true 면 아래 반쪽만 (원기둥 밑)
static func ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color, lower_half: bool = false) -> void:
	var pts: Array = []
	var n := 20
	for i in n + 1:
		var a := (PI * float(i) / n) if lower_half else (TAU * float(i) / n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	poly(ci, pts, color)


## 둥근 나무 한 그루 (잎 덩어리 두세 겹 + 줄기 + 그림자)
static func tree(ci: CanvasItem, base: Vector2, size: float, leaf: Color) -> void:
	ellipse(ci, base + Vector2(size * 0.5, size * 0.12), size * 0.75, size * 0.3, SHADOW)
	ci.draw_line(base, base + Vector2(0, -size * 0.8), Color(0.32, 0.22, 0.12), maxf(2.0, size * 0.14), true)
	ellipse(ci, base + Vector2(0, -size * 1.05), size * 0.72, size * 0.62, shade(leaf, 0.72))
	ellipse(ci, base + Vector2(-size * 0.12, -size * 1.22), size * 0.55, size * 0.48, leaf)
	ellipse(ci, base + Vector2(-size * 0.25, -size * 1.36), size * 0.26, size * 0.22, shade(leaf, 1.25))


## 뾰족한 침엽수 한 그루
static func pine(ci: CanvasItem, base: Vector2, size: float, leaf: Color) -> void:
	ellipse(ci, base + Vector2(size * 0.4, size * 0.1), size * 0.55, size * 0.22, SHADOW)
	ci.draw_line(base, base + Vector2(0, -size * 0.4), Color(0.30, 0.20, 0.10), maxf(2.0, size * 0.12), true)
	for k in 3:
		var y := -size * (0.35 + k * 0.42)
		var w := size * (0.62 - k * 0.15)
		poly(ci, [base + Vector2(-w, y), base + Vector2(0, y + size * 0.12), base + Vector2(0, y - size * 0.7)], leaf)
		poly(ci, [base + Vector2(0, y + size * 0.12), base + Vector2(w, y), base + Vector2(0, y - size * 0.7)], shade(leaf, 0.7))
