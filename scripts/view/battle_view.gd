class_name BattleView
extends Control
## 전장을 위에서 내려다본 모습으로 그립니다. (설계서 4-B-1 화면에는 백인단 블록)
##
## 백인단 하나 = 바라보는 방향으로 돌린 네모 블록. 남은 인원이 줄수록 블록이 작아집니다.
##   빨강 = 공격측, 파랑 = 방어측. 후퇴 중이면 옅게, 패주 중이면 회색.
##   블록 위 막대 = 사기 (초록 → 빨강), 안쪽 점 = 지휘관 생존 표시
## 공성전이면 수비측 도시 지도를 바닥에 그리고, 성문 앞 해자 매립 진행도와 성문 내구도를 막대로 보여 줍니다.
## 화면은 Battle 데이터를 읽기만 합니다.

signal unit_hovered(unit: BattleUnit)

const SIDE_COLORS := [Color(0.85, 0.30, 0.25), Color(0.25, 0.45, 0.85)]
const GROUND := Color(0.50, 0.58, 0.36)
const GRID_LINE := Color(0, 0, 0, 0.08)

var battle: Battle
var _hovered: BattleUnit = null
## 화면에 보여 줄 전장 영역 (칸 단위). 야전은 전체, 공성전은 성 주변
var view_rect := Rect2()


func show_battle(b: Battle) -> void:
	battle = b
	_hovered = null
	view_rect = Rect2(0, 0, b.width, b.height)
	if b is SiegeBattle:
		var m: CityMap = (b as SiegeBattle).siege.map
		var r := m.wall_radius + 13
		view_rect = Rect2(m.center.x - r, m.center.y - r, r * 2, r * 2).intersection(view_rect)
	queue_redraw()


## 전장 1칸의 화면 크기와 왼쪽 위 위치 (보여 줄 영역이 화면에 꽉 차게, 가로세로 비율 유지)
## 돌려주는 origin 은 "전장 (0,0) 칸의 화면 위치"
func _layout() -> Array:
	var tile := minf(size.x / view_rect.size.x, size.y / view_rect.size.y)
	var origin := (size - view_rect.size * tile) / 2.0 - view_rect.position * tile
	return [tile, origin]


func _draw() -> void:
	if battle == null:
		return
	var l := _layout()
	var tile: float = l[0]
	var origin: Vector2 = l[1]
	if battle is SiegeBattle:
		_draw_siege_ground(battle as SiegeBattle, tile, origin)
		for u in battle.units:
			if u.is_on_field():
				_draw_unit(u, tile, origin)
		_draw_messengers(tile, origin)
		return
	draw_rect(Rect2(origin, Vector2(battle.width, battle.height) * tile), GROUND)
	for x in range(0, battle.width + 1, 5):
		draw_line(origin + Vector2(x * tile, 0), origin + Vector2(x * tile, battle.height * tile), GRID_LINE)
	for y in range(0, battle.height + 1, 5):
		draw_line(origin + Vector2(0, y * tile), origin + Vector2(battle.width * tile, y * tile), GRID_LINE)
	for u in battle.units:
		if u.is_on_field():
			_draw_unit(u, tile, origin)
	_draw_messengers(tile, origin)


## 전령: 흰 점 (테두리는 편 색)
func _draw_messengers(tile: float, origin: Vector2) -> void:
	for m in battle.messengers:
		var p: Vector2 = origin + m.pos * tile
		draw_circle(p, maxf(tile * 0.18, 3.0), SIDE_COLORS[m.side])
		draw_circle(p, maxf(tile * 0.12, 2.0), Color.WHITE)


## 공성전 바닥: 도시 지도 칸 + 거둔 다리(해자) + 매립 진행도 + 성문 내구도
func _draw_siege_ground(b: SiegeBattle, tile: float, origin: Vector2) -> void:
	var sm := b.siege
	var m := sm.map
	var x0 := int(view_rect.position.x)
	var y0 := int(view_rect.position.y)
	for y in range(y0, y0 + int(view_rect.size.y)):
		for x in range(x0, x0 + int(view_rect.size.x)):
			var p := Vector2i(x, y)
			var color: Color = CityTilePainter.TERRAIN_COLORS[m.get_terrain(x, y)]
			var s := m.get_structure(x, y)
			if sm.is_moat(p):
				color = CityTilePainter.STRUCTURE_COLORS[CityMap.Structure.MOAT]
			elif s == CityMap.Structure.GATE and not sm.is_intact_gate(p):
				color = Color(0.25, 0.2, 0.15)  # 부서진 성문
			elif s != CityMap.Structure.NONE and CityTilePainter.STRUCTURE_COLORS.has(s):
				color = CityTilePainter.STRUCTURE_COLORS[s]
			if b.fire_tiles.has(m.index(x, y)):
				# 불탄 자리: 타는 동안은 불길, 다 탄 뒤엔 잿빛
				color = Color(0.95, 0.45, 0.1) if b.fire_left > 0 else Color(0.3, 0.28, 0.25)
			draw_rect(Rect2(origin + Vector2(x, y) * tile, Vector2(tile, tile)), color)
	# 목표 해자 매립 진행 막대, 성문 내구도 막대
	var fill: float = sm.moat_fill.get(m.index(b.moat_tile.x, b.moat_tile.y), 0.0) / GameConfig.MOAT_FILL_WORK
	_bar(origin + Vector2(b.moat_tile) * tile, tile, clampf(fill, 0.0, 1.0), Color(0.85, 0.75, 0.35))
	var hp: float = sm.gate_hp.get(m.index(b.gate_tile.x, b.gate_tile.y), 0.0) / GameConfig.GATE_HP
	_bar(origin + Vector2(b.gate_tile) * tile, tile, clampf(hp, 0.0, 1.0), Color(0.9, 0.3, 0.2))


func _bar(top_left: Vector2, tile: float, ratio: float, color: Color) -> void:
	var pos := top_left + Vector2(-tile, -tile * 0.4)
	draw_rect(Rect2(pos, Vector2(tile * 3.0, tile * 0.25)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(pos, Vector2(tile * 3.0 * ratio, tile * 0.25)), color)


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
