class_name IsoBuildingArt
extends RefCounted
## 이 파일이 하는 일: 입체 성 화면의 물건 그림(나무·언덕·집·관청·병영·창고·시장·성벽·성문 등)을 도형으로 그립니다.
## (입체 성 화면 시험판 2026-12-16)
##
## 한나라 성 모습을 흉내 냅니다: 판축(흙을 다져 쌓은) 누런 성벽, 성문 위 문루, 회색 기와 우진각 지붕,
## 붉은 기둥의 관청, 둥근 곡식 창고(囷), 천막 지붕 시장. 칸 하나(약 87m)에 집 서너 채를 모아 그립니다.
## 한 그림 안에서는 뒤(위쪽)에 있는 것부터 그려야 앞의 것이 뒤를 가립니다.
## IsoAtlas 가 게임 시작 때 종류마다 한 번만 부릅니다. 그리기만 하고 데이터는 바꾸지 않습니다.

const K := IsoSprites.K
const D := preload("res://scripts/view/iso_draw.gd")

const PLASTER := Color(0.86, 0.82, 0.70)      # 회벽
const TIMBER := Color(0.48, 0.32, 0.20)       # 나무 벽
const ROOF_TILE := Color(0.36, 0.38, 0.42)    # 회청 기와
const ROOF_DARK := Color(0.24, 0.26, 0.30)    # 짙은 기와 (관청)
const ROOF_TEAL := Color(0.26, 0.40, 0.40)    # 학당 기와
const THATCH := Color(0.70, 0.58, 0.34)       # 초가
const PILLAR := Color(0.62, 0.16, 0.12)       # 붉은 기둥
const STONE := Color(0.62, 0.60, 0.56)        # 돌 기단
const RAMMED := Color(0.72, 0.60, 0.42)       # 판축 흙벽
const GOLD := Color(0.92, 0.74, 0.30)
const LEAF := Color(0.30, 0.48, 0.22)
const LEAF_DARK := Color(0.20, 0.36, 0.18)
const HILL := Color(0.52, 0.50, 0.34)
const ROCK := Color(0.58, 0.56, 0.52)
const PLANK := Color(0.52, 0.36, 0.20)
const CLOTH := [Color(0.70, 0.20, 0.16), Color(0.22, 0.36, 0.58), Color(0.78, 0.62, 0.26)]

## 성벽 높이와 문루 높이 (픽셀)
const WALL_Z := 44.0
const TOWER_Z := 46.0


