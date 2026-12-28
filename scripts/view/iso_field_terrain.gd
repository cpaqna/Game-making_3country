class_name IsoFieldTerrain
extends Node2D
## 이 파일이 하는 일: 들판 전투 자리(FieldMap)의 땅을 높낮이가 있는 입체 지형으로 그립니다. (2026-12-28)
##
##   - 높이는 전투 계산과 같은 FieldMap.heights (1m = 그림 1픽셀쯤). 산 옆의 큰 비탈, 험지의 절벽(바위 벽)
##   - 땅은 늘 가파른 쪽(FieldMap.front)이 앞을 보게 놓음: 그 쪽이 왼쪽 위면 전장을 180도 돌려 그림(turned).
##     그러면 뒤로 가는 비탈은 완만해(FIELD_BACK_SLOPE_MAX) 산에 가려지는 땅이 없고, 절벽은 늘 벽면이 보임
##     → 땅은 한 장으로 깔고 부대는 그 위에 그리면 됨
##   - 모서리 색 = 둘레 네 칸 지형 색의 평균 × 빛(왼쪽 위에서 비춤) → 지형끼리 자연스럽게 이어짐
##   - 길은 땅을 따라 구부러지는 띠, 물 위에서는 나무 다리. 앞쪽 가장자리는 흙이 잘린 단면 (모형 전장처럼)
##   - 나무·바위·갈대는 props 노드(Y 정렬) 안에 세워, 부대와 앞뒤가 맞게 가려짐
## 전투가 열릴 때 한 번만 만들고, 그 뒤에는 그대로 다시 씁니다. 읽기만 하고 전장 데이터는 바꾸지 않습니다.
## 이 파일 안의 _kinds·_road·_cliff·_heights 는 돌려 놓은(화면 방향) 배열이고, 밖에서 부르는 함수는 모두 전장 좌표를 받습니다.

const Kind := WorldTerrain.Kind
const K := IsoSprites.K

## 지형별 색 (같은 순서), 바위가 드러난 높은 곳 색과 그 높이
const COLORS := [Color(0.16, 0.33, 0.48), Color(0.46, 0.58, 0.30), Color(0.56, 0.55, 0.33), Color(0.56, 0.51, 0.42),
	Color(0.31, 0.43, 0.22), Color(0.36, 0.45, 0.31), Color(0.22, 0.43, 0.57)]
const PEAK_COLOR := Color(0.70, 0.67, 0.61)
const PEAK_HEIGHT := 260.0
const ROAD := Color(0.66, 0.54, 0.37)
const PLANK := Color(0.54, 0.38, 0.22)
const CUT := Color(0.44, 0.33, 0.22)
## 앞쪽 단면이 가장 낮은 땅보다 이만큼 더 내려감
const BASE_DEPTH := 52.0
## 비탈 밝기: u 쪽(오른쪽 아래)으로 올라가는 비탈은 밝고 내려가는 비탈은 어두움
const LIGHT_U := 0.95
const LIGHT_V := 0.40
## 절벽: 바위 색, 세로로 갈라진 기둥 수(칸마다), 위에서 아래로 나눈 띠, 지층 한 켜의 두께(m)
const CLIFF := Color(0.60, 0.53, 0.45)
const CLIFF_COLUMNS := 6
const CLIFF_BANDS := 9
const CLIFF_STRATA := 11.0
const CLIFF_JAG := 5.0
## 절벽 칸의 단면: 앞쪽으로 이만큼(칸)은 윗땅이 이어지고, 여기서 뚝 떨어져 여기부터는 아랫땅 (비탈이 아니라 벽으로 보이게)
const CLIFF_EDGE := 0.42
const CLIFF_FOOT := 0.80
## 길 띠의 가로 단면: [가운데에서 거리(칸), 밝기, 불투명도] — 가장자리는 옅게, 바퀴 자국은 어둡게
const ROAD_PROFILE := [[-0.36, 1.0, 0.0], [-0.25, 1.0, 1.0], [-0.14, 1.0, 1.0], [-0.10, 0.82, 1.0], [-0.06, 1.0, 1.0],
	[0.06, 1.0, 1.0], [0.10, 0.82, 1.0], [0.14, 1.0, 1.0], [0.25, 1.0, 1.0], [0.36, 1.0, 0.0]]
