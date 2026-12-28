class_name FieldWalk
extends RefCounted
## 이 파일이 하는 일: 들판 전투에서 십이 걷는 길입니다. 절벽은 못 지나가므로 돌아가고, 오르막은 느리게 걷습니다. (2026-12-28)
##
##   - 절벽이 없는 전장: 목표로 곧장 (예전과 같음)
##   - 절벽이 있는 전장: 곧은 길이 절벽에 막히면 길찾기(AStarGrid2D)로 돌아가는 길을 잡음.
##     십마다 RETARGET_TICKS 틱에 한 번만 다시 살핌 (BattleUnit.path_cells 에 기억. 비어 있으면 곧장)

const NEAR_CELL := 0.6

var _grid: AStarGrid2D
var _fm: FieldMap


func _init(fm: FieldMap) -> void:
	_fm = fm
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, fm.width, fm.height)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for i in fm.cliff.size():
		if fm.cliff[i] == 1:
			_grid.set_point_solid(Vector2i(i % fm.width, i / fm.width))


## 십 u 를 goal 쪽으로 dist 칸(평평한 땅 기준)만큼 옮김
static func go(b: Battle, u: BattleUnit, goal: Vector2, dist: float) -> void:
	var fm := b.field_map
	if fm == null:
		u.pos += (goal - u.pos).limit_length(dist)
		return
	var to := goal
	if fm.has_cliffs():
		var walk := fm.walk()
		if u.path_goal == BattleUnit.NO_POST or (b.tick + u.slot) % GameConfig.RETARGET_TICKS == 0:
			walk._plan(u, goal)
		while not u.path_cells.is_empty():
			to = Vector2(u.path_cells[0]) + Vector2(0.5, 0.5)
			if u.pos.distance_to(to) > NEAR_CELL:
				break
			u.path_cells.remove_at(0)
			to = goal
	var way := to - u.pos
	var next := u.pos + way.limit_length(dist * fm.climb_mult(u.pos, way.normalized()))
	u.pos = fm.slide(u.pos, next)


func _plan(u: BattleUnit, goal: Vector2) -> void:
	var from := _cell(u.pos)
	var to := _cell(goal)
	u.path_goal = to
	u.path_cells.clear()
	if _fm.clear_line(u.pos, goal) or _grid.is_point_solid(from):
		return
	var cells := _grid.get_id_path(from, to)
	if not cells.is_empty():
		cells.remove_at(0)
	# 멀리까지 곧장 보이는 칸으로 건너뛰어 톱니처럼 걷지 않게
	while cells.size() > 1 and _fm.clear_line(u.pos, Vector2(cells[1]) + Vector2(0.5, 0.5)):
		cells.remove_at(0)
	u.path_cells.assign(cells)


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x), 0, _fm.width - 1), clampi(int(p.y), 0, _fm.height - 1))
