class_name IsoFieldArt
extends RefCounted
## 이 파일이 하는 일: 입체 들판 전투에 쓰는 그림(땅 바탕·물결·바위·갈대·병사)을 도형으로 그립니다. (2026-12-28)
##
##   - FIELD_LAND / FIELD_WATER / FIELD_PLAIN: 색을 입히지 않은 밝은 바탕. IsoFieldTerrain 이 꼭짓점마다 지형 색을 곱함
##   - ROCKS·REEDS: 산의 바위, 늪의 갈대 (땅 위에 세우는 물건)
##   - TROOPS_0 / 1: 빨강·파랑 병사 그림 묶음. 줄 = 자세(FRAMES), 칸 = 병종(창병·궁병·기병). 오른쪽을 보는 모습만 그리고
##     왼쪽을 볼 때는 뒤집어 붙임 (IsoTroop)
## IsoAtlas 가 게임 시작 때 종류마다 한 번만 부릅니다. 그리기만 하고 데이터는 바꾸지 않습니다.

const K := IsoSprites.K
const D := preload("res://scripts/view/iso_draw.gd")

const LAND := Color(0.90, 0.90, 0.90)
const ROCK := Color(0.60, 0.58, 0.54)
const REED := Color(0.56, 0.58, 0.28)
const REED_TIP := Color(0.52, 0.36, 0.20)

## 병사 그림 한 장 크기 (아틀라스 픽셀)와 그 안의 발 위치. 확대해도 또렷하게 SCALE 배로 크게 그려 둠
const SLOT := Vector2(42, 48)
const FOOT := Vector2(19, 44)
const SCALE := 2.0
## 자세: 서기, 걸음 둘, 치기(창 내지르기·활시위 당기기)
enum Pose { STAND, STEP_A, STEP_B, STRIKE }
const POSES := 4
## 병종 칸 순서
enum Arm { SPEAR, ARCHER, CAVALRY }

const SIDE_COLORS := [Color(0.80, 0.22, 0.18), Color(0.20, 0.38, 0.80)]
const SKIN := Color(0.86, 0.70, 0.52)
const HELMET := Color(0.22, 0.22, 0.25)
const LEG := Color(0.26, 0.22, 0.20)
const WOOD := Color(0.38, 0.27, 0.15)
const BLADE := Color(0.88, 0.90, 0.92)
const HORSE := Color(0.44, 0.30, 0.19)


static func draw(ci: CanvasItem, k: int, o: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4000 + k
	match k:
		K.FIELD_LAND_0, K.FIELD_LAND_1:
			D.ground(ci, o, LAND)
			for i in 34:  # 풀·흙 결: 바탕보다 조금 밝고 어두운 짧은 선
				var pt := D.p(o, rng.randf_range(0.05, 0.95), rng.randf_range(0.05, 0.95))
				ci.draw_line(pt, pt + Vector2(rng.randf_range(-2, 2), -rng.randf_range(1.5, 3.5)), D.shade(LAND, rng.randf_range(0.80, 1.11)), 1.5, true)
		K.FIELD_WATER:
			D.ground(ci, o, LAND)
			for i in 7:
				var u := rng.randf_range(0.05, 0.8)
				var v := rng.randf_range(0.1, 0.9)
				ci.draw_line(D.p(o, u, v), D.p(o, u + 0.15, v), Color.WHITE, 1.4, true)
		K.FIELD_PLAIN:
			D.ground(ci, o, Color.WHITE)
		K.ROCKS_0, K.ROCKS_1:
			_rocks(ci, o, rng, 4 if k == K.ROCKS_0 else 6)
		K.REEDS:
			_reeds(ci, o, rng)
		K.TROOPS_0, K.TROOPS_1:
			var cell := o - IsoDraw.GROUND_CENTER  # 그림 칸 왼쪽 위
			for arm in Arm.size():
				for pose in POSES:
					ci.draw_set_transform(cell + Vector2(arm, pose) * SLOT + FOOT, 0.0, Vector2(SCALE, SCALE))
					_soldier(ci, SIDE_COLORS[k - K.TROOPS_0], arm, pose)
			ci.draw_set_transform(Vector2.ZERO)


## 텍스처 안에서 이 병사 그림의 네모
static func troop_region(side: int, arm: int, pose: int) -> Rect2:
	return Rect2(IsoAtlas.region(K.TROOPS_0 + side).position + Vector2(arm, pose) * SLOT, SLOT)


## 바위 무더기: 뒤에서 앞 순서로, 왼쪽 위가 밝은 모난 바위
static func _rocks(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator, n: int) -> void:
	var spots: Array = []
	for i in n:
		spots.append(Vector2(rng.randf_range(0.18, 0.82), rng.randf_range(0.18, 0.82)))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x + a.y < b.x + b.y)
	for s: Vector2 in spots:
		var c := D.p(o, s.x, s.y)
		var w := rng.randf_range(6.0, 13.0)
		var h := w * rng.randf_range(0.8, 1.4)
		var top := c + Vector2(rng.randf_range(-w * 0.3, w * 0.2), -h)
		var ridge := c + Vector2(w * 0.1, w * 0.35)
		D.ellipse(ci, c + Vector2(w * 0.4, 1), w * 1.1, w * 0.4, D.SHADOW)
		var col := D.shade(ROCK, rng.randf_range(0.88, 1.08))
		D.poly(ci, [c + Vector2(-w, 0), c + Vector2(-w * 0.7, -h * 0.6), top, ridge], D.shade(col, 1.12))
		D.poly(ci, [ridge, top, c + Vector2(w * 0.75, -h * 0.5), c + Vector2(w, 0)], D.shade(col, 0.66))