const ROAD_STEP := 0.25
## 바탕 그림을 이만큼 안쪽에서 오려 씀 (가장자리의 투명한 색이 섞여 칸 선이 보이지 않게)
const UV_INSET := 0.06
## 부대가 선 숲은 이만큼 비쳐 보임
const PROP_FADE := 0.45
## 마우스 아래 땅을 찾을 때 훑는 간격 (칸)
const PICK_STEP := 0.06
const PROP_JITTER := 0.4
## 산과 들의 나무가 무리 지어 자라는 무늬의 촘촘함
const GROVE_FREQ := 0.09

var fm: FieldMap
## 나무·바위를 넣을 Y 정렬 노드 (부대와 같은 부모)
var prop_parent: Node2D
## 전장을 180도 돌려 그리는지 (IsoTroop 이 바라보는 방향도 돌림)
var turned := false
var _heights := PackedFloat32Array()  # 모서리 (가로+1)×(세로+1)
var _kinds := PackedByteArray()
var _road := PackedByteArray()
var _cliff := PackedByteArray()
var _base_z := 0.0
var _top_z := 0.0
var _mesh: ArrayMesh
var _props := {}  # 칸 번호 → Sprite2D
var _faded := {}
# 그물을 만드는 동안 쓰는 배열
var _verts := PackedVector2Array()
var _uvs := PackedVector2Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()


## 이 전장의 땅을 만듦 (그림 묶음이 준비된 뒤에 부름)
func build(p_fm: FieldMap) -> void:
	clear()
	fm = p_fm
	turned = fm.front < 0
	_heights = fm.heights.duplicate()
	_kinds = fm.kinds.duplicate()
	_road = fm.road.duplicate()
	_cliff = fm.cliff.duplicate()
	if turned:
		_heights.reverse()
		_kinds.reverse()
		_road.reverse()
		_cliff.reverse()
	_base_z = -BASE_DEPTH
	_top_z = 0.0
	for z in _heights:
		_base_z = minf(_base_z, z - BASE_DEPTH)
		_top_z = maxf(_top_z, z)
	_verts.clear()
	_uvs.clear()
	_colors.clear()
	_index.clear()
	_add_ground()
	_add_cut()
	if fm.road_dir != Vector2.ZERO:
		_add_road()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _index
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_add_props()
	queue_redraw()


func clear() -> void:
	for i: int in _props:
		_props[i].queue_free()
	_props.clear()
	_faded.clear()
	_mesh = null
	fm = null
	queue_redraw()


func _draw() -> void:
	if _mesh != null:
		draw_mesh(_mesh, IsoAtlas.texture)


# ─────────────────────────────────────────────
# 좌표
# ─────────────────────────────────────────────

## 전장 좌표 ↔ 화면 방향으로 돌려 놓은 좌표 (돌리기는 두 번 하면 제자리라 같은 함수)
func turn(p: Vector2) -> Vector2:
	return Vector2(fm.width, fm.height) - p if turned else p


## 전장 좌표(칸 단위) → 높이를 뺀 그림 좌표 (Y 정렬에 쓰는 발밑 자리)
func flat_pos(p: Vector2) -> Vector2:
	return _flat(turn(p))


static func _flat(v: Vector2) -> Vector2:
	return IsoTroop.iso_vec(v.x, v.y)


## 전장 좌표의 땅 높이
func height_at(p: Vector2) -> float:
	return fm.height_at(p) if fm != null else 0.0


## 땅 위 한 점의 그림 좌표
func ground_pos(p: Vector2) -> Vector2:
	return flat_pos(p) + Vector2(0, -height_at(p))


## 그림 좌표 → 전장 좌표 (높이를 몇 번 고쳐 가며 찾음)
func field_at(stage_pt: Vector2) -> Vector2:
	# 앞(높은 b)에서 뒤로 훑어, 땅이 그 점을 처음으로 가리는 자리 = 눈에 보이는 땅 (비탈·절벽에서도 맞음)
	var a := stage_pt.x / (IsoDraw.W * 0.5)
	var b0 := stage_pt.y / (IsoDraw.H * 0.5)
	var b := b0 + _top_z / (IsoDraw.H * 0.5)
	while b > b0 + _base_z / (IsoDraw.H * 0.5):
		var p := turn(Vector2((a + b) * 0.5, (b - a) * 0.5))
		if b * IsoDraw.H * 0.5 - height_at(p) <= stage_pt.y:
			return p
		b -= PICK_STEP
	return turn(Vector2((a + b0) * 0.5, (b0 - a) * 0.5))


# ─────────────────────────────────────────────
# 땅 그물 (여기부터는 돌려 놓은 좌표)
# ─────────────────────────────────────────────

