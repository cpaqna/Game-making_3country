class_name IsoSiteArt
extends RefCounted
## 이 파일이 하는 일: 입체 성 화면의 공사 현장과 공성전 흔적 그림을 도형으로 그립니다. (2026-12-18)
##
##   - 해자 공사(SITE_MOAT): 파헤친 흙바닥 + 가운데 파인 도랑 + 흙더미 (땅 층)
##   - 성벽 공사(SITE_WALL_U / V): 반쯤 다져 올린 판축 흙벽 + 양옆 나무 거푸집 판 + 기둥 + 흙 나르는 일꾼 (물건 층)
##   - 메운 해자(MOAT_FILLED): 흙·섶을 쏟아부어 메운 자리 (땅 층)
##   - 부서진 성문(GATE_BROKEN_U / V): 양쪽만 남은 성벽 + 무너진 흙더미·부서진 문짝 (물건 층)
##   - 불탄 자리(RUINS): 잿더미와 타다 남은 기둥 (물건 층)
## 판축은 나무판 두 장 사이에 흙을 붓고 공이로 다져 한 켜씩 올리는 한나라 성벽 쌓는 법입니다.
## IsoAtlas 가 게임 시작 때 종류마다 한 번만 부릅니다. 그리기만 하고 데이터는 바꾸지 않습니다.

const K := IsoSprites.K
const D := preload("res://scripts/view/iso_draw.gd")

const DUG := Color(0.55, 0.42, 0.28)        # 파헤친 흙
const TRENCH := Color(0.36, 0.27, 0.18)     # 파인 도랑 바닥
const RAMMED := Color(0.72, 0.60, 0.42)     # 판축 흙
const BOARD := Color(0.56, 0.40, 0.22)      # 거푸집 판
const POLE := Color(0.40, 0.28, 0.16)       # 기둥
const WORKER := Color(0.30, 0.34, 0.45)     # 일꾼 옷
const SKIN := Color(0.85, 0.70, 0.52)
## 반쯤 쌓은 흙벽 높이, 거푸집 판 높이 (픽셀)
const HALF_WALL_Z := 18.0
const BOARD_Z := 30.0


