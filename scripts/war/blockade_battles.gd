class_name BlockadeBattles
extends RefCounted
## 포위를 깨는 싸움: 구원군과 성안 출격 (2026-12-19 포위전 2단계, 사용자 요청: 공성전보다 구원군과의 야전이 핵심).
##
## [구원군] 성 주인 편 군대가 포위된 성에 닿으면 성으로 그냥 들어가지 못하고, 성을 둘러싼 적과 성 앞에서 야전을 벌임
##   (relief_arrive, WarSystem._arrive 가 부름). 포위군 중 싸우고 있지 않은 가장 큰 군대가 맞섬.
##   구원군이 이기면 그 포위군은 물러나고, 구원군은 다음 날 다시 성 앞에 서서 남은 포위군과 또 싸우거나 성에 들어감.
##   포위군이 이기면 다시 성을 둘러쌈(포위 날짜는 이어짐), 진 구원군은 물러남.
## [다투는 세력] 같은 성을 노리고 온 다른 세력(동맹이 아닌) 군대도 먼저 온 포위군과 성 앞에서 야전 (contest, 사용자 요청 2027-01-02:
##   "조조가 도착하면 유총군을 쳐야 되잖아". 전에는 먼저 온 쪽이 끝낼 때까지 몇십 일이고 기다리기만 했음).
##   새로 온 쪽이 포위군을 모두 물리치면 제가 성을 둘러싸고, 지거나 비기면 물러남.
##   AI 는 병사가 포위군의 AI_CONTEST_RATIO 배가 안 되면 덤비지 않고 돌아감. 플레이어 군대는 늘 싸움
## [출격] 성안 병사가 성문을 열고 나가 포위군과 야전 (sally). 출격대는 성안 병사의 SALLY_SHARE,
##   SALLY_FOOD_DAYS 일분 식량만 들고 나가며, 싸움이 끝나면 이기든 지든 살아남은 사람은 성으로 돌아옴.
##   플레이어는 전쟁 탭 [출격], AI 는 ai_sally: 성안 병사가 포위군보다 넉넉하면(AI_SALLY_RATIO),
##   또는 식량이 바닥나 가는데(AI_SALLY_DESPERATE_DAYS) 해 볼 만하면(AI_SALLY_DESPERATE_RATIO) 나감.
##   한 번 나가면 AI_SALLY_COOLDOWN_DAYS 동안은 다시 나가지 않음.
## 야전 중에는 Blockades 가 함락·강습 판단을 쉬고, 끝나면 WarOutcome 이 after_field 로 이긴 포위군을 다시 포위에 세움.


# ─────────────────────────────────────────────
# 구원군
# ─────────────────────────────────────────────

## 우리 편 군대가 성에 닿았는데 적이 그 성을 둘러싸고 있으면 야전을 걺. 싸움을 걸었으면(또는 기다려야 하면) true
static func relief_arrive(world: World, army: Army, city_id: int) -> bool:
	var b := world.war.blockade_at(city_id)
	if b == null or world.diplomacy.friendly(b.realm, army.realm) or army.is_convoy():
		return false
	var foe := _free_besieger(b)
	if foe == null:
		return true  # 포위군이 모두 다른 싸움 중: 성 앞에서 하루 기다렸다가 다시 (상태는 MARCH 그대로)
	WarSystem.start_field(world, army, foe)
	world.war.add_log(world, "구원군 도착! %s %d명이 %s를 둘러싼 %s %d명에게 덤벼듦" % [army.label, army.alive_count(),
			world.cities[city_id].name, Realms.realm_name(world, foe.realm), foe.alive_count()])
	return true


# ─────────────────────────────────────────────
# 같은 성을 노리는 다른 세력 (2027-01-02)
# ─────────────────────────────────────────────

## 적 성에 닿았는데 다른 세력이 먼저 둘러싸고 있으면 그 포위군과 야전. 이번 도착 처리가 끝났으면 true,
## 다툴 포위가 없으면 false (WarSystem._arrive_hostile 이 항복·강습·포위를 이어서 처리)
static func contest(world: World, army: Army, city_id: int) -> bool:
	var b := world.war.blockade_at(city_id)
	if b == null or world.diplomacy.friendly(b.realm, army.realm):
		return false
	Blockades.tidy(world, b)
	if b.armies.is_empty():
		Blockades.remove(world, b)  # 방금 싸움에 져 모두 물러난 포위: 이제 이 군대의 차례
		return false
	var foe := _free_besieger(b)
	if foe == null:
		army.state = Army.State.WAIT  # 포위군이 모두 다른 싸움 중: 끝나면 다시
		return true
	var city_name := world.cities[city_id].name
	if army.realm != world.player_realm and army.alive_count() < b.soldiers() * GameConfig.AI_CONTEST_RATIO:
		world.war.add_log(world, "%s %d명, %s을(를) 먼저 둘러싼 %s %d명을 보고 돌아섬" % [army.label, army.alive_count(),
				city_name, Realms.realm_name(world, b.realm), b.soldiers()])
		WarOutcome.retreat(world, army)
		return true
	WarSystem.start_field(world, army, foe)
	world.war.add_log(world, "%s을(를) 두고 다툼: %s %d명이 먼저 둘러싼 %s %d명을 침" % [city_name, army.label, army.alive_count(),
			Realms.realm_name(world, foe.realm), foe.alive_count()])
	return true


# ─────────────────────────────────────────────
# 출격
# ─────────────────────────────────────────────

