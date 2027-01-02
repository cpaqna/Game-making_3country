class_name BorderGuard
extends RefCounted
## 이 파일이 하는 일: 같은 군 안에서 적과 맞닿은 현에 병사를 더 두는 국경 방어선 (사용자 결정 2027-01-01)
##
## 전에는 군의 병사를 현마다 사람 수대로만 나눠, 적과 맞닿은 현이나 안쪽 현이나 병사가 비슷했습니다.
##   - 맞닿은 현(FRONT): 남의 세력(동맹·주인 없는 성은 아님) 성과 길로 바로 이어짐 → 사람 수에 비해 BORDER_FRONT_WEIGHT 배
##   - 뒷줄 현(SECOND): 맞닿은 현과 길로 바로 이어진 우리 현. 쳐들어온 적의 보급로 곁이라 습격하기 좋은 곳 → BORDER_SECOND_WEIGHT 배
##   - 나머지(INNER): 1배. 도적을 막을 병사는 남음
## 병사 수는 늘지 않고 나누는 몫만 바뀝니다. 작은 현에 병사가 너무 몰리면 농사지을 사람이 없어지므로, 맞닿은 현의 병사가
## 그 현 백성 어른의 BORDER_MAX_SHARE 를 넘을 만큼 병사가 많으면 넘는 몫은 사람 수대로 나눕니다.
## 몫은 Commandery.want 가 쓰고, 식량은 FoodRelief 가 국경 현(맞닿은 현·뒷줄 현)의 창고를 더 일찍·더 넉넉히 채웁니다.
## 출정할 때도 국경 현에는 수비대(hold)를 남기고, 다른 병사로 모자랄 때만 데려갑니다 (Muster.kept).
## 누가 어느 성의 주인인지만 보므로 모두가 아는 정보입니다. 플레이어와 AI 가 똑같은 규칙을 씁니다.

enum { INNER, SECOND, FRONT }


## 이 성이 국경에서 어디쯤인지 (하루 동안 기억. 성의 주인이 바뀌면 지워짐)
static func level(world: World, city_id: int) -> int:
	var g := world.groups
	if g.border_day != world.today:
		g.border_day = world.today
		g.border = {}
	if g.border.has(city_id):
		return g.border[city_id]
	var out := INNER
	var realm := world.cities[city_id].realm
	if realm != RealmData.NONE:
		if touches_enemy(world, city_id):
			out = FRONT
		else:
			for n in world.cities[city_id].neighbors:
				if world.cities[n].realm == realm and touches_enemy(world, n):
					out = SECOND
					break
	g.border[city_id] = out
	return out


static func touches_enemy(world: World, city_id: int) -> bool:
	var realm := world.cities[city_id].realm
	for n in world.cities[city_id].neighbors:
		var other := world.cities[n].realm
		if other != RealmData.NONE and not world.diplomacy.friendly(other, realm):
			return true
	return false


static func weight(world: World, city_id: int) -> float:
	match level(world, city_id):
		FRONT:
			return GameConfig.BORDER_FRONT_WEIGHT
		SECOND:
			return GameConfig.BORDER_SECOND_WEIGHT
	return 1.0


## 이 성이 딸린 묶음에 국경 현이 있는지 (없으면 예전처럼 사람 수대로)
static func active(world: World, city_id: int) -> bool:
	for c in Commandery.group(world, city_id):
		if level(world, c) != INNER:
			return true
	return false


## 묶음의 병사 total 명 가운데 이 현의 몫. 묶음의 몫을 모두 더하면 total
static func share(world: World, city_id: int, total: float) -> float:
	var homes := 0.0  # 병사가 아닌 어른 (병사까지 세면 병사가 모인 현의 몫이 다달이 더 커짐)
	var weighted := 0.0
	var top := 1.0
	for c in Commandery.group(world, city_id):
		var w := weight(world, c)
		homes += _homes(world, c)
		weighted += _homes(world, c) * w
		top = maxf(top, w)
	if homes <= 0.0:
		return total / Commandery.group(world, city_id).size()
	var guard := minf(total, GameConfig.BORDER_MAX_SHARE * weighted / top)
	var mine := _homes(world, city_id)
	return guard * mine * weight(world, city_id) / weighted + (total - guard) * mine / homes


## 출정할 병사를 뽑을 때 이 현에 남겨 둘 국경 수비대 (사용자 요청 2027-01-02: 모두 모여 떠나면 국경이 빔).
## 지금 남은 병사가 아니라 병사 목표 비율로 셈하므로, 여러 번 출정해도 수비대가 반의 반으로 줄지 않음
static func hold(world: World, city_id: int) -> int:
	var part := 0.0
	match level(world, city_id):
		FRONT:
			part = GameConfig.BORDER_HOLD_FRONT
		SECOND:
			part = GameConfig.BORDER_HOLD_SECOND
	if part <= 0.0:
		return 0
	var full := Commandery.adults(world, city_id) * float(world.cities[city_id].role_targets.get("soldier", 0.0))
	return roundi(Commandery.want(world, city_id, full) * part)


static func _homes(world: World, city_id: int) -> float:
	var census: Dictionary = world.cities[city_id].census
	return maxf(int(census.adults) - int(census.soldiers), 0.0)