## 모서리 (x, y) 를 둘러싼 네 칸 번호 (가장자리에서는 안쪽 칸을 거듭 셈)
func _around(x: int, y: int) -> Array[int]:
	var x0 := clampi(x - 1, 0, fm.width - 1)
	var x1 := clampi(x, 0, fm.width - 1)
	var y0 := clampi(y - 1, 0, fm.height - 1)
	var y1 := clampi(y, 0, fm.height - 1)
	return [y0 * fm.width + x0, y0 * fm.width + x1, y1 * fm.width + x0, y1 * fm.width + x1]

func _corner(x: int, y: int) -> Vector2:
	return _flat(Vector2(x, y)) + Vector2(0, -_heights[y * (fm.width + 1) + x])


## 모서리 색: 둘레 지형 색 평균 × 비탈 밝기
func _corner_color(x: int, y: int) -> Color:
	var c := Color(0, 0, 0)
	for i in _around(x, y):
		c += COLORS[_kinds[i]]
	c /= 4.0
	var w := fm.width + 1
	c = c.lerp(PEAK_COLOR, clampf(_heights[y * w + x] / PEAK_HEIGHT, 0.0, 1.0) * 0.6)
	var du := (_heights[y * w + mini(x + 1, w - 1)] - _heights[y * w + maxi(x - 1, 0)]) / (IsoDraw.H)
	var dv := (_heights[mini(y + 1, fm.height) * w + x] - _heights[maxi(y - 1, 0) * w + x]) / (IsoDraw.H)
	var grain := 1.0 + (IsoSprites.tile_hash(x + 31, y + 17) - 0.5) * 0.10
	c = IsoDraw.shade(c, clampf(1.0 + du * LIGHT_U + dv * LIGHT_V, 0.55, 1.5) * grain)
	c.a = 1.0
	return c


func _add_ground() -> void:
	var tex := IsoAtlas.texture.get_size()
	for y in fm.height:
		for x in fm.width:
			var k := _kinds[y * fm.width + x]
			if _cliff[y * fm.width + x] == 1:
				_add_cliff(x, y)
				continue
			var wet := k == Kind.WATER or k == Kind.SEA
			var art := K.FIELD_WATER if wet else (K.FIELD_LAND_0 if IsoSprites.tile_hash(x, y) < 0.5 else K.FIELD_LAND_1)
			var o := IsoAtlas.region(art).position + IsoDraw.GROUND_CENTER
			var at := _verts.size()
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				_verts.append(_corner(x + c.x, y + c.y))
				_uvs.append(IsoDraw.p(o, lerpf(UV_INSET, 1.0 - UV_INSET, c.x), lerpf(UV_INSET, 1.0 - UV_INSET, c.y)) / tex)
				_colors.append(_corner_color(x + c.x, y + c.y))
			# 가운데 점을 두어 세모 네 개로 (비탈이 한쪽 대각선으로 꺾여 보이지 않게)
			_verts.append((_verts[at] + _verts[at + 1] + _verts[at + 2] + _verts[at + 3]) / 4.0)
			_uvs.append(o / tex)
			_colors.append((_colors[at] + _colors[at + 1] + _colors[at + 2] + _colors[at + 3]) / 4.0)
			for j in 4:
				_index.append_array([at + j, at + (j + 1) % 4, at + 4])


## 절벽 칸: 윗땅이 조금 이어지다 뚝 떨어지는 바위 벽. 세로로 갈라진 기둥 × 높이마다 색이 다른 지층(이웃 절벽과 이어짐)
func _add_cliff(x: int, y: int) -> void:
	var w := fm.width + 1
	var c := y * w + x
	var fall_x := _heights[c] + _heights[c + w] - _heights[c + 1] - _heights[c + w + 1]
	var fall_y := _heights[c] + _heights[c + 1] - _heights[c + w] - _heights[c + w + 1]
	var along_x := fall_y >= fall_x  # 절벽 줄이 x 방향으로 뻗음 (앞 = y 쪽)
	var light := 0.98 if along_x else 0.70  # 왼쪽 아래를 보는 벽은 밝고 오른쪽 아래를 보는 벽은 어두움
	# 바탕을 먼저 깔아 옆 칸과의 틈을 막음
	var base := IsoDraw.shade(CLIFF, light * 0.7)
	_plain_quad([_corner(x, y), _corner(x + 1, y), _corner(x + 1, y + 1), _corner(x, y + 1)], [base, base, base, base])
	var quad: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var back := _corner_color(x, y).lerp(_corner_color(x + 1, y) if along_x else _corner_color(x, y + 1), 0.5)
	var fore := _corner_color(x, y + 1).lerp(_corner_color(x + 1, y + 1), 0.5) if along_x else _corner_color(x + 1, y).lerp(_corner_color(x + 1, y + 1), 0.5)
	var strip := CLIFF_BANDS + 2  # 윗땅 한 줄 + 벽 + 아랫땅 한 줄
	for i in CLIFF_COLUMNS:
		var col := IsoSprites.tile_hash(x * CLIFF_COLUMNS + i + (0 if along_x else 977), y * CLIFF_COLUMNS + (0 if along_x else i))
		for j in strip:
			var pts := []
			var colors := []
			for q in quad:
				var s := float(i + q.x) / CLIFF_COLUMNS
				var row := j + q.y
				var t := 0.0 if row == 0 else (1.0 if row == strip else lerpf(CLIFF_EDGE, CLIFF_FOOT, float(row - 1) / CLIFF_BANDS))
				var p := _cliff_point(x, y, s, t, along_x)
				pts.append(Vector2(p.x, p.y))
				if j == 0:
					colors.append(back.lightened(0.06 * q.y))
				elif j == strip - 1:
					colors.append(IsoDraw.shade(fore, 0.78 if q.y == 0 else 1.0))  # 벽 바로 밑은 그늘
				else:
					var layer := IsoSprites.tile_hash(floori(p.z / CLIFF_STRATA), 41)
					var c1 := IsoDraw.shade(CLIFF, light * (0.78 + 0.20 * layer + 0.24 * col) * lerpf(1.10, 0.80, float(j) / strip))
					colors.append(c1)
			_plain_quad(pts, colors)


