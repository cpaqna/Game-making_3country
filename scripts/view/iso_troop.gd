class_name IsoTroop
extends Node2D
## 이 파일이 하는 일: 입체 성 화면에서 전투 중인 백인단 하나를 작은 병사 무리로 그립니다. (입체 화면 공성전 2026-12-18)
##
## 노드 위치 = 부대 발밑(땅 위 점). 물건 층(Y 정렬)의 자식이라 성벽·집과 앞뒤가 맞게 가려집니다.
## 병사 10명 = 사람 하나 (최대 20), 바라보는 방향으로 대열을 짭니다. 남은 병사가 줄면 사람도 줄어듭니다.
##   빨강 = 공격(0쪽), 파랑 = 수비(1쪽). 후퇴 중이면 옅게, 패주 중이면 회색.
##   기병 = 말 탄 사람, 궁병 = 활, 창병 = 긴 창. 지휘관이 살아 있으면 뒤쪽에 깃발. 머리 위 막대 = 사기
## 성벽·성문 위에 선 부대는 성벽 높이(lift)만큼 올려 그립니다.
## 그리기만 하고 전투 데이터는 바꾸지 않습니다.

const SIDE_COLORS := [Color(0.80, 0.22, 0.18), Color(0.20, 0.38, 0.80)]
const SKIN := Color(0.86, 0.70, 0.52)
const SPEAR := Color(0.35, 0.26, 0.16)
const HORSE := Color(0.42, 0.30, 0.20)
## 사람 하나가 나타내는 병사 수, 최대 사람 수
const SOLDIERS_PER_FIGURE := 10
const MAX_FIGURES := 20
## 대열 크기 (칸 단위, BattlePainter 와 같음): 옆으로 반폭, 앞뒤 반폭
const HALF_ACROSS := 0.6
const HALF_DEPTH := 0.3

var unit: BattleUnit
## 성벽 위면 들어 올리는 높이 (그림 픽셀)
var lift := 0.0
## 마우스가 올라가 있으면 노란 테두리
var highlighted := false


## 지도 방향(칸 단위 du, dv) → 그림 좌표 차이
static func iso_vec(du: float, dv: float) -> Vector2:
	return Vector2((du - dv) * IsoDraw.W * 0.5, (du + dv) * IsoDraw.H * 0.5)


func _draw() -> void:
	if unit == null or not unit.is_on_field():
		return
	var u := unit
	var color: Color = SIDE_COLORS[u.side]
	match u.state:
		BattleUnit.State.RETREAT:
			color = color.lerp(Color.WHITE, 0.35)
		BattleUnit.State.ROUT:
			color = color.lerp(Color(0.5, 0.5, 0.5), 0.7)
	var up := Vector2(0, -lift)
	var ratio := sqrt(float(u.alive_count) / maxi(u.start_count, 1))
	var f := u.facing.normalized() if u.facing.length() > 0.01 else Vector2.RIGHT
	var across := f.orthogonal()
	var half_w := HALF_ACROSS * maxf(ratio, 0.35)
	var half_d := HALF_DEPTH * maxf(ratio, 0.5)
	if u.formation == BattleFormation.Kind.SQUARE:
		half_w = 0.42 * maxf(ratio, 0.35)
		half_d = half_w
	# 그림자 (대열 바닥)
	var shadow := PackedVector2Array()
	for c in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var m: Vector2 = across * half_w * c.x + f * half_d * c.y
		shadow.append(up + iso_vec(m.x, m.y))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.25))
	if highlighted:
		draw_polyline(shadow + PackedVector2Array([shadow[0]]), Color.YELLOW, 2.0, true)
	# 사람들: 뒤(화면 위)부터 그려야 앞사람이 뒷사람을 가림
	var figures := _figure_spots(u, f, across, half_w, half_d)
	figures.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var screen_f := iso_vec(f.x, f.y).normalized()
	for p in figures:
		_figure(up + p, color, screen_f)
	if u.commander >= 0:
		var back := iso_vec(-f.x * half_d, -f.y * half_d)
		_banner(up + back, color)
	_morale_bar(up + Vector2(0, -34), u.morale)


## 사람 하나하나의 발 위치 (노드 기준 그림 좌표)
func _figure_spots(u: BattleUnit, f: Vector2, across: Vector2, half_w: float, half_d: float) -> Array[Vector2]:
	var n := clampi(ceili(float(u.alive_count) / SOLDIERS_PER_FIGURE), 0, MAX_FIGURES)
	var spots: Array[Vector2] = []
	if n == 0:
		return spots
	var cols := mini(n, 5)
	var rows := ceili(float(n) / cols)
	for k in n:
		var cx := (k % cols + 0.5) / cols * 2.0 - 1.0
		var cy := (floori(float(k) / cols) + 0.5) / rows * 2.0 - 1.0
		if u.formation == BattleFormation.Kind.WEDGE:
			cx *= 1.0 - (1.0 - cy) * 0.35  # 앞줄일수록 좁게 (쐐기)
		var m: Vector2 = across * half_w * cx - f * half_d * cy
		spots.append(iso_vec(m.x, m.y))
	return spots


## 사람 하나 (foot = 발). 기병은 말을 탐, 궁병은 활, 창병은 창
func _figure(foot: Vector2, color: Color, screen_f: Vector2) -> void:
	var body := foot
	if unit.cavalry:
		# 말: 바라보는 쪽으로 긴 몸통 + 다리
		var a := foot - screen_f * 5.0 + Vector2(0, -5)
		var b := foot + screen_f * 5.0 + Vector2(0, -5)
		draw_line(a, b, HORSE, 5.0, true)
		draw_line(a, a + Vector2(0, 5), HORSE, 1.5)
		draw_line(b, b + Vector2(0, 5), HORSE, 1.5)
		draw_circle(b + screen_f * 2.0 + Vector2(0, -2), 2.0, HORSE)
		body = foot + Vector2(0, -6)
	draw_line(body, body + Vector2(0, -8), color.darkened(0.2), 4.0, true)
	draw_circle(body + Vector2(0, -10), 2.2, SKIN)
	if unit.archer:
		var c := body + Vector2(0, -6) + screen_f * 3.0
		draw_arc(c, 4.0, screen_f.angle() - 1.2, screen_f.angle() + 1.2, 6, SPEAR, 1.2)
	elif not unit.cavalry:
		draw_line(body + Vector2(2, 1), body + Vector2(2, -14) + screen_f * 3.0, SPEAR, 1.2, true)


## 지휘관 깃발
func _banner(foot: Vector2, color: Color) -> void:
	var top := foot + Vector2(0, -26)
	draw_line(foot, top, SPEAR, 1.5, true)
	var flag := PackedVector2Array([top, top + Vector2(10, 2), top + Vector2(9, 7), top + Vector2(0, 7)])
	draw_colored_polygon(flag, color.lightened(0.15))
	draw_polyline(flag + PackedVector2Array([top]), Color(1, 1, 1, 0.6), 1.0)


## 사기 막대 (초록 → 빨강)
func _morale_bar(center: Vector2, morale: float) -> void:
	var w := 26.0
	var pos := center - Vector2(w * 0.5, 0)
	draw_rect(Rect2(pos, Vector2(w, 3.5)), Color(0, 0, 0, 0.6))
	var m := clampf(morale / 100.0, 0.0, 1.0)
	draw_rect(Rect2(pos, Vector2(w * m, 3.5)), Color.RED.lerp(Color.GREEN, m))
