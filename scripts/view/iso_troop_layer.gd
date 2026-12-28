class_name IsoTroopLayer
extends Node2D
## 이 파일이 하는 일: 입체 화면에서 전투 하나의 부대들을 보여 주는 층의 공통 부분입니다. (2026-12-28 공성전·들판이 함께 씀)
##
##   - 전장의 십마다 병사 무리(IsoTroop)를 Y 정렬 층(troop_parent)에 놓고 매 프레임 옮김
##   - 이 노드 자체는 그 위에: 백인단 깃발과 사기 막대, 화살(포물선), 전령
## 공성전은 IsoBattleLayer, 들판은 IsoFieldLayer 가 이어받아 "어디에, 얼마나 높이 서는지"(_place)만 다르게 정합니다.
## 전투는 화면과 상관없이 GameLoop 가 진행하고, 이 노드는 그 상태를 읽어 그리기만 합니다.

const ARROW_HEIGHT := 40.0       # 화살 포물선 꼭대기 높이 (그림 픽셀)
const MESSENGER_RADIUS := 6.0
const PICK_RADIUS := 0.5         # 마우스로 부대를 고르는 거리 (칸)
const SIDE_LIGHT := [Color(1.0, 0.80, 0.70, 0.6), Color(0.80, 0.88, 1.0, 0.6)]
const POLE := Color(0.35, 0.26, 0.16)
## 걷기·찌르기 그림이 바뀌는 빠르기 (초당), 전투가 이만큼(초) 안 흐르면 멈춘 것으로 봄
const STEPS_PER_SECOND := 5.0
const STILL_SECONDS := 0.4
## 깃대 높이, 깃발 크기, 사기 막대 크기 (그림 픽셀). 멀리서 볼 때는 화면에서 MARK_MIN_SCALE 배보다 작아지지 않게 키움
const POLE_HEIGHT := 40.0
const FLAG := Vector2(17, 11)
const BAR := Vector2(30, 4)
const MARK_MIN_SCALE := 0.55

## 병사 무리를 넣을 Y 정렬 층
var troop_parent: Node2D
## 지금 보여 주는 전투 (없으면 null)
var battle: Battle
## 마우스 아래 부대 (노란 테두리)
var hovered: BattleUnit
var _troops := {}  # BattleUnit → IsoTroop
var _seen_tick := -1
var _since_tick := 0.0
var _clock := 0.0


## 전장 좌표(칸 단위, 칸 (0,0) 의 왼쪽 위 = (0,0)) → 무대 그림 좌표 (땅 높이 포함)
func stage_pos(p: Vector2) -> Vector2:
	return IsoTroop.iso_vec(p.x, p.y)


## 부대 u 의 병사 무리 t 를 제자리에 놓음: t.position = 발밑(정렬 자리), t.lift = 올려 그릴 높이. fresh = 막 나타남
func _place(u: BattleUnit, t: IsoTroop, _fresh: bool, _delta: float) -> void:
	t.position = stage_pos(u.pos)


## 매 프레임: 전투 상태에 맞춰 병사 무리를 만들고·옮기고·지움 (b = null 이면 모두 지움)
func sync(b: Battle, delta: float) -> void:
	if b != battle:
		_seen_tick = -1
	battle = b
	var seen := {}
	if b != null:
		_since_tick = 0.0 if b.tick != _seen_tick else _since_tick + delta
		_seen_tick = b.tick
		var running := _since_tick < STILL_SECONDS and not b.finished
		if running:
			_clock += delta
		for u in b.units:
			if not u.is_on_field() or u.alive_count == 0:
				continue
			seen[u] = true
			var t: IsoTroop = _troops.get(u)
			var fresh := t == null
			if fresh:
				t = IsoTroop.new()
				t.unit = u
				troop_parent.add_child(t)
				_troops[u] = t
			_place(u, t, fresh, delta)
			t.moving = running and _walks(u)
			t.beat = int(_clock * STEPS_PER_SECOND)
			t.highlighted = u == hovered
			t.refresh()
	for u: BattleUnit in _troops.keys():
		if not seen.has(u):
			_troops[u].queue_free()
			_troops.erase(u)
	queue_redraw()


func clear_troops() -> void:
	hovered = null
	sync(null, 0.0)


## 걷는 중인지: 전진·후퇴·패주 (쏘려고 멈춘 궁병은 서 있음)
func _walks(u: BattleUnit) -> bool:
	if u.state == BattleUnit.State.ADVANCE:
		return not (u.can_shoot() and u.aim != null and u.pos.distance_to(u.aim.pos) <= battle.shot_range(u, u.aim))
	return u.state == BattleUnit.State.RETREAT or u.state == BattleUnit.State.ROUT


