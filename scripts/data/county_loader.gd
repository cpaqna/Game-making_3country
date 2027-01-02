class_name CountyLoader
extends RefCounted
## 이 파일이 하는 일: 군 하나에 성 하나였던 전국 지도에 현(縣)을 더합니다. (2026-12-23 사용자 승인, 1단계 하북·중원 → 2026-12-24 전국)
##
## data/counties.json 을 읽어서
##   - 군의 치소가 이미 있는 성(낙양·업·진류 …)이면 그 성은 군 전체가 아니라 치소 현 하나 몫의 인구만 갖게 줄이고
##     (같은 백성을 두 번 세지 않음), 나머지 현을 새 성으로 만듭니다.
##   - 처음 주인은 군마다 정한 세력(realm). 190년에 실제로 그 군을 다스린 군주(태수·자사·군벌)가 갖고(군의 일부만 가진 세력은 현에 realm 을 따로 적음, 2027-01-02), 나머지는 한나라 땅(한나라 수비병과 민병이 지킴, 2027-01-02)
##   - 땅 성질(말·농사·치안·교화·병사 비율)은 like 에 적힌 가까운 옛 성에서 물려받습니다.
##   - 길과 물길은 이 군들에 닿는 옛 것을 빼고 counties.json 것으로 바꿉니다.
## 현이 어느 군인지는 CityData.seat(치소 성 번호)로 압니다. 군을 나누지 않은 성은 seat = -1 (Commandery).

const PATH := "res://data/counties.json"


## 옛 18개 성(cities)에 현을 더합니다. scale = 실제 인구를 게임 인구로 줄이는 비율
static func add_counties(cities: Array[CityData], scale: float) -> void:
	var data := DataLoader.load_json(PATH)
	var coms: Array = data.get("commanderies", [])
	var likes: Array[CityData] = []  # 군마다 땅 성질을 물려줄 성
	for com in coms:
		likes.append(cities[int(com.like)])
	var base_count := cities.size()
	for d in data.get("counties", []):
		var com: Dictionary = coms[int(d.commandery)]
		cities.append(_make_county(d, com, likes[int(d.commandery)], scale))
	for com in coms:
		var seat := int(com.seat)
		if seat < base_count:
			_shrink_to_seat(cities[seat], com, scale)
		else:
			cities[seat].education = likes[coms.find(com)].education * GameConfig.COUNTY_EDUCATION_SHARE
			cities[seat].description = "%s의 치소" % com.name


## 새 현 하나
static func _make_county(d: Dictionary, com: Dictionary, like: CityData, scale: float) -> CityData:
	var ratio := like.start_role_ratio.duplicate()
	ratio["soldier"] = float(ratio.get("soldier", 0.0))
	var c := CityData.from_dict({
		"id": d.id, "name": d.name, "realm": d.get("realm", com.realm), "pos": d.pos, "commandery": com.name,
		"description": "%s에 딸린 현%s" % [com.name, " (요충지)" if d.key_point else ""],
		"historical_population": d.population, "counties": 1, "loss_190": com.loss_190,
		"security": like.security, "education": like.education * GameConfig.COUNTY_EDUCATION_SHARE,
		"agri": like.agri, "horse_breed": like.horse_breed, "role_ratio": ratio,
		"map": {"river": d.river, "manors": int(d.id) % 2, "castle": CastleClass.of_county(
			int(d.id) == int(com.seat), d.key_point, int(d.population), int(com.population))},
	}, scale)
	c.hanja = str(d.hanja)
	c.seat = int(com.seat)
	if c.realm == RealmData.NONE:
		c.role_targets["soldier"] = han_share(c)
	return c


## 군웅이 차지하지 않은 현을 지키는 한나라 수비병 비율 (성인 중). 군치소가 더 많음 (사용자 결정 2027-01-02)
static func han_share(c: CityData) -> float:
	return GameConfig.HAN_SEAT_SOLDIERS if c.seat == c.id else GameConfig.HAN_COUNTY_SOLDIERS


## 이미 있던 성을 군 전체에서 치소 현 하나로 줄임
static func _shrink_to_seat(c: CityData, com: Dictionary, scale: float) -> void:
	c.seat = c.id
	c.counties = 1
	c.realm = int(com.realm)
	if c.realm == RealmData.NONE:
		c.role_targets["soldier"] = han_share(c)
	c.loss_190 = float(com.loss_190)
	c.historical_population = int(com.seat_population)
	c.start_population = roundi(c.historical_population * c.loss_190 * scale)
	if c.boats > 0:
		c.boats = int(c.start_population * GameConfig.BOATS_PER_PERSON)


## 길: 이 군들의 성이 낀 옛 길을 빼고 counties.json 의 길과 들길을 넣음
static func merge_roads(old_roads: Array[Vector2i], cities: Array[CityData]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r in old_roads:
		if cities[r.x].seat < 0 and cities[r.y].seat < 0:
			out.append(r)
	for r in DataLoader.load_json(PATH).get("roads", []):
		out.append(Vector2i(int(r[0]), int(r[1])))
	out.append_array(load_tracks())
	return out


## 벌판의 들길 (저장소 밖 build_tracks.py 가 고름). 길과 똑같이 쓰되 느림 (World.tracks)
static func load_tracks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r in DataLoader.load_json(PATH).get("tracks", []):
		out.append(Vector2i(mini(int(r[0]), int(r[1])), maxi(int(r[0]), int(r[1]))))
	return out


## 물길: counties.json 의 뱃길 (강을 따라 바로 다음 나루까지. 현이 없는 옛 지도의 물길 waterways.json 을 대신함, 2026-12-24)
static func load_waterways() -> Dictionary:
	var out := {}
	for r in DataLoader.load_json(PATH).get("waterways", []):
		var a := int(r[0])
		var b := int(r[1])
		out[Vector2i(mini(a, b), maxi(a, b))] = Waterways.from_row(r)
	return out
