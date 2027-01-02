class_name ExpeditionReport
extends RefCounted
## 이 파일이 하는 일: 출정 창 오른쪽(고른 대로 보내면 어떻게 되는지)의 줄들을 만듭니다. (ExpeditionPanel 에서 나눔, 2027-01-02)
## 세계를 읽기만 하고 아무것도 바꾸지 않습니다.

const S := preload("res://scripts/view/report_style.gd")


static func open_better(now: float, open: Dictionary) -> bool:
	return not open.blocks.is_empty() and open.fed >= maxf(now, 1.0) * GameConfig.OPEN_ROUTE_GAIN


## 도착한 뒤 계속 먹일 수 있는 병사 수: 지금 보급로와, 막는 나루를 차지했을 때
static func supply_row(world: World, a: int, t: int, count: int) -> Dictionary:
	var now := Supply.flow_soldiers(world, a, t)
	var open := Supply.open_flow(world, a, t)
	var sub := ""
	if not open.blocks.is_empty() and open.fed > maxf(now, 0.0):
		var names := PackedStringArray()
		for c in open.blocks:
			names.append(world.cities[c].name)
		sub = "나루 %s을(를) 차지하면 뱃길로 약 %s명까지%s" % [", ".join(names), S.comma(int(open.fed)), " (추천)" if open_better(now, open) else ""]
	return S.row("보급로", "너무 멀어 닿지 못함" if now < 0.0 else "약 %s명" % S.comma(int(now)), sub, {"tone": "bad" if now < count else "", "tip": "수송대가 도착한 뒤에도 계속 먹일 수 있는 병사"})


## 수송대가 지날 길 곁의 적 성: 지나치면 그 성 병사가 수송대를 덮침 (ConvoyRaids, 2027-01-01). 없으면 빈 배열
static func raid_rows(world: World, a: int, t: int) -> Array:
	var route := SupplyRoute.plan(world, t, world.player_realm)
	var from := -1
	for c in Commandery.group(world, a):
		if c != t and route.best_mode(c) >= 0 and (from < 0 or route.best_days(c) < route.best_days(from)):
			from = c
	if from < 0:
		return []
	var leg := route.leg(from, route.best_mode(from))
	var foes := ConvoyRaids.threats(world, leg.path, world.player_realm, leg.boat)
	foes.erase(t)  # 목표 성은 둘러싸여 나오지 못함
	if foes.is_empty():
		return []
	var names := PackedStringArray()
	var total := 0
	for c: int in foes:
		total += foes[c]
		if names.size() < 4:
			names.append(world.cities[c].name)
	return [S.row("보급로 곁의 적 성", "%d곳" % foes.size(), "%s%s · 병사 약 %s명" % [", ".join(names), " 등" if foes.size() > names.size() else "", S.comma(total)],
		{"tone": "warn", "tip": "그냥 지나치면 성안 병사가 나와 수송대를 덮칩니다.\n먼저 빼앗거나, 군대를 보내 에워싸거나, 내정 창의 [수송대 호위]로 병사를 딸려 보내세요"})]


## 짐을 무엇으로 나르는지: 배 / 수레 / 병사가 들고 감
static func transport_row(world: World, river: Dictionary, need: Dictionary, carts: int, porters: int, by_boat: bool) -> Dictionary:
	if by_boat:
		var sub := "%s 나루에서 타고, 배가 모이는 데 약 %d일. " % [world.cities[river.port].name, ceili(RiverMarch.gather_days(river, world, need.boats))]
		if need.food_boats > 0:
			sub += "그중 %d척에 군량을 싣습니다. " % need.food_boats
		elif carts > 0:
			sub += "수레 %d대를 싣고 가 내린 뒤 끕니다. " % carts
		sub += "물러날 때도 배가 빠르면 배로 옵니다" if river.all_boat else "내리면 배가 돌아가 물러날 때는 걸어옵니다"
		return S.row("배", "%d척 · 사공 %d명" % [need.boats, need.boats * GameConfig.BOAT_CREW], sub)
	if carts > 0:
		return S.row("치중대", "수레 %d대 · 수송인 %d명" % [carts, carts * GameConfig.CART_CREW], "", {"tip": "짐꾼으로 꾸릴 수 있는 수레는 %d대" % porters})
	return S.row("치중대", "없음", "병사가 군량을 지고 가서 빠릅니다")


## 싸워 차지할 나루 목록과 지키는 병사 어림
static func blocks_row(world: World, blocks: Array, assault: bool) -> Dictionary:
	var parts := PackedStringArray()
	for c in blocks:
		var believed := Intel.believed_soldiers(world, world.player_realm, c)
		parts.append("%s 약 %d명" % [world.cities[c].name, roundi(believed + Militia.believed_extra(world.cities[c], believed))])
	return S.row("막는 나루", ", ".join(parts), "닿는 대로 %s해 차지하고 수비대를 남긴 뒤 계속 갑니다. 싸우는 날은 걸리는 날에 안 들어 있습니다" % (
			"강습" if assault else "포위"), {"tone": "warn"})


## 출정한 뒤 국경 현과 요충지 나루에 남는 수비대 (사용자 요청 2027-01-02: 모두 모으면 국경이 빔)
static func guard_rows(world: World, members: PackedInt32Array, count: int) -> Array:
	var kept := Muster.kept_in(world, members)
	if kept <= 0:
		return []
	var over := count - (Muster.soldiers(world, members) - kept)
	if over > 0:
		return [S.alert("국경 수비대 %s명 중 %s명까지 데려갑니다" % [S.comma(kept), S.comma(mini(over, kept))])]
	return [S.row("국경에 남는 수비대", "%s명" % S.comma(kept), "", {"tip": "적과 맞닿은 현과 그 뒷줄 현, 요충지 나루에 남아 지킵니다.\n병사를 더 많이 고르면 이들도 데려갑니다"})]


## 장군 후보를 채움 (고르던 사람이 아직 있으면 그대로). 항목 번호 = 사람 ID + 1, 0 = 알아서
static func fill_generals(world: World, general_pick: OptionButton, city_id: int) -> void:
	var store := world.store
	var before := general_pick.get_selected_id()
	general_pick.clear()
	general_pick.add_item("알아서 (병력에 맞는 계급)" if not BattleCommand.candidates(world, city_id, 1).is_empty() else "백부장이 없어 십인장이 이끎", 0)
	for id in BattleCommand.candidates(world, city_id, GameConfig.GENERAL_LIST_COUNT):
		general_pick.add_item("%s · 통솔 %d · %s" % [store.names[id], int(store.leadership[id]), PopulationStore.RANK_NAMES[store.rank[id]]], id + 1)
	general_pick.select(maxi(general_pick.get_item_index(before), 0))
