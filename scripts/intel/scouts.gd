class_name Scouts
extends RefCounted
## 척후 규칙 (Phase 4-⑥)
##
## [보내기] send: 살필 자리에서 가장 가까운 내 도시(병사가 있는 곳)가 병사 SCOUT_SIZE 명을 보냄.
##   군량 SCOUT_FOOD_DAYS 일분을 도시 식량에서 덜어 감.
## [6시간마다] advance (하루의 1/4 만큼씩)
##   - 가는 중·돌아오는 중이면 하루 SCOUT_SPEED 만큼 곧장 움직임
##   - 살피는 중에는 그 자리 둘레(VISION_SCOUT)를 봄 (Vision)
##   - 군량이 돌아갈 몫만 남으면 돌아옴. 돌아오면 다시 그 도시 사람이 됨
##   - 적 군대·적 도시 SCOUT_CATCH_RANGE 안에 있으면 하루 SCOUT_CATCH_CHANCE 확률로 잡힘 (산 속이면 덜 잡힘)
##     잡힌 척후병은 그 세력의 포로가 됩니다 (Prisoners: 교환·몸값으로 되찾을 수 있음)
## [불러들이기] recall: 바로 돌아오게 함


## 척후를 보냄. 못 보내면 까닭 글자, 보내면 빈 글자
static func send(world: World, realm: int, target: Vector2) -> String:
	var from := _nearest_city(world, realm, target)
	if from < 0:
		return "척후를 보낼 병사가 있는 내 도시가 없습니다."
	var city := world.cities[from]
	var ids := _pick_soldiers(world, from, GameConfig.SCOUT_SIZE)
	if ids.size() < GameConfig.SCOUT_SIZE:
		return "%s에 척후로 보낼 병사가 모자랍니다." % city.name
	var war := world.war
	var s := Scout.new()
	s.id = war.next_army_id  # 군대와 같은 번호 줄을 써서 army_id 가 겹치지 않게 함
	war.next_army_id += 1
	s.realm = realm
	s.home_city = from
	s.members = ids
	s.pos = city.world_pos
	s.target = target
	s.food = minf(float(GameConfig.SCOUT_FOOD_DAYS * ids.size()), maxf(city.food, 0.0))
	city.move_food(-s.food, FoodBook.Why.ARMY)
	s.label = "%s 척후 %d호" % [city.name, s.id]
	for pid in ids:
		world.store.set_army(pid, s.id)
	city.census.population -= ids.size()
	city.census.adults -= ids.size()
	city.census.soldiers -= ids.size()
	war.scouts.append(s)
	_log(world, s, "%s에서 척후 %d명 출발 (약 %d일 거리)" % [city.name, ids.size(), ceili(s.days_to(target))])
	return ""


static func recall(world: World, scout: Scout) -> void:
	if scout.state == Scout.State.GO or scout.state == Scout.State.WATCH:
		scout.state = Scout.State.BACK


## share 일(1 = 하루)만큼 진행 (WarSystem.advance 가 부름)
static func advance(world: World, share: float) -> void:
	var war := world.war
	for s in war.scouts:
		if s.state == Scout.State.DONE:
			continue
		if s.alive_count(world.store) == 0:
			s.state = Scout.State.DONE
			continue
		s.food -= s.alive_count(world.store) * GameConfig.FOOD_PER_PERSON_PER_DAY * share
		var home := _home(world, s)
		if home < 0:
			_lost(world, s, "돌아갈 내 도시가 없어 흩어짐")
			continue
		var home_pos := world.cities[home].world_pos
		# 돌아갈 몫(+하루 여유)만 남으면 돌아옴
		var need := (s.days_to(home_pos) + 1.0) * s.alive_count(world.store) * GameConfig.FOOD_PER_PERSON_PER_DAY
		if s.state != Scout.State.BACK and s.food <= need:
			s.state = Scout.State.BACK
		match s.state:
			Scout.State.GO:
				s.pos = s.pos.move_toward(s.target, share * GameConfig.SCOUT_SPEED * WorldTerrain.speed_at(s.pos))  # 산·늪·숲에선 느림
				if s.pos.distance_to(s.target) < 0.01:
					s.state = Scout.State.WATCH
					_log(world, s, "%s, 살필 자리에 닿아 숨음" % s.label)
			Scout.State.BACK:
				s.pos = s.pos.move_toward(home_pos, share * GameConfig.SCOUT_SPEED * WorldTerrain.speed_at(s.pos))
				if s.pos.distance_to(home_pos) < 0.01:
					_come_home(world, s, home)
					continue
		_check_caught(world, s, share)
	war.scouts = war.scouts.filter(func(s: Scout) -> bool: return s.state != Scout.State.DONE)


