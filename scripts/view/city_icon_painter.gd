class_name CityIconPainter
extends RefCounted
## 이 파일이 하는 일: 전국 지도를 멀리서 볼 때 도시 하나를 "작은 성곽" 모양으로 그립니다. (그래픽 개선 2026-12-15)
##
## 세력 색 네모 성벽 + 네 귀퉁이 망루 + 가운데 지붕 하나 + 그림자.
## 크기는 WorldView.city_radius() 를 그대로 써서 클릭 판정과 맞습니다.
## 내 세력 도시는 금빛 테두리. 그리기만 하고 데이터는 바꾸지 않습니다.

const SHADOW := Color(0, 0, 0, 0.35)
const OUTLINE := Color(0.08, 0.07, 0.06, 0.85)
const PLAYER_OUTLINE := Color(1.0, 0.82, 0.2)
const ROOF := Color(0.16, 0.16, 0.18)


## p = 도시 화면 위치, r = 반지름(픽셀), color = 세력 색, mine = 내 세력 도시인지
static func draw(ci: CanvasItem, p: Vector2, r: float, color: Color, mine: bool) -> void:
	var half := r * 0.85
	var body := Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0)
	ci.draw_rect(Rect2(body.position + Vector2(2, 3), body.size), SHADOW)
	# 성벽 (안쪽은 조금 밝은 마당)
	ci.draw_rect(body, color.darkened(0.15))
	var yard := body.grow(-maxf(r * 0.22, 2.0))
	ci.draw_rect(yard, color.lightened(0.25))
	# 망루 네 개
	var tw := maxf(r * 0.42, 3.0)
	for corner in [body.position, Vector2(body.end.x, body.position.y), Vector2(body.position.x, body.end.y), body.end]:
		var tower := Rect2(corner - Vector2(tw, tw) / 2.0, Vector2(tw, tw))
		ci.draw_rect(tower, color.darkened(0.3))
		ci.draw_rect(tower, OUTLINE, false, 1.0)
	# 가운데 관청 지붕
	var rw := yard.size.x * 0.42
	ci.draw_colored_polygon(PackedVector2Array([
		p + Vector2(-rw, rw * 0.35), p + Vector2(rw, rw * 0.35),
		p + Vector2(rw * 0.6, -rw * 0.45), p + Vector2(-rw * 0.6, -rw * 0.45)]), ROOF)
	# 테두리 (내 도시는 금빛 두 줄)
	if mine:
		ci.draw_rect(body.grow(2.0), PLAYER_OUTLINE, false, 3.0)
	else:
		ci.draw_rect(body, OUTLINE, false, 1.5)
