class_name SupplyRoute
extends RefCounted
## 수송로 고르기: 수레 길과 뱃길을 섞어 가장 빨리 닿는 길 (2026-12-24)
##
## 예전에는 길 전체가 물길일 때만 배를 썼습니다. 이제는 배로 갈 수 있는 데까지 배로 가고, 나루에서 수레로 갈아 싣습니다(거꾸로도).
##   - 한 수송대는 한 가지(수레 또는 배)만 씁니다. 갈아 싣는 나루에 닿으면 짐을 그 성 창고에 부리고,
##     그 성의 짐꾼(또는 배)이 새 수송대를 꾸려 이어서 나릅니다 (ConvoyRelay). 짐꾼이 모자라면 남은 짐은 창고에 남음
##   - 갈아 싣는 곳은 포위되지 않은 내 성이고, 짐꾼(배로 바꿀 땐 배)이 있어야 함
##   - 지나는 성은 모두 내 땅. 끝점(적 성 앞의 군대)만 남의 땅이어도 됨
## 목적지에서 거꾸로 한 번만 퍼져 나가며 재므로, 어느 성에서 보내는 것이 가장 빠른지 한꺼번에 알 수 있습니다.

enum { LAND, WATER }

const FAR := 1 << 30
const TENTH := 10.0  # 일수는 1/10일 단위 정수로 잼
const BITS := 21     # 대기 줄 값 = 일수 << 21 | 성 번호 << 1 | 수단

var world: World
var dst := -1
var home_realm := -1
var force := false  # 막는 남의 나루를 차지했다고 치고 잼 (사용자 요청 2026-12-26, Supply.open_flow)
var _dist: PackedInt32Array  # [성 × 2 + 수단] → 목적지까지 1/10일
var _queue: PackedInt64Array
var _next: PackedInt32Array  # 같은 칸 → 다음 칸 (같은 성이면 갈아 싣기, -1 = 목적지)


## dst 까지의 수송로를 모두 잼. realm = 지나갈 수 있는 세력 (Realms.ANY_REALM 이면 아무 땅이나, 대신 갈아 싣지 않음).
## p_force = 남의 나루도 뱃길로 지나감 (하나마다 FORCE_PORT_DAYS 를 더 침). 거기서 수레로 갈아 실을 수도 있음
## cart_end = 마지막은 꼭 수레여야 함 (길 위의 영채로 보낼 때)
static func plan(p_world: World, p_dst: int, realm: int, cart_end: bool = false, p_force: bool = false) -> SupplyRoute:
	var r := SupplyRoute.new()
	r.world = p_world
	r.dst = p_dst
	r.force = p_force
	r.home_realm = realm
	r._search(realm, cart_end)
	return r


func _search(realm: int, cart_end: bool) -> void:
	var n := world.cities.size() * 2
	_dist.resize(n)
	_dist.fill(FAR)
	_next.resize(n)
	_next.fill(-1)
	var any := realm == Realms.ANY_REALM
	_queue = PackedInt64Array([dst << 1])
	_dist[dst * 2] = 0
	if not cart_end:
		_dist[dst * 2 + 1] = 0
		_queue.append((dst << 1) | 1)
	var switch_cost := roundi(GameConfig.TRANSSHIP_DAYS * TENTH)
	var port_cost := roundi(GameConfig.FORCE_PORT_DAYS * TENTH)
	var land_scale := TENTH / RouteFinder.PER_DAY / GameConfig.CART_SPEED_FACTOR
	var at := 0
	while at < _queue.size():
		var item := _queue[at]
		at += 1
		var s := int(item & ((1 << BITS) - 1))
		var d0 := int(item >> BITS)
		if d0 > _dist[s]:
			continue
		var c := s >> 1
		if s & 1 == LAND:
			var hops := world.routes.neighbor_days(world, c)
			var nbs := world.cities[c].neighbors
			for i in nbs.size():
				if any or world.cities[nbs[i]].realm == realm:
					_relax(nbs[i] * 2, d0 + maxi(roundi(hops[i] * land_scale), 1), s)
		else:
			for nb in Waterways.neighbors(world, c):
				if any or world.cities[nb].realm == realm:
					_relax(nb * 2 + 1, d0 + ceili(Waterways.days(world, nb, c) * TENTH), s)
				elif force:
					_relax(nb * 2 + 1, d0 + ceili(Waterways.days(world, nb, c) * TENTH) + port_cost, s)
		# 이 성까지 다른 수단으로 와서 갈아 싣는 경우
		if not any and (can_transship(world, c, realm, s & 1) \
				or (force and c != dst and s & 1 == LAND and world.cities[c].realm != realm and world.water_links.has(c) and Supply.porter_carts(world.cities[c]) > 0)):
			_relax(s ^ 1, d0 + switch_cost, s)