## 무대 그림 좌표 가까이의 부대 (없으면 null)
func unit_at(stage_pt: Vector2) -> BattleUnit:
	var best: BattleUnit = null
	var best_d := PICK_RADIUS * IsoDraw.H
	for u: BattleUnit in _troops:
		var t: IsoTroop = _troops[u]
		var d := (t.position + Vector2(0, -t.lift - 6.0)).distance_to(stage_pt)
		if d < best_d:
			best_d = d
			best = u
	return best


## 싸우는 병사 수 [0쪽, 1쪽]
static func men_on_field(b: Battle) -> Array[int]:
	var men: Array[int] = [0, 0]
	for u in b.units:
		if u.is_on_field():
			men[u.side] += u.alive_count
	return men


func _draw() -> void:
	if battle == null:
		return
	for u in battle.units:
		if u.shot_target != null and _troops.has(u) and _troops.has(u.shot_target):
			var from: IsoTroop = _troops[u]
			var to: IsoTroop = _troops[u.shot_target]
			_arrow(from.position + Vector2(0, -from.lift - 9), to.position + Vector2(0, -to.lift - 5), SIDE_LIGHT[u.side])
	var grow := maxf(1.0, MARK_MIN_SCALE / maxf(get_global_transform().get_scale().x, 0.01))
	for c in battle.companies:
		_draw_company(c, grow)
	if battle.finished:
		return
	for msg in battle.messengers:
		var p := stage_pos(msg.pos) + Vector2(0, -8)
		draw_circle(p, MESSENGER_RADIUS * grow, IsoFieldArt.SIDE_COLORS[msg.side])
		draw_circle(p, MESSENGER_RADIUS * 0.55 * grow, Color.WHITE)


## 백인단 깃발(지휘관이 있는 십, 없으면 남은 첫 십)과 사기 막대. 모든 십이 패주하면 깃발을 버림
func _draw_company(c: BattleUnit, grow: float) -> void:
	var at: IsoTroop = null
	var morale := 0.0
	var men := 0
	for sq: BattleUnit in c.squads:
		var t: IsoTroop = _troops.get(sq)
		if t == null or not sq.is_fighting():
			continue
		men += sq.alive_count
		morale += sq.morale * sq.alive_count
		if at == null or sq.parent_idx.has(c.commander):
			at = t
	if at == null or men == 0:
		return
	var foot := at.position + Vector2(0, -at.lift)
	var top := foot + Vector2(0, -POLE_HEIGHT * grow)
	var color: Color = IsoFieldArt.SIDE_COLORS[c.side]
	draw_line(foot, top, POLE, 1.6 * grow, true)
	var s := FLAG * grow
	var flag := PackedVector2Array([top, top + Vector2(s.x, s.y * 0.2), top + Vector2(s.x * 0.8, s.y * 0.6), top + s, top + Vector2(0, s.y * 0.85)])
	draw_colored_polygon(flag, color)
	draw_polyline(flag + PackedVector2Array([top]), Color(1, 1, 1, 0.75), grow, true)
	# 사기 막대 (초록 → 빨강)
	var size := BAR * grow
	var pos := top + Vector2(-size.x * 0.5, -size.y - 3.0 * grow)
	var ratio := clampf(morale / men / 100.0, 0.0, 1.0)
	draw_rect(Rect2(pos - Vector2(grow, grow), size + Vector2(2, 2) * grow), Color(0, 0, 0, 0.65))
	draw_rect(Rect2(pos, Vector2(size.x * ratio, size.y)), Color.RED.lerp(Color.GREEN, ratio))


## 화살: 쏘는 쪽에서 맞는 쪽으로 포물선 + 화살촉
func _arrow(a: Vector2, b: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	var arc := minf(ARROW_HEIGHT, a.distance_to(b) * 0.35)
	for k in 9:
		var t := k / 8.0
		pts.append(a.lerp(b, t) + Vector2(0, -arc * 4.0 * t * (1.0 - t)))
	draw_polyline(pts, color, 1.0, true)
	var dir := (pts[8] - pts[7]).normalized()
	var side := dir.orthogonal() * 3.0
	draw_colored_polygon(PackedVector2Array([pts[8], pts[8] - dir * 6 + side, pts[8] - dir * 6 - side]), color)
