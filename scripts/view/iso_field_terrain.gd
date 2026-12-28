class_name IsoFieldTerrain
extends Node2D
## 이 파일이 하는 일: 들판 전투 자리(FieldMap)의 땅을 높낮이가 있는 입체 지형으로 그립니다. (2026-12-28)
##
##   - 칸 모서리마다 높이를 정함: 구릉은 조금, 산은 높게, 물은 낮게. 이웃끼리 평균을 내 부드러운 비탈로 만들고
##     비탈 기울기를 MAX_STEP 으로 막음 → 산 뒤의 땅이 산에 가려지지 않아, 땅은 한 장으로 깔고 부대는 그 위에 그리면 됨
##   - 모서리 색 = 둘레 네 칸 지형 색의 평균 × 빛(왼쪽 위에서 비춤) → 지형끼리 자연스럽게 이어짐
##   - 길은 땅을 따라 구부러지는 띠, 물 위에서는 나무 다리. 앞쪽 가장자리는 흙이 잘린 단면 (모형 전장처럼)
##   - 나무·바위·갈대는 props 노드(Y 정렬) 안에 세워, 부대와 앞뒤가 맞게 가려짐
## 전투가 열릴 때 한 번만 만들고, 그 뒤에는 그대로 다시 씁니다. 높이는 화면용일 뿐 전투 계산(FieldMap.damage_mult)과 무관합니다.

const Kind := WorldTerrain.Kind
const K := IsoSprites.K

## 지형별 높이 (그림 픽셀, WorldTerrain.Kind 순서: 바다, 평지, 구릉, 산, 숲, 늪, 강·호수)와 칸마다 들쭉날쭉한 정도
const HEIGHTS := [-16.0, 0.0, 34.0, 96.0, 3.0, -5.0, -14.0]
const ROUGH := [0.0, 3.0, 12.0, 40.0, 4.0, 1.0, 0.0]
## 길이 산을 지날 때의 가장 높은 높이 (고갯길), 높이를 부드럽게 하는 횟수
const ROAD_MAX_HEIGHT := 26.0
const SMOOTH_PASSES := 2
## 이웃 모서리끼리 가장 큰 높이 차이 (마름모 반 높이 32 보다 작아야 뒤 비탈이 가려지지 않음)
const MAX_STEP := 25.0
## 지형별 색 (같은 순서), 바위가 드러난 높은 곳 색과 그 높이
const COLORS := [Color(0.16, 0.33, 0.48), Color(0.46, 0.58, 0.30), Color(0.56, 0.55, 0.33), Color(0.56, 0.51, 0.42),
	Color(0.31, 0.43, 0.22), Color(0.36, 0.45, 0.31), Color(0.22, 0.43, 0.57)]
const PEAK_COLOR := Color(0.70, 0.67, 0.61)
const PEAK_HEIGHT := 150.0
const ROAD := Color(0.66, 0.54, 0.37)
const PLANK := Color(0.54, 0.38, 0.22)
const CUT := Color(0.44, 0.33, 0.22)
## 앞쪽 단면이 내려가는 바닥 높이
const BASE_Z := -52.0
## 비탈 밝기: u 쪽(오른쪽 아래)으로 올라가는 비탈은 밝고 내려가는 비탈은 어두움
const LIGHT_U := 0.95
const LIGHT_V := 0.40
## 길 띠의 가로 단면: [가운데에서 거리(칸), 밝기, 불투명도] — 가장자리는 옅게, 바퀴 자국은 어둡게
const ROAD_PROFILE := [[-0.36, 1.0, 0.0], [-0.25, 1.0, 1.0], [-0.14, 1.0, 1.0], [-0.10, 0.82, 1.0], [-0.06, 1.0, 1.0],
	[0.06, 1.0, 1.0], [0.10, 0.82, 1.0], [0.14, 1.0, 1.0], [0.25, 1.0, 1.0], [0.36, 1.0, 0.0]]
const ROAD_STEP := 0.25
## 바탕 그림을 이만큼 안쪽에서 오려 씀 (가장자리의 투명한 색이 섞여 칸 선이 보이지 않게)
const UV_INSET := 0.06
## 부대가 선 숲은 이만큼 비쳐 보임
const PROP_FADE := 0.45
const PROP_JITTER := 0.4

var fm: FieldMap
## 나무·바위를 넣을 Y 정렬 노드 (부대와 같은 부모)
var prop_parent: Node2D
var _heights := PackedFloat32Array()  # 모서리 (가로+1)×(세로+1)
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
	_make_heights()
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

## 전장 좌표(칸 단위) → 높이를 뺀 그림 좌표 (Y 정렬에 쓰는 발밑 자리)
static func flat_pos(p: Vector2) -> Vector2:
	return IsoTroop.iso_vec(p.x, p.y)


## 전장 좌표의 땅 높이 (모서리 네 개 사이를 이음)
func height_at(p: Vector2) -> float:
	if fm == null:
		return 0.0
	var x := clampf(p.x, 0.0, fm.width - 0.001)
	var y := clampf(p.y, 0.0, fm.height - 0.001)
	var i := int(y) * (fm.width + 1) + int(x)
	var fx := x - int(x)
	var fy := y - int(y)
	return lerpf(lerpf(_heights[i], _heights[i + 1], fx), lerpf(_heights[i + fm.width + 1], _heights[i + fm.width + 2], fx), fy)


## 땅 위 한 점의 그림 좌표
func ground_pos(p: Vector2) -> Vector2:
	return flat_pos(p) + Vector2(0, -height_at(p))


