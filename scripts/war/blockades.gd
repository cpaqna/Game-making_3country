class_name Blockades
extends RefCounted
## 포위전 규칙 (2026-12-19, 사용자 요청: 성은 굶겨서 떨어뜨리고 구원군과의 싸움이 핵심).
##
## 역사 근거 (설계 문서 "포위전·보급로·거점 설계안"): 하비(198)·업(204)은 몇 달 포위 끝에 굶주림과 내부 배신으로,
## 성도(214)는 항복으로 떨어졌고, 진창(229)·가맹관은 대군의 강습을 작은 수비대가 막아 냈다.
##
## [시작] 군대가 적 성에 닿으면 (지키는 병사가 있으면) 바로 성벽에 붙지 않고 성을 둘러쌈 (start).
##   - 같은 성을 둘러싼 우리 편(같은 세력·동맹) 군대가 이미 있으면 그 포위에 합류
##   - 짐을 부린 치중대(수레·수송인)는 빈 수레로 고향에 돌아가 다음 수송대로 쓰임 (Convoys.send_train_home)
##   - 출정할 때 "도착하면 바로 강습"을 고른 군대는 예전처럼 곧바로 공성전 (Army.assault_on_arrival)
## [매일] (daily, WarSystem 이 부름)
##   - 둘러싸인 성은 CityData.blockaded = true → Taxation 이 성 밖 수확을 끊고 백성도 비축을 나눠 먹음
##   - 포위군은 그 자리에서 먹고(보급·현지 조달은 WarSystem), 지키는 병사가 0이 되면 그냥 들어감
##   - 성이 떨어질 압력 = 굶주림(비축 일수) + 포위 기간, × 병력 차, 구원군이 오는 중이면 크게 줄어듦
##     압력² × BLOCKADE_FALL_CHANCE 확률로 그날 성이 떨어짐:
##       포위군 세력의 신의가 높을수록 "항복"(성문을 열고 넘어옴, 수비병은 새 주인의 병사)
##       아니면 "내응"(누군가 밤에 성문을 엶 → 성문이 부서진 채로 강습 공성전, 수비 사기 꺾임)
##   - AI 포위군은 병력이 넉넉하면 강습하고, 사기가 무너지면 포위를 풂 (_ai_decide)
##   - 같은 성을 노리는 다른 세력이 닿으면 먼저 둘러싼 포위군과 야전 (BlockadeBattles.contest, 2027-01-02)
##   - 구원군이 닿거나 성안 군대가 출격하면 포위군과 야전 (BlockadeBattles). 야전 중에는 함락·강습 판단을 쉼
## [명령] 플레이어는 전쟁 탭에서 [강습](assault)·[포위 풀기](lift)를 고름.

const Role := PopulationStore.Role


## 군대가 적 성 앞에 닿음: 우리 편 포위가 있으면 합류, 없으면 새 포위
static func start(world: World, army: Army, city_id: int) -> void:
	var war := world.war
	var b := war.blockade_at(city_id)
	army.state = Army.State.BLOCKADE
	army.target_city = city_id
	if not RiverMarch.goes_on(army, city_id):  # 막는 나루를 뚫고 더 갈 군대는 수레와 배를 데리고 있음 (2026-12-26)
		Convoys.send_train_home(world, army)  # 짐을 부린 치중대는 돌아가 수송대로 쓰임 (2026-12-19)
		RiverMarch.release_spare(world, army)  # 군량을 부린 배도 돌아감. 병사가 탈 배는 곁에 남음
	if b != null:
		if not b.armies.has(army):
			b.armies.append(army)
		war.add_log(world, "%s, %s 포위에 합류" % [army.label, world.cities[city_id].name])
		return
	b = Blockade.new()
	b.city = city_id
	b.realm = army.realm
	b.start_day = world.today
	b.armies = [army] as Array[Army]
	war.blockades.append(b)
	world.groups.clear()  # 둘러싸인 성은 병력 묶음에서 빠짐 (Commandery)
	var city := world.cities[city_id]
	city.blockaded = true
	war.add_log(world, "%s 포위 시작: %s %d명이 성을 둘러쌈 (성안 병사 %d명, 민병 %d명)" % [city.name,
			Realms.realm_name(world, army.realm), army.alive_count(), int(city.census.soldiers), Militia.count(city)])
	if city.realm == world.player_realm:
		FoodRelief.alert(world, city, "blockade", "%s이(가) %s에게 포위되었습니다! 성 밖 수확이 끊기고 비축으로 버텨야 합니다 (온 성이 먹으면 식량 약 %d일분)" % [
				city.name, Realms.realm_name(world, army.realm), int(city.food / maxf(city.census.population * GameConfig.FOOD_PER_PERSON_PER_DAY, 1.0))], 0)


