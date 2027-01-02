class_name Waterways
extends RefCounted
## 뱃길 (2026-12-24, 사용자: "배로 운송을 해야 보급이 원활해지는데 … 강을 통한 운항로도 활성화되어야 해")
##
## 강가의 성(나루)끼리 강을 따라 바로 다음 나루까지 이은 길입니다. 땅의 길(roads)과 따로라서, 길이 없는 골짜기(삼협 등)도 배로는 갑니다.
## 자료는 data/counties.json 의 waterways (저장소 밖 build_waterways.py 가 world_map.json 의 강줄기를 따라 만듦).
##   - 내려갈 때는 빠르고 거슬러 오를 때는 느림: 당육전에 적힌 강마다의 하루 거리 (GameConfig.BOAT_LI)
##   - 척당 짐은 어느 강이나 같고, 큰 강은 여러 척이 함께, 중간 강은 한 번에 몇 척까지만 감 (fleet)
##   - 수송대의 배와, 배를 탄 군대(RiverMarch, 2026-12-25)가 다님
##   - 내 나루를 이어서 감. 사이에 남의 나루가 있으면 그 강은 막힘 (SupplyRoute)


const NO_LIMIT := 1 << 30


## 자료 한 줄 [상류쪽 성, 하류쪽 성, 이름, 내려가는 거리, 거슬러 오르는 거리, 중간 점] → 사전.
## 옛 지도(waterways.json)는 거리가 없음 → 땅의 길 일수를 BOAT_SPEED_FACTOR 로 나눠 씀
static func from_row(r: Array) -> Dictionary:
	var points := PackedVector2Array()
	if r.size() > 5:
		for p in r[5]:
			points.append(Vector2(p[0], p[1]))
	return {"top": int(r[0]), "bottom": int(r[1]), "name": str(r[2]) if r.size() > 2 else "물길",
			"down": float(r[3]) if r.size() > 4 else -1.0, "up": float(r[4]) if r.size() > 4 else -1.0, "points": points}


## 세계를 만들 때 한 번: 나루마다 이웃 나루와 걸리는 날을 적어 둠
static func link(world: World) -> void:
	for key: Vector2i in world.waterways:
		var w: Dictionary = world.waterways[key]
		for pair in [[w.top, w.bottom], [w.bottom, w.top]]:
			var a: int = pair[0]
			var b: int = pair[1]
			if not world.water_links.has(a):
				world.water_links[a] = PackedInt32Array()
			world.water_links[a].append(b)
			world.water_days[Vector2i(a, b)] = _days(world, w, a, b)


static func _days(world: World, w: Dictionary, a: int, b: int) -> float:
	if w.down < 0.0:
		return Realms.travel_days(world, a, b) / GameConfig.BOAT_SPEED_FACTOR
	var li: Array = GameConfig.BOAT_LI.get(w.name, GameConfig.BOAT_LI[""])
	var per_li := GameConfig.MAP_UNITS_PER_MARCH_DAY * GameConfig.CART_SPEED_FACTOR / GameConfig.CART_LI  # 1리 = 지도 몇 칸
	var down: float = w.down if a == w.top else w.up
	var up: float = w.up if a == w.top else w.down
	return maxf((up / li[0] + down / li[1]) / per_li, 0.5)


static func has(world: World, a: int, b: int) -> bool:
	return world.water_days.has(Vector2i(a, b))


## 이 뱃길을 한 수송대로 함께 갈 수 있는 배 수 (큰 강은 제한 없음, 중간 강은 MID_RIVER_FLEET). 거리가 없는 옛 지도 물길은 제한 없음
static func fleet(world: World, a: int, b: int) -> int:
	var w: Dictionary = world.waterways[Vector2i(mini(a, b), maxi(a, b))]
	return NO_LIMIT if w.down < 0.0 or GameConfig.BIG_RIVERS.has(w.name) else GameConfig.MID_RIVER_FLEET


## a 나루에서 바로 옆 b 나루까지 배로 걸리는 날
static func days(world: World, a: int, b: int) -> float:
	return world.water_days.get(Vector2i(a, b), INF)


static func neighbors(world: World, c: int) -> PackedInt32Array:
	return world.water_links.get(c, PackedInt32Array())


## 뱃길을 그릴 점들 (a 나루 → b 나루 순서, 양 끝은 성 자리)
static func line(world: World, a: int, b: int) -> PackedVector2Array:
	var w: Dictionary = world.waterways[Vector2i(mini(a, b), maxi(a, b))]
	var out := PackedVector2Array([world.cities[w.top].world_pos])
	out.append_array(w.points)
	out.append(world.cities[w.bottom].world_pos)
	if a != w.top:
		out.reverse()
	return out


## a → b 뱃길을 t (0~1) 만큼 간 곳의 지도 위치 (강줄기를 따라)
static func point_at(world: World, a: int, b: int, t: float) -> Vector2:
	var pts := line(world, a, b)
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var left := total * clampf(t, 0.0, 1.0)
	for i in pts.size() - 1:
		var d := pts[i].distance_to(pts[i + 1])
		if left <= d and d > 0.0:
			return pts[i].lerp(pts[i + 1], left / d)
		left -= d
	return pts[pts.size() - 1]


## 짐을 부린 배가 돌아갈 뱃길: 고향 나루(내 땅이고 포위되지 않음), 안 되면 가장 가까운 내 나루까지. 없으면 빈 배열.
## mine_only = 내 나루만 지나감 (배를 다른 성으로 옮길 때, Transport)
static func home_path(world: World, from: int, home: int, realm: int, mine_only := false) -> Array[int]:
	var dist := {from: 0.0}
	var prev := {}
	var open := [from]
	var best := -1
	while not open.is_empty():
		var at := 0
		for i in open.size():
			if dist[open[i]] < dist[open[at]] or (dist[open[i]] == dist[open[at]] and open[i] < open[at]):
				at = i
		var c: int = open.pop_at(at)
		if world.cities[c].realm == realm and not world.war.besieged(c):
			if c == home:
				best = c
				break
			if best < 0:
				best = c
		elif mine_only and c != from:
			continue
		for nb in neighbors(world, c):
			var d: float = dist[c] + days(world, c, nb)
			if d < dist.get(nb, INF):
				dist[nb] = d
				prev[nb] = c
				if not open.has(nb):
					open.append(nb)
	var path: Array[int] = []
	while best >= 0:
		path.push_front(best)
		best = prev.get(best, -1)
	return path
