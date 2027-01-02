class_name Governors
extends RefCounted
## 이 파일이 하는 일: 성마다 한 자리인 태수 (사용자 결정 2026-12-23)
## 플레이어는 태수만 직접 임명하고, 나머지 문관은 저절로 일함 (Registry). 그래서 태수의 용인술이 중요함:
##   - 그 성의 요직에 누구를 앉히는지 (Registry), 과거 석차와 천거 (Talent) 를 태수와 군주를 합친 용인술로 정함 (태수 몫이 더 큼, Patronage.city_judgment)
##   - 태수 본인의 행정도 호구 조사의 큰 몫을 맡음
## [임명] 같은 세력의 문관, 또는 백부장 이상 무관. 마음을 연 사람(충성 LOYALTY_COUNCIL_MIN 이상)만, 군주는 안 됨 (candidates·problem).
##   다른 성 사람도 됨: 그 성으로 옮겨 가고, 길을 걷는 날만큼 뒤에 부임함 (governor_from). 둘러싸인 성은 드나들지 못함.
## [빈자리] 태수가 없고 군주가 그 성에 살면 군주가 직접 다스림 (head). 둘 다 없으면 태수 몫의 일이 비고 용인도 절반.
##   죽거나, 떠나거나, 벼슬을 잃거나, 군주가 되면 자리가 빔 (check_vacancies, 매일). 출정 중이면 자리는 지키되 돌아올 때까지 일은 못 함.
## [AI] 매달 빈자리를 채움: 그 성 문관 중 군주의 용인술대로 (Patronage: 용인술 낮은 군주는 아첨꾼을 태수로), 마땅한 사람이 없으면 다른 성에서.
##   해마다 1월에는 훨씬 나은 사람(GOVERNOR_REVIEW_MARGIN)이 있으면 바꿈. 플레이어도 태수 창에서 맡길 수 있음 (RealmData.auto_governor).

const NO_ID := PopulationStore.NO_ID


## 지금 그 성을 다스리는 사람: 부임한 태수, 태수 자리가 비었으면 그 성에 사는 군주, 없으면 -1
static func head(world: World, city: CityData) -> int:
	if city.governor != NO_ID:
		var away := world.store.army_id[city.governor] >= 0 or world.today < city.governor_from
		return NO_ID if away or not _still_valid(world, city) else city.governor
	if city.realm < 0:
		return NO_ID
	var ruler := world.realms[city.realm].ruler_id
	if ruler >= 0 and world.store.alive[ruler] == 1 and world.store.city_id[ruler] == city.id and world.store.army_id[ruler] < 0:
		return ruler
	return NO_ID


## 태수로 남아 있을 수 있는지: 살아 있고, 그 성에 살고, 벼슬이 있고, 군주가 아님
static func _still_valid(world: World, city: CityData) -> bool:
	var id := city.governor
	var store := world.store
	return city.realm >= 0 and store.alive[id] == 1 and store.city_id[id] == city.id \
			and Loyalty.is_officer(store, id) and world.realms[city.realm].ruler_id != id


## 모든 태수: 사람 ID → 성 번호
static func all_ids(world: World) -> Dictionary:
	var out := {}
	for c in world.cities:
		if c.governor != NO_ID:
			out[c.governor] = c.id
	return out


# ─────────────────────────────────────────────
# 임명과 해임
# ─────────────────────────────────────────────

## 이 사람을 이 성 태수로 임명할 수 없는 이유 (할 수 있으면 빈 글자)
static func problem(world: World, city: CityData, id: int) -> String:
	var store := world.store
	if city.realm < 0 or id < 0 or store.alive[id] == 0 or world.cities[store.city_id[id]].realm != city.realm:
		return "내 세력 사람이 아닙니다"
	if world.realms[city.realm].ruler_id == id:
		return "군주는 태수가 되지 않습니다 (태수가 없는 성에 살면 직접 다스립니다)"
	if not Loyalty.is_officer(store, id):
		return "문관이나 백부장 이상 무관만 태수가 됩니다"
	if store.army_id[id] >= 0:
		return "출정 중입니다"
	if not Loyalty.counsels(store, id):
		return "아직 마음을 열지 않았습니다 (충성 %d 이상)" % GameConfig.LOYALTY_COUNCIL_MIN
	var from := store.city_id[id]
	if from != city.id:
		if world.cities[from].blockaded or city.blockaded:
			return "성이 적에게 둘러싸여 오갈 수 없습니다"
		if travel_days(world, from, city.id) < 0:
			return "갈 수 있는 길이 없습니다"
	return ""


