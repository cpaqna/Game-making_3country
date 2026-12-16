class_name IsoGroundArt
extends RefCounted
## 이 파일이 하는 일: 입체 성 화면의 땅 그림(풀밭·흙·물·밭·길·다리)을 도형으로 그립니다. (입체 성 화면 시험판 2026-12-16)
##
## IsoAtlas 가 게임 시작 때 종류마다 한 번만 부릅니다. 무늬의 무작위는 그림용이라 world.rng 를 쓰지 않고
## 종류 번호를 씨앗으로 한 작은 난수기를 씁니다 (늘 같은 그림, 시뮬레이션과 무관).
## 그리기만 하고 데이터는 바꾸지 않습니다.

const K := IsoSprites.K
const D := preload("res://scripts/view/iso_draw.gd")

const GRASS := Color(0.42, 0.55, 0.28)
const GRASS_DARK := Color(0.33, 0.45, 0.22)
const FOREST_FLOOR := Color(0.27, 0.38, 0.19)
const HILL_FLOOR := Color(0.50, 0.50, 0.32)
const EARTH := Color(0.66, 0.56, 0.40)
const WATER := Color(0.22, 0.42, 0.55)
const WATER_LIGHT := Color(0.55, 0.72, 0.82, 0.55)
const FARM_GREEN := Color(0.50, 0.60, 0.26)
const FARM_GOLD := Color(0.74, 0.64, 0.30)
const DIRT := Color(0.60, 0.48, 0.32)
const LOT := Color(0.55, 0.55, 0.34)
const PAVED := Color(0.62, 0.58, 0.50)
const PLANK := Color(0.52, 0.36, 0.20)