static func draw(ci: CanvasItem, k: int, o: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + k
	match k:
		K.TREES_0, K.TREES_1, K.TREES_2, K.TREES_3:
			_grove(ci, o, rng, [7, 6, 5, 1][k - K.TREES_0], k == K.TREES_1)
		K.HILL_0, K.HILL_1:
			_hill(ci, o, rng, k == K.HILL_1)
		K.HOUSES_0:
			_house(ci, o, 0.10, 0.12, 0.42, 0.40, ROOF_TILE, true)
			_house(ci, o, 0.55, 0.10, 0.90, 0.38, ROOF_TILE, false)
			_house(ci, o, 0.15, 0.55, 0.50, 0.88, ROOF_TILE, false)
			_house(ci, o, 0.60, 0.55, 0.90, 0.85, THATCH, true)
		K.HOUSES_1:
			_house(ci, o, 0.10, 0.10, 0.50, 0.40, THATCH, true)
			_house(ci, o, 0.60, 0.15, 0.90, 0.50, THATCH, false)
			D.tree(ci, D.p(o, 0.30, 0.72), 9, LEAF)
			_house(ci, o, 0.55, 0.62, 0.90, 0.90, ROOF_TILE, true)
		K.HOUSES_2:
			# 마당을 둘러싼 집 (ㄷ자)
			_house(ci, o, 0.10, 0.10, 0.90, 0.34, ROOF_TILE, true)
			_house(ci, o, 0.10, 0.36, 0.34, 0.90, ROOF_TILE, false)
			D.tree(ci, D.p(o, 0.62, 0.62), 8, LEAF)
			_house(ci, o, 0.66, 0.40, 0.90, 0.90, ROOF_TILE, false)
		K.HOUSES_3:
			_house(ci, o, 0.12, 0.12, 0.48, 0.46, THATCH, false)
			_house(ci, o, 0.56, 0.14, 0.88, 0.44, ROOF_TILE, true)
			_house(ci, o, 0.14, 0.58, 0.44, 0.88, ROOF_TILE, true)
			_house(ci, o, 0.56, 0.56, 0.88, 0.88, THATCH, false)
		K.SCHOOL:
			_courtyard_wall(ci, o, PLASTER)
			D.tree(ci, D.p(o, 0.25, 0.25), 9, LEAF)
			_hall(ci, o, 0.30, 0.28, 0.82, 0.74, 14.0, ROOF_TEAL, TIMBER, false)
		K.GOVERNOR:
			D.box(ci, o, 0.05, 0.05, 0.95, 0.95, 0, 5, STONE)  # 돌 기단
			_hall(ci, o, 0.18, 0.22, 0.82, 0.78, 20.0, ROOF_DARK, PILLAR, true, 5.0)
		K.BARRACKS:
			_house(ci, o, 0.08, 0.10, 0.92, 0.32, ROOF_TILE, true, 9.0)
			_house(ci, o, 0.08, 0.42, 0.60, 0.64, ROOF_TILE, true, 9.0)
			_banner(ci, D.p(o, 0.80, 0.70), PILLAR)
			_soldiers(ci, o, rng)
		K.GRANARY:
			for c in [Vector2(0.30, 0.30), Vector2(0.70, 0.32), Vector2(0.32, 0.72), Vector2(0.72, 0.72)]:
				_round_granary(ci, o, c.x, c.y)
		K.MARKET_0, K.MARKET_1:
			var offs := 0 if k == K.MARKET_0 else 1
			_stall(ci, o, 0.10, 0.10, CLOTH[offs % 3])
			_stall(ci, o, 0.55, 0.12, CLOTH[(offs + 1) % 3])
			_stall(ci, o, 0.12, 0.55, CLOTH[(offs + 2) % 3])
			_stall(ci, o, 0.56, 0.56, CLOTH[offs % 3])
		K.DOCK:
			D.box(ci, o, 0.05, 0.35, 0.95, 0.65, 0, 4, PLANK)
			for i in 9:
				var u := 0.08 + i * 0.1
				ci.draw_line(D.p(o, u, 0.35, 4), D.p(o, u, 0.65, 4), D.shade(PLANK, 0.75), 1.0, true)
			_boat(ci, D.p(o, 0.55, 0.85))
		K.MANOR:
			_manor(ci, o)
		K.WALL_U:
			_wall(ci, o, true)
		K.WALL_V:
			_wall(ci, o, false)
		K.TOWER:
			D.box(ci, o, 0.08, 0.08, 0.92, 0.92, 0, WALL_Z + 6, RAMMED)
			_strata(ci, o, 0.08, 0.08, 0.92, 0.92, WALL_Z + 6)
			_merlons_ring(ci, o, 0.08, 0.92, WALL_Z + 6)
			_pavilion(ci, o, 0.28, 0.28, 0.72, 0.72, WALL_Z + 6, true)
		K.GATE_U:
			_gate(ci, o, true)
		K.GATE_V:
			_gate(ci, o, false)


# ─────────────────────────────────────────────
# 자연
# ─────────────────────────────────────────────

## 나무 숲: n 그루를 뒤(위)에서 앞(아래) 순서로
static func _grove(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator, n: int, pines: bool) -> void:
	var spots: Array = []
	for i in n:
		spots.append(Vector2(rng.randf_range(0.15, 0.85), rng.randf_range(0.15, 0.85)))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x + a.y < b.x + b.y)
	for s in spots:
		var size := rng.randf_range(9.0, 14.0)
		var leaf := LEAF.lerp(LEAF_DARK, rng.randf())
		if pines:
			D.pine(ci, D.p(o, s.x, s.y), size * 1.2, leaf)
		else:
			D.tree(ci, D.p(o, s.x, s.y), size, leaf)


