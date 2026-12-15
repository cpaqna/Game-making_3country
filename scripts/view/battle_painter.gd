class_name BattlePainter
extends RefCounted
## 전투를 그리는 "붓" (Phase 4-③). 하나로 이어진 지도(WorldView)가 전투 자리에 겹쳐 그릴 때 씁니다.
##
## 백인단 하나 = 바라보는 방향으로 돌린 네모 블록. 남은 인원이 줄수록 블록이 작아집니다.
##   빨강 = 0쪽(공격·먼저 온 쪽), 파랑 = 1쪽(수비·상대). 후퇴 중이면 옅게, 패주 중이면 회색.
##   진형: 횡진 = 옆으로 넓은 네모, 방진 = 정사각형, 봉시진 = 앞이 뾰족한 쐐기
##   병종: 기병 = 앞쪽 흰 삼각형, 궁병 = 뒤쪽 흰 활 모양(쏘는 중이면 상대까지 옅은 화살 선), 창병 = 표시 없음
##   블록 위 막대 = 사기 (초록 → 빨강), 안쪽 점 = 지휘관 생존 표시. 흰 점 = 길 위의 전령
## 야전이면 그 자리의 상세 지형(FieldMap) 칸과 길을 먼저 깔고,
## 공성전이면 도시 칸 위에 해자 매립·부서진 성문·불탄 자리와 진행 막대를 덧그립니다.
## 그리기만 하고 전투 데이터는 바꾸지 않습니다.

const SIDE_COLORS := [Color(0.85, 0.30, 0.25), Color(0.25, 0.45, 0.85)]
const GROUND := Color(0.50, 0.58, 0.36)
const GRID_LINE := Color(0, 0, 0, 0.08)
## 야전 상세 지형 칸 색 (WorldTerrain.Kind 순서: 바다, 평지, 구릉, 산, 숲, 늪, 강·호수), 길 색
const FIELD_COLORS := [Color(0.25, 0.42, 0.62), Color(0.62, 0.70, 0.42), Color(0.66, 0.58, 0.38),
	Color(0.50, 0.42, 0.34), Color(0.22, 0.45, 0.24), Color(0.40, 0.56, 0.52), Color(0.30, 0.50, 0.70)]
const ROAD_COLOR := Color(0.78, 0.68, 0.48)


## 전투 하나를 그림. origin = 전장 (0,0) 칸의 화면 위치, tile = 전장 한 칸의 화면 크기
static func draw_battle(ci: CanvasItem, battle: Battle, origin: Vector2, tile: float, hovered: BattleUnit = null) -> void:
	if battle is SiegeBattle:
		draw_siege_overlay(ci, battle as SiegeBattle, tile, origin)
	elif battle.field_map != null:
		draw_field_map(ci, battle.field_map, origin, tile)
	else:
		ci.draw_rect(Rect2(origin, Vector2(battle.width, battle.height) * tile), Color(GROUND, 0.85))
		ci.draw_rect(Rect2(origin, Vector2(battle.width, battle.height) * tile), Color(1, 1, 1, 0.5), false, 1.0)
	draw_arrows(ci, battle, origin, tile)
	for u in battle.units:
		if u.is_on_field():
			draw_unit(ci, u, tile, origin, hovered)
	for m in battle.messengers:
		ci.draw_circle(origin + m.pos * tile, maxf(tile * 0.18, 3.0), SIDE_COLORS[m.side])
		ci.draw_circle(origin + m.pos * tile, maxf(tile * 0.12, 2.0), Color.WHITE)


## 야전 상세 지형 (FieldMap): 칸마다 지형 색, 길, 확대하면 칸 선
static func draw_field_map(ci: CanvasItem, fm: FieldMap, origin: Vector2, tile: float) -> void:
	var cell := Vector2(tile, tile)
	for y in fm.height:
		for x in fm.width:
			var i := y * fm.width + x
			var color: Color = ROAD_COLOR if fm.road[i] == 1 else FIELD_COLORS[fm.kinds[i]]
			ci.draw_rect(Rect2(origin + Vector2(x, y) * tile, cell + Vector2(0.5, 0.5)), Color(color, 0.92))
	if tile >= GameConfig.TERRAIN_GRID_PX:
		var size := Vector2(fm.width, fm.height) * tile
		for x in range(1, fm.width):
			ci.draw_line(origin + Vector2(x * tile, 0), origin + Vector2(x * tile, size.y), GRID_LINE)
		for y in range(1, fm.height):
			ci.draw_line(origin + Vector2(0, y * tile), origin + Vector2(size.x, y * tile), GRID_LINE)


## 병종 표시: 기병 = 앞쪽 흰 삼각형, 궁병 = 뒤쪽 흰 활 모양 줄 (창병은 표시 없음)
static func _draw_kind_mark(ci: CanvasItem, u: BattleUnit, center: Vector2, across: Vector2, half_w: float, half_d: float, tile: float) -> void:
	var white := Color(1, 1, 1, 0.85)
	var w := maxf(tile * 0.06, 1.2)
	if u.cavalry:
		var tip := center + u.facing * half_d * 0.9
		var base := center - u.facing * half_d * 0.3
		ci.draw_colored_polygon(PackedVector2Array([tip, base + across * half_w * 0.35, base - across * half_w * 0.35]), white)
	elif u.archer:
		var back := center - u.facing * half_d * 0.5
		ci.draw_line(back + across * half_w * 0.7, back - across * half_w * 0.7, white, w)
		ci.draw_line(back, back + u.facing * half_d * 0.9, white, w)