## 적 군대·적 도시 가까이 있으면 잡힐 수 있음. 잡히면 그 세력의 포로가 됨 (Prisoners)
static func _check_caught(world: World, s: Scout, share: float) -> void:
	var captor := RealmData.NONE
	for c in world.cities:
		if c.world_pos.distance_to(s.pos) <= GameConfig.SCOUT_CATCH_RANGE \
				and c.realm != RealmData.NONE and not world.diplomacy.friendly(c.realm, s.realm):  # 거리를 먼저 봄 (빠름)
			captor = c.realm
			break
	if captor == RealmData.NONE:
		for a in world.war.armies:
			if not world.diplomacy.friendly(a.realm, s.realm) and a.realm != RealmData.NONE and a.state != Army.State.DONE \
					and not a.is_convoy() and a.world_pos(world).distance_to(s.pos) <= GameConfig.SCOUT_CATCH_RANGE:
				captor = a.realm
				break
	if captor == RealmData.NONE:
		return
	var chance := GameConfig.SCOUT_CATCH_CHANCE * WorldTerrain.hide_factor(s.pos)  # 숲·산 속이면 덜 잡힘
	if world.rng.randf() < 1.0 - pow(1.0 - chance, share):  # 하루 내내 곁에 있으면 꼭 chance 가 되게 나눔
		_captured(world, s, captor)


## 잡힘: 척후병은 붙잡은 세력의 가장 가까운 도시로 끌려가 포로(농민)가 됨
static func _captured(world: World, s: Scout, captor: int) -> void:
	var jail := _nearest_city(world, captor, s.pos, false)
	if jail < 0:
		_lost(world, s, "적에게 들켜 흩어짐")
		return
	var store := world.store
	for pid in s.members:
		if store.alive[pid] == 1 and store.army_id[pid] == s.id:
			Prisoners.record(world, pid, s.realm, captor, store.rank[pid])
			store.set_army(pid, PopulationStore.NO_ID)
			store.set_city(pid, jail)
			store.set_role(pid, PopulationStore.Role.FARMER, world.today)
			store.set_rank(pid, PopulationStore.Rank.COMMONER)
	s.state = Scout.State.DONE
	if s.realm == world.player_realm:
		world.war.add_log(world, "%s 적에게 들켜 잡힘 → %s의 포로 (%s)" % [s.label, Realms.realm_name(world, captor), world.cities[jail].name])
	elif captor == world.player_realm:
		world.war.add_log(world, "%s 척후 %d명을 붙잡아 %s에 가둠" % [Realms.realm_name(world, s.realm), s.members.size(), world.cities[jail].name])


## 척후가 사라짐 (돌아갈 곳이 없어 흩어짐): 척후병은 목숨을 잃음
static func _lost(world: World, s: Scout, why: String) -> void:
	for pid in s.members:
		if world.store.alive[pid] == 1 and world.store.army_id[pid] == s.id:
			LifecycleSystem.die(world, pid)
	s.state = Scout.State.DONE
	_log(world, s, "%s %s" % [s.label, why])


## 돌아옴: 척후병은 그 도시 사람으로, 남은 군량은 도시 창고로
static func _come_home(world: World, s: Scout, city_id: int) -> void:
	for pid in s.members:
		if world.store.alive[pid] == 1 and world.store.army_id[pid] == s.id:
			world.store.set_army(pid, PopulationStore.NO_ID)
			world.store.set_city(pid, city_id)
	world.cities[city_id].move_food(maxf(s.food, 0.0), FoodBook.Why.RETURNED)
	s.state = Scout.State.DONE
	_log(world, s, "%s, %s로 돌아옴" % [s.label, world.cities[city_id].name])


## 돌아갈 도시: 고향이 아직 내 땅이면 고향, 아니면 가장 가까운 내 도시
static func _home(world: World, s: Scout) -> int:
	if world.cities[s.home_city].realm == s.realm:
		return s.home_city
	return _nearest_city(world, s.realm, s.pos, false)


## pos 에서 가장 가까운 realm 의 도시 (need_soldiers 면 병사가 SCOUT_SIZE 명 이상 있는 곳만)
static func _nearest_city(world: World, realm: int, pos: Vector2, need_soldiers: bool = true) -> int:
	var best := -1
	var best_d := INF
	for c in world.cities:
		if c.realm != realm or (need_soldiers and c.census.soldiers < GameConfig.SCOUT_SIZE):
			continue
		var d := c.world_pos.distance_to(pos)
		if d < best_d:
			best_d = d
			best = c.id
	return best


## 도시의 병사 n 명을 고름 (군대에 속하지 않은 사람, 계급 없는 병사 먼저)
static func _pick_soldiers(world: World, city_id: int, n: int) -> PackedInt32Array:
	var store := world.store
	var alive := store.alive
	var city_arr := store.city_id
	var army_arr := store.army_id
	var role_arr := store.role
	var rank_arr := store.rank
	var out := PackedInt32Array()
	for want_plain in [true, false]:
		for id in store.resident_ids(city_id):
			if out.size() >= n:
				return out
			if alive[id] == 1 and city_arr[id] == city_id and army_arr[id] < 0 \
					and role_arr[id] == PopulationStore.Role.SOLDIER and (rank_arr[id] == 0) == want_plain:
				out.append(id)
	return out


## 소식은 플레이어의 척후 것만 남김 (AI 척후는 조용히 움직임)
static func _log(world: World, s: Scout, text: String) -> void:
	if s.realm == world.player_realm:
		world.war.add_log(world, text)
