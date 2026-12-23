class_name Expedition
extends RefCounted
## 출정: 도시의 병사로 군대를 꾸려 목표 도시를 향해 길을 떠나게 합니다. (Phase 4-③)
##
## 1. 길 찾기 (Realms.find_path, 행군 일수 합이 가장 적은 길)
## 2. 백인단 편성 (ArmyBuilder: 계급 높은 사람부터)
## 3. 부대원에게 군대 번호를 적음 (PopulationStore.army_id) → 도시 인구 조사에서 빠지고 군량을 먹음
## 4. 치중대(Supply): 소 수레와 수송인을 붙임. 먼 길이면 도착할 때까지 먹을 만큼 더 실음 (with_train 이 false 면 병사 휴대분만 들고 빠르게)
## 5. 군량을 고향 도시 식량에서 덜어 감 (병사 휴대분 + 수레 적재량, 최대 고향 식량의 절반)
## 6. 출정 비용: 병사 1명당 군주 비축 식량 DISPATCH_FOOD_PER_SOLDIER (기병은 CAVALRY_FOOD_EXTRA 더). 채비 값
##    (사용자 결정 2026-12-12: 병장기 없음, 2026-12-22: 금을 없애고 식량으로 냄)
## 7. 기병(cavalry 명): 도시의 말을 태워 앞쪽 백인단부터 기병으로 (백인단 하나를 다 태울 말이 있을 때만)
## 8. 궁병(archers 명): 뒤쪽 백인단부터 궁병으로 (백인단 단위, 화살값 ARCHER_FOOD_EXTRA). 나머지는 창병
##    (사용자 결정 2026-12-13: 창병·궁병·기병)


## 출정 비용 (군주 비축 식량): 병사 count 명 중 기병 cavalry 명 (도시의 말 수까지만 셈), 궁병 archers 명
static func cost(city: CityData, count: int, cavalry: int = 0, archers: int = 0) -> float:
	var cav := mini(cavalry, mini(city.horses, count))
	var arc := mini(archers, count - cav)
	return count * GameConfig.DISPATCH_FOOD_PER_SOLDIER + cav * GameConfig.CAVALRY_FOOD_EXTRA + arc * GameConfig.ARCHER_FOOD_EXTRA


## 출정할 수 없는 까닭 (할 수 있으면 빈 글자)
static func problem(world: World, from_city: int, count: int, target: int, cavalry: int = 0, archers: int = 0) -> String:
	if from_city == target:
		return "같은 도시로는 출정할 수 없습니다."
	if world.cities[from_city].realm == RealmData.NONE:
		return "주인 없는 도시에서는 출정할 수 없습니다."
	if count < GameConfig.EXPEDITION_STEP:
		return "병사가 너무 적습니다 (최소 %d명)." % GameConfig.EXPEDITION_STEP
	if Realms.find_path(world, from_city, target).is_empty():
		return "길로 이어져 있지 않습니다."
	var city := world.cities[from_city]
	if city.food < cost(city, count, cavalry, archers):
		return "출정 비용 식량 %d이 필요한데 %s 비축은 %d뿐입니다." % [int(cost(city, count, cavalry, archers)), city.name, int(city.food)]
	return ""


