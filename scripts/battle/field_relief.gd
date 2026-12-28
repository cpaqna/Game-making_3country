class_name FieldRelief
extends RefCounted
## 이 파일이 하는 일: 들판 전투 자리(FieldMap)의 땅 높이와 절벽을 만듭니다. (사용자 요청 2026-12-28: 산·언덕 근처는 큰 경사, 험지는 절벽)
##
##   1. 칸 지형(구릉·산)을 넓게 번지게 해 큰 비탈을 만들고, 험한 만큼 산줄기 무늬를 얹음 → 평지도 산 옆이면 기울어짐
##   2. 험한 곳은 층층이 끊어 계단처럼 만듦 → 층이 바뀌는 곳이 절벽
##   3. 길 둘레는 골짜기로 파고 완만하게. 군대가 진을 치는 양 끝에도 절벽을 두지 않음
##   4. 가파른 쪽은 한 방향뿐: 앞(front)으로는 절벽까지 떨어지고, 뒤로는 완만함 (한쪽만 가파른 지층 산처럼).
##      입체 화면이 늘 가파른 쪽을 보게 돌려 보여 주므로(IsoFieldTerrain) 산 뒤에 부대가 숨지 않음.
##      앞이 오른쪽 아래인지 왼쪽 위인지는 전장마다 반반 → 어느 편도 유리하지 않음
##   5. 절벽 때문에 두 진영이 끊기면 가운데에 고갯길을 냄. 어디서도 못 가는 자리는 막힌 땅으로 침
## 계산은 "앞 = 오른쪽 아래"로 돌려 놓은 배열로 하고 마지막에 되돌립니다 (180도 돌리기 = 배열 뒤집기).

const Kind := WorldTerrain.Kind


static func build(fm: FieldMap, seed_value: int) -> void:
	fm.front = 1 if posmod(seed_value, 2) == 0 else -1
	var kinds := fm.kinds.duplicate()
	if fm.front < 0:
		kinds.reverse()
	var w := fm.width + 1
	var h := fm.height + 1
	var ground := _corner_values(kinds, fm.width, fm.height, GameConfig.FIELD_KIND_HEIGHT)
	var rough := _corner_values(kinds, fm.width, fm.height, GameConfig.FIELD_KIND_ROUGH)
	for n in GameConfig.FIELD_RELIEF_BLUR:
		ground = _blur(ground, w, h)
		rough = _blur(rough, w, h)
	var ridge := FastNoiseLite.new()
	ridge.seed = seed_value + 29
	ridge.frequency = GameConfig.FIELD_RIDGE_FREQ
	var bump := FastNoiseLite.new()
	bump.seed = seed_value + 31
	bump.frequency = GameConfig.FIELD_BUMP_FREQ
	for i in w * h:
		var x := i % w
		var y := i / w
		var z := ground[i] + rough[i] * GameConfig.FIELD_RIDGE_HEIGHT * ridge.get_noise_2d(x, y)
		z = lerpf(z, _terrace(z), smoothstep(GameConfig.FIELD_TERRACE_ROUGH[0], GameConfig.FIELD_TERRACE_ROUGH[1], rough[i]))
		ground[i] = z + bump.get_noise_2d(x, y) * lerpf(2.0, 10.0, minf(rough[i], 1.0))
	if fm.road_dir != Vector2.ZERO:
		ground = _carve_road(ground, fm, w, h)
	var drop := _drop_limits(fm, w, h, false)
	var z1 := _limit(ground, drop, w, h)
	var cliff := _find_cliffs(z1, kinds, fm)
	if not _joined(cliff, fm):
		z1 = _limit(ground, _drop_limits(fm, w, h, true), w, h)
		cliff = _find_cliffs(z1, kinds, fm)
		_joined(cliff, fm)
	if fm.front < 0:
		z1.reverse()
		cliff.reverse()
	fm.heights = z1
	fm.cliff = cliff


