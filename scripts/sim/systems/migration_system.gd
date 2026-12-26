class_name MigrationSystem
extends SimSystem
## 유민의 발생·이동·정착을 처리합니다. (설계서 3-A 유민)
##
## 성마다 매달 결산일 (경제 결산 다음에 실행):
##   1. 발생: 치안 붕괴, 굶주림·기근(땅이 모자람), 과도한 징병으로 "이탈 압력"이 생긴 도시에서
##      가구(가장 + 배우자 + 14세 미만 자녀)가 통째로 유민이 됨. 병사가 떠나면 탈영.
##   2. 이동: 유민 가구는 지금 도시보다 매력도(치안·식량·교화도)가 높은 인접 도시로 옮겨 감.
##      → 살기 좋은 도시로 사람이 몰리는 "유민 블랙홀"
##   3. 정착: 땅이 남는 도시에 있는 유민은 일정 확률로 그 도시 농민이 됨. 치안(백성 곡식)이 낮거나 굶는 도시에서는 느리게.
##      학당 교화도가 높을수록 잘 정착함.
##   [구휼] 구휼하는 성이 있으면 소문을 들은 유민이 이웃이 아니어도 그쪽으로 걸어감 (RefugeeRelief, 2026-12-24)
##
## 사람 데이터는 그대로이고 city_id 와 직업만 바뀝니다. (능력치·가족 관계 영구 유지)
## 유민은 일하지 않고 식량만 먹으므로, 유민이 몰린 도시는 식량 부담이 커집니다.

const Role := PopulationStore.Role
const NO_ID := PopulationStore.NO_ID


func get_system_name() -> String:
	return "유민"


## 매달 1일: 한 달이 지난 이동 기록을 지움
func on_month_start(world: World) -> void:
	for head in world.moved_on.keys():
		if world.today - int(world.moved_on[head]) >= GameConfig.DAYS_PER_MONTH:
			world.moved_on.erase(head)
	RefugeeRelief.refresh(world)  # 구휼 소문이 퍼진 곳


func on_city_month(world: World, city_ids: PackedInt32Array) -> void:
	for city in world.pick_cities(city_ids):
		RefugeeRelief.feed(city)  # 구휼: 유민 먹일 곡식을 군주 비축에서
	# 떠날 압력이 있거나 떠도는 유민이 있는 성만 봅니다. 없으면 할 일이 없음 (가구 묶기는 무거운 일)
	var active := PackedInt32Array()
	for id in city_ids:
		var city := world.cities[id]
		if flight_pressure(city) > 0.0 or city.military_hardship > 0.0 or city.census.get("refugees", 0) > 0:
			active.append(id)
	if active.is_empty():
		return
	var households := _flee(world, active)
	var left := _move(world, households, active)
	_settle(world, active, households)
	if not left.is_empty():
		# 떠난 사람을 이 성 인구에서 바로 뺌: 도착한 성의 결산이 며칠 뒤라, 그냥 두면 두 성이 함께 먹이게 됨
		EconomySystem.take_census(world, left)


# ─────────────────────────────────────────────
# 도시 지표
# ─────────────────────────────────────────────

## 이탈 압력 (0~1): 치안 붕괴 + 굶주림 + 과도한 징병
static func flight_pressure(city: CityData) -> float:
	var p := 0.0
	var threshold := GameConfig.FLIGHT_SECURITY_THRESHOLD
	if city.security < threshold:
		p += (threshold - city.security) / threshold * GameConfig.FLIGHT_WEIGHT_SECURITY
	p += city.hardship() * GameConfig.FLIGHT_WEIGHT_HUNGER  # 군창이 비었거나 땅이 모자라 굶으면
	var adults: int = city.census.adults
	if adults > 0:
		var soldier_ratio: float = float(city.census.soldiers) / adults
		var limit := Recruitment.flight_ratio(city)  # 녹봉이 후하면 병사가 많아도 덜 떠남
		if soldier_ratio > limit:
			p += (soldier_ratio - limit) * GameConfig.FLIGHT_WEIGHT_CONSCRIPTION
	return clampf(p * Taxation.flight_factor(city), 0.0, 1.0)  # 세금이 높을수록 잘 떠남