static func _reeds(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator) -> void:
	for i in 9:
		var base := D.p(o, rng.randf_range(0.12, 0.88), rng.randf_range(0.12, 0.88))
		for j in 4:
			var tip := base + Vector2(rng.randf_range(-5, 5), -rng.randf_range(8, 15))
			ci.draw_line(base + Vector2(j - 1.5, 0), tip, D.shade(REED, rng.randf_range(0.75, 1.1)), 1.3, true)
			if j == 0:
				ci.draw_line(tip, tip + Vector2(0, -3.5), REED_TIP, 2.2, true)


## 병사 한 사람 (발 = 원점, 오른쪽을 봄)
static func _soldier(ci: CanvasItem, color: Color, arm: int, pose: int) -> void:
	D.ellipse(ci, Vector2(1, 0), 6.5 if arm == Arm.CAVALRY else 3.4, 1.5, Color(0, 0, 0, 0.30))
	var hip := Vector2(0, -4)
	var step := 1.6 if pose == Pose.STEP_A else (-1.6 if pose == Pose.STEP_B else 0.8)
	if arm == Arm.CAVALRY:
		_horse(ci, step)
		hip = Vector2(-0.5, -7.5)
		ci.draw_line(hip, Vector2(0.8, -4.2), LEG, 1.3, true)  # 말 옆구리에 붙인 다리
	else:
		ci.draw_line(hip, Vector2(step, 0), LEG, 1.4, true)
		ci.draw_line(hip, Vector2(-step, 0), LEG, 1.4, true)
	# 몸통(갑옷): 왼쪽이 밝고 오른쪽이 어두움, 허리띠
	var chest := hip + Vector2(0.6 if pose == Pose.STRIKE else 0.0, -5)
	ci.draw_line(hip + Vector2(0, 0.6), chest, D.shade(color, 0.72), 4.2, true)
	ci.draw_line(hip + Vector2(-0.7, 0.4), chest + Vector2(-0.7, 0), color, 2.2, true)
	ci.draw_line(hip + Vector2(-2, -0.6), hip + Vector2(2, -0.6), LEG, 0.8)
	# 머리: 얼굴과 투구
	var head := chest + Vector2(0.2, -2.2)
	ci.draw_circle(head, 1.7, SKIN)
	D.poly(ci, [head + Vector2(-2.1, -0.2), head + Vector2(-1.4, -1.9), head + Vector2(0.1, -2.9), head + Vector2(1.6, -1.7), head + Vector2(2.1, -0.5)], HELMET)
	_weapon(ci, arm, pose, chest)


static func _weapon(ci: CanvasItem, arm: int, pose: int, chest: Vector2) -> void:
	var hand := chest + Vector2(2.2, 2.0)
	if arm == Arm.ARCHER:
		var c := hand + Vector2(0.6, -0.8)
		ci.draw_arc(c + Vector2(-1.5, 0), 4.2, -1.1, 1.1, 8, WOOD, 1.0, true)
		var pull := Vector2(-2.6, 0) if pose == Pose.STRIKE else Vector2.ZERO  # 시위 당기기
		var a := c + Vector2(-1.5, 0) + Vector2.from_angle(-1.1) * 4.2
		var b := c + Vector2(-1.5, 0) + Vector2.from_angle(1.1) * 4.2
		var mid := (a + b) * 0.5 + pull
		ci.draw_polyline(PackedVector2Array([a, mid, b]), BLADE, 0.5, true)
		if pose == Pose.STRIKE:
			ci.draw_line(mid, mid + Vector2(6.5, 0), WOOD, 0.7, true)
		ci.draw_line(chest + Vector2(0, 0.6), hand, SKIN, 1.1, true)
		return
	var butt := hand + Vector2(-1.2, 7.0)
	var tip := hand + Vector2(1.2, -10.5)
	if pose == Pose.STRIKE:  # 창을 앞으로 내지름
		butt = hand + Vector2(-6.0, 1.0)
		tip = hand + Vector2(7.0, -0.6)
	elif arm == Arm.CAVALRY:  # 말 위에서는 비스듬히 겨눔
		butt = hand + Vector2(-5.5, 3.5)
		tip = hand + Vector2(7.0, -4.5)
	ci.draw_line(chest + Vector2(0, 0.6), hand, SKIN, 1.1, true)
	ci.draw_line(butt, tip, WOOD, 0.9, true)
	ci.draw_line(tip, tip + (tip - butt).normalized() * 2.0, BLADE, 1.3, true)


static func _horse(ci: CanvasItem, step: float) -> void:
	var dark := D.shade(HORSE, 0.7)
	for x: float in [-3.6, 3.0]:
		ci.draw_line(Vector2(x, -4), Vector2(x + step, 0), dark, 1.2, true)
		ci.draw_line(Vector2(x + 1.0, -4), Vector2(x + 1.0 - step, 0), HORSE, 1.2, true)
	ci.draw_line(Vector2(-4.2, -5.4), Vector2(4.0, -5.4), HORSE, 4.0, true)
	ci.draw_line(Vector2(-4.2, -4.4), Vector2(4.0, -4.4), dark, 1.6, true)
	ci.draw_line(Vector2(4.0, -6.0), Vector2(6.6, -10.2), HORSE, 2.6, true)   # 목
	ci.draw_line(Vector2(6.4, -10.2), Vector2(9.0, -8.8), HORSE, 2.0, true)   # 머리
	ci.draw_line(Vector2(3.6, -7.6), Vector2(5.8, -11.0), dark, 1.0, true)    # 갈기
	ci.draw_line(Vector2(-4.8, -6.0), Vector2(-6.6, -2.6), dark, 1.4, true)   # 꼬리