## 군대를 만들어 떠나보냅니다. 실패하면 null
## with_train: 치중대(소 수레) 동행 여부. 동행하면 군량이 넉넉하지만 수레 속도로 느려짐
## raid_policy: 적 수송대를 만났을 때의 방식. -1 이면 치중대가 있으면 수레째, 없으면(빠른 기습) 일부만 챙김
## cavalry: 말을 태울 병사 수 (도시의 말 수까지. 백인단 단위로 태움)
## archers: 궁병 수 (백인단 단위. 기병이 아닌 뒤쪽 부대부터)
## assault: true 면 적 성에 닿자마자 강습(공성전), false 면 먼저 성을 둘러싸 포위 (2026-12-19 포위전, Blockades)
static func dispatch(world: World, from_city: int, count: int, target: int, with_train: bool = true, raid_policy: int = -1,
		cavalry: int = 0, archers: int = 0, assault: bool = false) -> Army:
	if problem(world, from_city, count, target, cavalry, archers) != "":
		return null
	var city := world.cities[from_city]
	# 동맹 중인 세력의 도시로 출정 = 배신 (신의가 크게 깎이고 상대는 원한을 품음, Phase 4-⑥)
	if world.diplomacy.allied(city.realm, world.cities[target].realm):
		Alliances.betray(world, city.realm, world.cities[target].realm)
	var units := ArmyBuilder.build(world, from_city, count, 0)
	if units.is_empty():
		return null
	mount(city, units, cavalry)
	arm_archers(units, archers)
	var n_units := 0
	var n_cav := 0
	var n_arc := 0
	for u in units:
		n_units += u.alive_count
		n_cav += u.alive_count if u.cavalry else 0
		n_arc += u.alive_count if u.archer else 0
	var fee := n_units * GameConfig.DISPATCH_FOOD_PER_SOLDIER + n_cav * GameConfig.CAVALRY_FOOD_EXTRA + n_arc * GameConfig.ARCHER_FOOD_EXTRA
	city.food = maxf(city.food - fee, 0.0)  # 출정 비용 (채비 값, 군주 비축 식량)
	var war := world.war
	var army := Army.new()
	army.id = war.next_army_id
	war.next_army_id += 1
	army.realm = city.realm
	army.home_city = from_city
	army.left_on = world.today
	army.target_city = target
	army.assault_on_arrival = assault  # 도착하면 포위 대신 바로 강습 (2026-12-19 포위전)
	army.units = units
	army.path = Realms.find_path(world, from_city, target)
	army.prev_road_t = army.road_t()
	army.label = "%s %s 출진" % [Realms.realm_name(world, city.realm), city.name]
	var n := army.alive_count()
	for pid in army.member_ids():
		world.store.set_army(pid, army.id)
	if with_train:
		Supply.attach_train(world, army, from_city, Supply.carts_needed(n, Supply.train_days_for(army.path, world)))
	army.raid_policy = raid_policy if raid_policy >= 0 else (Army.RaidPolicy.HAUL if army.carts > 0 else Army.RaidPolicy.SKIM)
	# 군량: 고향 식량에서 덜어 감
	var food := Supply.starting_food(n, army.carts, city.food)
	city.food -= food
	army.food = food
	# 도시 인구 조사 숫자에서 바로 빼 둠 (다음 달 인구 조사 때 다시 정확히 셈)
	city.census.population -= n
	city.census.adults -= n
	city.census.soldiers -= n
	war.armies.append(army)
	var days := ceili(Realms.path_days(world, army.path) / army.speed_factor())
	var horse_text := (", 기병 %d" % army.cavalry_count()) if army.horses() > 0 else ""
	horse_text += (", 궁병 %d" % n_arc) if n_arc > 0 else ""
	war.add_log(world, "%s에서 %s %d명%s 출진 → %s (식량 %d, 약 %d일, 수레 %d대·수송인 %d명, 군량 %d일분)" % [city.name,
			Realms.realm_name(world, city.realm), n, horse_text, world.cities[target].name, int(fee), days, army.carts, army.crew.size(), int(army.food_days())])
	return army


## 앞쪽 백인단부터 말을 태움: 부대원 수만큼 말이 있고 cavalry 명을 넘지 않을 때까지
static func mount(city: CityData, units: Array[BattleUnit], cavalry: int) -> void:
	var left := mini(cavalry, city.horses)
	for u in units:
		if u.alive_count > left:
			break
		u.cavalry = true
		u.horses = u.alive_count
		left -= u.alive_count
		city.horses -= u.alive_count


## 뒤쪽 백인단부터 궁병으로: 기병이 아닌 부대를 archers 명을 넘지 않을 때까지 (화살은 ARCHER_VOLLEYS 번 일제 사격분)
static func arm_archers(units: Array[BattleUnit], archers: int) -> void:
	var left := archers
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if u.cavalry or u.alive_count > left:
			continue
		u.archer = true
		u.volleys = GameConfig.ARCHER_VOLLEYS
		left -= u.alive_count