## 그림 좌표 → 전장 좌표 (높이를 몇 번 고쳐 가며 찾음)
func field_at(stage_pt: Vector2) -> Vector2:
	var p := Vector2.ZERO
	var h := 0.0
	for i in 8:
		var a := stage_pt.x / (IsoDraw.W * 0.5)
		var b := (stage_pt.y + h) / (IsoDraw.H * 0.5)
		p = Vector2((a + b) * 0.5, (b - a) * 0.5)
		h = lerpf(h, height_at(p), 0.7)
	return p


# ─────────────────────────────────────────────
# 높이
# ─────────────────────────────────────────────

func _make_heights() -> void:
	var w := fm.width + 1
	var h := fm.height + 1
	_heights.resize(w * h)
	for y in h:
		for x in w:
			var total := 0.0
			for c in _around(x, y):
				total += _tile_height(c)
			_heights[y * w + x] = total / 4.0
	for n in SMOOTH_PASSES:
		var old := _heights.duplicate()
		for y in h:
			for x in w:
				var side := old[y * w + maxi(x - 1, 0)] + old[y * w + mini(x + 1, w - 1)] \
						+ old[maxi(y - 1, 0) * w + x] + old[mini(y + 1, h - 1) * w + x]
				_heights[y * w + x] = old[y * w + x] * 0.5 + side * 0.125
	# 기울기 막기: 낮은 이웃보다 MAX_STEP 넘게 높으면 깎음 (앞에서 뒤로, 뒤에서 앞으로 한 번씩이면 모두 지켜짐)
	for y in h:
		for x in w:
			var i := y * w + x
			if x > 0:
				_heights[i] = minf(_heights[i], _heights[i - 1] + MAX_STEP)
			if y > 0:
				_heights[i] = minf(_heights[i], _heights[i - w] + MAX_STEP)
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if x < w - 1:
				_heights[i] = minf(_heights[i], _heights[i + 1] + MAX_STEP)
			if y < h - 1:
				_heights[i] = minf(_heights[i], _heights[i + w] + MAX_STEP)


func _tile_height(i: int) -> float:
	var k := fm.kinds[i]
	var z: float = HEIGHTS[k] + (IsoSprites.tile_hash(i % fm.width, i / fm.width) - 0.5) * 2.0 * ROUGH[k]
	return minf(z, ROAD_MAX_HEIGHT) if fm.road[i] == 1 else z


## 모서리 (x, y) 를 둘러싼 네 칸 번호 (가장자리에서는 안쪽 칸을 거듭 셈)
func _around(x: int, y: int) -> Array[int]:
	var x0 := clampi(x - 1, 0, fm.width - 1)
	var x1 := clampi(x, 0, fm.width - 1)
	var y0 := clampi(y - 1, 0, fm.height - 1)
	var y1 := clampi(y, 0, fm.height - 1)
	return [y0 * fm.width + x0, y0 * fm.width + x1, y1 * fm.width + x0, y1 * fm.width + x1]


# ─────────────────────────────────────────────
# 땅 그물
# ─────────────────────────────────────────────

func _corner(x: int, y: int) -> Vector2:
	return flat_pos(Vector2(x, y)) + Vector2(0, -_heights[y * (fm.width + 1) + x])


## 모서리 색: 둘레 지형 색 평균 × 비탈 밝기
func _corner_color(x: int, y: int) -> Color:
	var c := Color(0, 0, 0)
	for i in _around(x, y):
		c += COLORS[fm.kinds[i]]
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
			var k := fm.kinds[y * fm.width + x]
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


## 앞쪽 두 가장자리의 흙 단면
func _add_cut() -> void:
	for x in fm.width:
		_cut_quad(Vector2i(x, fm.height), Vector2i(x + 1, fm.height), IsoDraw.SHADE_LEFT)
	for y in fm.height:
		_cut_quad(Vector2i(fm.width, y), Vector2i(fm.width, y + 1), IsoDraw.SHADE_RIGHT)


func _cut_quad(a: Vector2i, b: Vector2i, light: float) -> void:
	var top := IsoDraw.shade(CUT, light)
	var low := IsoDraw.shade(CUT, light * 0.6)
	_plain_quad([_corner(a.x, a.y), _corner(b.x, b.y), flat_pos(b) + Vector2(0, -BASE_Z), flat_pos(a) + Vector2(0, -BASE_Z)], [top, top, low, low])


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
		var k := fm.kind_at(a)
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
	return flat_pos(p) + Vector2(0, -maxf(height_at(p), 0.0)) if bridge else ground_pos(p)


# ─────────────────────────────────────────────
# 나무·바위
# ─────────────────────────────────────────────

func _add_props() -> void:
	for i in fm.kinds.size():
		var x := i % fm.width
		var y := i / fm.width
		var art := _prop_kind(fm.kinds[i], IsoSprites.tile_hash(x, y)) if fm.road[i] == 0 else -1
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
		s.position = flat_pos(c)
		s.offset = -IsoDraw.GROUND_CENTER + Vector2(0, -height_at(c))
		prop_parent.add_child(s)
		_props[i] = s


## 지형 → 그 위에 세울 물건 (없으면 -1). h = 칸마다 늘 같은 0~1 값
static func _prop_kind(kind: int, h: float) -> int:
	match kind:
		Kind.FOREST:
			return K.TREES_0 + mini(int(h * 3.0), 2)
		Kind.PLAIN:
			return K.TREES_3 if h > 0.95 else -1
		Kind.HILLS:
			return K.ROCKS_0 if h < 0.10 else (K.TREES_3 if h > 0.80 else -1)
		Kind.MOUNTAIN:
			return K.ROCKS_0 if h < 0.25 else (K.ROCKS_1 if h < 0.45 else (K.TREES_1 if h > 0.80 else -1))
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
