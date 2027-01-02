class_name SiegeMap
extends RefCounted
## 공성전 전장: 수비측 도시 지도(CityMap)를 그대로 씁니다. (설계서 4-A 심시티와 공성 전장의 일체화)
##
## 칸마다 지나갈 수 있는지를 정하고(AStarGrid2D 길찾기), 전투 중 바뀌는 것을 따로 기록합니다.
##   - 막힌 칸: 판축성벽, 강, 아직 안 메운 해자, 부서지지 않은 성문
##   - 해자 다리(성문 앞 길)는 적이 오면 거둬들이므로 공성전에서는 해자로 취급 (메워야 지나감)
##   - 해자 매립 진행도(moat_fill), 성문 내구도(gate_hp)
## 메운 해자는 전투가 끝난 뒤에도 메워진 채로 남습니다. (도시 지도에서 해자가 사라짐)

const S := CityMap.Structure
const T := CityMap.Terrain

var map: CityMap
var astar := AStarGrid2D.new()
## 칸 번호 → 매립 진행량 (moat_work 가 되면 메워짐)
var moat_fill := {}
## 칸 번호 → 성문 내구도
var gate_hp := {}
## 다리였던 칸 (공성전 동안 해자)
var raised_bridges: Array[int] = []
## 성 등급(대·중·소)에 따른 해자 한 칸 매립량, 온전한 성문 내구도, 사다리를 오르는 틱 (CastleClass)
var moat_work := 0.0
var gate_full := 0.0
var ladder_ticks := 0
## 성문(4곳, 소성은 2곳)의 칸 위치와 바깥 방향
var gates: Array[Vector2i] = []
var gate_dirs: Array[Vector2i] = []
## 막힌 칸이 바뀔 때마다 1씩 커짐 (해자 메움·성문 부서짐 → 부대들이 기억한 길을 다시 찾음)
var version := 0


## p_map 이 없으면 빈 채로 만듦 (저장한 게임을 되살릴 때 SaveCodec 이 씀)
func _init(p_map: CityMap = null) -> void:
	if p_map == null:
		return
	map = p_map
	moat_work = CastleClass.moat_work(map.castle)
	gate_full = CastleClass.gate_hp(map.castle)
	ladder_ticks = CastleClass.ladder_ticks(map.castle)
	var c := map.center
	var r := map.wall_radius
	var moat_r := r + GameConfig.MOAT_GAP + 1
	for dir in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var g: Vector2i = c + dir * r
		if map.in_bounds(g.x, g.y) and map.get_structure(g.x, g.y) == S.GATE:
			gates.append(g)
			gate_dirs.append(dir)
			gate_hp[map.index(g.x, g.y)] = gate_full
			var bridge: Vector2i = c + dir * moat_r
			if map.in_bounds(bridge.x, bridge.y) and map.get_structure(bridge.x, bridge.y) == S.ROAD:
				raised_bridges.append(map.index(bridge.x, bridge.y))
	rebuild_paths()


## 지금 막힌 칸대로 길찾기 판을 다시 만듦 (전투 시작, 저장한 게임을 불러온 뒤)
func rebuild_paths() -> void:
	astar.region = Rect2i(0, 0, map.width, map.height)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in map.height:
		for x in map.width:
			astar.set_point_solid(Vector2i(x, y), is_solid(Vector2i(x, y)))


func is_moat(p: Vector2i) -> bool:
	var i := map.index(p.x, p.y)
	if moat_fill.get(i, 0.0) >= moat_work:
		return false
	return map.structure[i] == S.MOAT or i in raised_bridges


func is_intact_gate(p: Vector2i) -> bool:
	return gate_hp.get(map.index(p.x, p.y), 0.0) > 0.0


func is_solid(p: Vector2i) -> bool:
	if not map.in_bounds(p.x, p.y):
		return true
	var i := map.index(p.x, p.y)
	if map.terrain[i] == T.RIVER or map.structure[i] == S.WALL:
		return true
	if is_moat(p):
		return true
	return map.structure[i] == S.GATE and is_intact_gate(p)


func is_inside(p: Vector2i) -> bool:
	return map.in_bounds(p.x, p.y) and map.is_inside_wall(p.x, p.y)


## 해자 칸에 매립 작업을 더함. 메워지면 true
func add_fill(p: Vector2i, amount: float) -> bool:
	var i := map.index(p.x, p.y)
	moat_fill[i] = moat_fill.get(i, 0.0) + amount
	if moat_fill[i] >= moat_work:
		astar.set_point_solid(p, false)
		version += 1
		return true
	return false


## 성문을 침. 부서지면 true
func hit_gate(p: Vector2i, amount: float) -> bool:
	var i := map.index(p.x, p.y)
	gate_hp[i] = maxf(gate_hp.get(i, 0.0) - amount, 0.0)
	if gate_hp[i] <= 0.0:
		astar.set_point_solid(p, false)
		version += 1
		return true
	return false


## from 에서 to 까지 칸 경로 (못 가면 빈 배열). to 가 막힌 칸이면 그 옆까지
func path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not map.in_bounds(from.x, from.y) or not map.in_bounds(to.x, to.y):
		return []
	return astar.get_id_path(from, to, true)


## 전투가 끝난 뒤 도시 지도에 남는 변화: 메운 해자는 빈 땅이 됨. 다리·성문은 복구
func apply_to_city_map() -> int:
	var filled := 0
	for i in moat_fill:
		if moat_fill[i] >= moat_work:
			if map.structure[i] == S.MOAT:
				map.structure[i] = S.NONE
				filled += 1
	return filled
