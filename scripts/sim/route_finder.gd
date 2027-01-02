class_name RouteFinder
extends RefCounted
## 도시 사이의 가장 짧은 길(행군 일수 합이 가장 적은 길)을 찾습니다. (2026-12-23 속도 개선, Realms.find_path 가 부름)
##
## 다익스트라 방식: 출발 도시에서 가까운 도시부터 하나씩 확정해 나갑니다.
##   - 아무 세력 땅이나 지나는 길: 길과 도시는 움직이지 않으므로, 출발 도시마다 모든 도시까지의 길을
##     한 번에 계산해 기억해 둡니다. 두 번째부터는 바로 꺼내 씁니다.
##   - 한 세력 땅만 지나는 길: 땅 주인이 바뀌므로 그때그때 계산합니다. 목적지를 찾으면 바로 멈춥니다.
## 일수가 같으면 번호가 작은 도시를 먼저 확정하므로 결과가 늘 같습니다.

const FAR := 1 << 30
const PER_DAY := 100.0  # 안에서는 1/100일 단위 정수로 잼 (같은 값이 늘 같은 길을 고르게. 2027-01-02)
const CITY_BITS := 20  # 대기 줄 값 = 1/100일 단위 일수 × 2^20 + 도시 번호 (정렬하면 일수 → 번호 순)
const CITY_MASK := (1 << CITY_BITS) - 1

var _trees := {}  # 출발 도시 → 도시마다 바로 앞 도시 (PackedInt32Array, 닿지 못하면 -1)
var _dists := {}  # 출발 도시 → 도시마다 행군 일수 합(1/100일) (_trees 와 함께 만듦, 닿지 못하면 FAR)
var _last_dist: PackedInt32Array  # 방금 _search 가 구한 일수 합
var _days := {}   # 도시 → 이웃마다 행군 일수(1/100일) (neighbors 와 같은 순서)


func find(world: World, a: int, b: int, through_realm: int) -> Array[int]:
	var prev: PackedInt32Array
	if through_realm == Realms.ANY_REALM:
		_ensure_tree(world, a)
		prev = _trees[a]
	else:
		prev = _search(world, a, b, through_realm)
	var path: Array[int] = []
	if a != b and prev[b] < 0:
		return path  # 갈 수 없음
	var c := b
	while c != -1:
		path.append(c)
		c = prev[c]
	path.reverse()
	return path


## a → b 로 가는 가장 짧은 길(아무 땅이나 지남)의 행군 일수 합. 길 목록을 만들지 않아 빠름. 갈 수 없으면 -1
func days_to(world: World, a: int, b: int) -> float:
	_ensure_tree(world, a)
	var d: int = _dists[a][b]
	return d / PER_DAY if d < FAR else -1.0


## 여러 성(sources) 가운데 가장 가까운 곳까지의 길: {"days": 성마다 행군 일수(닿지 못하거나 limit_days 를 넘으면 -1), "next": 그쪽으로 가는 다음 성(-1 = 없음)}
func nearest_of(world: World, sources: Array[int], limit_days: float) -> Dictionary:
	var limit := int(limit_days * PER_DAY)
	var n := world.cities.size()
	var days := PackedInt32Array(); days.resize(n); days.fill(-1)
	var next := PackedInt32Array(); next.resize(n); next.fill(-1)
	var queue := PackedInt64Array(sources)  # 일수 0 이면 값 = 성 번호 (성 번호 순이라 이미 정렬됨)
	for s in sources:
		days[s] = 0
	var at := 0
	while at < queue.size():
		var c := int(queue[at] & CITY_MASK)
		var d0 := int(queue[at] >> CITY_BITS)
		at += 1
		if d0 > days[c]:
			continue
		var hops := neighbor_days(world, c)
		for i in hops.size():
			var nb := world.cities[c].neighbors[i]
			var d := d0 + hops[i]
			if d <= limit and (days[nb] < 0 or d < days[nb]):
				days[nb] = d
				next[nb] = c
				var key := (d << CITY_BITS) | nb
				queue.insert(queue.bsearch(key), key)
	var out := PackedFloat32Array()
	out.resize(n)
	for c in n:
		out[c] = days[c] / PER_DAY if days[c] >= 0 else -1.0
	return {"days": out, "next": next}


## a 에서 한 세력 땅만 지나 닿는 도시마다의 행군 일수 (1/100일, PackedInt32Array, 닿지 못하면 FAR). 여러 성을 한꺼번에 볼 때 씀
func days_within(world: World, a: int, realm: int) -> PackedInt32Array:
	_search(world, a, -1, realm)
	return _last_dist


## a 에서 모든 도시까지의 길을 아직 모르면 계산해 기억해 둠
func _ensure_tree(world: World, a: int) -> void:
	if not _trees.has(a):
		_trees[a] = _search(world, a, -1, Realms.ANY_REALM)
		_dists[a] = _last_dist


## a 에서 시작해 도시마다 "바로 앞 도시"를 구함. b >= 0 이면 b 를 확정하는 순간 멈춤
func _search(world: World, a: int, b: int, through_realm: int) -> PackedInt32Array:
	var n := world.cities.size()
	var dist := PackedInt32Array(); dist.resize(n); dist.fill(FAR)
	var prev := PackedInt32Array(); prev.resize(n); prev.fill(-1)
	dist[a] = 0
	var queue := PackedInt64Array([a])  # 줄 세운 대기 줄. 앞에서부터 꺼내고(at), 새 값은 제자리에 끼워 넣음
	var at := 0
	while at < queue.size():
		var item := queue[at]
		at += 1
		var best := int(item & CITY_MASK)
		var d0 := int(item >> CITY_BITS)
		if d0 > dist[best]:
			continue  # 더 짧은 길을 이미 찾은 옛 값
		if best == b:
			break
		var city := world.cities[best]
		var days := neighbor_days(world, best)
		for i in city.neighbors.size():
			var nb := city.neighbors[i]
			if through_realm != Realms.ANY_REALM and nb != b and world.cities[nb].realm != through_realm:
				continue
			var d := d0 + days[i]
			if d < dist[nb]:
				dist[nb] = d
				prev[nb] = best
				var key := (d << CITY_BITS) | nb
				queue.insert(queue.bsearch(key), key)
	_last_dist = dist
	return prev


## 이 도시에서 이웃 도시마다의 행군 일수, 1/100일 단위 (한 번 계산해 기억)
func neighbor_days(world: World, c: int) -> PackedInt32Array:
	if not _days.has(c):
		var out := PackedInt32Array()
		for nb in world.cities[c].neighbors:
			out.append(roundi(Realms.travel_days(world, c, nb) * PER_DAY))
		_days[c] = out
	return _days[c]
