class_name Vision
extends RefCounted
## 시야 (전장의 안개, Phase 4-⑤ 보급 2부)
##
## 한 세력은 자기 도시(성루 거리)·군대(수송대 포함)·영채·척후 둘레만 봅니다. (척후는 Phase 4-⑥) 그 밖의 적 군대·수송대·영채·전투는 보이지 않습니다.
##   - 도시 둘레 VISION_CITY, 군대 둘레 VISION_ARMY, 영채 둘레 VISION_DEPOT, 척후 둘레 VISION_SCOUT (전국 지도 좌표 거리)
##   - 성 밖 들판의 적은 농민이 보고 달려와 늦게 알려 줌 (FarmerWatch)
##   - 산 속(data/world_map.json 의 mountains)에 있는 것은 VISION_MOUNTAIN_FACTOR 만큼 더 가까이 가야 보임
##   - 도시 자체(큰 성)는 언제나 보임
## 계산만 하는 곳입니다. 화면(WorldView·WarPanel)이 플레이어 세력 기준으로 무엇을 그릴지 정할 때 씁니다.

## 산 다각형 (처음 쓸 때 한 번 읽어 둠. 지도 파일에 mountains 가 없으면 빈 목록)
static var _mountains: Array[PackedVector2Array] = []
static var _loaded := false


## realm 세력이 pos 를 볼 수 있는지
static func sees(world: World, realm: int, pos: Vector2) -> bool:
	var f := GameConfig.VISION_MOUNTAIN_FACTOR if in_mountain(pos) else 1.0
	var r := GameConfig.VISION_CITY * f
	for c in world.cities:
		if friend(world, realm, c.realm) and c.world_pos.distance_to(pos) <= r:
			return true
	r = GameConfig.VISION_ARMY * f
	for a in world.war.armies:
		if friend(world, realm, a.realm) and a.state != Army.State.DONE and a.world_pos(world).distance_to(pos) <= r:
			return true
	r = GameConfig.VISION_DEPOT * f
	for d in world.war.depots:
		if friend(world, realm, d.realm) and d.world_pos(world).distance_to(pos) <= r:
			return true
	r = GameConfig.VISION_SCOUT * f
	for s in world.war.scouts:
		if friend(world, realm, s.realm) and s.state != Scout.State.DONE and s.pos.distance_to(pos) <= r:
			return true
	return false


## 군대(수송대)를 볼 수 있는지: 내 편은 언제나
static func sees_army(world: World, realm: int, army: Army) -> bool:
	return friend(world, realm, army.realm) or sees(world, realm, army.world_pos(world))


static func sees_depot(world: World, realm: int, depot: Depot) -> bool:
	return friend(world, realm, depot.realm) or sees(world, realm, depot.world_pos(world))


## 전투: 내 편이 끼었거나 그 자리가 보이면
static func sees_battle(world: World, realm: int, wb: WarBattle) -> bool:
	return wb.involves_realm(world, realm) or sees(world, realm, wb.world_pos)


## 같은 세력이거나 동맹 (동맹은 시야를 나눔, Phase 4-⑥)
static func friend(world: World, realm: int, other: int) -> bool:
	return realm == other or world.diplomacy.allied(realm, other)


static func in_mountain(pos: Vector2) -> bool:
	if not _loaded:
		_loaded = true
		for m in DataLoader.load_world_map().get("mountains", []):
			var poly := PackedVector2Array()
			for p in m.get("points", []):
				poly.append(Vector2(float(p[0]), float(p[1])))
			if poly.size() >= 3:
				_mountains.append(poly)
	for poly in _mountains:
		if Geometry2D.is_point_in_polygon(pos, poly):
			return true
	return false
