class_name WarSystem
extends SimSystem
## 군대와 전투를 6시간(한 때)씩 진행합니다. (Phase 4-③, 시뮬레이션 순서의 맨 끝. 2027-01-02 하루씩 → 6시간씩)
##
## [시계 하나] 전투는 하루에 정확히 BATTLE_TICKS_PER_DAY 틱씩 진행됩니다.
##   - 평소: 한 때(6시간)가 지날 때 그때까지의 틱을 돌림 (Simulation.step_quarter)
##   - 내 전투가 있을 때: GameLoop 가 프레임마다 battle_tick() 을 조금씩 부르고, 6시간치 틱이 차면 한 때를 넘김
##   어느 쪽이든 전투 결과는 똑같습니다. (설계서 4-D: 보든 안 보든 같은 엔진)
##
## [때마다] 끝난 전투 정리, 군량, 행군, 마주침, 영채에 닿은 적, 수송대 만남, 척후 걸음을 하루의 1/4 만큼씩 (advance)
## [날이 바뀌는 때의 순서] (남은 전투 틱) → 끝난 전투 정리(WarOutcome) → 자연사 정리
##   → 현지 조달·군량 → 행군(수송대는 Convoys.march) → 마주침 → 포위(Blockades) → 영채(꺼내기·둔전·적 도착) → 수송대 약탈·마중 → 새 수송대
##   → 척후 → 백성의 보고 (Phase 4-⑥)


func get_system_name() -> String:
	return "전쟁"


## 모든 전투를 한 틱 진행 (GameLoop 도 부름)
static func battle_tick(world: World) -> void:
	for wb in world.war.battles:
		if not wb.battle.finished:
			wb.battle.weather = Weather.at(world, wb.world_pos)  # 그 자리 오늘 날씨
			wb.battle.step()
	world.war.tick_in_day += 1


func on_quarter(world: World) -> void:
	advance(world, false)


func on_day(world: World) -> void:
	advance(world, true)


## 6시간만큼 진행. day_end = 날이 바뀌는 때인지 (집결·포위·둔전·습격·새 수송대·백성의 보고는 이때 하루 한 번)
static func advance(world: World, day_end: bool) -> void:
	var share := 1.0 / GameConfig.QUARTERS_PER_DAY
	var war := world.war
	# (이번 때의 전투 틱은 Simulation.step_quarter 가 이미 돌림)
	# 끝난 전투 정리
	for wb in war.battles:
		if wb.battle.finished and not wb.resolved:
			WarOutcome.resolve(world, wb)
	war.battles = war.battles.filter(func(wb: WarBattle) -> bool: return not wb.resolved)
	if day_end:
		_bury(world)
	for army in war.armies:
		army.trail.clear()
	for army in war.armies:
		if army.is_convoy():
			if army.state == Army.State.MARCH:
				Convoys.march(world, army, share)
		elif army.state == Army.State.MARCH:
			_supply(world, army, share)
			_march(world, army, share)
		elif army.state == Army.State.MUSTER:
			_supply(world, army, share)
			if day_end:
				Muster.daily(world, army)  # 여러 현의 병사가 모이는 중 (2026-12-23)
		elif army.state == Army.State.WAIT or army.state == Army.State.BATTLE or army.state == Army.State.CAMP \
				or army.state == Army.State.BLOCKADE:
			Depots.forage(world, army, share)  # 적 도시 앞이면 들판에서 거둠
			_supply(world, army, share)  # 기다리거나 싸우거나 영채를 지키거나 포위하는 동안에도 먹음
			if army.state == Army.State.WAIT:
				_arrive_hostile(world, army, army.from_city())
	_find_encounters(world)
	if day_end:
		Blockades.daily(world)  # 포위: 성이 떨어질 압력·항복·내응·AI 강습 (2026-12-19)
		Depots.daily(world)
	Depots.watch(world)  # 영채에 닿은 적
	Convoys.find_meetings(world)
	if day_end:
		ConvoyRaids.daily(world)  # 적 성 병사가 길목에서 수송대를 덮침 (2027-01-01)
		Convoys.order_convoys(world)
		SupplyRequest.watch(world)  # 내 군대의 군량이 바닥나 가면 알림 (2027-01-02)
	Scouts.advance(world, share)  # 척후 (Phase 4-⑥)
	if day_end:
		FarmerWatch.daily(world)  # 백성의 보고
	war.armies = war.armies.filter(func(a: Army) -> bool: return a.state != Army.State.DONE)