func _relax(s: int, d: int, from: int) -> void:
	if d >= _dist[s]:
		return
	_dist[s] = d
	_next[s] = from
	var key := (d << BITS) | s
	_queue.insert(_queue.bsearch(key), key)


## 이 성에서 짐을 to_mode 로 옮겨 실을 수 있는지
static func can_transship(p_world: World, c: int, realm: int, to_mode: int) -> bool:
	var city := p_world.cities[c]
	if city.realm != realm or p_world.war.besieged(c):
		return false
	if to_mode == WATER:
		return city.boats >= GameConfig.TRANSSHIP_MIN_BOATS and p_world.water_links.has(c)
	return Supply.porter_carts(city) > 0


## c 성에서 mode 로 떠나면 목적지까지 걸리는 날 (갈아 싣는 날도 셈). 갈 수 없으면 INF
## (떠나자마자 갈아 싣는 길은 그 수단으로 가는 것이 아니므로 INF)
func days(c: int, mode: int) -> float:
	var s := c * 2 + mode
	return _dist[s] / TENTH if _dist[s] < FAR and _next[s] != s ^ 1 else INF


## 배가 있으면 배까지 따져 가장 빠른 날
func best_days(c: int) -> float:
	var d := days(c, LAND)
	return minf(d, days(c, WATER)) if world.cities[c].boats > 0 and c != dst else d


## 이 성에서 고를 수단. 배는 짐꾼과 군량이 훨씬 적게 들므로, 수레보다 BOAT_PREFER 배까지는 늦어도 배를 고름. 갈 수 없으면 -1
func best_mode(c: int) -> int:
	if world.cities[c].boats > 0 and c != dst and days(c, WATER) <= days(c, LAND) * GameConfig.BOAT_PREFER and days(c, WATER) < INF:
		return WATER
	return LAND if days(c, LAND) < INF else -1


## c 에서 mode 로 떠난 수송대 하나가 갈 길: {"path": 성 순서, "days": 가는 날, "end": 끝 성, "boat": 배인지,
## "fleet": 한 번에 함께 갈 수 있는 배 수 (길에서 가장 좁은 강에 맞춤, 수레면 제한 없음)}
## (end 가 목적지가 아니면 거기서 갈아 실음)
func leg(c: int, mode: int) -> Dictionary:
	var path: Array[int] = [c]
	var s := c * 2 + mode
	var fleet := Waterways.NO_LIMIT
	while _next[s] >= 0 and _next[s] >> 1 != s >> 1:
		s = _next[s]
		path.append(s >> 1)
		if mode == WATER:
			fleet = mini(fleet, Waterways.fleet(world, path[-2], path[-1]))
	var total := (_dist[c * 2 + mode] - _dist[s]) / TENTH
	if force and mode == WATER:  # 길 고를 때만 친 값은 뺌
		for i in path.size() - 1:
			total -= GameConfig.FORCE_PORT_DAYS if world.cities[path[i]].realm != home_realm else 0.0
	return {"path": path, "days": total, "end": s >> 1, "boat": mode == WATER, "fleet": fleet}


## c 에서 배로 떠난 길을 여는 데 차지해야 할 남의 나루 (가는 순서대로, 목적지는 뺌)
func blocks(c: int, realm: int) -> Array[int]:
	var out: Array[int] = []
	for p: int in leg(c, WATER).path:
		if p != dst and world.cities[p].realm != realm:
			out.append(p)
	return out


## 갈아 싣는 나루가 한 번에 이어 나를 수 있는 양 (그 성의 짐꾼 수레 또는 배). 이보다 많이 실어 가면 작은 나루 창고에 쌓이기만 함.
## 갈아 싣지 않는 길이면 INF
func hub_limit(l: Dictionary) -> float:
	if l.end == dst:
		return INF
	var mode := SupplyRoute.LAND if l.boat else SupplyRoute.WATER
	var city := world.cities[l.end]
	var next := leg(l.end, mode)
	var n := Supply.porter_carts(city) if mode == LAND else mini(city.boats, next.fleet)
	return n * maxf(Convoys.load_of(mode == WATER, next.days).net, 0.0)
