class_name ConvoyRaids
extends RefCounted
## 이 파일이 하는 일: 지나친 적 현성이 보급로를 끊습니다. (사용자 결정 2027-01-01: 적 현성 병사가 가까운 길의 수송대를 습격하는 규칙은 "무조건 있어야지")
##
## [습격] 병사가 있는 적 성에서 RAID_REACH 안을 짐 실은 수송대가 지나가면, 하루 RAID_CHANCE 확률로 성안 병사의 RAID_PARTY_SHARE 가 나와 덮침.
##   - 둘러싸인(포위된) 성은 나올 수 없음 → 지나치려면 먼저 빼앗거나, 병사를 남겨 에워싸거나, 수송대에 호위를 붙여야 함
##   - 수송대와 그 적 성 사이를 수송대 편 성이 가로막고 있으면 그 너머까지는 못 나옴 (screened, 사용자 지적 2027-01-02)
##   - 숲·산길은 눈에 덜 띄고(WorldTerrain.hide_factor), 강 위의 배는 덮치기 어려움(RAID_BOAT_MULT)
##   - 호위(ConvoyEscort)가 없거나 습격대보다 훨씬 적으면: 수송인은 달아나고 짐은 그 성 창고로 감
##   - 습격대가 호위의 RAID_DARE_RATIO 배가 안 되면 덤비지 않음. 그 사이면 길에서 야전 (이기면 짐을 빼앗고, 지거나 비기면 제 성으로 돌아감)
##   - 한 번 나온 성은 RAID_COOLDOWN_DAYS 동안 쉼. 성마다 "길목 습격" 정책으로 끌 수 있음 (CityData.policy["raid"])
## [막힌 길] 이미 떠난 수송대도, 앞에 있는 성이 적에게 넘어가면 그 자리에서 돌아섬(turn_back). 미처 못 돌아서고 적 성에 닿으면 붙잡힘(stopped_at)
## 다른 세력에게 주는 예물 수송대(Army.deliver_realm)는 사신 행렬이라 건드리지 않음. 플레이어와 AI 가 같은 규칙을 씀.

## 길 위의 자리를 몇 군데 재어 가까운 성을 찾을지
const SAMPLES := 8


## 하루 진행 (WarSystem 이 수송대가 움직인 뒤 부름)
static func daily(world: World) -> void:
	if world.today < GameConfig.AI_WAR_START_DAY:
		return  # 게임 처음 준비 기간에는 서로 건드리지 않음 (AI 출정과 같음)
	for convoy: Army in world.war.armies.duplicate():
		if not is_prey(convoy) or convoy.state != Army.State.MARCH or not convoy.is_on_road():
			continue
		var pos := convoy.world_pos(world)
		var reach := GameConfig.RAID_REACH * minf(WorldTerrain.hide_factor(pos), 1.0)
		var near := near_leg(world, convoy.from_city(), convoy.to_city(), convoy.boats > 0)
		for c in near:
			var city := world.cities[c]
			if city.world_pos.distance_to(pos) > reach or world.today < city.next_raid_day or not can_raid(world, c, convoy.realm) \
					or not PopulationPolicy.is_on(city, "raid") or screened(world, c, pos, convoy.realm, near):
				continue
			var luck := world.rng.randf_range(1.0 - GameConfig.RAID_PARTY_SPREAD / GameConfig.RAID_PARTY_SHARE, 1.0 + GameConfig.RAID_PARTY_SPREAD / GameConfig.RAID_PARTY_SHARE)
			var party := mini(int(city.census.soldiers * GameConfig.RAID_PARTY_SHARE * luck), GameConfig.RAID_PARTY_MAX)
			if party < GameConfig.RAID_PARTY_MIN or party < convoy.alive_count() * GameConfig.RAID_DARE_RATIO:
				continue
			if world.rng.randf() >= GameConfig.RAID_CHANCE * (GameConfig.RAID_BOAT_MULT if convoy.boats > 0 else 1.0):
				continue
			strike(world, c, convoy, party)
			break


