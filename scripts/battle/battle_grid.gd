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

var cells := {}


## 전장에 있는 부대를 다시 담음. units 의 순번을 BattleUnit.slot 에 적어 둠 (쌍을 한 번만 보려고)
func rebuild(units: Array[BattleUnit]) -> void:
	cells.clear()
	for i in units.size():
		var u := units[i]
		u.slot = i
		if not u.is_on_field():
			continue
		var k := key(u.pos)
		if cells.has(k):
			cells[k].append(u)
		else:
			cells[k] = [u]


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
	var r := minf(CELL, max_r)
	while true:
		var best: BattleUnit = null
		var best_d := INF
		for e: BattleUnit in query(p, r):
			if e.side == side or not e.is_on_field():
				continue
			if filter.is_valid() and not filter.call(e):
				continue
			var d := p.distance_squared_to(e.pos)
			if d < best_d:
				best_d = d
				best = e
		# 네모 안에서 찾은 가장 가까운 부대가 반경 r 안이면 그 밖에 더 가까운 부대는 없음
		if best != null and best_d <= r * r:
			return best
		if r >= max_r:
			return best if best != null and best_d <= max_r * max_r else null
		r = minf(r * 2.0, max_r)
	return null