## 도시 매력도: 유민이 어느 도시로 갈지 고를 때 씀
static func attractiveness(city: CityData) -> float:
	# 백성 살림(세후 식량 여유)이 넉넉할수록 + (0.8배 이하면 0, 1.2배 이상이면 최대)
	var food_score := clampf((city.civil_food_ratio - 0.8) / 0.4, 0.0, 1.0) * GameConfig.ATTRACT_FOOD_POINTS
	# 집이 90%를 넘게 차면 벌점이 붙기 시작해 꽉 차면 최대 (이방이 모자란 도시엔 유민이 덜 옴)
	var crowd_penalty := clampf((float(city.facilities.crowding) - 0.9) / 0.1, 0.0, 1.0) * GameConfig.ATTRACT_CROWDING_PENALTY
	# 땅이 인구 한계의 90%를 넘게 찼으면 벌점 (곧 기근이 올 곳엔 유민이 덜 감)
	crowd_penalty += clampf((NaturalGrowth.land_pressure(city) - 0.9) / 0.1, 0.0, 1.0) * GameConfig.ATTRACT_LAND_PENALTY
	return city.security + Taxation.attract_bonus(city) + food_score + city.education * GameConfig.ATTRACT_EDUCATION_WEIGHT \
			- city.hardship() * GameConfig.ATTRACT_HUNGER_PENALTY - crowd_penalty


# ─────────────────────────────────────────────
# 가구 묶기
# ─────────────────────────────────────────────

## 가구 = 가장(기혼 남성 또는 미혼 성인) + 배우자 + 14세 미만 자녀.
## 기혼 여성은 남편 가구에, 아이는 아버지(없으면 어머니) 가구에 들어갑니다. 출정 중인 군대는 도시에 없으므로 가구에서 뺌.
##
## [속도, 2026-12-23] 예전에는 모든 가구를 사전으로 묶었지만, 실제로 움직이는 가구는 얼마 안 됩니다.
## 그래서 먼저 "이번 달 떠나는 가장"과 "이미 떠도는 유민 가장"만 고르고, 그 가구의 식구만 모읍니다.
## 돌려주는 값: {가장 ID: [가구원 ID, ...]} (가장 자신 포함, 가장 ID 순)
func _pick_households(world: World, active: PackedInt32Array, rates: PackedFloat32Array, desert: PackedFloat32Array, fleeing: Dictionary) -> Dictionary:
	var store := world.store
	var rng := world.rng
	var alive := store.alive
	var city_of := store.city_id
	var army := store.army_id
	var roles := store.role
	var spouse := store.spouse_id
	var gender := store.gender
	var female := PopulationStore.Gender.FEMALE
	var households := {}
	var children := PackedInt32Array()
	for id in store.people_of(active):
		var c := city_of[id]
		if army[id] >= 0:
			continue
		var r := roles[id]
		if r == Role.CHILD:
			children.append(id)
			continue
		var s := spouse[id]
		if s != NO_ID and gender[id] == female:
			continue  # 기혼 여성은 남편 가구에 들어감
		if r == Role.BANDIT:
			continue  # 도적은 Bandits 가 따로
		if r != Role.REFUGEE:
			var rate := maxf(rates[c], desert[c]) if r == Role.SOLDIER else rates[c]
			if rate <= 0.0 or rng.randf() >= rate:
				continue
			fleeing[id] = true
		households[id] = [id, s] if s != NO_ID else [id]
	if households.is_empty():
		return households
	# 아이를 움직이는 가구에만 붙임. "가장이 될 수 있는 사람"인지는 위와 같은 조건으로 봄
	var father := store.father_id
	var mother := store.mother_id
	for child in children:
		var f := father[child]
		var m := mother[child]
		var head := NO_ID
		if f != NO_ID and alive[f] == 1 and army[f] < 0 and active.has(city_of[f]) and roles[f] != Role.CHILD:
			head = f
		elif m != NO_ID and alive[m] == 1:
			head = m if spouse[m] == NO_ID else spouse[m]
		if head != NO_ID and households.has(head) and city_of[head] == city_of[child]:
			households[head].append(child)
	return households