## 덮칠 만한 수송대: 짐을 싣고 내 편에게 가는(또는 싣고 돌아가는) 수송대
static func is_prey(convoy: Army) -> bool:
	return convoy.is_convoy() and (convoy.cargo > 0.0 or convoy.herd > 0) and convoy.deliver_realm < 0 and convoy.state != Army.State.DONE


## 이 성이 realm 세력의 수송대를 덮칠 수 있는 처지인지 (주인이 있고, 우리 편이 아니고, 둘러싸이지 않음)
static func can_raid(world: World, city_id: int, realm: int) -> bool:
	var owner := world.cities[city_id].realm
	return owner != RealmData.NONE and not world.diplomacy.friendly(owner, realm) and not world.cities[city_id].blockaded \
			and not world.war.besieged(city_id)


## 적 성 raider 와 pos 에 있는 수송대 사이를 수송대 편 성이 막고 있는지 (near = 그 구간 둘레의 성들, near_leg).
## 막는 성 = 수송대 편이고, 나설 병사가 있고, 포위되지 않았고, 그 성을 거쳐 가도 곧장 가는 것보다 RAID_SCREEN_DETOUR 배를 넘지 않는 성 (거의 가는 길목)
static func screened(world: World, raider: int, pos: Vector2, realm: int, near: PackedInt32Array) -> bool:
	var from := world.cities[raider].world_pos
	var straight := from.distance_to(pos)
	for s in near:
		var city := world.cities[s]
		var left := city.world_pos.distance_to(pos)
		if left < straight and city.world_pos.distance_to(from) + left <= straight * GameConfig.RAID_SCREEN_DETOUR \
				and city.realm != RealmData.NONE and world.diplomacy.friendly(city.realm, realm) \
				and int(city.census.soldiers) >= GameConfig.RAID_PARTY_MIN and not world.war.besieged(s):
			return true
	return false


## 성안 병사가 soldiers 명일 때 나올 것으로 어림하는 습격대 인원 (실제로는 그때그때 조금 다름)
static func party_size(soldiers: int) -> int:
	return mini(int(soldiers * GameConfig.RAID_PARTY_SHARE), GameConfig.RAID_PARTY_MAX)


## 습격대가 나옴: 호위가 맞설 만하면 야전, 아니면 그대로 빼앗음
static func strike(world: World, city_id: int, convoy: Army, party: int) -> void:
	var city := world.cities[city_id]
	city.next_raid_day = world.today + GameConfig.RAID_COOLDOWN_DAYS
	var guards := convoy.alive_count()
	if guards < party * GameConfig.ESCORT_STAND_RATIO:
		seize(world, convoy, city_id, "%s 병사 %d명이 길목에서 덮침" % [city.name, party])
		return
	var army := _sortie(world, city_id, party, convoy)
	if army == null:
		return
	WarSystem.start_field(world, convoy, army)
	var wb := world.war.battles[world.war.battles.size() - 1]
	wb.raid = true
	wb.world_pos = convoy.world_pos(world)
	_tell(world, convoy, city, "%s 병사 %d명이 %s를 덮쳐, 호위 %d명이 맞서 싸웁니다" % [city.name, army.alive_count(), convoy.label, guards])


## 습격대를 꾸림: 실제 병사가 성을 나와 수송대가 있는 길 위에 섬. 싸움이 끝나면 성으로 돌아감 (BlockadeBattles.after_field 의 출격대와 같음)
static func _sortie(world: World, city_id: int, count: int, convoy: Army) -> Army:
	var units := ArmyBuilder.build(world, city_id, count, 0)
	if units.is_empty():
		return null
	var city := world.cities[city_id]
	var army := Army.new()
	army.id = world.war.next_army_id
	world.war.next_army_id += 1
	army.realm = city.realm
	army.home_city = city_id
	army.target_city = city_id
	army.left_on = world.today
	army.sally = true
	army.units = units
	army.path = [convoy.from_city(), convoy.to_city()] as Array[int]
	army.progress = convoy.progress
	army.prev_road_t = army.road_t()
	army.label = "%s %s 습격대" % [Realms.realm_name(world, city.realm), city.name]
	for pid in army.member_ids():
		world.store.set_army(pid, army.id)
	var n := army.alive_count()
	army.food = minf(army.daily_food() * GameConfig.SALLY_FOOD_DAYS, maxf(city.food, 0.0))
	city.move_food(-army.food, FoodBook.Why.ARMY)
	for key in ["population", "adults", "soldiers"]:
		city.census[key] -= n
	world.war.armies.append(army)
	return army


