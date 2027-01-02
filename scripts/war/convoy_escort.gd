class_name ConvoyEscort
extends RefCounted
## 이 파일이 하는 일: 적 성 곁을 지나는 수송대에 호위 병사를 붙입니다. (2027-01-01, ConvoyRaids 와 짝)
##
## 수송대를 보내는 성이 "수송대 호위" 정책(CityData.policy["escort"], 기본 켬)이면, 가는 길에서 가장 큰 습격대(ConvoyRaids.threats)에
## 맞설 만큼 그 성 병사를 딸려 보냄. 성을 비우지 않게 병사의 ESCORT_MAX_SHARE 까지만.
## 호위는 실제 병사라 그동안 성을 지키지 못하고 군량을 먹으며, 수송대가 집에 돌아오면 함께 돌아옴.


## 수송대에 호위를 붙임 (붙인 인원을 돌려줌). days = 가는 데 걸리는 날
static func attach(world: World, convoy: Army, days: float) -> int:
	var city := world.cities[convoy.home_city]
	if convoy.deliver_realm >= 0 or not PopulationPolicy.is_on(city, "escort"):
		return 0
	var worst := 0
	var foes := ConvoyRaids.threats(world, convoy.path, convoy.realm, convoy.boats > 0)
	for c: int in foes:
		worst = maxi(worst, ConvoyRaids.party_size(foes[c]))
	var want := mini(worst, int(int(city.census.soldiers) * GameConfig.ESCORT_MAX_SHARE))
	if want < GameConfig.ESCORT_MIN:
		return 0
	var units := ArmyBuilder.build(world, city.id, want, 0)
	if units.is_empty():
		return 0
	convoy.units = units
	convoy.left_on = world.today
	for pid in convoy.member_ids():
		world.store.set_army(pid, convoy.id)
	var n := convoy.alive_count()
	for key in ["population", "adults", "soldiers"]:
		city.census[key] -= n
	# 호위가 오가며 먹을 군량도 함께 실음
	var food := minf(n * GameConfig.MARCH_FOOD_MULTIPLIER * GameConfig.FOOD_PER_PERSON_PER_DAY * 2.0 * days, maxf(city.food, 0.0))
	city.move_food(-food, FoodBook.Why.CONVOY)
	convoy.food += food
	return n


## 호위를 성에 풀어 줌. 같은 묶음의 성이면 제 성으로 돌아가고, 아니면 그 성 병사가 됨. 갈 내 성이 없으면(-1) 떠나온 길의 성에 백성으로 흩어짐
static func release(world: World, convoy: Army, city_id: int) -> void:
	if convoy.units.is_empty():
		return
	var store := world.store
	for u in convoy.units:
		for i in u.members.size():
			var pid := u.members[i]
			if u.alive[i] == 0 or store.alive[pid] == 0 or store.army_id[pid] != convoy.id:
				continue
			store.set_army(pid, PopulationStore.NO_ID)
			store.set_stamina(pid, maxi(int(u.hp[i]), 1))
			if city_id < 0:
				store.set_city(pid, convoy.from_city())
				store.set_role(pid, PopulationStore.Role.FARMER, world.today)
				store.set_rank(pid, PopulationStore.Rank.COMMONER)
				continue
			if not Commandery.same_group(world, store.city_id[pid], city_id) or world.cities[store.city_id[pid]].realm != convoy.realm:
				store.set_city(pid, city_id)
			var census: Dictionary = world.cities[store.city_id[pid]].census  # 다음 인구 조사까지 쓸 숫자를 바로 맞춤
			for key in ["population", "adults", "soldiers"]:
				census[key] += 1
	convoy.units = [] as Array[BattleUnit]
