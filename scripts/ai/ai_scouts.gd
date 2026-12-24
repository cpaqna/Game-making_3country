class_name AiScouts
extends RefCounted
## AI 군주의 척후 (Phase 4-⑥). 플레이어와 같은 Scouts.send 를 씁니다.
## 매달, 내보낸 척후가 AI_SCOUT_MAX 보다 적으면 길로 이어진 이웃 적 성 중 지금 모르는(정보망 밖) 가장 가까운 성에
## 척후를 보냅니다. 자리는 그 성에서 내 쪽으로 AI_SCOUT_STANDOFF 만큼 떨어진 곳(잡히는 거리 밖, 성은 보이는 거리).


static func plan(world: World, realm: RealmData) -> void:
	var out := 0
	var watched := {}
	for s in world.war.scouts:
		if s.realm == realm.id:
			out += 1
			watched[_nearest_city_to(world, s.target)] = true
	if out >= GameConfig.AI_SCOUT_MAX:
		return
	var best := -1
	var best_from := -1
	var best_d := INF
	ThinkMemo.begin()  # 고르는 동안은 세계가 안 바뀜
	for src in Realms.cities_of(world, realm.id):
		var from := world.cities[src]
		for n in from.neighbors:
			var c := world.cities[n]
			if c.realm == realm.id or watched.has(n) or Intel.knows_city(world, realm.id, n):
				continue
			var d := from.world_pos.distance_to(c.world_pos)
			if d < best_d:
				best_d = d
				best = n
				best_from = src
	ThinkMemo.end()
	if best < 0:
		return
	var target := world.cities[best].world_pos
	var spot := target + (world.cities[best_from].world_pos - target).normalized() * GameConfig.AI_SCOUT_STANDOFF
	Scouts.send(world, realm.id, spot)


static func _nearest_city_to(world: World, pos: Vector2) -> int:
	var best := -1
	var best_d := INF
	for c in world.cities:
		var d := c.world_pos.distance_to(pos)
		if d < best_d:
			best_d = d
			best = c.id
	return best