## 길 위에서 자연사한 사람을 빼고, 아무도 남지 않은 군대를 지움 (하루 한 번)
static func _bury(world: World) -> void:
	for army in world.war.armies:
		if army.state == Army.State.MARCH or army.state == Army.State.WAIT or army.state == Army.State.CAMP \
				or army.state == Army.State.BLOCKADE or army.state == Army.State.MUSTER:
			army.compact(world.store)
			if army.is_convoy() and army.crew.is_empty():
				ConvoyEscort.release(world, army, WarOutcome.fallback_city(world, army, army.from_city()))
				army.state = Army.State.DONE
			elif not army.is_convoy() and army.units.is_empty():
				Supply.scatter_train(world, army)
				army.state = Army.State.DONE


# ─────────────────────────────────────────────
# 군량
# ─────────────────────────────────────────────

## share 일치(1 = 하루) 군량을 먹고, 모자라면 사기와 체력이 떨어짐
static func _supply(_world: World, army: Army, share: float = 1.0) -> void:
	army.food -= army.daily_food() * share
	if army.food >= 0.0:
		return
	army.food = 0.0
	for u in army.units:
		u.morale = maxf(u.morale - GameConfig.NO_FOOD_MORALE_LOSS * share, 0.0)
		for i in u.members.size():
			if u.alive[i] == 1:
				u.hp[i] = maxf(u.hp[i] - GameConfig.NO_FOOD_STAMINA_LOSS * share, 1.0)


# ─────────────────────────────────────────────
# 행군과 도착
# ─────────────────────────────────────────────

## share 일(1 = 하루)만큼 행군
static func _march(world: World, army: Army, share: float = 1.0) -> void:
	army.prev_road_t = army.road_t()
	if army.push_on >= 0 and army.mission == Army.Mission.ATTACK:
		army.target_city = army.push_on  # 막는 나루에서 싸우는 동안 바뀌었던 목적지를 되돌림
	if not army.is_on_road():
		_arrive(world, army, army.from_city())
		return
	# 성에 닿고도 시간이 남으면 다음 길로 이어 걸음 (2027-01-02 사용자 결정: 실제 거리만큼 행군)
	var left := share
	while left > 0.0 and army.state == Army.State.MARCH and army.is_on_road():
		if RiverMarch.before_leg(world, army):
			return  # 배에 타거나 내리는 중
		left = _step(army, left, leg_days(world, army))
		if left >= 0.0:
			army.finish_leg()
			_arrive(world, army, army.from_city())


## 남은 시간(left, 날 수)만큼 지금 구간을 감. 구간을 다 가면 그러고도 남은 시간을, 다 못 가면 음수를 돌려줌
static func _step(army: Army, left: float, days: float) -> float:
	var need := (1.0 - army.progress) * days
	if need > left:
		army.progress += left / days
		return -1.0
	return left - need


## 군대가 지금 구간을 처음부터 끝까지 가는 데 걸리는 날
static func leg_days(world: World, army: Army) -> float:
	if army.sails():
		return Waterways.days(world, army.from_city(), army.to_city())
	return Realms.travel_days(world, army.from_city(), army.to_city()) \
			/ (army.speed_factor() * Weather.march_mult(Weather.at(world, army.world_pos(world))))  # 비·눈이면 길이 진창