## 언덕: 둥근 흙더미 + 바위 몇 개
static func _hill(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator, big: bool) -> void:
	var c := D.p(o, 0.5, 0.5)
	var rx := 50.0 if big else 40.0
	var hh := 26.0 if big else 16.0
	D.ellipse(ci, c + Vector2(8, 4), rx, rx * 0.42, D.SHADOW)
	var pts: Array = []
	for i in 17:
		var a := PI * float(i) / 16.0
		pts.append(c + Vector2(-cos(a) * rx, -sin(a) * hh + 0.0))
	pts.append(c + Vector2(rx * 0.4, rx * 0.2))
	pts.append(c + Vector2(-rx * 0.4, rx * 0.2))
	D.poly(ci, pts, D.shade(HILL, 0.9))
	# 햇빛 받는 왼쪽 비탈
	D.poly(ci, [c + Vector2(-rx, 0), c + Vector2(-rx * 0.2, -hh), c + Vector2(0, -hh * 0.6), c + Vector2(-rx * 0.4, rx * 0.2)], D.shade(HILL, 1.08))
	for i in 3:
		var pt := c + Vector2(rng.randf_range(-rx * 0.6, rx * 0.6), rng.randf_range(-hh * 0.6, 0))
		D.ellipse(ci, pt, 4.0, 2.6, ROCK)


# ─────────────────────────────────────────────
# 집과 관청
# ─────────────────────────────────────────────

## 작은 집 한 채: 벽 상자 + 지붕. 기와면 우진각, 초가면 맞배
static func _house(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float,
		roof: Color, along_u: bool, wall_h: float = 8.0) -> void:
	D.shadow(ci, o, u0, v0, u1, v1, 0.06)
	D.box(ci, o, u0, v0, u1, v1, 0, wall_h, PLASTER)
	# 앞(왼쪽 아래) 벽에 문 하나
	var mid := (u0 + u1) * 0.5
	D.poly(ci, [D.p(o, mid - 0.04, v1, 0), D.p(o, mid + 0.04, v1, 0), D.p(o, mid + 0.04, v1, wall_h * 0.7), D.p(o, mid - 0.04, v1, wall_h * 0.7)], TIMBER)
	var rh := minf(u1 - u0, v1 - v0) * 30.0
	if roof == THATCH:
		D.gable_roof(ci, o, u0, v0, u1, v1, wall_h, rh, roof, along_u)
	else:
		D.hip_roof(ci, o, u0, v0, u1, v1, wall_h, rh, roof, along_u)


## 큰 전각: 붉은 기둥 벽 + (double 이면 두 겹 처마) 지붕. z0 = 기단 높이
static func _hall(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float, wall_h: float,
		roof: Color, wall: Color, double: bool, z0: float = 0.0) -> void:
	D.shadow(ci, o, u0, v0, u1, v1, 0.08)
	D.box(ci, o, u0, v0, u1, v1, z0, z0 + wall_h, PLASTER)
	# 기둥 줄
	for i in 5:
		var u := lerpf(u0, u1, (i + 0.5) / 5.0)
		ci.draw_line(D.p(o, u, v1, z0), D.p(o, u, v1, z0 + wall_h), wall, 2.2, true)
	for i in 4:
		var v := lerpf(v0, v1, (i + 0.5) / 4.0)
		ci.draw_line(D.p(o, u1, v, z0), D.p(o, u1, v, z0 + wall_h), D.shade(wall, 0.75), 2.2, true)
	var top := z0 + wall_h
	if double:
		# 아래 처마(넓고 낮음) + 위 지붕
		D.hip_roof(ci, o, u0, v0, u1, v1, top, 9.0, roof, true, 0.10)
		D.box(ci, o, u0 + 0.10, v0 + 0.10, u1 - 0.10, v1 - 0.10, top + 6, top + 13, PLASTER)
		D.hip_roof(ci, o, u0 + 0.10, v0 + 0.10, u1 - 0.10, v1 - 0.10, top + 13, 18.0, roof, true, 0.08)
		# 용마루 끝 금빛 장식
		var r1 := D.p(o, u0 + 0.10 + (v1 - v0 - 0.2) * 0.45, (v0 + v1) * 0.5, top + 31)
		var r2 := D.p(o, u1 - 0.10 - (v1 - v0 - 0.2) * 0.45, (v0 + v1) * 0.5, top + 31)
		ci.draw_circle(r1, 2.0, GOLD)
		ci.draw_circle(r2, 2.0, GOLD)
	else:
		D.hip_roof(ci, o, u0, v0, u1, v1, top, 16.0, roof, true, 0.08)