## 출격할 인원: 성안 병사의 share. 몇십 명뿐인 현성도 EXPEDITION_MIN 명은 나갈 수 있음
## (사용자 지적 2027-01-02: 출격이 안 됨. 전에는 나갈 인원이 100명은 되어야 해서 병사 143명 미만인 성은 늘 막혔음)
static func sally_count(world: World, b: Blockade, share: float = GameConfig.SALLY_SHARE) -> int:
	var n: int = world.cities[b.city].census.soldiers
	return maxi(int(n * share), mini(n, GameConfig.EXPEDITION_MIN))


## 출격할 수 없는 까닭 (할 수 있으면 빈 글자)
static func sally_problem(world: World, b: Blockade) -> String:
	if world.war.siege_at(b.city) != null:
		return "성벽에서 싸우는 중이라 나갈 수 없습니다"
	if _free_besieger(b) == null:
		return "포위군이 다른 싸움 중이라 맞설 적이 없습니다"
	if sally_count(world, b) < GameConfig.EXPEDITION_MIN:
		return "성안 병사가 %d명뿐이라 나갈 수 없습니다 (최소 %d명, 민병은 성만 지킴)" % [int(world.cities[b.city].census.soldiers), GameConfig.EXPEDITION_MIN]
	return ""


## 성안 병사의 share 만큼 나가 포위군과 야전. 나갈 수 없으면 null
static func sally(world: World, b: Blockade, share: float = GameConfig.SALLY_SHARE) -> WarBattle:
	var city := world.cities[b.city]
	var count := sally_count(world, b, share)
	var foe := _free_besieger(b)
	if sally_problem(world, b) != "":
		return null
	var units := ArmyBuilder.build(world, b.city, count, 0)
	if units.is_empty():
		return null
	var war := world.war
	var army := Army.new()
	army.id = war.next_army_id
	war.next_army_id += 1
	army.realm = city.realm
	army.home_city = b.city
	army.left_on = world.today
	army.target_city = b.city
	army.sally = true
	army.units = units
	army.path = [b.city] as Array[int]
	army.label = "%s %s 출격대" % [Realms.realm_name(world, city.realm), city.name]
	for pid in army.member_ids():
		world.store.set_army(pid, army.id)
	var n := army.alive_count()
	# 며칠분 식량만 들고 나감 (싸움이 하루를 넘겨도 굶지 않게)
	var food := minf(army.daily_food() * GameConfig.SALLY_FOOD_DAYS, maxf(city.food, 0.0))
	city.move_food(-food, FoodBook.Why.ARMY)
	army.food = food
	city.census.population -= n
	city.census.adults -= n
	city.census.soldiers -= n
	war.armies.append(army)
	b.last_sally_day = world.today
	war.add_log(world, "%s 성문이 열리고 %d명이 출격! (포위군 %s %d명)" % [city.name, n,
			Realms.realm_name(world, foe.realm), foe.alive_count()])
	WarSystem.start_field(world, army, foe)
	return war.battles[war.battles.size() - 1]


## AI 성의 출격 판단: 넉넉하면 나가 깨뜨리고, 굶어 가면 해 볼 만할 때 마지막으로 나감
static func ai_sally(world: World, b: Blockade) -> void:
	if world.today - b.last_sally_day < GameConfig.AI_SALLY_COOLDOWN_DAYS or b.fighting():
		return
	var city := world.cities[b.city]
	var foe := _free_besieger(b)
	if foe == null:
		return
	var out: float = city.census.soldiers * GameConfig.SALLY_SHARE
	var ratio: float = out / maxf(b.soldiers(), 1.0)
	var desperate := city.food_reserve_days() < GameConfig.AI_SALLY_DESPERATE_DAYS
	if ratio >= GameConfig.AI_SALLY_RATIO or (desperate and ratio >= GameConfig.AI_SALLY_DESPERATE_RATIO):
		sally(world, b)


# ─────────────────────────────────────────────
# 야전이 끝난 뒤 (WarOutcome._resolve_field 가 부름)
# ─────────────────────────────────────────────

## 포위군·출격대의 뒷정리. 처리했으면 true (아니면 WarOutcome 이 보통 야전처럼 처리)
static func after_field(world: World, army: Army, won: bool) -> bool:
	if army.sally:
		# 출격대는 이기든 지든 성으로 돌아감 (그 사이 성을 잃었으면 보통 군대처럼 물러남)
		if world.cities[army.home_city].realm == army.realm:
			WarOutcome.enter_city(world, army, army.home_city)
		else:
			army.sally = false
			WarOutcome.retreat(world, army)
		return true
	if won and army.mission == Army.Mission.ATTACK:
		var b := world.war.blockade_at(army.target_city)
		if b != null and b.armies.has(army):
			army.state = Army.State.BLOCKADE  # 이긴 포위군은 다시 성을 둘러쌈
			return true
		if army.at_city() and not world.diplomacy.friendly(world.cities[army.from_city()].realm, army.realm):
			army.state = Army.State.WAIT  # 포위군을 물리친 쪽: 그 성 앞에 남아 남은 포위군과 또 싸우거나 성을 둘러쌈 (contest)
			return true
	return false


## 포위군 중 지금 싸우고 있지 않은 가장 큰 군대 (없으면 null)
static func _free_besieger(b: Blockade) -> Army:
	var best: Army = null
	for a in b.armies:
		if a.state == Army.State.BLOCKADE and (best == null or a.alive_count() > best.alive_count()):
			best = a
	return best