# ─────────────────────────────────────────────
# 1. 발생
# ─────────────────────────────────────────────

## 떠날 가구를 골라 유민으로 만들고, 떠도는 가구 모두(새 유민 + 예전 유민)를 돌려줍니다.
func _flee(world: World, active: PackedInt32Array) -> Dictionary:
	var store := world.store
	var rates := PackedFloat32Array()
	var desert := PackedFloat32Array()  # 병사 가구의 탈영률: 비축이 모자라 군량·봉록이 불안하면 (사용자 결정 2026-12-13)
	rates.resize(world.cities.size())
	desert.resize(world.cities.size())
	for city in world.pick_cities(active):
		rates[city.id] = flight_pressure(city) * GameConfig.FLIGHT_MAX_MONTHLY_RATE \
				* (1.0 + GameConfig.RELIEF_FLIGHT_BONUS * RefugeeRelief.pull(world, city.id))  # 구휼 소문이 들리면 더 잘 떠남
		desert[city.id] = city.military_hardship * GameConfig.DESERTION_MAX_MONTHLY_RATE / city.soldier_pay
	var fleeing := {}
	var households := _pick_households(world, active, rates, desert, fleeing)
	for head in fleeing:
		for id in households[head]:
			if store.role[id] != Role.CHILD:
				_become_refugee(world, id)
		world.cities[store.city_id[head]].count("fled", households[head].size())
	return households


static func _become_refugee(world: World, id: int) -> void:
	var store := world.store
	if store.rank[id] != PopulationStore.Rank.OFFICIAL:
		store.set_rank(id, PopulationStore.Rank.COMMONER)  # 탈영병은 계급을 잃음
	store.set_role(id, Role.REFUGEE, world.today)


# ─────────────────────────────────────────────
# 2. 이동
# ─────────────────────────────────────────────

## 유민 가구마다, 인접 도시 중 가장 매력적인 곳이 지금 도시보다 충분히 좋으면 이주 (한 가구는 한 달에 한 번만).
## 돌려주는 값: 사람이 떠난 성 번호들
func _move(world: World, households: Dictionary, active: PackedInt32Array) -> PackedInt32Array:
	var store := world.store
	var left := PackedInt32Array()
	# 도시별로 "옮겨 갈 곳"을 미리 정함 (없으면 -1)
	var destination := {}
	var called := {}     # 구휼 소문을 듣고 길을 나설 확률과 한 달 동안 걸어 닿을 성 (RefugeeRelief)
	var called_to := {}
	for city in world.pick_cities(active):
		var best := -1
		var best_score := attractiveness(city) + GameConfig.MOVE_ATTRACT_MARGIN
		for n in city.neighbors:
			if not PopulationPolicy.accepts_refugees(world.cities[n]):
				continue  # 유민을 받지 않는 성 (인구 정책)
			var score := attractiveness(world.cities[n])
			if score > best_score:
				best = n
				best_score = score
		destination[city.id] = best
		called[city.id] = RefugeeRelief.pull(world, city.id) * GameConfig.RELIEF_ANSWER_SHARE
		called_to[city.id] = RefugeeRelief.walk_to(world, city.id) if called[city.id] > 0.0 else -1

	for head in households:
		if store.role[head] != Role.REFUGEE:
			continue
		var from := store.city_id[head]
		if world.today - int(world.moved_on.get(head, -GameConfig.DAYS_PER_MONTH)) < GameConfig.DAYS_PER_MONTH:
			continue
		var to: int = destination[from]
		if called_to[from] >= 0 and world.rng.randf() < called[from]:
			to = called_to[from]
		if to < 0:
			continue
		world.moved_on[head] = world.today
		if not left.has(from):
			left.append(from)
		var census := world.cities[to].census  # 도착한 성은 다음 결산 때까지 유민으로 어림해 더함
		for id in households[head]:
			store.set_city(id, to)
			census.population += 1
			if store.role[id] == Role.REFUGEE:
				census.refugees += 1
		world.cities[to].count("arrived", households[head].size())
	return left