## 궁병의 화살: 쏘고 있는 상대까지 옅은 선
static func draw_arrows(ci: CanvasItem, battle: Battle, origin: Vector2, tile: float) -> void:
	for u in battle.units:
		if u.shot_target != null and u.is_on_field() and u.shot_target.is_on_field():
			var color := Color(SIDE_COLORS[u.side].lightened(0.6), 0.85)
			ci.draw_line(origin + u.pos * tile, origin + u.shot_target.pos * tile, color, maxf(tile * 0.06, 1.5))


## 공성전: 도시 칸(CityTilePainter 가 이미 그림) 위에 전투 중 바뀐 칸만 덧그림
## 메운 해자 = 흙색, 부서진 성문 = 검은 갈색, 불탄 자리 = 불길(타는 중)·잿빛(다 탐)
## + 목표 해자 매립 진행 막대, 성문 내구도 막대
static func draw_siege_overlay(ci: CanvasItem, b: SiegeBattle, tile: float, origin: Vector2) -> void:
	var sm := b.siege
	var m := sm.map
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			var s := m.get_structure(x, y)
			var color := Color.TRANSPARENT
			if s == CityMap.Structure.MOAT and not sm.is_moat(p):
				color = Color(0.55, 0.45, 0.3)  # 메운 해자
			elif s == CityMap.Structure.GATE and not sm.is_intact_gate(p):
				color = Color(0.25, 0.2, 0.15)  # 부서진 성문
			if b.fire_tiles.has(m.index(x, y)):
				color = Color(0.95, 0.45, 0.1) if b.fire_left > 0 else Color(0.3, 0.28, 0.25)
			if color.a > 0.0:
				ci.draw_rect(Rect2(origin + Vector2(x, y) * tile, Vector2(tile, tile)), color)
	# 목표 해자 매립 진행 막대, 성문 내구도 막대
	var fill: float = sm.moat_fill.get(m.index(b.moat_tile.x, b.moat_tile.y), 0.0) / GameConfig.MOAT_FILL_WORK
	_bar(ci, origin + Vector2(b.moat_tile) * tile, tile, clampf(fill, 0.0, 1.0), Color(0.85, 0.75, 0.35))
	var hp: float = sm.gate_hp.get(m.index(b.gate_tile.x, b.gate_tile.y), 0.0) / GameConfig.GATE_HP
	_bar(ci, origin + Vector2(b.gate_tile) * tile, tile, clampf(hp, 0.0, 1.0), Color(0.9, 0.3, 0.2))


static func _bar(ci: CanvasItem, top_left: Vector2, tile: float, ratio: float, color: Color) -> void:
	var pos := top_left + Vector2(-tile, -tile * 0.4)
	ci.draw_rect(Rect2(pos, Vector2(tile * 3.0, tile * 0.25)), Color(0, 0, 0, 0.6))
	ci.draw_rect(Rect2(pos, Vector2(tile * 3.0 * ratio, tile * 0.25)), color)


static func draw_unit(ci: CanvasItem, u: BattleUnit, tile: float, origin: Vector2, hovered: BattleUnit = null) -> void:
	var center := origin + u.pos * tile
	var ratio := sqrt(float(u.alive_count) / maxi(u.start_count, 1))
	var across := u.facing.orthogonal()
	var half_w := 0.6 * tile * ratio   # 옆으로 넓은 대열 (횡진)
	var half_d := 0.3 * tile * maxf(ratio, 0.4)
	if u.formation == BattleFormation.Kind.SQUARE:
		half_w = 0.42 * tile * ratio  # 방진: 네모
		half_d = half_w
	var pts := PackedVector2Array([
		center + across * half_w + u.facing * half_d,
		center - across * half_w + u.facing * half_d,
		center - across * half_w - u.facing * half_d,
		center + across * half_w - u.facing * half_d,
	])
	if u.formation == BattleFormation.Kind.WEDGE:
		# 봉시진: 앞이 뾰족한 쐐기 (pts[0]~[1] 이 앞쪽 변이 되도록 끝점 둘을 가운데로 모음)
		var tip := center + u.facing * half_d * 2.0
		pts = PackedVector2Array([tip + across * 0.01, tip - across * 0.01,
			center - across * half_w - u.facing * half_d, center + across * half_w - u.facing * half_d])
	var color: Color = SIDE_COLORS[u.side]
	match u.state:
		BattleUnit.State.RETREAT:
			color = color.lerp(Color.WHITE, 0.35)
		BattleUnit.State.ROUT:
			color = color.lerp(Color(0.5, 0.5, 0.5), 0.7)
	ci.draw_colored_polygon(pts, color)
	# 앞쪽(바라보는 쪽) 테두리를 진하게 → 방향이 보이게
	ci.draw_line(pts[0], pts[1], color.darkened(0.5), maxf(tile * 0.08, 1.5))
	if u == hovered:
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color.YELLOW, 2.0)
	_draw_kind_mark(ci, u, center, across, half_w, half_d, tile)
	if u.commander >= 0:
		ci.draw_circle(center, maxf(tile * 0.08, 1.5), Color(1, 0.9, 0.3))
	# 사기 막대
	var bar_w := tile * 1.0
	var bar_pos := center + Vector2(-bar_w / 2.0, -tile * 0.75)
	ci.draw_rect(Rect2(bar_pos, Vector2(bar_w, maxf(tile * 0.08, 2.0))), Color(0, 0, 0, 0.5))
	var m := clampf(u.morale / 100.0, 0.0, 1.5)
	ci.draw_rect(Rect2(bar_pos, Vector2(bar_w * minf(m, 1.0), maxf(tile * 0.08, 2.0))), Color.RED.lerp(Color.GREEN, minf(m, 1.0)))