## 짐을 빼앗김: 수송인과 호위는 흩어져 달아나고, 식량은 그 성의 군주 창고로
static func seize(world: World, convoy: Army, city_id: int, how: String) -> void:
	var city := world.cities[city_id]
	var loot := convoy.cargo + convoy.food
	city.move_food(loot, FoodBook.Why.LOOT)
	city.count("raided_food", int(loot))
	remember(world, convoy.realm, city_id, loot)
	city.horses += convoy.herd
	var lost := " · 말 %d필을 빼앗김" % convoy.herd
	_tell(world, convoy, city, "%s! %s" % [how, convoy.label + lost if convoy.herd > 0 else "%s의 식량 %d을 빼앗김" % [convoy.label, int(loot)] if convoy.cargo > 0.0 else "빈 수레를 버리고 달아남"])
	convoy.cargo = 0.0
	convoy.herd = 0
	convoy.food = 0.0
	ConvoyEscort.release(world, convoy, WarOutcome.fallback_city(world, convoy, convoy.from_city()))
	Supply.scatter_train(world, convoy)
	convoy.state = Army.State.DONE


## 호위와 습격대의 야전이 끝남 (WarOutcome._resolve_field 가 군대 정리 뒤에 부름). 습격대 쪽 뒷정리는 after_field 가 함
static func after_battle(world: World, convoy: Army, foe: Army, lost: bool) -> void:
	if not lost:
		convoy.state = Army.State.MARCH  # 이겼거나 비김: 짐을 지키고 가던 길을 계속 감
		if convoy.realm == world.player_realm:
			world.war.add_log(world, "%s, 습격을 물리치고 계속 감" % convoy.label)
		return
	if foe.sally and world.cities[foe.home_city].realm == foe.realm:
		seize(world, convoy, foe.home_city, "%s가 호위를 깨뜨림" % foe.label)
		return
	Supply.raid(world, convoy, foe)


## 빼앗긴 식량을 기억해 둠 → AI 는 그 성을 먼저 치려 함 (AiWar). {성: [잃은 식량, 마지막 날]}
static func remember(world: World, victim: int, city_id: int, loot: float) -> void:
	if victim < 0 or victim >= world.realms.size():
		return
	var notes: Dictionary = world.realms[victim].raided_by
	notes[city_id] = [lost_to(world, victim, city_id) + loot, world.today]


## 최근 RAID_MEMORY_DAYS 일 사이에 이 성의 습격으로 잃은 식량
static func lost_to(world: World, victim: int, city_id: int) -> float:
	if victim < 0 or victim >= world.realms.size():
		return 0.0
	var note: Array = world.realms[victim].raided_by.get(city_id, [])
	return note[0] if not note.is_empty() and world.today - int(note[1]) <= GameConfig.RAID_MEMORY_DAYS else 0.0


# ─────────────────────────────────────────────
# 막힌 길
# ─────────────────────────────────────────────

## 짐을 싣고 가는데 앞에 있는 성이 적에게 넘어갔으면 그 자리에서 돌아섬. 돌아섰으면 true
static func turn_back(world: World, convoy: Army) -> bool:
	if not is_prey(convoy) or convoy.mission != Army.Mission.SUPPLY:
		return false
	var last := convoy.path.size() - 1
	for i in range(convoy.leg + 1, last + 1):
		if i == last and convoy.supply_city < 0 and not convoy.relay:
			break  # 군대에게 가는 수송대의 끝은 원래 적 성 앞
		if closed(world, convoy.path[i], convoy.realm):
			if convoy.realm == world.player_realm:
				world.war.add_log(world, "%s, %s이(가) 적에게 넘어가 길이 막혀 돌아섬" % [convoy.label, world.cities[convoy.path[i]].name])
			Convoys._go_home(world, convoy, convoy.from_city())
			return true
	return false