static func draw(ci: CanvasItem, k: int, o: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3000 + k
	match k:
		K.SITE_MOAT:
			_moat_site(ci, o, rng)
		K.SITE_WALL_U, K.SITE_WALL_V:
			_wall_site(ci, o, k == K.SITE_WALL_U, rng)
		K.MOAT_FILLED:
			D.ground(ci, o, D.shade(DUG, 1.08))
			for i in 7:
				D.cone(ci, D.p(o, rng.randf_range(0.15, 0.85), rng.randf_range(0.15, 0.85)), rng.randf_range(7, 11), rng.randf_range(3, 6), D.shade(DUG, rng.randf_range(0.85, 1.15)))
			for i in 5:  # 섶(나뭇가지) 묶음
				var a := D.p(o, rng.randf_range(0.1, 0.9), rng.randf_range(0.1, 0.9))
				ci.draw_line(a, a + Vector2(rng.randf_range(-10, 10), rng.randf_range(-4, 4)), POLE, 2.0, true)
		K.GATE_BROKEN_U, K.GATE_BROKEN_V:
			_broken_gate(ci, o, k == K.GATE_BROKEN_U, rng)
		K.RUINS:
			_ruins(ci, o, rng)


## 해자 공사: 흙바닥, 가운데 도랑, 가장자리 흙더미
static func _moat_site(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator) -> void:
	D.ground(ci, o, DUG)
	D.flat(ci, o, 0.2, 0.2, 0.8, 0.8, 0, TRENCH)
	# 도랑 안쪽 경사면 (밝은 줄)
	ci.draw_polyline(PackedVector2Array([D.p(o, 0.2, 0.8), D.p(o, 0.2, 0.2), D.p(o, 0.8, 0.2)]), D.shade(DUG, 1.15), 2.0, true)
	for i in 6:
		var u := rng.randf_range(0.05, 0.95)
		var v := 0.08 if i % 2 == 0 else 0.92
		if i >= 4:
			var t := u
			u = v
			v = t
		D.cone(ci, D.p(o, u, v), rng.randf_range(6, 9), rng.randf_range(5, 8), D.shade(DUG, rng.randf_range(0.9, 1.1)))
	_worker(ci, D.p(o, 0.5, 0.45), true)


## 성벽 공사: 반쯤 쌓은 흙벽 + 거푸집 + 기둥 + 일꾼
static func _wall_site(ci: CanvasItem, o: Vector2, along_u: bool, rng: RandomNumberGenerator) -> void:
	var r := [0.0, 0.25, 1.0, 0.75] if along_u else [0.25, 0.0, 0.75, 1.0]
	D.ground(ci, o, DUG)
	# 뒤쪽 거푸집 판 (흙벽보다 먼저 그려야 가려짐)
	if along_u:
		D.box(ci, o, r[0], r[1] - 0.04, r[2], r[1], 0, BOARD_Z, BOARD)
	else:
		D.box(ci, o, r[0] - 0.04, r[1], r[0], r[3], 0, BOARD_Z, BOARD)
	# 반쯤 다진 흙벽 + 다진 켜 무늬
	D.box(ci, o, r[0], r[1], r[2], r[3], 0, HALF_WALL_Z, RAMMED, D.shade(RAMMED, 1.08))
	var z := 5.0
	while z < HALF_WALL_Z - 1:
		ci.draw_line(D.p(o, r[0], r[3], z), D.p(o, r[2], r[3], z), D.shade(RAMMED, 0.68), 1.0, true)
		ci.draw_line(D.p(o, r[2], r[1], z), D.p(o, r[2], r[3], z), D.shade(RAMMED, 0.50), 1.0, true)
		z += 5.0
	# 앞쪽 거푸집 판 (가운데가 트여 흙벽이 보이도록 아래쪽만)
	if along_u:
		D.box(ci, o, r[0], r[3], r[2], r[3] + 0.04, HALF_WALL_Z - 6, BOARD_Z - 8, BOARD)
	else:
		D.box(ci, o, r[2], r[1], r[2] + 0.04, r[3], HALF_WALL_Z - 6, BOARD_Z - 8, BOARD)
	# 거푸집을 붙잡는 기둥
	for a in [0.1, 0.5, 0.9]:
		var front := D.p(o, a, r[3] + 0.05) if along_u else D.p(o, r[2] + 0.05, a)
		ci.draw_line(front, front + Vector2(0, -BOARD_Z - 6), POLE, 2.5, true)
	# 흙더미와 일꾼 (공이로 다지는 사람, 흙 나르는 사람)
	D.cone(ci, D.p(o, 0.85, 0.9) if along_u else D.p(o, 0.9, 0.85), 8, 7, D.shade(DUG, 1.05))
	_worker(ci, D.p(o, 0.35, 0.5, HALF_WALL_Z), false)
	_worker(ci, D.p(o, 0.65, 0.5, HALF_WALL_Z) if along_u else D.p(o, 0.5, 0.65, HALF_WALL_Z), false)
	_worker(ci, D.p(o, rng.randf_range(0.6, 0.8), 0.95) if along_u else D.p(o, 0.95, rng.randf_range(0.6, 0.8)), true)


## 일꾼 한 사람 (foot = 발 위치). with_basket = 흙 바구니를 멤, 아니면 다짐 공이를 듦
static func _worker(ci: CanvasItem, foot: Vector2, with_basket: bool) -> void:
	ci.draw_line(foot, foot + Vector2(0, -9), WORKER, 4.0, true)
	ci.draw_circle(foot + Vector2(0, -12), 2.6, SKIN)
	if with_basket:
		ci.draw_line(foot + Vector2(-7, -10), foot + Vector2(7, -10), POLE, 1.5, true)
		ci.draw_circle(foot + Vector2(-7, -7), 2.8, D.shade(DUG, 0.9))
		ci.draw_circle(foot + Vector2(7, -7), 2.8, D.shade(DUG, 0.9))
	else:
		ci.draw_line(foot + Vector2(3, -14), foot + Vector2(3, 1), POLE, 2.0, true)
		ci.draw_rect(Rect2(foot + Vector2(1, 0), Vector2(4, 3)), POLE)


## 부서진 성문: 양쪽 성벽 토막 + 가운데 무너진 흙더미와 부서진 문짝
static func _broken_gate(ci: CanvasItem, o: Vector2, along_u: bool, rng: RandomNumberGenerator) -> void:
	var r := [0.0, 0.25, 1.0, 0.75] if along_u else [0.25, 0.0, 0.75, 1.0]
	var wall_z := IsoBuildingArt.WALL_Z
	var top := D.shade(RAMMED, 1.12)
	if along_u:
		D.box(ci, o, 0.0, r[1], 0.3, r[3], 0, wall_z, RAMMED, top)
	else:
		D.box(ci, o, r[0], 0.0, r[2], 0.3, 0, wall_z, RAMMED, top)
	# 무너진 흙더미와 부서진 문짝 (가운데)
	for i in 5:
		var c := D.p(o, rng.randf_range(0.35, 0.65), 0.5 + rng.randf_range(-0.2, 0.2)) if along_u \
				else D.p(o, 0.5 + rng.randf_range(-0.2, 0.2), rng.randf_range(0.35, 0.65))
		D.cone(ci, c, rng.randf_range(8, 12), rng.randf_range(6, 12), D.shade(RAMMED, rng.randf_range(0.8, 1.0)))
	var a := D.p(o, 0.45, 0.6) if along_u else D.p(o, 0.6, 0.45)
	D.poly(ci, [a, a + Vector2(14, 4), a + Vector2(11, 9), a + Vector2(-3, 5)], BOARD)
	ci.draw_line(a + Vector2(-2, 2), a + Vector2(12, 6), D.shade(BOARD, 0.6), 1.0, true)
	if along_u:
		D.box(ci, o, 0.7, r[1], 1.0, r[3], 0, wall_z, RAMMED, top)
	else:
		D.box(ci, o, r[0], 0.7, r[2], 1.0, 0, wall_z, RAMMED, top)


## 불탄 자리: 검은 잿바닥 + 타다 남은 기둥 + 연기 빛 얼룩
static func _ruins(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator) -> void:
	D.flat(ci, o, 0.1, 0.1, 0.9, 0.9, 0, Color(0.20, 0.18, 0.16, 0.85))
	for i in 6:
		D.cone(ci, D.p(o, rng.randf_range(0.2, 0.8), rng.randf_range(0.2, 0.8)), rng.randf_range(6, 10), rng.randf_range(3, 6), Color(0.28, 0.26, 0.24))
	for i in 5:
		var base := D.p(o, rng.randf_range(0.2, 0.8), rng.randf_range(0.2, 0.8))
		ci.draw_line(base, base + Vector2(rng.randf_range(-4, 4), -rng.randf_range(8, 18)), Color(0.12, 0.10, 0.08), 3.0, true)
