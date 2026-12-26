class_name AiOperation
extends RefCounted
## 이 파일이 하는 일: 보급로를 여는 작전 (사용자 요청 2026-12-26: "처음부터 보급로 계산할 때 남의 나루 차지하는 옵션을 고려해서 작전을 짜야지")
##
## 칠 만한 성마다 보급로를 두 가지로 잼:
##   - 지금: 우리 땅과 우리 나루만 지나는 길 (Supply.flow_soldiers)
##   - 나루를 차지했을 때: 막고 있는 남의 나루를 뚫은 뱃길 (Supply.open_flow)
## 지금 보급로로는 그 성을 칠 만한 병력을 먹일 수 없고, 나루를 차지하면 넉넉해지는 성은 "나루부터" 침:
## 첫 번째로 막는 나루의 값어치에 진짜 목표의 인구 × AI_OP_WORTH_SHARE 를 더하고, 나설 기준도 AI_OP_BAR_MULT 배로 낮춤.
## 목표는 이웃 성만이 아니라, 강을 따라 나루 몇 곳(AI_OP_MAX_PORTS) 너머에 있는 큰 성도 봄 (_river_goals)
## 나루를 하나 차지할 때마다 다음 달에 다시 재므로, 나루를 차례로 뚫고 나서 진짜 목표를 치는 순서가 됨 (AiWar.plan 이 부름)


## 첫 번째로 차지할 나루 → {"worth": 더할 인구, "goal": 진짜 목표 성}. 필요 없으면 빈 사전
static func plan(world: World, realm: RealmData, candidates: Array[int], need: float) -> Dictionary:
	var out := {}
	var goals := []  # [목표 성, 보급할 내 집결지]
	for dst in candidates:
		var near := AiWar.stage_for(world, realm.id, dst)
		if near >= 0:  # 없으면 뱃길로만 닿은 나루: 그대로 치면 됨
			goals.append([dst, near])
	goals.append_array(_river_goals(world, realm))
	for g in goals:
		var dst: int = g[0]
		var stage: int = g[1]
		var target := world.cities[dst]
		var believed := Intel.believed_soldiers(world, realm.id, dst)
		believed += Militia.believed_extra(target, believed)
		var want := maxf(believed * AiStrategy.defense_factor(realm) * need, AiWar.min_army(target))
		var now := Supply.flow_soldiers(world, stage, dst)
		if now >= want:
			continue  # 지금 보급로로 넉넉함
		var open := Supply.open_flow(world, stage, dst)
		if open.blocks.is_empty() or open.fed < want or open.fed < now * GameConfig.OPEN_ROUTE_GAIN:
			continue
		var first: int = open.blocks[0]
		var worth: float = target.census.population * GameConfig.AI_OP_WORTH_SHARE
		if first != dst and worth > float(out.get(first, {"worth": 0.0}).worth):
			out[first] = {"worth": worth, "goal": dst}
	return out


## 강을 따라 남의 나루 1~AI_OP_MAX_PORTS 곳 너머에 있는 성 중 탐나는(인구 ÷ 뚫을 나루 수) 곳 AI_OP_GOALS 개: [[목표, 집결지], ...].
## 집결지는 배가 가장 많은 묶음 (가까워도 배가 없으면 먹일 수 없음)
static func _river_goals(world: World, realm: RealmData) -> Array:
	var found := {}  # 목표 → [값어치, 집결지, 배]
	for base in Commandery.bases_of(world, realm.id):
		var port := -1
		var boats := 0
		for c in Commandery.group(world, base):
			var n := RiverMarch.usable_boats(world.cities[c])
			boats += n
			if n > 0 and world.water_links.has(c) and (port < 0 or n > RiverMarch.usable_boats(world.cities[port])):
				port = c
		if port < 0:
			continue
		var tree := RiverMarch._tree(world, port, realm.id, true)
		for dst: int in tree.dist:
			var city := world.cities[dst]
			if world.diplomacy.friendly(city.realm, realm.id) or world.war.besieged(dst):
				continue
			var blocks := 0
			var p: int = tree.prev.get(dst, port)
			while p != port and blocks <= GameConfig.AI_OP_MAX_PORTS:
				blocks += 0 if world.diplomacy.friendly(world.cities[p].realm, realm.id) else 1
				p = tree.prev[p]
			if blocks < 1 or blocks > GameConfig.AI_OP_MAX_PORTS:
				continue
			var worth: float = city.census.population / (blocks + 1.0)
			if not found.has(dst) or boats > found[dst][2]:
				found[dst] = [worth, base, boats]
	var list := []
	for dst: int in found:
		list.append([found[dst][0], dst, found[dst][1]])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var out := []
	for item in list:
		if out.size() >= GameConfig.AI_OP_GOALS:
			break
		if not AiOpportunity.assess(world, realm, item[1]).blocked:
			out.append([item[1], item[2]])
	return out