## 이 성을 둘러싼 포위가 우리 편 것인지 (합류할 수 있는지)
static func joinable(world: World, army: Army, city_id: int) -> bool:
	var b := world.war.blockade_at(city_id)
	return b != null and world.diplomacy.friendly(b.realm, army.realm)


## 하루 진행: 성마다 포위 표시, 포위마다 정리·압력·함락 판단·AI 판단
static func daily(world: World) -> void:
	var war := world.war
	for b in war.blockades.duplicate():
		tidy(world, b)
		if b.armies.is_empty():
			remove(world, b)
			continue
		var city := world.cities[b.city]
		if world.diplomacy.friendly(city.realm, b.realm):
			end_all(world, b)  # 다른 길로 우리 편이 이미 차지함
			continue
		if b.fighting():
			continue  # 구원군·출격대와 야전 중: 끝날 때까지 함락·강습 판단을 미룸
		if Militia.defenders(city) <= 0:
			_take(world, b, "지키는 병사가 모두 흩어져 %s이(가) 성에 들어감" % Realms.realm_name(world, b.realm))
			continue
		b.pressure = pressure(world, b)
		if world.rng.randf() < b.pressure * b.pressure * GameConfig.BLOCKADE_FALL_CHANCE:
			_fall(world, b)
			continue
		if b.realm != world.player_realm:
			_ai_decide(world, b)
		if world.war.blockades.has(b) and city.realm != world.player_realm:
			BlockadeBattles.ai_sally(world, b)  # 성안 AI 수비가 나가 싸울지
	# 성마다 "둘러싸여 있음" 표시 (강습 공성전 중인 성도 포함) → 내일 Taxation 이 읽음
	for city in world.cities:
		city.blockaded = war.besieged(city.id)


## 성이 떨어질 압력 (0~1): 굶주림 + 포위 기간, × 병력 차, 구원군이 오면 줄어듦
static func pressure(world: World, b: Blockade) -> float:
	var city := world.cities[b.city]
	var hunger := clampf((GameConfig.BLOCKADE_HUNGER_DAYS - city.food_reserve_days()) / GameConfig.BLOCKADE_HUNGER_DAYS, 0.0, 1.0)
	if city.food <= 0.0:
		hunger = 1.0
	var long := clampf(float(b.days(world)) / GameConfig.BLOCKADE_LONG_DAYS, 0.0, 1.0)
	var p := hunger * GameConfig.BLOCKADE_HUNGER_WEIGHT + long * GameConfig.BLOCKADE_LONG_WEIGHT
	# 포위군이 성안 병사보다 훨씬 많으면 버틸 마음이 꺾이고, 적으면 버팀
	var ratio := float(b.soldiers()) / maxf(Militia.defense_power(city), 1.0)  # 민병은 MILITIA_STRENGTH 로 셈
	p *= clampf(ratio / GameConfig.BLOCKADE_RATIO_REF, GameConfig.BLOCKADE_RATIO_MULT_MIN, GameConfig.BLOCKADE_RATIO_MULT_MAX)
	if relief_coming(world, b.city):
		p *= GameConfig.BLOCKADE_RELIEF_HOPE  # 구원군이 온다는 희망
	return clampf(p, 0.0, 1.0)


## 이 성을 구하러 오는 우리 편(성 주인 쪽) 군대가 길 위에 있는지
static func relief_coming(world: World, city_id: int) -> bool:
	var owner := world.cities[city_id].realm
	for a in world.war.armies:
		if a.is_convoy() or (a.state != Army.State.MARCH and a.state != Army.State.MUSTER) or a.mission != Army.Mission.ATTACK:
			continue
		if world.diplomacy.friendly(a.realm, owner) and a.target_city == city_id:
			return true
	return false


# ─────────────────────────────────────────────
# 명령: 강습·포위 풀기 (플레이어는 전쟁 탭, AI 는 _ai_decide)
# ─────────────────────────────────────────────

## 강습: 주력 군대가 성벽에 붙어 공성전을 시작함. 나머지 군대는 공성전이 끝나기를 기다림
static func assault(world: World, b: Blockade, gates_open: bool = false) -> WarBattle:
	tidy(world, b)
	if b.fighting():
		return null  # 구원군·출격대와 야전 중에는 성벽에 붙지 못함
	if b.armies.is_empty():
		remove(world, b)
		return null
	var main := b.armies[0]
	for a in b.armies:
		if a.alive_count() > main.alive_count():
			main = a
	remove(world, b)
	for a in b.armies:
		a.state = Army.State.WAIT  # 공성전이 끝나면 WarSystem 이 다시 도착 처리 (지면 다시 포위)
	var wb := WarSystem.start_siege(world, main, b.city)
	if gates_open and wb != null:
		_open_gates(wb)
	return wb


