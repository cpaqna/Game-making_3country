class_name Commandery
extends RefCounted
## 이 파일이 하는 일: 군(郡)에 딸린 현들을 하나의 병력 묶음으로 다룹니다. (2026-12-23 사용자 결정)
##
## [사용자 결정] 병사는 평소 제 현에 흩어져 살며 지키고, 출정할 때 집결지로 걸어와 모인 뒤 떠난다 (Muster).
##
## [묶음(group)] 같은 군에서 같은 세력이 가진 현들. 단 내 땅으로 길이 이어진 현끼리만 묶이고, 적에게 둘러싸인 성은 빠짐.
##   군을 나누지 않은 성(CityData.seat = -1)은 혼자 한 묶음 → 예전과 똑같이 움직임.
## [집결지(base)] 묶음 안에 치소가 있으면 치소, 없으면 사람이 가장 많은 현. 플레이어의 출정 창과 AI 는 집결지 단위로 생각함.
## [병사 나누기(spread)] 매달 결산일에(한 군의 현들은 결산일이 같음, SettleDays) 묶음의 병사를 현마다 성인 수에 맞게 나눔 (요충지 나루와 국경 현은 더 많이, want).
##   다른 군에서 온 병사(새로 점령한 군대, 재배치된 군대)가 이렇게 여러 현으로 흩어짐. 고향으로 돌아온 군대는 바로 제 현으로 감 (WarOutcome)

const Role := PopulationStore.Role


## 게임 시작: 군마다 딸린 현 목록을 만듦
static func link(world: World) -> void:
	world.commanderies = {}
	for c in world.cities:
		if c.seat < 0:
			continue
		if not world.commanderies.has(c.seat):
			world.commanderies[c.seat] = []  # 사전 안이라 Packed 가 아닌 일반 배열 (복사본에 추가되는 문제)
		world.commanderies[c.seat].append(c.id)
	world.groups.clear()


## 이 성의 집결지 (성 번호)
static func base(world: World, city_id: int) -> int:
	if world.cities[city_id].seat < 0:
		return city_id
	_refresh(world)
	return world.groups.base_of[city_id]


## 이 성과 함께 병사를 모으는 현들 (자기 포함)
static func group(world: World, city_id: int) -> PackedInt32Array:
	if world.cities[city_id].seat < 0:
		return PackedInt32Array([city_id])
	_refresh(world)
	return world.groups.members[world.groups.base_of[city_id]]


## 세력의 집결지들 (군을 나누지 않은 성은 그 성, ID 순)
static func bases_of(world: World, realm_id: int) -> Array[int]:
	var out: Array[int] = []
	for c in Realms.cities_of(world, realm_id):
		if base(world, c) == c:
			out.append(c)
	return out


static func same_group(world: World, a: int, b: int) -> bool:
	return a == b or (world.cities[a].seat >= 0 and world.cities[a].seat == world.cities[b].seat
			and base(world, a) == base(world, b))


## 묶음의 병사 수 (지난 인구 조사 기준)
static func soldiers(world: World, city_id: int) -> int:
	return _sum(world, city_id, "soldiers")


static func adults(world: World, city_id: int) -> int:
	return _sum(world, city_id, "adults")


static func _sum(world: World, city_id: int, key: String) -> int:
	if world.cities[city_id].seat < 0:
		return int(world.cities[city_id].census.get(key, 0))
	var n := 0
	for c in group(world, city_id):
		n += int(world.cities[c].census.get(key, 0))
	return n


## 화면에 보일 묶음 이름. 예) "진류군 (현 17곳)", "평원군 치평 (현 3곳)", 나누지 않은 성은 성 이름
static func label(world: World, city_id: int) -> String:
	var city := world.cities[city_id]
	var n := group(world, city_id).size()
	if city.seat < 0:
		return city.name
	var name := city.name if city.id == city.seat else "%s %s" % [city.commandery, city.name]
	return name if n == 1 else "%s (현 %d곳)" % [name, n]


## 묶음의 어느 현이든 이 성과 길로 맞닿아 있는지
static func borders(world: World, city_id: int, other: int) -> bool:
	for c in group(world, city_id):
		if world.cities[c].neighbors.has(other):
			return true
	return false


## 묶음의 군주 비축 식량 합
static func food(world: World, city_id: int) -> float:
	var key := ["식량", city_id]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var f := 0.0
	for c in group(world, city_id):
		f += maxf(world.cities[c].food, 0.0)
	return ThinkMemo.keep(key, f)


## 묶음이 지금 더 꾸릴 수 있는 수레 수
static func porter_carts(world: World, city_id: int) -> int:
	var key := ["수레", city_id]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var n := 0
	for c in group(world, city_id):
		n += Supply.porter_carts(world.cities[c])
	return ThinkMemo.keep(key, n)


## 묶음에 병사가 total 명일 때 이 현이 맡을 몫: 요충지 나루는 붙박이 수비대(KeyPorts)를 먼저 받고, 나머지는 성인 수대로 (2026-12-26).
## 적과 맞닿은 현이 있는 묶음은 나머지를 국경 쪽에 더 둠 (BorderGuard, 2027-01-01)
static func want(world: World, city_id: int, total: float) -> float:
	var people := adults(world, city_id)
	if people <= 0:
		return 0.0
	var fixed := KeyPorts.group_garrison(world, city_id)
	var scale := minf(1.0, total * GameConfig.KEY_PORT_GROUP_SHARE / fixed) if fixed > 0 else 1.0  # 병사가 줄었으면 수비대도 줄임
	var rest := total - fixed * scale
	var share := BorderGuard.share(world, city_id, rest) if BorderGuard.active(world, city_id) \
			else rest * int(world.cities[city_id].census.adults) / people
	return KeyPorts.garrison(world, city_id) * scale + share