## 도시에 닿았을 때: 적 도시 → 공성(또는 무혈 입성), 내 도시이고 목적지 → 주둔, 내 도시인데 지나가는 길 → 계속
static func _arrive(world: World, army: Army, city_id: int) -> void:
	var city := world.cities[city_id]
	if not world.diplomacy.friendly(city.realm, army.realm):
		_arrive_hostile(world, army, city_id)
	elif BlockadeBattles.relief_arrive(world, army, city_id):
		pass  # 우리 편 성을 적이 둘러싸고 있음 → 성 앞에서 포위군과 야전 (구원군)
	elif city.realm != army.realm:
		if not army.is_on_road():  # 가는 사이 목표가 동맹이 됨 → 돌아감 (지나가는 동맹 도시는 그냥 지나감)
			WarOutcome.retreat(world, army)
	elif not army.is_on_road():
		world.war.add_log(world, "%s, %s에 도착해 주둔" % [army.label, city.name])
		WarOutcome.enter_city(world, army, city_id)


## 적(또는 주인 없는) 도시 앞: 이미 공성전이 있으면 기다리고, 지키는 병사가 없으면 바로 점령,
## 있으면 성을 둘러싸 포위 (2026-12-19 포위전, Blockades). "도착하면 바로 강습"을 고른 군대만 곧바로 공성전
static func _arrive_hostile(world: World, army: Army, city_id: int) -> void:
	var war := world.war
	var city := world.cities[city_id]
	if world.diplomacy.friendly(city.realm, army.realm):
		army.state = Army.State.MARCH  # 기다리는 사이 우리 편(또는 동맹)이 점령함 → 계속 감
		return
	if war.siege_at(city_id) != null:
		army.state = Army.State.WAIT
		return
	army.target_city = city_id
	Muster.on_threat(world, city_id)  # 여기서 모이던 적 병사는 성을 지킴 (2026-12-23)
	world.diplomacy.mark_war(army.realm, city.realm, world.today)  # 최근에 싸운 세력 (AiStrategy 주적)
	# 지키는 사람이 없는 성(병사도 민병도 없음)은 바로 점령. 민병만 있는 성은 압도적이거나 백성이 굶으면 항복 (Militia, 2026-12-23)
	var surrender := Militia.surrenders(city, army.alive_count())
	if Militia.defenders(city) <= 0 or surrender:
		var b := war.blockade_at(city_id)
		if b != null:
			world.groups.clear()
			war.blockades.erase(b)  # 남의 포위가 있던 빈 성: 먼저 들어간 쪽이 차지
		if surrender:
			war.add_log(world, "%s 백성이 싸우지 않고 항복 (민병 %d명)" % [city.name, Militia.count(city)])
		WarOutcome.capture(world, army, city_id)
		return
	if war.blockade_at(city_id) != null and not Blockades.joinable(world, army, city_id):
		army.state = Army.State.WAIT  # 다른 세력이 이미 둘러싸고 있음 → 그쪽이 끝나기를 기다림
		return
	if army.assault_on_arrival and war.blockade_at(city_id) == null:
		start_siege(world, army, city_id)
		return
	Blockades.start(world, army, city_id)


## 군대가 성벽에 붙어 공성전(강습)을 시작함 (도착 즉시 강습 또는 포위 중 강습 명령)
static func start_siege(world: World, army: Army, city_id: int) -> WarBattle:
	var war := world.war
	var city := world.cities[city_id]
	var wb := WarBattle.new()
	wb.kind = WarBattle.Kind.SIEGE
	wb.city = city_id
	wb.armies = [army] as Array[Army]
	wb.world_pos = city.world_pos
	wb.battle = SiegeBattle.create_siege_from_units(world, army.home_city, army.units, city_id)
	army.state = Army.State.BATTLE
	army.target_city = city_id
	war.battles.append(wb)
	world.groups.clear()  # 둘러싸인 성은 병력 묶음에서 빠짐 (Commandery)
	city.blockaded = true
	war.add_log(world, "%s 공성전 시작: %s %d명 대 수비 %d명" % [city.name, Realms.realm_name(world, army.realm),
			army.alive_count(), _garrison(world, city_id)])
	return wb


## 도시에 남아 지키는 사람 수: 병사(출정 중인 군대 제외) + 민병 (Militia)
static func _garrison(world: World, city_id: int) -> int:
	return Militia.defenders(world.cities[city_id])