## 낮은 담장 (마당 둘레)
static func _courtyard_wall(ci: CanvasItem, o: Vector2, color: Color) -> void:
	D.box(ci, o, 0.06, 0.06, 0.94, 0.10, 0, 5, color)
	D.box(ci, o, 0.06, 0.10, 0.10, 0.94, 0, 5, color)
	D.box(ci, o, 0.90, 0.10, 0.94, 0.94, 0, 5, color)
	D.box(ci, o, 0.10, 0.90, 0.90, 0.94, 0, 5, color)


## 둥근 곡식 창고(囷): 흙벽 원통 + 초가 원뿔 지붕
static func _round_granary(ci: CanvasItem, o: Vector2, u: float, v: float) -> void:
	var base := D.p(o, u, v)
	D.ellipse(ci, base + Vector2(6, 3), 15, 6, D.SHADOW)
	D.cylinder(ci, o, u, v, 12.0, 0, 13, RAMMED)
	D.cone(ci, D.p(o, u, v, 13), 15.0, 15.0, THATCH)


## 시장 노점: 낮은 좌판 + 비스듬한 천 차양 + 물건 점
static func _stall(ci: CanvasItem, o: Vector2, u: float, v: float, cloth: Color) -> void:
	var u1 := u + 0.32
	var v1 := v + 0.30
	D.shadow(ci, o, u, v, u1, v1, 0.05)
	D.box(ci, o, u, v, u1, v1, 0, 4, TIMBER)
	# 기둥 두 개 (앞)
	ci.draw_line(D.p(o, u, v1, 0), D.p(o, u, v1, 12), TIMBER, 1.5, true)
	ci.draw_line(D.p(o, u1, v1, 0), D.p(o, u1, v1, 12), TIMBER, 1.5, true)
	# 차양: 뒤가 높고 앞이 낮게
	D.poly(ci, [D.p(o, u - 0.02, v - 0.02, 16), D.p(o, u1 + 0.02, v - 0.02, 16), D.p(o, u1 + 0.02, v1 + 0.04, 11), D.p(o, u - 0.02, v1 + 0.04, 11)], cloth)
	ci.draw_line(D.p(o, u - 0.02, v1 + 0.04, 11), D.p(o, u1 + 0.02, v1 + 0.04, 11), D.shade(cloth, 0.6), 1.5, true)
	# 물건 (항아리·보따리)
	for i in 3:
		ci.draw_circle(D.p(o, u + 0.08 + i * 0.09, v1 + 0.05, 2), 2.2, [GOLD, PLASTER, D.shade(cloth, 1.2)][i])


## 군기
static func _banner(ci: CanvasItem, base: Vector2, color: Color) -> void:
	var top := base + Vector2(0, -42)
	ci.draw_line(base, top, TIMBER, 2.0, true)
	D.poly(ci, [top, top + Vector2(16, 3), top + Vector2(14, 10), top + Vector2(0, 12)], color)
	ci.draw_line(top + Vector2(0, 12), top + Vector2(14, 10), D.shade(color, 0.6), 1.0, true)