# ─────────────────────────────────────────────
# 3. 정착
# ─────────────────────────────────────────────

## 살 만한 도시에 있는 유민은 일정 확률로 그 도시 농민이 됨. 단 빈집(이방 수용 인원 − 정착 인구) 수까지만
## 오늘 결산하는 성의 유민과, 오늘 막 다른 성에 닿은 유민(그 성 형편으로 판단)이 대상. 나머지는 사는 성의 결산일에
func _settle(world: World, active: PackedInt32Array, households: Dictionary) -> void:
	var store := world.store
	var chances := PackedFloat32Array()
	var room := PackedInt32Array()
	chances.resize(world.cities.size())  # 오늘 볼 성이 아니면 0 → 정착하지 않음
	room.resize(world.cities.size())
	# 오늘 닿은 사람 (성마다 몇 명인지, 누구인지)
	var newcomers := PackedInt32Array()
	var arrived := {}
	for head in households:
		var to := store.city_id[head]
		if world.moved_on.get(head, -1) == world.today and not active.has(to):
			for id in households[head]:
				newcomers.append(id)
				arrived[to] = int(arrived.get(to, 0)) + 1
	var places := active.duplicate()
	places.append_array(PackedInt32Array(arrived.keys()))
	for city in world.pick_cities(places):
		var free: int = Facilities.free_housing(city)
		if city.pop_cap > 0:  # 땅이 먹일 수 있는 수까지만 정착 (넘으면 기근)
			free = mini(free, maxi(city.pop_cap - (city.census.population - int(arrived.get(city.id, 0))), 0))
		room[city.id] = free
		# 백성 곡식이 모자라거나 굶는 성에서도 빈 땅이 있으면 느리게나마 정착함.
		# 막아 두면 유민은 농사를 못 짓고 → 성은 더 굶고 → 아무도 정착하지 못해 인구가 끝없이 무너졌음 (2026-12-23 시뮬)
		var calm := city.security >= GameConfig.SETTLE_SECURITY_MIN and city.hardship() <= 0.0
		var ok := NaturalGrowth.land_pressure(city) < 1.0 \
				and PopulationPolicy.accepts_refugees(city)  # 땅이 남고, 유민을 받는 성이어야 정착
		var edu_mult := 1.0 + city.education / 100.0 * (GameConfig.SETTLE_EDUCATION_MULTIPLIER - 1.0)
		chances[city.id] = GameConfig.SETTLE_MONTHLY_RATE * edu_mult * (1.0 if calm else GameConfig.SETTLE_UNREST_MULT) if ok else 0.0
		if RefugeeRelief.is_active(city):
			chances[city.id] *= GameConfig.RELIEF_SETTLE_MULT
	var roles := store.role
	var alive := store.alive
	var candidates := PackedInt32Array()
	for id in store.special_ids():
		if roles[id] == Role.REFUGEE and active.has(store.city_id[id]):
			candidates.append(id)
	candidates.append_array(newcomers)
	for id in candidates:
		if alive[id] == 0 or roles[id] != Role.REFUGEE:
			continue
		var c := store.city_id[id]
		if room[c] > 0 and chances[c] > 0.0 and world.rng.randf() < chances[c]:
			room[c] -= 1
			store.set_role(id, Role.FARMER, world.today)
			world.cities[c].count("settled")
			if RefugeeRelief.is_active(world.cities[c]):
				RefugeeRelief.give_seed(world.cities[c])
