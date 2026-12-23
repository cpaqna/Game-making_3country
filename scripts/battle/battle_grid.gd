class_name BattleGrid
extends RefCounted
## 이 파일이 하는 일: 전장의 십들을 칸 묶음(CELL 칸 크기)으로 나눠 담아 "가까운 부대 찾기"를 빠르게 합니다.
## (2026-12-18 모든 전투를 10인단으로 바꾸면서 부대 수가 10배가 되어, 모든 부대끼리 비교하면 너무 느림)
##
## 매 틱 rebuild 로 다시 담고(위치가 바뀌므로), query 로 어떤 점 둘레의 부대만 꺼내 봅니다.
## 멀리 있는 적은 nearest 가 반경을 두 배씩 넓히며 찾고, 그래도 없으면 부르는 쪽이 백인단 단위로 찾습니다.

const CELL := 2.0
const OFFSET := 1024  # 음수 좌표(전장 밖으로 나간 부대)도 담기 위한 밀어 두기
const ROW := 65536

var cells := {}  # 칸 번호 → 그 칸의 모든 부대
## 편마다 따로 담은 칸 묶음과, 그 편 부대가 있는 칸 범위 (2026-12-23 속도: 적만 보고, 적이 없는 곳은 건너뜀)
var side_cells: Array[Dictionary] = [{}, {}]
var side_min: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]
var side_max: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]


## 전장에 있는 부대를 다시 담음. units 의 순번을 BattleUnit.slot 에 적어 둠 (쌍을 한 번만 보려고)
func rebuild(units: Array[BattleUnit]) -> void:
	cells.clear()
	for side in 2:
		side_cells[side].clear()
		side_min[side] = Vector2i(1 << 30, 1 << 30)
		side_max[side] = Vector2i(-1, -1)
	var i := 0
	for u in units:
		u.slot = i
		i += 1
		if u.state == BattleUnit.State.GONE:
			continue
		var p := u.pos
		var cell := Vector2i(floori(p.x / CELL) + OFFSET, floori(p.y / CELL) + OFFSET)
		var k := cell.x + cell.y * ROW
		if cells.has(k):
			cells[k].append(u)
		else:
			cells[k] = [u]
		var side := u.side
		var mine := side_cells[side]
		if mine.has(k):
			mine[k].append(u)
		else:
			mine[k] = [u]
			side_min[side] = side_min[side].min(cell)
			side_max[side] = side_max[side].max(cell)


static func key(p: Vector2) -> int:
	return (floori(p.x / CELL) + OFFSET) + (floori(p.y / CELL) + OFFSET) * ROW


## p 둘레 r 칸(네모) 안 묶음의 부대들
func query(p: Vector2, r: float) -> Array:
	var out: Array = []
	var x0 := floori((p.x - r) / CELL) + OFFSET
	var x1 := floori((p.x + r) / CELL) + OFFSET
	var y0 := floori((p.y - r) / CELL) + OFFSET
	var y1 := floori((p.y + r) / CELL) + OFFSET
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var k := cx + cy * ROW
			if cells.has(k):
				out.append_array(cells[k])
	return out


## p 에서 가장 가까운, side 가 아닌 편의 부대 (max_r 칸 안. filter 가 있으면 그것도 맞아야 함). 없으면 null
func nearest(p: Vector2, side: int, max_r: float, filter: Callable = Callable()) -> BattleUnit:
	var foe := 1 - side
	var foes := side_cells[foe]
	if foes.is_empty():
		return null
	var lo := side_min[foe]
	var hi := side_max[foe]
	var check := filter.is_valid()
	var r := minf(CELL, max_r)
	while true:
		var best: BattleUnit = null
		var best_d := INF
		# 적이 있는 칸 범위와 겹치는 곳만 봄
		var x0 := maxi(floori((p.x - r) / CELL) + OFFSET, lo.x)
		var x1 := mini(floori((p.x + r) / CELL) + OFFSET, hi.x)
		var y0 := maxi(floori((p.y - r) / CELL) + OFFSET, lo.y)
		var y1 := mini(floori((p.y + r) / CELL) + OFFSET, hi.y)
		for cy in range(y0, y1 + 1):
			for k in range(x0 + cy * ROW, x1 + cy * ROW + 1):
				if not foes.has(k):
					continue
				for e: BattleUnit in foes[k]:
					var d := p.distance_squared_to(e.pos)
					if d < best_d and e.state != BattleUnit.State.GONE and (not check or filter.call(e)):
						best_d = d
						best = e
		# 네모 안에서 찾은 가장 가까운 부대가 반경 r 안이면 그 밖에 더 가까운 부대는 없음
		if best != null and best_d <= r * r:
			return best
		if r >= max_r:
			return best if best != null and best_d <= max_r * max_r else null
		r = minf(r * 2.0, max_r)
	return null