## 절벽 칸의 한 점 (s = 옆으로, t = 위에서 아래로, 0~1) → (그림 x, 그림 y, 땅 높이).
## 위아래 가장자리는 이웃 땅과 꼭 맞고, 옆 가장자리는 이웃 절벽 칸과 같은 단면이라 이어짐
func _cliff_point(x: int, y: int, s: float, t: float, along_x: bool) -> Vector3:
	var w := fm.width + 1
	var c := y * w + x
	var top := lerpf(_heights[c], _heights[c + 1] if along_x else _heights[c + w], s)
	var low := lerpf(_heights[c + w] if along_x else _heights[c + 1], _heights[c + w + 1], s)
	var z := lerpf(top, low, clampf((t - CLIFF_EDGE) / (CLIFF_FOOT - CLIFF_EDGE), 0.0, 1.0))
	var g := Vector2(x + s, y + t) if along_x else Vector2(x + t, y + s)
	var p := _flat(g) + Vector2(0, -z)
	if t > 0.0 and t < 1.0:
		p += Vector2(0.4, 1.0) * (IsoSprites.tile_hash(roundi(g.x * 24.0), roundi(g.y * 24.0)) - 0.5) * CLIFF_JAG
	return Vector3(p.x, p.y, z)


## 앞쪽 두 가장자리의 흙 단면
func _add_cut() -> void:
	for x in fm.width:
		_cut_quad(Vector2i(x, fm.height), Vector2i(x + 1, fm.height), IsoDraw.SHADE_LEFT)
	for y in fm.height:
		_cut_quad(Vector2i(fm.width, y), Vector2i(fm.width, y + 1), IsoDraw.SHADE_RIGHT)


func _cut_quad(a: Vector2i, b: Vector2i, light: float) -> void:
	var top := IsoDraw.shade(CUT, light)
	var low := IsoDraw.shade(CUT, light * 0.6)
	_plain_quad([_corner(a.x, a.y), _corner(b.x, b.y), _flat(b) + Vector2(0, -_base_z), _flat(a) + Vector2(0, -_base_z)], [top, top, low, low])


## 무늬 없는 네모 하나
func _plain_quad(pts: Array, colors: Array) -> void:
	var uv := (IsoAtlas.region(K.FIELD_PLAIN).position + IsoDraw.GROUND_CENTER) / IsoAtlas.texture.get_size()
	var at := _verts.size()
	for j in 4:
		_verts.append(pts[j])
		_uvs.append(uv)
		_colors.append(colors[j])
	_index.append_array([at, at + 1, at + 2, at, at + 2, at + 3])


