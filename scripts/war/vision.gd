class_name Vision
extends RefCounted
## 시야 (전장의 안개, Phase 4-⑤ 보급 2부)
##
## 한 세력은 자기 도시(성루 거리)·군대(수송대 포함)·영채·척후 둘레만 봅니다. (척후는 Phase 4-⑥) 그 밖의 적 군대·수송대·영채·전투는 보이지 않습니다.
##   - 도시 둘레 VISION_CITY, 군대 둘레 VISION_ARMY, 영채 둘레 VISION_DEPOT, 척후 둘레 VISION_SCOUT (전국 지도 좌표 거리)
##   - 성 밖 들판의 적은 농민이 보고 달려와 늦게 알려 줌 (FarmerWatch)
##   - 숲·산·구릉·늪(전국 지형 칸 WorldTerrain)에 있는 것은 TERRAIN_HIDE 배만큼 더 가까이 가야 보임
##   - 도시 자체(큰 성)는 언제나 보임
## 계산만 하는 곳입니다. 화면(WorldView·WarPanel)이 플레이어 세력 기준으로 무엇을 그릴지 정할 때 씁니다.

## realm 세력이 pos 를 볼 수 있는지
static func sees(world: World, realm: int, pos: Vector2) -> bool:
	var f := WorldTerrain.hide_factor(pos)  # 숲·산 속이면 더 가까이 가야 보임
	var r := GameConfig.VISION_CITY * f
	for c in world.cities:  # 거리를 먼저 봄 (세력 관계를 따지는 것보다 빠름)
		if c.world_pos.distance_to(pos) <= r and friend(world, realm, c.realm):
			return true
	return sees_afield(world, realm, pos)


## 성 밖에 나가 있는 우리 편(군대·영채·척후)이 pos 를 볼 수 있는지
static func sees_afield(world: World, realm: int, pos: Vector2) -> bool:
	var f := WorldTerrain.hide_factor(pos)
	var eyes := _eyes_afield(world, realm)
	for kind in 3:
		var r: float = EYE_RANGES[kind] * f
		var spots: PackedVector2Array = eyes[kind]
		for p in spots:
			if p.distance_to(pos) <= r:
				return true
	return false


const EYE_RANGES := [GameConfig.VISION_ARMY, GameConfig.VISION_DEPOT, GameConfig.VISION_SCOUT]
## 성 밖 우리 편의 자리 [군대들, 영채들, 척후들] (EYE_RANGES 와 같은 순서).
## AI 가 생각하는 동안에는 한 번만 모아 둠: 성 천 곳을 볼 때마다 군대 수백 개의 자리를 다시 구하느라 느렸음 (2026-12-24)
static func _eyes_afield(world: World, realm: int) -> Array:
	var key := ["들판의 눈", realm]
	if ThinkMemo.on and ThinkMemo.data.has(key):
		return ThinkMemo.data[key]
	var armies := PackedVector2Array()
	for a in world.war.armies:
		if friend(world, realm, a.realm) and a.state != Army.State.DONE:
			armies.append(a.world_pos(world))
	var depots := PackedVector2Array()
	for d in world.war.depots:
		if friend(world, realm, d.realm):
			depots.append(d.world_pos(world))
	var scouts := PackedVector2Array()
	for s in world.war.scouts:
		if friend(world, realm, s.realm) and s.state != Scout.State.DONE:
			scouts.append(s.pos)
	return ThinkMemo.keep(key, [armies, depots, scouts])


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