## 포위 풀기: 모든 포위군이 물러남
static func lift(world: World, b: Blockade) -> void:
	tidy(world, b)
	if b.fighting():
		return  # 야전 중에는 물러나지 못함 (싸움이 끝난 뒤에)
	remove(world, b)
	for a in b.armies:
		WarOutcome.retreat(world, a)
	world.war.add_log(world, "%s 포위를 풂 (%d일)" % [world.cities[b.city].name, b.days(world)])


# ─────────────────────────────────────────────
# 성이 떨어짐
# ─────────────────────────────────────────────

## 항복 또는 내응: 포위군 세력의 신의가 높을수록 항복
static func _fall(world: World, b: Blockade) -> void:
	var city := world.cities[b.city]
	var trust: float = world.realms[b.realm].trust if b.realm >= 0 and b.realm < world.realms.size() else GameConfig.TRUST_START
	var surrender_share := clampf(trust / 100.0, GameConfig.BLOCKADE_SURRENDER_MIN, GameConfig.BLOCKADE_SURRENDER_MAX)
	if world.rng.randf() < surrender_share:
		_take(world, b, "포위 %d일 만에 %s이(가) 항복함 (식량 %d일분 남음)" % [b.days(world), city.name, int(city.food_reserve_days())])
		return
	world.war.add_log(world, "포위 %d일, %s에서 누군가 밤에 성문을 엶!" % [b.days(world), city.name])
	if city.realm == world.player_realm:
		FoodRelief.alert(world, city, "betray", "%s에서 내응이 일어나 성문이 열렸습니다!" % city.name, 0)
	assault(world, b, true)


## 싸우지 않고 성을 차지: 주력 군대가 들어가고(나머지도 들어감), 성안 병사는 새 주인의 병사가 됨
static func _take(world: World, b: Blockade, text: String) -> void:
	remove(world, b)
	world.war.add_log(world, text)
	var first := true
	for a in b.armies:
		if first:
			WarOutcome.capture(world, a, b.city)
			first = false
		elif not RiverMarch.go_on(world, a, b.city):
			WarOutcome.enter_city(world, a, b.city)


## 내응으로 열린 성문: 모든 성문이 부서진 채로 시작하고, 수비 사기가 꺾임
static func _open_gates(wb: WarBattle) -> void:
	var sb := wb.battle as SiegeBattle
	if sb == null:
		return
	for g in sb.siege.gates:
		sb.siege.hit_gate(g, GameConfig.GATE_HP * 10.0)
	for u in sb.units:
		if u.side == 1:
			u.morale *= GameConfig.BLOCKADE_BETRAY_MORALE
	for c in sb.companies:
		if c.side == 1:
			c.morale *= GameConfig.BLOCKADE_BETRAY_MORALE


# ─────────────────────────────────────────────
# AI 포위군의 판단
# ─────────────────────────────────────────────

## 병력이 넉넉하면 강습, 오래 버티면 조금 모자라도 강습, 사기가 무너지면 포위를 풂
static func _ai_decide(world: World, b: Blockade) -> void:
	var city := world.cities[b.city]
	var ratio := float(b.soldiers()) / maxf(Militia.defense_power(city), 1.0)  # 민병은 MILITIA_STRENGTH 로 셈
	if ratio >= GameConfig.AI_ASSAULT_RATIO:
		assault(world, b)
		return
	if b.days(world) >= GameConfig.AI_BLOCKADE_PATIENCE_DAYS and ratio >= GameConfig.AI_LATE_ASSAULT_RATIO:
		assault(world, b)
		return
	var morale := 0.0
	for a in b.armies:
		morale += a.avg_morale()
	if morale / b.armies.size() < GameConfig.AI_BLOCKADE_GIVEUP_MORALE:
		lift(world, b)


# ─────────────────────────────────────────────
# 정리
# ─────────────────────────────────────────────

## 전멸했거나 다른 일로 떠난 군대를 포위에서 뺌
static func tidy(world: World, b: Blockade) -> void:
	b.armies = b.armies.filter(func(a: Army) -> bool:
		return (a.state == Army.State.BLOCKADE or a.state == Army.State.BATTLE) and not a.units.is_empty() \
				and world.war.armies.has(a))


## 포위가 끝난 군대들: 우리 편이 성을 가졌으면 들어가고, 아니면 물러남
static func end_all(world: World, b: Blockade) -> void:
	remove(world, b)
	for a in b.armies:
		if RiverMarch.go_on(world, a, b.city):
			continue
		if world.cities[b.city].realm == a.realm:
			WarOutcome.enter_city(world, a, b.city)
		else:
			WarOutcome.retreat(world, a)


static func remove(world: World, b: Blockade) -> void:
	world.war.blockades.erase(b)
	world.groups.clear()
	world.cities[b.city].blockaded = world.war.besieged(b.city)