# ─────────────────────────────────────────────
# 마주침: 같은 길 위의 두 적군이 가까워지거나 서로 지나치면 그 자리에서 야전
# ─────────────────────────────────────────────

static func _find_encounters(world: World) -> void:
	var war := world.war
	var marching: Array[Army] = []
	for a in war.armies:
		if a.state == Army.State.MARCH and a.is_on_road() and not a.is_convoy():
			marching.append(a)
	for i in marching.size():
		for j in range(i + 1, marching.size()):
			var a := marching[i]
			var b := marching[j]
			if a.state != Army.State.MARCH or b.state != Army.State.MARCH:
				continue
			var crossed := Army.passed(a, b)  # 그사이 길 하나를 다 지나며 서로 엇갈림
			if (a.road_key() != b.road_key() and not crossed) or world.diplomacy.friendly(a.realm, b.realm):
				continue
			if a.last_foe == b.id and b.last_foe == a.id and world.today - a.last_foe_day < GameConfig.FIELD_REENGAGE_DAYS:
				continue  # 방금 싸운 두 군대는 FIELD_REENGAGE_DAYS 동안 다시 맞붙지 않음 (2026-12-22)
			if crossed:
				start_field(world, a, b)
				continue
			# 마주 오는 군대끼리만 부딪힘 (같은 쪽으로 가는 군대 = 이긴 쪽이 물러나는 쪽을 따라가는 경우는 싸우지 않음)
			if (a.from_city() < a.to_city()) == (b.from_city() < b.to_city()):
				continue
			var now := a.road_t() - b.road_t()
			var before := a.prev_road_t - b.prev_road_t
			# 가까워지는 중이거나 서로 엇갈려 지나칠 때만 (2026-12-22: 무승부로 둘 다 물러난 군대가 같은 자리에서
			# 등을 돌려 멀어지는데도 날마다 다시 맞붙던 문제 — 215년 한 해 야전 240번)
			var closing := absf(now) < absf(before)
			if (absf(now) <= GameConfig.ENCOUNTER_RANGE and closing) or now * before < 0.0:
				start_field(world, a, b)


## 두 군대가 그 자리에서 야전을 시작함 (영채 수비대와 적군이 맞붙을 때 Depots 도 부름)
static func start_field(world: World, a: Army, b: Army) -> void:
	var wb := WarBattle.new()
	wb.kind = WarBattle.Kind.FIELD
	wb.armies = [a, b] as Array[Army]
	wb.world_pos = (a.world_pos(world) + b.world_pos(world)) / 2.0
	wb.battle = Battle.create_from_units(world, [a.home_city, b.home_city], a.units, b.units)
	# 그 자리에 87m 상세 지형 격자를 만듦 (사용자 결정 2026-12-13: 전투 자리만 상세 격자)
	wb.battle.field_map = FieldMap.generate(wb.world_pos, wb.battle.width, wb.battle.height,
			_road_dir(world, a if a.is_on_road() else b), world.rng.randi())
	a.state = Army.State.BATTLE
	b.state = Army.State.BATTLE
	world.diplomacy.mark_war(a.realm, b.realm, world.today)
	world.war.battles.append(wb)
	world.war.add_log(world, "%s %d명과 %s %d명이 길에서 마주쳐 야전!%s" % [Realms.realm_name(world, a.realm), a.alive_count(),
			Realms.realm_name(world, b.realm), b.alive_count(),
			" (두 선단이 강가에 내려 싸움)" if a.sails() and b.sails() else ""])


## 군대가 걷던 길의 방향 (길 위가 아니면 ZERO → 전장에 길을 긋지 않음)
static func _road_dir(world: World, army: Army) -> Vector2:
	if not army.is_on_road() or Realms.is_track(world, army.from_city(), army.to_city()):  # 들길에는 닦인 길이 없음
		return Vector2.ZERO
	return world.cities[army.to_city()].world_pos - world.cities[army.from_city()].world_pos