## 부임하는 데 걸리는 날 (같은 성이면 0, 길이 없으면 -1)
static func travel_days(world: World, from: int, to: int) -> int:
	if from == to:
		return 0
	var path := Realms.find_path(world, from, to)
	return -1 if path.is_empty() else ceili(Realms.path_days(world, path))


## 태수로 임명. 할 수 없으면 이유를, 했으면 빈 글자를 돌려줌
static func appoint(world: World, city: CityData, id: int) -> String:
	var why := problem(world, city, id)
	if why != "" or city.governor == id:
		return why
	var store := world.store
	var from := store.city_id[id]
	var old_post := world.cities[from]
	if old_post.governor == id:
		old_post.governor = NO_ID  # 다른 성 태수였으면 그 자리는 빔
	city.governor = id
	city.governor_from = world.today + travel_days(world, from, city.id)
	if from != city.id:
		store.set_city(id, city.id)
		count_in_census(world, id, from, -1)
		count_in_census(world, id, city.id, 1)
		Registry.refresh(world, old_post)
	Registry.refresh(world, city)
	return ""


## 떠난(-1) 사람이나 닿은(+1) 사람 하나를 그 성의 인구 조사 값에 바로 반영 (성 전체를 다시 세지 않으려고. 정확한 값은 다음 결산일에)
static func count_in_census(world: World, id: int, city_id: int, step: int) -> void:
	var civil := world.store.role[id] == PopulationStore.Role.OFFICIAL
	var c := world.cities[city_id].census
	c.population += step
	c.adults += step
	if civil or world.store.role[id] == PopulationStore.Role.SOLDIER:
		c["officials" if civil else "soldiers"] += step
	if civil:
		var ids: PackedInt32Array = c.get("official_ids", PackedInt32Array())
		if step > 0:
			ids.append(id)
		elif ids.has(id):
			ids.remove_at(ids.find(id))
		c.official_ids = ids


## 태수 자리를 비움. reason 이 있고 내 성이면 알림
static func vacate(world: World, city: CityData, reason: String) -> void:
	if city.governor == NO_ID:
		return
	var name := world.store.names[city.governor]
	city.governor = NO_ID
	Registry.refresh(world, city)
	if reason != "" and city.realm == world.player_realm and not is_auto_city(world, city):
		FoodRelief.alert(world, city, "governor", "%s 태수 %s: %s. 새 태수를 임명해 주세요" % [city.name, name, reason], 0)


# ─────────────────────────────────────────────
# 매일·매달 (GovernorSystem)
# ─────────────────────────────────────────────

## 죽거나 떠난 태수의 자리를 비움
static func check_vacancies(world: World) -> void:
	for city in world.cities:
		if city.governor == NO_ID or _still_valid(world, city):
			continue
		var store := world.store
		var why := "세상을 떠났습니다" if store.alive[city.governor] == 0 else (
				"성을 떠났습니다" if store.city_id[city.governor] != city.id else "자리에서 물러났습니다")
		vacate(world, city, why)


## 저절로 임명하는 세력인지 (AI, 또는 맡기기를 켠 플레이어)
static func is_auto(world: World, realm_id: int) -> bool:
	return realm_id >= 0 and (realm_id != world.player_realm or world.realms[realm_id].auto_governor)


## 저절로 임명하는 성인지: 플레이어도 군치소의 태수만 직접 고르고, 딸린 현의 현령은 저절로 채워짐 (2026-12-23)
static func is_auto_city(world: World, city: CityData) -> bool:
	return is_auto(world, city.realm) or (city.realm >= 0 and is_county(city))


## 치소가 아닌 현인지 (다스리는 사람이 태수가 아니라 현령)
static func is_county(city: CityData) -> bool:
	return city.seat >= 0 and city.seat != city.id


## 그 성을 다스리는 자리 이름
static func title(city: CityData) -> String:
	return "현령" if is_county(city) else "태수"


static func monthly(world: World) -> void:
	var review := world.get_month() == 1
	for city in world.cities:
		if city.realm == world.player_realm and city.realm >= 0 and city.governor == NO_ID and not is_auto_city(world, city) \
				and head(world, city) == NO_ID:
			FoodRelief.alert(world, city, "governor", "%s에 태수가 없습니다. 태수를 임명해 주세요" % city.name)
	_fill(world, review, false)


