class_name BattleView
extends Control
## 전장을 위에서 내려다본 모습으로 그립니다. (설계서 4-B-1 화면에는 백인단 블록)
##
## 백인단 하나 = 바라보는 방향으로 돌린 네모 블록. 남은 인원이 줄수록 블록이 작아집니다.
##   빨강 = 공격측, 파랑 = 방어측. 후퇴 중이면 옅게, 패주 중이면 회색.
##   블록 위 막대 = 사기 (초록 → 빨강), 안쪽 점 = 지휘관 생존 표시
## 화면은 Battle 데이터를 읽기만 합니다.

signal unit_hovered(unit: BattleUnit)

const SIDE_COLORS := [Color(0.85, 0.30, 0.25), Color(0.25, 0.45, 0.85)]
const GROUND := Color(0.50, 0.58, 0.36)
const GRID_LINE := Color(0, 0, 0, 0.08)

var battle: Battle
var _hovered: BattleUnit = null


func show_battle(b: Battle) -> void:
	battle = b
	_hovered = null
	queue_redraw()


## 전장 1칸의 화면 크기와 왼쪽 위 위치 (화면에 꽉 차게, 가로세로 비율 유지)
func _layout() -> Array:
	var tile := minf(size.x / battle.width, size.y / battle.height)
	var origin := (size - Vector2(battle.width, battle.height) * tile) / 2.0
	return [tile, origin]


func _draw() -> void:
	if battle == null:
		return
	var l := _layout()
	var tile: float = l[0]
	var origin: Vector2 = l[1]
	draw_rect(Rect2(origin, Vector2(battle.width, battle.height) * tile), GROUND)
	for x in range(0, battle.width + 1, 5):
		draw_line(origin + Vector2(x * tile, 0), origin + Vector2(x * tile, battle.height * tile), GRID_LINE)
	for y in range(0, battle.height + 1, 5):
		draw_line(origin + Vector2(0, y * tile), origin + Vector2(battle.width * tile, y * tile), GRID_LINE)
	for u in battle.units:
		if u.is_on_field():
			_draw_unit(u, tile, origin)


func _draw_unit(u: BattleUnit, tile: float, origin: Vector2) -> void:
	var center := origin + u.pos * tile
	var ratio := sqrt(float(u.alive_count) / maxi(u.start_count, 1))
	var across := u.facing.orthogonal()
	var half_w := 0.6 * tile * ratio   # 옆으로 넓은 대열
	var half_d := 0.3 * tile * maxf(ratio, 0.4)
	var pts := PackedVector2Array([
		center + across * half_w + u.facing * half_d,
		center - across * half_w + u.facing * half_d,
		center - across * half_w - u.facing * half_d,
		center + across * half_w - u.facing * half_d,
	])
	var color: Color = SIDE_COLORS[u.side]
	match u.state:
		BattleUnit.State.RETREAT:
			color = color.lerp(Color.WHITE, 0.35)
		BattleUnit.State.ROUT:
			color = color.lerp(Color(0.5, 0.5, 0.5), 0.7)
	draw_colored_polygon(pts, color)
	# 앞쪽(바라보는 쪽) 테두리를 진하게 → 방향이 보이게
	draw_line(pts[0], pts[1], color.darkened(0.5), maxf(tile * 0.08, 1.5))
	if u == _hovered:
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.YELLOW, 2.0)
	if u.commander >= 0:
		draw_circle(center, maxf(tile * 0.08, 1.5), Color(1, 0.9, 0.3))
	# 사기 막대
	var bar_w := tile * 1.0
	var bar_pos := center + Vector2(-bar_w / 2.0, -tile * 0.75)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, maxf(tile * 0.08, 2.0))), Color(0, 0, 0, 0.5))
	var m := clampf(u.morale / 100.0, 0.0, 1.5)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * minf(m, 1.0), maxf(tile * 0.08, 2.0))), Color.RED.lerp(Color.GREEN, minf(m, 1.0)))


func _gui_input(event: InputEvent) -> void:
	if battle == null or not (event is InputEventMouseMotion):
		return
	var l := _layout()
	var p: Vector2 = (event.position - l[1]) / l[0]
	var best: BattleUnit = null
	var best_d := 1.0
	for u in battle.units:
		if u.is_on_field() and u.pos.distance_to(p) < best_d:
			best_d = u.pos.distance_to(p)
			best = u
	if best != _hovered:
		_hovered = best
		unit_hovered.emit(best)
		queue_redraw()
