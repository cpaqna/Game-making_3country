class_name BattleSpace
extends RefCounted
## 이 파일이 하는 일: 전장의 자리 계산 — 십들이 움직이는 순서, 가장 가까운 적 찾기, 서로 밀어내기.
## (2026-12-18 모든 전투를 10인단으로: Battle 에서 떼어 냄. 부대 수가 많아 칸 묶음 BattleGrid 를 씀)


## 이번 틱에 십들이 판단·움직이는 순서: 섞음 (목록 앞쪽 편이 늘 먼저 움직여 생기는 치우침을 없앰. world.rng 라 재현됨)
static func turn_order(b: Battle) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = b.units.duplicate()
	var rng := b.world.rng
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp: BattleUnit = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## 조건에 맞는 가장 가까운 적: 가까이는 칸 묶음(BattleGrid)으로, 멀면 백인단 단위로 찾음
static func find_enemy(b: Battle, u: BattleUnit, filter: Callable) -> BattleUnit:
	# 가장 가까운 적 백인단(십들의 가운데)이 가까울 때만 칸 묶음으로 자세히 찾음
	var dc := INF
	for c in b.companies:
		if c.side != u.side and c.is_on_field():
			dc = minf(dc, u.pos.distance_squared_to(c.pos))
	if dc <= GameConfig.GRID_SEARCH * GameConfig.GRID_SEARCH:
		var e := b.grid.nearest(u.pos, u.side, sqrt(dc) + GameConfig.SQUAD_GAP * GameConfig.SQUAD_ROW, filter)
		if e != null:
			return e
	var best: BattleUnit = null
	var best_d := INF
	for c in b.companies:
		if c.side == u.side or not c.is_on_field() or u.pos.distance_squared_to(c.pos) >= best_d:
			continue
		for sq: BattleUnit in c.squads:
			if sq.is_on_field() and (not filter.is_valid() or filter.call(sq)):
				var d := u.pos.distance_squared_to(sq.pos)
				if d < best_d:
					best_d = d
					best = sq
	return best


## 아군끼리 겹치지 않게 살짝 밀어냄 (적끼리도 ENEMY_SPACING 까지)
## 모든 쌍의 밀림을 지금 자리로 한꺼번에 계산한 뒤 더함 (차례로 밀면 먼저 계산되는 편이 유리해짐)
static func separate(b: Battle) -> void:
	b.grid.rebuild(b.units)
	var n := b.units.size()
	var shift := PackedVector2Array()
	shift.resize(n)
	# [속도] 자리·편·성벽 위 여부를 배열로 꺼내 두고, 가까운 칸 묶음을 바로 훑음 (2026-12-23)
	var pos := PackedVector2Array(); pos.resize(n)
	for i in n:
		pos[i] = b.units[i].pos
	var friend_gap := GameConfig.UNIT_SPACING
	var enemy_gap := GameConfig.ENEMY_SPACING
	var reach := maxf(friend_gap, enemy_gap)
	var reach_sq := reach * reach
	var cells := b.grid.cells
	for a in b.units:
		if a.state == BattleUnit.State.GONE:
			continue
		var slot := a.slot
		var p := pos[slot]
		var side := a.side
		var x0 := floori((p.x - reach) / BattleGrid.CELL) + BattleGrid.OFFSET
		var x1 := floori((p.x + reach) / BattleGrid.CELL) + BattleGrid.OFFSET
		var y0 := floori((p.y - reach) / BattleGrid.CELL) + BattleGrid.OFFSET
		var y1 := floori((p.y + reach) / BattleGrid.CELL) + BattleGrid.OFFSET
		for cy in range(y0, y1 + 1):
			for k in range(x0 + cy * BattleGrid.ROW, x1 + cy * BattleGrid.ROW + 1):
				if not cells.has(k):
					continue
				for o: BattleUnit in cells[k]:
					var other := o.slot
					if other <= slot:
						continue
					var d := pos[other] - p
					if d.length_squared() > reach_sq:
						continue
					if o.side != side and o.on_wall != a.on_wall:
						continue
					var gap := friend_gap if o.side == side else enemy_gap
					var dist := d.length()
					if dist >= gap:
						continue
					# 완전히 겹치면 순번으로 위아래를 정함
					var dir := d / dist if dist > 0.001 else Vector2.DOWN
					var push := dir * (gap - dist) * 0.5
					shift[slot] -= push
					shift[other] += push
	var bottom := b.height - 0.5
	for u in b.units:
		var q := u.pos + shift[u.slot]
		q.y = clampf(q.y, 0.5, bottom)
		u.pos = q if b.field_map == null else b.field_map.slide(u.pos, q)  # 절벽으로는 밀려나지 않음