## 연병장 병사 점들 (줄지어 선)
static func _soldiers(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator) -> void:
	for row in 2:
		for col in 5:
			var pt := D.p(o, 0.18 + col * 0.08, 0.74 + row * 0.08)
			ci.draw_line(pt, pt + Vector2(0, -5), Color(0.55, 0.20, 0.16), 2.5, true)
			ci.draw_circle(pt + Vector2(0, -6.5), 1.4, Color(0.85, 0.72, 0.58))


## 작은 배
static func _boat(ci: CanvasItem, c: Vector2) -> void:
	D.poly(ci, [c + Vector2(-16, -2), c + Vector2(16, -2), c + Vector2(11, 4), c + Vector2(-11, 4)], D.shade(PLANK, 0.8))
	D.poly(ci, [c + Vector2(-6, -2), c + Vector2(6, -2), c + Vector2(4, -9), c + Vector2(-4, -9)], THATCH)


## 오벽(호족 장원): 높은 담 + 망루 + 안채
static func _manor(ci: CanvasItem, o: Vector2) -> void:
	D.box(ci, o, 0.05, 0.05, 0.95, 0.12, 0, 12, RAMMED)
	D.box(ci, o, 0.05, 0.12, 0.12, 0.95, 0, 12, RAMMED)
	_house(ci, o, 0.25, 0.25, 0.70, 0.55, ROOF_TILE, true, 9.0)
	# 망루 (오른쪽 뒤 모퉁이)
	D.box(ci, o, 0.76, 0.06, 0.94, 0.24, 0, 30, RAMMED)
	D.hip_roof(ci, o, 0.76, 0.06, 0.94, 0.24, 30, 10, ROOF_TILE, true, 0.04)
	D.box(ci, o, 0.88, 0.12, 0.95, 0.95, 0, 12, RAMMED)
	D.box(ci, o, 0.12, 0.88, 0.88, 0.95, 0, 12, RAMMED)


# ─────────────────────────────────────────────
# 성벽·성문
# ─────────────────────────────────────────────

## 성벽 한 칸: 판축 흙벽 + 위 통로 + 여장(성가퀴). along_u = 벽이 u 방향으로 이어짐
static func _wall(ci: CanvasItem, o: Vector2, along_u: bool) -> void:
	var r := _wall_rect(along_u)
	D.box(ci, o, r[0], r[1], r[2], r[3], 0, WALL_Z, RAMMED, D.shade(RAMMED, 1.12))
	_strata(ci, o, r[0], r[1], r[2], r[3], WALL_Z)
	_merlons(ci, o, along_u, r)


## 성벽이 차지하는 칸 안 네모 (u0, v0, u1, v1). 벽 두께는 칸의 절반
static func _wall_rect(along_u: bool) -> Array:
	return [0.0, 0.25, 1.0, 0.75] if along_u else [0.25, 0.0, 0.75, 1.0]


## 판축 층 무늬 (흙을 한 켜씩 다져 쌓은 가로줄)
static func _strata(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float, z1: float) -> void:
	var c1 := D.shade(RAMMED, 0.68)
	var c2 := D.shade(RAMMED, 0.50)
	var z := 5.0
	while z < z1 - 2:
		ci.draw_line(D.p(o, u0, v1, z), D.p(o, u1, v1, z), c1, 1.0, true)
		ci.draw_line(D.p(o, u1, v0, z), D.p(o, u1, v1, z), c2, 1.0, true)
		z += 5.0


