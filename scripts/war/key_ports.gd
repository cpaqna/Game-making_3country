class_name KeyPorts
extends RefCounted
## 이 파일이 하는 일: 요충지 나루를 가려내고 거기 둘 수비 병력을 정합니다.
## (사용자 요청 2026-12-26: "상대가 나루를 장악하면 보급로가 줄어드는 걸 알고 있으니까 나루가 요충지가 되잖아. 그럼 상대도 요충지 병력은 늘려 놓아야")
##
## [값어치] 그 나루를 빼앗겼을 때 잃는 것을 사람 수로 셈 (나루 하나의 사람 = 그 묶음(Commandery) 사람 ÷ 묶음의 나루 수)
##   - 끊김(cut): 그 나루가 없으면 우리 뱃길이 둘로 갈라져, 작은 쪽에 사는 사람 수
##   - 열림(open): 적이 그 나루에서 뱃길로 KEY_PORT_REACH 나루 안에 닿는 우리 사람 수 × KEY_PORT_OPEN_SHARE
## [위험] 바로 옆 길에 남의 세력이 있거나, 주인 없는 나루만 지나 KEY_PORT_REACH 나루 안에서 남의 세력이 배로 올 수 있어야 함
## [수비대] 값어치 × KEY_PORT_GARRISON_SHARE 명을 값어치 큰 나루부터. 세력 병사의 KEY_PORT_REALM_SHARE, 그 묶음 병사의 KEY_PORT_GROUP_SHARE 를 넘지 않게
##   → 병사 나누기(Commandery.want)·집결(Muster 는 이 몫을 마지막에 뽑음)·AI 병사 비율·재배치·출정 한도가 이 숫자를 봄
## 지도와 주인만 보고 셈하므로 누구나 아는 정보입니다. 한 달에 한 번, 또는 성의 주인이 바뀌면 다시 셈 (World.groups).


## 이 나루의 {"cut", "open", "value", "garrison"}. 요충지가 아니면 빈 사전
static func info(world: World, city_id: int) -> Dictionary:
	var realm := world.cities[city_id].realm
	if realm == RealmData.NONE or not world.water_links.has(city_id):
		return {}
	return of_realm(world, realm).get(city_id, {})


## 이 성에 붙박아 둘 요충지 수비대 (요충지가 아니면 0)
static func garrison(world: World, city_id: int) -> int:
	return int(info(world, city_id).get("garrison", 0))


## 묶음에 딸린 요충지 수비대의 합
static func group_garrison(world: World, city_id: int) -> int:
	var n := 0
	for c in Commandery.group(world, city_id):
		n += garrison(world, c)
	return n


## 세력의 요충지 나루들 (성 번호 → info)
static func of_realm(world: World, realm: int) -> Dictionary:
	var g := world.groups
	var month := world.today / GameConfig.DAYS_PER_MONTH
	if g.ports_month != month:
		g.ports_month = month
		g.key_ports = {}
	if not g.key_ports.has(realm):
		g.key_ports[realm] = _find(world, realm)
	return g.key_ports[realm]


static func _find(world: World, realm: int) -> Dictionary:
	var people := _port_people(world, realm)
	var found := []  # [값어치, 성, 끊김, 열림]
	for p: int in people:
		if not _exposed(world, p, realm):
			continue
		var cut := _cut(world, p, people)
		var open := _behind(world, p, people) * GameConfig.KEY_PORT_OPEN_SHARE
		if cut + open >= GameConfig.KEY_PORT_MIN_PEOPLE:
			found.append([cut + open, p, cut, open])
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var left := 0  # 이 세력이 요충지에 붙박아 둘 수 있는 병사
	for c in Realms.cities_of(world, realm):
		left += int(world.cities[c].census.soldiers)
	left = int(left * GameConfig.KEY_PORT_REALM_SHARE)
	var group_left := {}
	var out := {}
	for f in found:
		var p: int = f[1]
		var b := Commandery.base(world, p)
		if not group_left.has(b):
			group_left[b] = int(Commandery.soldiers(world, b) * GameConfig.KEY_PORT_GROUP_SHARE)
		var census: Dictionary = world.cities[p].census
		var homes := maxi(int(census.adults) - int(census.soldiers), 0)  # 병사가 그 성 일하는 어른보다 많아지지 않게
		var n := clampi(int(f[0] * GameConfig.KEY_PORT_GARRISON_SHARE), GameConfig.UNIT_SIZE, GameConfig.KEY_PORT_GARRISON_MAX)
		n = maxi(mini(mini(n, homes), mini(left, group_left[b])), 0)
		left -= n
		group_left[b] -= n
		out[p] = {"value": f[0], "cut": f[2], "open": f[3], "garrison": n}
	return out


## 우리 나루마다 딸린 사람 수 (묶음 사람을 묶음의 나루들이 나눠 가짐)
static func _port_people(world: World, realm: int) -> Dictionary:
	var out := {}
	for b in Commandery.bases_of(world, realm):
		var ports: Array[int] = []
		var n := 0
		for c in Commandery.group(world, b):
			n += int(world.cities[c].census.population)
			if world.water_links.has(c):
				ports.append(c)
		for c in ports:
			out[c] = float(n) / ports.size()
	return out


## 남의 세력이 이 나루를 칠 만큼 가까이 있는지
static func _exposed(world: World, port: int, realm: int) -> bool:
	for n in world.cities[port].neighbors:
		if _hostile(world, n, realm):
			return true
	var seen := {port: true}
	var ring: Array[int] = [port]
	for step in GameConfig.KEY_PORT_REACH:
		var next: Array[int] = []
		for c in ring:
			for n in Waterways.neighbors(world, c):
				if seen.has(n):
					continue
				seen[n] = true
				if _hostile(world, n, realm):
					return true
				if world.cities[n].realm == RealmData.NONE:
					next.append(n)
		ring = next
	return false


static func _hostile(world: World, city_id: int, realm: int) -> bool:
	var other := world.cities[city_id].realm
	return other != RealmData.NONE and not world.diplomacy.friendly(other, realm)


## 이 나루를 빼면 우리 뱃길이 갈라지는지: 갈라진 덩어리 중 가장 큰 것을 뺀 나머지 사람 수
static func _cut(world: World, port: int, people: Dictionary) -> float:
	var seen := {port: true}
	var total := 0.0
	var most := 0.0
	for start in Waterways.neighbors(world, port):
		if seen.has(start) or not people.has(start):
			continue
		var part := 0.0
		seen[start] = true
		var todo: Array[int] = [start]
		while not todo.is_empty():
			var c: int = todo.pop_back()
			part += people[c]
			for n in Waterways.neighbors(world, c):
				if not seen.has(n) and people.has(n):
					seen[n] = true
					todo.append(n)
		total += part
		most = maxf(most, part)
	return total - most


## 이 나루에서 우리 뱃길로 KEY_PORT_REACH 나루 안에 있는 사람 수 (자기 포함)
static func _behind(world: World, port: int, people: Dictionary) -> float:
	var seen := {port: true}
	var ring: Array[int] = [port]
	var sum: float = people[port]
	for step in GameConfig.KEY_PORT_REACH:
		var next: Array[int] = []
		for c in ring:
			for n in Waterways.neighbors(world, c):
				if not seen.has(n) and people.has(n):
					seen[n] = true
					sum += people[n]
					next.append(n)
		ring = next
	return sum
