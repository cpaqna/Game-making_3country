class_name IsoTroop
extends Node2D
## 이 파일이 하는 일: 입체 화면에서 전투 중인 십(10명) 하나를 병사 무리로 그립니다. (공성전 2026-12-18, 들판 2026-12-28)
##
## 노드 위치 = 부대 발밑(땅 위 점). Y 정렬 층의 자식이라 성벽·집·나무와 앞뒤가 맞게 가려집니다.
## 살아 있는 병사 한 명 = 사람 하나 (이 게임의 병사는 모두 실제 사람). 바라보는 방향으로 대열을 짜고, 쓰러지면 줄어듭니다.
##   빨강 = 공격(0쪽), 파랑 = 수비(1쪽). 후퇴 중이면 옅게, 패주 중이면 회색.
##   창병 = 긴 창, 궁병 = 활, 기병 = 말. 움직이면 걷고, 맞붙으면 창을 내지르고, 쏠 때는 시위를 당김
## 성벽 위·언덕 위 부대는 그 높이(lift)만큼 올려 그립니다. 깃발과 사기 막대는 IsoTroopLayer 가 백인단마다 그립니다.
## 사람 그림은 미리 그려 둔 묶음(IsoFieldArt)을 붙이고, 모습이 바뀔 때만 다시 그립니다. 전투 데이터는 바꾸지 않습니다.

## 대열 크기 (칸 단위): 횡진의 옆 반폭·앞뒤 반폭, 방진의 반폭, 한 줄 사람 수
const HALF_ACROSS := 0.19
const HALF_DEPTH := 0.09
const HALF_SQUARE := 0.15
const PER_ROW := 5
const PER_ROW_SQUARE := 4
## 기병은 말 길이만큼 앞뒤로 더 벌려 섬
const CAVALRY_DEPTH := 1.8
## 봉시진 앞줄이 좁아지는 정도, 줄이 조금 흐트러지는 정도(그림 픽셀)
const WEDGE_NARROW := 0.7
const JITTER := 1.4
## 발밑 편 색의 진하기
const FOOTPRINT_ALPHA := 0.38
## 바라보는 방향을 이만큼으로 나눠 봄 (조금 돌 때마다 다시 그리지 않게)
const FACING_STEPS := 16.0
## 쏜 뒤 시위를 당긴 모습으로 있는 걸음 수 (걸음 = IsoTroopLayer.STEPS_PER_SECOND)
const SHOOT_STEPS := 3

var unit: BattleUnit
## 성벽·언덕 위면 들어 올리는 높이 (그림 픽셀)
var lift := 0.0
## 전장을 180도 돌려 보여 주는지 (IsoFieldTerrain.turned)
var turned := false
## 마우스가 올라가 있으면 노란 테두리
var highlighted := false
## 지금 걷는 중인지, 움직임 번호 (IsoTroopLayer 가 전투가 흐를 때만 늘림)
var moving := false
var beat := 0
var _shoot_until := -1
var _key := 0


## 지도 방향(칸 단위 du, dv) → 그림 좌표 차이
static func iso_vec(du: float, dv: float) -> Vector2:
	return Vector2((du - dv) * IsoDraw.W * 0.5, (du + dv) * IsoDraw.H * 0.5)


## 모습이 바뀌었으면 다시 그림 (매 프레임 IsoTroopLayer 가 부름)
func refresh() -> void:
	if unit.shot_target != null:
		_shoot_until = beat + SHOOT_STEPS
	var animated := beat if moving or unit.state == BattleUnit.State.ENGAGED or beat <= _shoot_until else -1
	var key := hash([unit.alive_count, unit.state, unit.formation, _facing_step(), animated, highlighted, int(lift)])
	if key != _key:
		_key = key
		queue_redraw()


func _facing_step() -> int:
	return roundi((unit.facing.angle() + (PI if turned else 0.0)) / TAU * FACING_STEPS)