## 병사 목표 비율은 묶음이 함께 씀 (플레이어 내정 창·AI)
static func set_soldier_target(world: World, city_id: int, ratio: float) -> void:
	for c in group(world, city_id):
		world.cities[c].role_targets["soldier"] = ratio


# ─────────────────────────────────────────────
# 묶음 계산 (하루에 한 번)
# ─────────────────────────────────────────────

static func _refresh(world: World) -> void:
	var g := world.groups
	if g.day == world.today and g.base_of.size() == world.cities.size():
		return
	var n := world.cities.size()
	g.day = world.today
	g.members = {}
	g.base_of = PackedInt32Array()
	g.base_of.resize(n)
	var cut := {}  # 적에게 둘러싸인 성: 드나들 수 없으니 혼자 한 묶음
	for b in world.war.blockades:
		cut[b.city] = true
	for wb in world.war.battles:
		if wb.kind == WarBattle.Kind.SIEGE and not wb.resolved:
			cut[wb.city] = true
	# 같은 세력 땅으로 길이 이어진 덩어리 (둘러싸인 성은 길이 끊긴 것으로 봄)
	var part := PackedInt32Array()
	part.resize(n)
	part.fill(-1)
	for start in n:
		g.base_of[start] = start
		if part[start] >= 0:
			continue
		part[start] = start
		if cut.has(start):
			continue
		var todo := PackedInt32Array([start])
		while not todo.is_empty():
			var c := todo[todo.size() - 1]
			todo.resize(todo.size() - 1)
			for nb in world.cities[c].neighbors:
				if part[nb] < 0 and not cut.has(nb) and world.cities[nb].realm == world.cities[start].realm:
					part[nb] = start
					todo.append(nb)
	for seat in world.commanderies:
		var by_part := {}
		for c in world.commanderies[seat]:
			# 주인 없는 현은 저마다 따로 (모을 군주가 없음)
			var key: int = part[c] if world.cities[c].realm != RealmData.NONE else -1 - c
			if not by_part.has(key):
				by_part[key] = []
			by_part[key].append(c)
		for key in by_part:
			var list: Array = by_part[key]
			var head: int = list[0]
			for c in list:
				if c == seat:
					head = c
					break
				if int(world.cities[c].census.population) > int(world.cities[head].census.population):
					head = c
			g.members[head] = PackedInt32Array(list)
			for c in list:
				g.base_of[c] = head


# ─────────────────────────────────────────────
# 병사를 현마다 나누기 (월간 결산일)
# ─────────────────────────────────────────────

## 오늘 결산하는 성들의 묶음마다, 병사를 성인 수에 맞게 현으로 나눔. 사람이 옮겨진 성은 뒤이은 인구 조사에서 다시 셈
static func spread_due(world: World, city_ids: PackedInt32Array) -> void:
	var done := {}
	for c in city_ids:
		if world.cities[c].seat < 0 or world.cities[c].realm == RealmData.NONE:
			continue
		var b := base(world, c)
		if not done.has(b):
			done[b] = true
			spread(world, b)


## 묶음 하나의 병사를 나눔. 넘치는 현에서 모자란 현으로, 고향이 그 현인 사람을 먼저 보냄. 백부장 이상은 있던 곳에 남음
static func spread(world: World, base_id: int) -> void:
	var list := group(world, base_id)
	if list.size() < 2:
		return
	var total := soldiers(world, base_id)
	var people := adults(world, base_id)
	if total <= 0 or people <= 0:
		return
	var lack := {}
	var over := {}
	for c in list:
		var census: Dictionary = world.cities[c].census
		var share := roundi(want(world, c, total))
		var diff := int(census.soldiers) - share
		var margin := maxi(int(share * GameConfig.SPREAD_TOLERANCE), GameConfig.SPREAD_MIN_MOVE)
		if diff > 0:  # 조금 넘치는 현들도 함께 보탬 (문턱은 모자란 쪽에만: 여러 현이 조금씩 넘치면 국경이 못 채워졌음, 2027-01-02)
			over[c] = diff
		elif diff < -margin:
			lack[c] = -diff
	if over.is_empty() or lack.is_empty():
		return
	var store := world.store
	var pool: Array[int] = []  # 옮길 수 있는 병사
	for c in over:
		var movable: Array[int] = []
		for id in store.resident_ids(c):
			if store.alive[id] == 1 and store.city_id[id] == c and store.role[id] == Role.SOLDIER \
					and store.army_id[id] < 0 and store.rank[id] < PopulationStore.Rank.CENTURION:
				movable.append(id)
		# 고향이 이 현이 아닌 사람부터 내보냄 (같으면 번호 순)
		var away := movable.filter(func(id: int) -> bool: return store.home_city[id] != c)
		var own := movable.filter(func(id: int) -> bool: return store.home_city[id] == c)
		pool.append_array((away + own).slice(0, over[c]))
	# 고향으로 갈 수 있는 사람 먼저
	var rest: Array[int] = []
	for id in pool:
		var h := store.home_city[id]
		if int(lack.get(h, 0)) > 0:
			_move(world, id, h)
			lack[h] -= 1
		else:
			rest.append(id)
	for c in lack:
		while int(lack[c]) > 0 and not rest.is_empty():
			_move(world, rest.pop_back(), c)
			lack[c] -= 1


## 병사 한 사람을 다른 현으로 옮기고 인구 조사 숫자도 바로 맞춤
static func _move(world: World, id: int, to: int) -> void:
	var a := world.cities[world.store.city_id[id]].census
	var b := world.cities[to].census
	for key in ["population", "adults", "soldiers"]:
		a[key] -= 1
		b[key] += 1
	world.store.set_city(id, to)