## 길 띠: 전장 가운데를 지나는 줄을 짧게 끊어 땅 높이를 따라 붙임. 물 위는 나무 다리
func _add_road() -> void:
	var center := Vector2(fm.width, fm.height) * 0.5
	var dir := fm.road_dir
	var across := dir.orthogonal()
	var area := Rect2(Vector2.ZERO, Vector2(fm.width, fm.height))
	var n := ceili(area.size.length() / ROAD_STEP)
	for i in range(-n, n):
		var a := center + dir * i * ROAD_STEP
		var b := a + dir * ROAD_STEP
		if not (area.grow(-0.3).has_point(a) and area.grow(-0.3).has_point(b)):
			continue
		var k := fm.kind_at(turn(a))
		var bridge := k == Kind.WATER or k == Kind.SEA
		var base := PLANK if bridge else ROAD
		if bridge and posmod(i, 2) == 0:
			base = IsoDraw.shade(PLANK, 0.86)  # 널판 이음매
		for j in ROAD_PROFILE.size() - 1:
			var p0: Array = ROAD_PROFILE[j]
			var p1: Array = ROAD_PROFILE[j + 1]
			var c0 := IsoDraw.shade(base, 1.0 if bridge else p0[1])
			var c1 := IsoDraw.shade(base, 1.0 if bridge else p1[1])
			c0.a = p0[2]
			c1.a = p1[2]
			_plain_quad([_road_pos(a + across * p0[0], bridge), _road_pos(b + across * p0[0], bridge),
				_road_pos(b + across * p1[0], bridge), _road_pos(a + across * p1[0], bridge)], [c0, c0, c1, c1])


func _road_pos(p: Vector2, bridge: bool) -> Vector2:
	var z := height_at(turn(p))
	return _flat(p) + Vector2(0, -maxf(z, -2.0) if bridge else -z)


# ─────────────────────────────────────────────
# 나무·바위
# ─────────────────────────────────────────────

func _add_props() -> void:
	var grove := FastNoiseLite.new()
	grove.seed = int(fm.origin.x * 31.0 + fm.origin.y * 17.0)
	grove.frequency = GROVE_FREQ
	for i in _kinds.size():
		var x := i % fm.width
		var y := i / fm.width
		var art := _prop_kind(_kinds[i], IsoSprites.tile_hash(x, y), grove.get_noise_2d(x, y),
				(x > 0 and _cliff[i - 1] == 1) or (y > 0 and _cliff[i - fm.width] == 1)) if _road[i] == 0 and _cliff[i] == 0 else -1
		if art < 0:
			continue
		var s := Sprite2D.new()
		s.texture = IsoAtlas.texture
		s.region_enabled = true
		s.region_rect = IsoAtlas.region(art)
		s.centered = false
		s.flip_h = IsoSprites.tile_hash(x + 7, y + 3) < 0.5
		# 칸마다 자리를 조금 흩뜨려 줄 맞춘 것처럼 보이지 않게
		var c := Vector2(x + 0.5, y + 0.5) + Vector2(IsoSprites.tile_hash(x + 5, y) - 0.5, IsoSprites.tile_hash(x, y + 5) - 0.5) * PROP_JITTER
		s.position = _flat(c)
		s.offset = -IsoDraw.GROUND_CENTER + Vector2(0, -height_at(turn(c)))
		prop_parent.add_child(s)
		_props[_kinds.size() - 1 - i if turned else i] = s  # 전장 칸 번호로 기억


## 지형 → 그 위에 세울 물건 (없으면 -1). h = 칸마다 늘 같은 0~1 값, grove = 나무가 모여 자라는 무늬 (-1~1), foot = 절벽 바로 밑
static func _prop_kind(kind: int, h: float, grove: float, foot: bool) -> int:
	if foot:
		return K.ROCKS_1 if h < 0.55 else (K.ROCKS_0 if h < 0.8 else -1)  # 벽에서 굴러떨어진 바위
	match kind:
		Kind.FOREST:
			return K.TREES_0 + mini(int(h * 3.0), 2)
		Kind.PLAIN:
			return K.TREES_3 if h > 0.97 or (grove > 0.35 and h > 0.75) else -1
		Kind.HILLS:
			return K.ROCKS_0 if h < 0.05 else (K.TREES_3 if grove > 0.15 and h > 0.45 else -1)
		Kind.MOUNTAIN:
			if grove > 0.08:
				return K.TREES_0 + mini(int(h * 4.0), 1) if h < 0.75 else -1
			return K.ROCKS_0 if h < 0.10 else (K.ROCKS_1 if h < 0.17 else -1)
		Kind.MARSH:
			return K.REEDS if h < 0.6 else -1
	return -1


## 부대가 선 칸의 나무를 비쳐 보이게 (cells = 칸 번호 → true)
func fade_props(cells: Dictionary) -> void:
	for i: int in _faded.keys():
		if not cells.has(i):
			_props[i].modulate.a = 1.0
			_faded.erase(i)
	for i: int in cells:
		if _props.has(i) and not _faded.has(i):
			_props[i].modulate.a = PROP_FADE
			_faded[i] = true