## 길 가운데 성에 닿음: 적이 지키는 성이면 붙잡힘 (짐이 없는 수레도 지나가지 못함). 붙잡혔으면 true
static func stopped_at(world: World, convoy: Army, node: int) -> bool:
	if convoy.deliver_realm >= 0 or not closed(world, node, convoy.realm) or int(world.cities[node].census.soldiers) <= 0:
		return false
	seize(world, convoy, node, "%s을(를) 지나려다 성문에서 붙잡힘" % world.cities[node].name)
	return true


## realm 의 수송대가 지나갈 수 없는 적 성인지 (우리 편이 둘러싸고 있으면 지나갈 수 있음)
static func closed(world: World, city_id: int, realm: int) -> bool:
	var owner := world.cities[city_id].realm
	if owner == RealmData.NONE or world.diplomacy.friendly(owner, realm):
		return false
	var b := world.war.blockade_at(city_id)
	return b == null or not world.diplomacy.friendly(b.realm, realm)


# ─────────────────────────────────────────────
# 길과 성의 거리
# ─────────────────────────────────────────────

## a~b 구간을 지나는 동안 습격이 닿을 수 있는 성들 (지도는 변하지 않으므로 구간마다 한 번만 재어 기억)
static func near_leg(world: World, a: int, b: int, by_boat: bool) -> PackedInt32Array:
	var key := Vector3i(mini(a, b), maxi(a, b), 1 if by_boat else 0)
	if world.raid_legs.has(key):
		return world.raid_legs[key]
	var spots := _spots(world, key.x, key.y, by_boat)
	var step := 0.0  # 잰 자리 사이의 빈틈만큼 넉넉하게 모음 (정확한 거리는 daily 가 다시 봄)
	for i in SAMPLES:
		step = maxf(step, spots[i].distance_to(spots[i + 1]))
	var out := PackedInt32Array()
	for c in world.cities:
		for p in spots:
			if c.world_pos.distance_to(p) <= GameConfig.RAID_REACH + step / 2.0:
				out.append(c.id)
				break
	world.raid_legs[key] = out
	return out


## a~b 구간 위의 자리들 (고르게 SAMPLES + 1 곳)
static func _spots(world: World, a: int, b: int, by_boat: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var river := by_boat and Waterways.has(world, a, b)
	for i in SAMPLES + 1:
		var t := float(i) / SAMPLES
		out.append(Waterways.point_at(world, a, b, t) if river else world.cities[a].world_pos.lerp(world.cities[b].world_pos, t))
	return out


## 이 길을 지나는 realm 세력의 수송대를 덮칠 수 있는 적 성들과 병사 수 (아는 만큼만, Intel): {성: 병사}
static func threats(world: World, path: Array[int], realm: int, by_boat: bool = false) -> Dictionary:
	var out := {}
	for i in path.size() - 1:
		var near := near_leg(world, path[i], path[i + 1], by_boat)
		for c in near:
			if not out.has(c) and can_raid(world, c, realm):
				var n := int(Intel.believed_soldiers(world, realm, c))
				if party_size(n) >= GameConfig.RAID_PARTY_MIN and _exposed(world, c, path[i], path[i + 1], realm, by_boat, near):
					out[c] = n
	return out


## 이 구간을 지나는 동안 적 성 c 가 가로막히지 않고 닿을 수 있는 자리가 있는지
static func _exposed(world: World, c: int, a: int, b: int, realm: int, by_boat: bool, near: PackedInt32Array) -> bool:
	var spots := _spots(world, a, b, by_boat)
	var gap := spots[0].distance_to(spots[1]) / 2.0
	for p in spots:
		if world.cities[c].world_pos.distance_to(p) <= GameConfig.RAID_REACH + gap and not screened(world, c, p, realm, near):
			return true
	return false


## 플레이어와 관계있는 습격만 알림으로 띄움 (내 수송대가 당했거나, 내 성이 덮쳤거나)
static func _tell(world: World, convoy: Army, city: CityData, text: String) -> void:
	if convoy.realm == world.player_realm:
		FoodRelief.alert(world, world.cities[convoy.home_city], "raid", text, 0, city)
	elif city.realm == world.player_realm:
		world.war.add_log(world, text)