static func draw(ci: CanvasItem, k: int, o: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + k
	match k:
		K.GRASS_0, K.GRASS_1, K.GRASS_2, K.GRASS_3:
			var base := GRASS.lerp(GRASS_DARK, (k - K.GRASS_0) * 0.12)
			D.ground(ci, o, base)
			_speckle(ci, o, rng, 26, base, 0.18)
			if k == K.GRASS_3:
				_flowers(ci, o, rng)
		K.FOREST_FLOOR:
			D.ground(ci, o, FOREST_FLOOR)
			_speckle(ci, o, rng, 30, FOREST_FLOOR, 0.2)
		K.HILL_FLOOR:
			D.ground(ci, o, HILL_FLOOR)
			_speckle(ci, o, rng, 24, HILL_FLOOR, 0.18)
		K.EARTH_0, K.EARTH_1:
			D.ground(ci, o, EARTH)
			_speckle(ci, o, rng, 18, EARTH, 0.1)
			if k == K.EARTH_1:
				_tufts(ci, o, rng, 4)
		K.WATER_0, K.WATER_1:
			_water(ci, o, rng)
		K.LOT_0, K.LOT_1:
			var lot := LOT if k == K.LOT_0 else LOT.lerp(EARTH, 0.35)
			D.ground(ci, o, lot)
			_speckle(ci, o, rng, 22, lot, 0.16)
			_tufts(ci, o, rng, 3)
		K.GARDEN:
			# 채마밭: 작은 밭 네 뙈기
			D.ground(ci, o, LOT)
			for c in [Vector2(0.08, 0.08), Vector2(0.54, 0.08), Vector2(0.08, 0.54), Vector2(0.54, 0.54)]:
				D.flat(ci, o, c.x, c.y, c.x + 0.38, c.y + 0.38, 0, DIRT)
				for i in 4:
					var v: float = c.y + 0.06 + i * 0.09
					ci.draw_line(D.p(o, c.x + 0.04, v), D.p(o, c.x + 0.34, v), FARM_GREEN, 2.0, true)
		K.FARM_U_0, K.FARM_U_1, K.FARM_V_0, K.FARM_V_1:
			var along_u := k == K.FARM_U_0 or k == K.FARM_U_1
			var crop := FARM_GREEN if k == K.FARM_U_0 or k == K.FARM_V_0 else FARM_GOLD
			_farm(ci, o, crop, along_u)
		K.ROAD_U, K.ROAD_V, K.ROAD_X:
			D.ground(ci, o, GRASS)
			_speckle(ci, o, rng, 16, GRASS, 0.15)
			_road_band(ci, o, k - K.ROAD_U, DIRT, 0.30)
		K.STREET_U, K.STREET_V, K.STREET_X:
			D.ground(ci, o, EARTH)
			_road_band(ci, o, k - K.STREET_U, PAVED, 0.36)
		K.BRIDGE_U, K.BRIDGE_V:
			_water(ci, o, rng)
			_bridge(ci, o, k == K.BRIDGE_U)


## 바탕색보다 조금 밝고 어두운 작은 점을 흩뿌려 풀·흙 결을 냄
static func _speckle(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator, n: int, base: Color, spread: float) -> void:
	for i in n:
		var u := rng.randf_range(0.06, 0.94)
		var v := rng.randf_range(0.06, 0.94)
		var f := 1.0 + rng.randf_range(-spread, spread)
		var c := D.shade(base, f)
		var pt := D.p(o, u, v)
		ci.draw_line(pt, pt + Vector2(rng.randf_range(-2, 2), -rng.randf_range(1.5, 4.0)), c, 1.5, true)


static func _flowers(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator) -> void:
	for i in 5:
		var pt := D.p(o, rng.randf_range(0.15, 0.85), rng.randf_range(0.15, 0.85))
		ci.draw_circle(pt, 1.4, Color(0.92, 0.86, 0.55))


static func _tufts(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator, n: int) -> void:
	for i in n:
		var pt := D.p(o, rng.randf_range(0.15, 0.85), rng.randf_range(0.15, 0.85))
		for dx in [-2.0, 0.0, 2.0]:
			ci.draw_line(pt, pt + Vector2(dx, -4), GRASS_DARK, 1.2, true)


## 물: 짙은 파랑 바탕 + 밝은 물결 몇 줄
static func _water(ci: CanvasItem, o: Vector2, rng: RandomNumberGenerator) -> void:
	D.ground(ci, o, WATER)
	for i in 7:
		var u := rng.randf_range(0.1, 0.8)
		var v := rng.randf_range(0.1, 0.9)
		var a := D.p(o, u, v)
		var b := D.p(o, u + 0.14, v)
		ci.draw_line(a, b, WATER_LIGHT, 1.4, true)


## 밭: 두렁(흙 테두리) 안에 고랑 줄
static func _farm(ci: CanvasItem, o: Vector2, crop: Color, along_u: bool) -> void:
	D.ground(ci, o, DIRT)
	D.flat(ci, o, 0.06, 0.06, 0.94, 0.94, 0, crop)
	var n := 9
	for i in n:
		var t := 0.06 + 0.88 * (i + 0.5) / n
		var a: Vector2
		var b: Vector2
		if along_u:
			a = D.p(o, 0.08, t)
			b = D.p(o, 0.92, t)
		else:
			a = D.p(o, t, 0.08)
			b = D.p(o, t, 0.92)
		ci.draw_line(a, b, D.shade(crop, 0.72), 2.0, true)
		ci.draw_line(a + Vector2(0, -1.5), b + Vector2(0, -1.5), D.shade(crop, 1.18), 1.0, true)


## 길 띠: dir 0 = u 방향, 1 = v 방향, 2 = 네거리. half = 띠 반폭(칸 비율)
static func _road_band(ci: CanvasItem, o: Vector2, dir: int, color: Color, half: float) -> void:
	var lo := 0.5 - half
	var hi := 0.5 + half
	if dir == 0 or dir == 2:
		D.flat(ci, o, -0.01, lo, 1.01, hi, 0, color)
	if dir == 1 or dir == 2:
		D.flat(ci, o, lo, -0.01, hi, 1.01, 0, color)
	# 수레바퀴 자국
	var rut := D.shade(color, 0.82)
	if dir == 0:
		for v in [0.43, 0.57]:
			ci.draw_line(D.p(o, 0, v), D.p(o, 1, v), rut, 1.0, true)
	elif dir == 1:
		for u in [0.43, 0.57]:
			ci.draw_line(D.p(o, u, 0), D.p(o, u, 1), rut, 1.0, true)


## 나무 다리: 물 위 널판 + 난간
static func _bridge(ci: CanvasItem, o: Vector2, along_u: bool) -> void:
	if along_u:
		D.box(ci, o, -0.01, 0.30, 1.01, 0.70, 0, 5, PLANK)
		for i in 10:
			var u := 0.05 + i * 0.1
			ci.draw_line(D.p(o, u, 0.30, 5), D.p(o, u, 0.70, 5), D.shade(PLANK, 0.75), 1.0, true)
		ci.draw_line(D.p(o, 0, 0.70, 9), D.p(o, 1, 0.70, 9), D.shade(PLANK, 0.6), 1.5, true)
	else:
		D.box(ci, o, 0.30, -0.01, 0.70, 1.01, 0, 5, PLANK)
		for i in 10:
			var v := 0.05 + i * 0.1
			ci.draw_line(D.p(o, 0.30, v, 5), D.p(o, 0.70, v, 5), D.shade(PLANK, 0.75), 1.0, true)
		ci.draw_line(D.p(o, 0.70, 0, 9), D.p(o, 0.70, 1, 9), D.shade(PLANK, 0.6), 1.5, true)