## 새 게임: 성마다 지금 있는 문관 중에서 태수를 세움 (플레이어 성도 옛 태수가 있는 채로 시작) + 장부율
static func init(world: World) -> void:
	_fill(world, false, true)
	Registry.init(world)


## 빈자리를 채움. review 면 있는 자리도 더 나은 사람이 있는지 봄. everyone 이면 플레이어 세력도
static func _fill(world: World, review: bool, everyone: bool) -> void:
	var missing := {}  # 세력 → 그 성에 마땅한 사람이 없는 성들
	for city in world.cities:
		if city.realm < 0 or not (everyone or is_auto_city(world, city)):
			continue
		if city.governor != NO_ID and not review:
			continue
		var now := head(world, city)
		var bar := -INF
		if city.governor != NO_ID:
			if now == NO_ID:
				continue  # 출정 중이거나 부임하는 길: 그대로 둠
			bar = score(world, city.realm, now) + GameConfig.GOVERNOR_REVIEW_MARGIN
		elif now != NO_ID:
			bar = merit(world.store, now)  # 군주가 직접 다스리는 성: 군주보다 나은 사람이 있을 때만 맡김
		var best := NO_ID
		for id in city.census.get("official_ids", PackedInt32Array()):
			if id == city.governor:
				continue
			var s := score(world, city.realm, id)
			if s > bar and problem(world, city, id) == "":
				best = id
				bar = s
		if best != NO_ID:
			appoint(world, city, best)
		elif now == NO_ID:
			if not missing.has(city.realm):
				missing[city.realm] = []
			missing[city.realm].append(city)
	for realm_id in missing:
		_send_from_afar(world, realm_id, missing[realm_id])


## 그 성에 마땅한 사람이 없으면(막 빼앗은 성 등) 같은 세력 다른 성의 문관을 보냄. 먼 성일수록 덜 고름
static func _send_from_afar(world: World, realm_id: int, vacant: Array) -> void:
	var governors := all_ids(world)
	var pool: Array[Vector2i] = []  # (점수 × 100, 사람)
	for c in Realms.cities_of(world, realm_id):
		for id in world.cities[c].census.get("official_ids", PackedInt32Array()):
			if not governors.has(id):
				pool.append(Vector2i(int(score(world, realm_id, id) * 100.0), id))
	pool.sort()
	pool.reverse()
	for city: CityData in vacant:
		var best := -1
		var best_score := -INF
		for i in pool.size():
			if pool[i].x / 100.0 <= best_score:
				break  # 뒤로 갈수록 점수가 낮으므로 더 볼 필요 없음
			var id := pool[i].y
			if problem(world, city, id) != "":
				continue
			var s := pool[i].x / 100.0 - travel_days(world, world.store.city_id[id], city.id) * GameConfig.GOVERNOR_FAR_PENALTY
			if s > best_score:
				best = i
				best_score = s
		if best >= 0:
			appoint(world, city, pool[best].y)
			pool.remove_at(best)


## 태수로서의 재주: 행정과 용인술의 평균
static func merit(store: PopulationStore, id: int) -> float:
	return (store.admin[id] + store.judgment[id]) * 0.5


## 군주 눈에 비친 점수 (용인술 낮은 군주에게는 아첨꾼이 좋아 보임)
static func score(world: World, realm_id: int, id: int) -> float:
	return Patronage.blend(Patronage.judgment(world, realm_id), merit(world.store, id), Patronage.steady_favor(world.store, id))


## 태수 창의 후보: 세력의 문관·백부장 이상 무관 중 임명할 수 있는 사람, 재주가 높은 순 GOVERNOR_LIST_COUNT 명
static func candidates(world: World, city: CityData) -> PackedInt32Array:
	var list: Array[Vector2i] = []
	var store := world.store
	for id in store.special_ids():
		if store.alive[id] == 1 and id != city.governor and problem(world, city, id) == "":
			list.append(Vector2i(int(merit(store, id) * 100.0), id))
	list.sort()
	list.reverse()
	var out := PackedInt32Array()
	for v in list.slice(0, GameConfig.GOVERNOR_LIST_COUNT):
		out.append(v.y)
	return out