## 성가퀴: 벽 양쪽 가장자리를 따라 작은 네모 돌기
static func _merlons(ci: CanvasItem, o: Vector2, along_u: bool, r: Array) -> void:
	var col := D.shade(RAMMED, 1.05)
	for i in 4:
		var a := 0.05 + i * 0.25
		if along_u:
			D.box(ci, o, a, r[1], a + 0.13, r[1] + 0.07, WALL_Z, WALL_Z + 5, col)
			D.box(ci, o, a, r[3] - 0.07, a + 0.13, r[3], WALL_Z, WALL_Z + 5, col)
		else:
			D.box(ci, o, r[0], a, r[0] + 0.07, a + 0.13, WALL_Z, WALL_Z + 5, col)
			D.box(ci, o, r[2] - 0.07, a, r[2], a + 0.13, WALL_Z, WALL_Z + 5, col)


## 각루 둘레 성가퀴
static func _merlons_ring(ci: CanvasItem, o: Vector2, lo: float, hi: float, z: float) -> void:
	var col := D.shade(RAMMED, 1.05)
	for i in 4:
		var a := lo + 0.02 + i * (hi - lo) / 4.0
		D.box(ci, o, a, lo, a + 0.1, lo + 0.06, z, z + 5, col)
		D.box(ci, o, lo, a, lo + 0.06, a + 0.1, z, z + 5, col)
	for i in 4:
		var a := lo + 0.02 + i * (hi - lo) / 4.0
		D.box(ci, o, a, hi - 0.06, a + 0.1, hi, z, z + 5, col)
		D.box(ci, o, hi - 0.06, a, hi, a + 0.1, z, z + 5, col)


## 성문: 성벽 + 문 구멍 + 문루(성문 위 누각)
static func _gate(ci: CanvasItem, o: Vector2, along_u: bool) -> void:
	var r := _wall_rect(along_u)
	D.box(ci, o, r[0], r[1], r[2], r[3], 0, WALL_Z, RAMMED, D.shade(RAMMED, 1.12))
	_strata(ci, o, r[0], r[1], r[2], r[3], WALL_Z)
	# 문 구멍 (어두운 아치): 벽의 앞면에
	var dark := Color(0.12, 0.09, 0.07)
	if along_u:
		D.poly(ci, [D.p(o, 0.38, r[3], 0), D.p(o, 0.62, r[3], 0), D.p(o, 0.62, r[3], 18), D.p(o, 0.5, r[3], 23), D.p(o, 0.38, r[3], 18)], dark)
	else:
		D.poly(ci, [D.p(o, r[2], 0.38, 0), D.p(o, r[2], 0.62, 0), D.p(o, r[2], 0.62, 18), D.p(o, r[2], 0.5, 23), D.p(o, r[2], 0.38, 18)], dark)
	_pavilion(ci, o, r[0] + 0.08, r[1] + 0.04, r[2] - 0.08, r[3] - 0.04, WALL_Z, along_u)


## 성 위 누각: 붉은 기둥 + 두 겹 지붕
static func _pavilion(ci: CanvasItem, o: Vector2, u0: float, v0: float, u1: float, v1: float, z0: float, along_u: bool) -> void:
	D.box(ci, o, u0, v0, u1, v1, z0, z0 + 12, PLASTER)
	for i in 4:
		var u := lerpf(u0, u1, (i + 0.5) / 4.0)
		ci.draw_line(D.p(o, u, v1, z0), D.p(o, u, v1, z0 + 12), PILLAR, 2.0, true)
		var v := lerpf(v0, v1, (i + 0.5) / 4.0)
		ci.draw_line(D.p(o, u1, v, z0), D.p(o, u1, v, z0 + 12), D.shade(PILLAR, 0.75), 2.0, true)
	D.hip_roof(ci, o, u0, v0, u1, v1, z0 + 12, 8.0, ROOF_DARK, along_u, 0.08)
	D.box(ci, o, u0 + 0.08, v0 + 0.06, u1 - 0.08, v1 - 0.06, z0 + 17, z0 + 25, PLASTER)
	D.hip_roof(ci, o, u0 + 0.08, v0 + 0.06, u1 - 0.08, v1 - 0.06, z0 + 25, 13.0, ROOF_DARK, along_u, 0.07)