func _draw() -> void:
	if unit == null or not unit.is_on_field() or IsoAtlas.texture == null:
		return
	var u := unit
	var tint := Color.WHITE
	match u.state:
		BattleUnit.State.RETREAT:
			tint = Color(1.0, 1.0, 1.0, 0.75)
		BattleUnit.State.ROUT:
			tint = Color(0.62, 0.62, 0.62)
	var f := Vector2.from_angle(_facing_step() / FACING_STEPS * TAU)
	var up := Vector2(0, -lift)
	_footprint(up, f)
	var arm := IsoFieldArt.Arm.CAVALRY if u.cavalry else (IsoFieldArt.Arm.ARCHER if u.archer else IsoFieldArt.Arm.SPEAR)
	var flip := iso_vec(f.x, f.y).x < 0.0
	var size := IsoFieldArt.SLOT / IsoFieldArt.SCALE
	var foot := IsoFieldArt.FOOT / IsoFieldArt.SCALE
	if flip:
		foot.x = size.x - foot.x
	# 뒤(화면 위)에 선 사람부터 그려야 앞사람이 뒷사람을 가림
	var spots := _spots(u, f)
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y < b.y)
	for s in spots:
		var rect := Rect2(up + Vector2(s.x, s.y) - foot, Vector2(-size.x if flip else size.x, size.y))
		draw_texture_rect_region(IsoAtlas.texture, rect, IsoFieldArt.troop_region(u.side, arm, _pose(int(s.z))), tint)


## 사람마다 발 위치 (x, y = 노드 기준 그림 좌표, z = 몇 번째 사람)
func _spots(u: BattleUnit, f: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := u.alive_count
	var square := u.formation == BattleFormation.Kind.SQUARE
	var per_row := PER_ROW_SQUARE if square else PER_ROW
	var half_w := HALF_SQUARE if square else HALF_ACROSS
	var half_d := HALF_SQUARE if square else HALF_DEPTH * (CAVALRY_DEPTH if u.cavalry else 1.0)
	var rows := ceili(float(n) / per_row)
	var across := f.orthogonal()
	for k in n:
		var row := k / per_row
		var in_row := mini(per_row, n - row * per_row)
		var cx := ((k % per_row) + 0.5 - in_row * 0.5) / per_row * 2.0
		var cy := 1.0 - (row + 0.5) / rows * 2.0  # 1 = 앞줄
		if u.formation == BattleFormation.Kind.WEDGE:
			cx *= 1.0 - (cy + 1.0) * 0.5 * WEDGE_NARROW
		var m := across * half_w * cx + f * half_d * cy
		var p := iso_vec(m.x, m.y) + Vector2(IsoSprites.tile_hash(k, 3) - 0.5, IsoSprites.tile_hash(k, 8) - 0.5) * JITTER
		out.append(Vector3(p.x, p.y, k))
	return out


## k 번째 사람의 자세 (사람마다 박자를 어긋나게)
func _pose(k: int) -> int:
	if beat <= _shoot_until:
		return IsoFieldArt.Pose.STRIKE
	if unit.state == BattleUnit.State.ENGAGED:
		return IsoFieldArt.Pose.STRIKE if posmod(beat + k * 3, 4) < 2 else IsoFieldArt.Pose.STAND
	if moving:
		return IsoFieldArt.Pose.STEP_A if posmod(beat + k, 2) == 0 else IsoFieldArt.Pose.STEP_B
	return IsoFieldArt.Pose.STAND


## 발밑에 깔린 편 색 (멀리서도 어느 편인지 보이게), 고른 부대는 노란 테두리
func _footprint(up: Vector2, f: Vector2) -> void:
	var across := f.orthogonal()
	var pts := PackedVector2Array()
	for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var m := across * (HALF_ACROSS + 0.03) * c.x + f * (HALF_SQUARE + 0.03) * c.y
		pts.append(up + iso_vec(m.x, m.y))
	var fill: Color = IsoFieldArt.SIDE_COLORS[unit.side] if unit.state != BattleUnit.State.ROUT else Color(0.4, 0.4, 0.4)
	draw_colored_polygon(pts, Color(fill, FOOTPRINT_ALPHA))
	if highlighted:
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.YELLOW, 2.0, true)