## 칸 지형 값 → 모서리 값 (둘레 네 칸 평균)
static func _corner_values(kinds: PackedByteArray, tw: int, th: int, table: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize((tw + 1) * (th + 1))
	for y in th + 1:
		var y0 := maxi(y - 1, 0) * tw
		var y1 := mini(y, th - 1) * tw
		for x in tw + 1:
			var x0 := maxi(x - 1, 0)
			var x1 := mini(x, tw - 1)
			out[y * (tw + 1) + x] = (table[kinds[y0 + x0]] + table[kinds[y0 + x1]] + table[kinds[y1 + x0]] + table[kinds[y1 + x1]]) / 4.0
	return out


static func _blur(v: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var out := v.duplicate()
	for y in h:
		for x in w:
			var i := y * w + x
			out[i] = v[i] * 0.2 + (v[y * w + maxi(x - 1, 0)] + v[y * w + mini(x + 1, w - 1)]
					+ v[maxi(y - 1, 0) * w + x] + v[mini(y + 1, h - 1) * w + x]) * 0.2
	return out


## 층층이 끊기: 한 층(FIELD_TERRACE_STEP)의 대부분은 완만하고 마지막에 확 솟음
static func _terrace(z: float) -> float:
	var s := GameConfig.FIELD_TERRACE_STEP
	var n := floorf(z / s)
	var t := z / s - n
	return s * (n + lerpf(t * 0.35, 1.0, smoothstep(0.72, 0.90, t)))


## 길 둘레를 골짜기로: 길 위 높이는 산을 덜 타고 고르게, 멀어질수록 원래 높이
static func _carve_road(v: PackedFloat32Array, fm: FieldMap, w: int, h: int) -> PackedFloat32Array:
	var smooth := v
	for n in GameConfig.FIELD_ROAD_BLUR:
		smooth = _blur(smooth, w, h)
	var out := v.duplicate()
	for y in h:
		for x in w:
			var i := y * w + x
			var near := 1.0 - smoothstep(1.0, GameConfig.FIELD_VALLEY_WIDTH, road_distance(fm, Vector2(x, y)))
			if near > 0.0:
				out[i] = lerpf(v[i], minf(smooth[i] * GameConfig.FIELD_VALLEY_FLOOR, v[i]), near)
	return out


## 길 가운데 줄까지의 거리 (길이 전장 한가운데를 지나므로 180도 돌려도 같음)
static func road_distance(fm: FieldMap, p: Vector2) -> float:
	if fm.road_dir == Vector2.ZERO:
		return INF
	return absf((p - Vector2(fm.width, fm.height) / 2.0).dot(fm.road_dir.orthogonal()))


## 모서리마다 앞 이웃보다 얼마나 높을 수 있는지: 보통은 절벽까지, 길·진 치는 곳·(pass_road 면) 가운데 고갯길은 완만하게
static func _drop_limits(fm: FieldMap, w: int, h: int, pass_road: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	var camp := GameConfig.FIELD_CAMP_WIDTH
	for y in h:
		for x in w:
			var gentle := x <= camp or x >= fm.width - camp or road_distance(fm, Vector2(x, y)) < GameConfig.FIELD_ROAD_CLEAR \
					or (pass_road and absf(y - fm.height / 2.0) <= GameConfig.FIELD_ROAD_CLEAR)
			out[y * w + x] = GameConfig.FIELD_SLOPE_MAX if gentle else GameConfig.FIELD_CLIFF_MAX
	return out


## 기울기 막기 (깎기만 함): 앞으로 갈수록 오르는 비탈은 FIELD_BACK_SLOPE_MAX 까지, 앞으로 떨어지는 비탈은 drop 까지
static func _limit(src: PackedFloat32Array, drop: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var v := src.duplicate()
	var rise := GameConfig.FIELD_BACK_SLOPE_MAX
	for n in 40:
		var changed := false
		for y in h:
			for x in w:
				var i := y * w + x
				var top := v[i]
				if x > 0:
					top = minf(top, v[i - 1] + rise)
				if y > 0:
					top = minf(top, v[i - w] + rise)
				if top < v[i] - 0.01:
					v[i] = top
					changed = true
		for y in range(h - 1, -1, -1):
			for x in range(w - 1, -1, -1):
				var i := y * w + x
				var top := v[i]
				if x < w - 1:
					top = minf(top, v[i + 1] + minf(drop[i], drop[i + 1]))
				if y < h - 1:
					top = minf(top, v[i + w] + minf(drop[i], drop[i + w]))
				if top < v[i] - 0.01:
					v[i] = top
					changed = true
		if not changed:
			break
	return v


## 한 칸 안에서 FIELD_CLIFF_DROP 넘게 떨어지면 절벽 칸
static func _find_cliffs(v: PackedFloat32Array, kinds: PackedByteArray, fm: FieldMap) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(kinds.size())
	var w := fm.width + 1
	for i in kinds.size():
		if kinds[i] == Kind.WATER or kinds[i] == Kind.SEA:
			continue
		var c := (i / fm.width) * w + i % fm.width
		var d := maxf(maxf(v[c] - v[c + 1], v[c + w] - v[c + w + 1]), maxf(v[c] - v[c + w], v[c + 1] - v[c + w + 1]))
		out[i] = 1 if d > GameConfig.FIELD_CLIFF_DROP else 0
	return out


## 왼쪽 진영에서 오른쪽 진영까지 걸어갈 수 있는지. 갈 수 있으면 아무도 못 닿는 자리를 막힌 땅으로 표시함
static func _joined(cliff: PackedByteArray, fm: FieldMap) -> bool:
	if not cliff.has(1):
		return true
	var tw := fm.width
	var seen := PackedByteArray()
	seen.resize(cliff.size())
	var todo: Array[int] = [(fm.height / 2) * tw]
	seen[todo[0]] = 1
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var x := i % tw
		for j: int in [i - 1 if x > 0 else -1, i + 1 if x < tw - 1 else -1, i - tw, i + tw]:
			if j >= 0 and j < cliff.size() and seen[j] == 0 and cliff[j] == 0:
				seen[j] = 1
				todo.append(j)
	if seen[(fm.height / 2) * tw + tw - 1] == 0:
		return false
	for i in cliff.size():
		if seen[i] == 0:
			cliff[i] = 1
	return true
