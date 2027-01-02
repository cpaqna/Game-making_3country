class_name World
extends RefCounted
## 게임 세계 전체의 "데이터"를 담는 그릇입니다.
##
## - store: 모든 사람 (PopulationStore)
## - cities: 모든 도시 (CityData 배열, 배열 번호 = 도시 ID)
## - today: 오늘 날짜 (게임 시작일 = 0, 하루 지날 때마다 1 증가)
##
## 화면(View) 코드는 World 를 "읽기만" 하고, 값을 바꾸는 일은 sim 폴더의 시스템들이 합니다.

var store := PopulationStore.new()
## 오늘 생일인 사람을 빨리 찾는 색인 (생애주기 시스템이 사용)
var birthdays := BirthdayIndex.new()
var cities: Array[CityData] = []
## 군웅 세력들 (배열 번호 = 세력 ID). 도시 주인은 CityData.realm
var realms: Array[RealmData] = []
## 도시끼리 이어진 길. Vector2i(도시A, 도시B)
var roads: Array[Vector2i] = []
## 배로 갈 수 있는 물길: Vector2i(작은 도시 ID, 큰 도시 ID) → 물길 사전 (Waterways.from_row). 현까지 있는 지도는 counties.json, 옛 지도는 waterways.json
var waterways := {}
## roads 가운데 벌판의 들길인 것: Vector2i(작은 번호, 큰 번호) → true (도로보다 느림, 사용자 결정 2027-01-02)
var tracks := {}
## 도시 ID → 배로 바로 갈 수 있는 나루들, Vector2i(떠나는 곳, 닿는 곳) → 뱃길 일수 (Waterways.link 가 한 번 채움)
var water_links := {}
var water_days := {}
## 군(郡)마다 딸린 현: 치소 성 번호 → 현 성 번호들 (치소 포함, Commandery.link)
var commanderies := {}
## 군마다 "함께 병사를 모으는 현들"을 오늘 하루 기억해 둠 (Commandery.group)
var groups := CommanderyGroups.new()
## 길 구간마다 습격이 닿는 성들 (ConvoyRaids.near_leg 가 한 번 재어 기억)
var raid_legs := {}
## 길 찾기 (한 번 찾은 길을 기억함, 2026-12-23)
var routes := RouteFinder.new()
## 구휼 소문이 퍼진 곳 (매달 1일에 다시 셈, 비어 있으면 구휼하는 성이 없음. RefugeeRelief)
var relief_call := {}
## 출신 성마다 지금 병사인 사람 수 (어디에 있든. AI 가 매달 생각하기 전에 셈, Recruitment.count_origins)
var soldier_origins := PackedInt32Array()
## 플레이어가 맡은 세력 ID (내정·출정 창에는 이 세력 도시만 나옴)
var player_realm := 0
## 움직이는 군대와 벌어지는 전투 (Phase 4-③)
var war := WarState.new()
## 외교: 동맹·원한·포로 (Phase 4-⑥)
var diplomacy := DiplomacyState.new()
## 역사 인물의 상성 (사용자 결정 2026-12-22): 사람 ID → {"master": 주군 이름, "likes": [군주 이름], "dislikes": [군주 이름]}
var bonds := {}
## 등용을 거절하고 은거한 문관·장교: 사람 ID → {"civil": 문관이었는지, "refused": 거절한 세력}
var recluses := {}
## 유민 가구가 마지막으로 다른 성으로 옮긴 날: 가장 ID → 날짜 (MigrationSystem). 성마다 결산일이 달라서,
## 이 기록이 없으면 한 가구가 하루에 한 성씩 연달아 떠돌게 됨. 한 달에 한 번만 옮김 (2026-12-23)
var moved_on := {}
## 다른 성으로 옮겨 가는 중인 인재들과, 옮겨 온 사람 → 성 번호 (TalentMoves, 2027-01-02)
var talent_moves: Array[Dictionary] = []
var posted := {}
var today := 0
## 오늘 몇 번째 때인지 (0~3, 한 때 = 6시간, 2027-01-02)
var quarter := 0
## 성마다 오늘 날씨 (Weather.Kind, 매일 WeatherSystem. 비어 있으면 모두 맑음)
var weather := PackedByteArray()
## 모든 무작위 계산은 이 rng 하나를 씁니다. 같은 seed 면 언제나 같은 결과가 나옵니다.
var rng := RandomNumberGenerator.new()


## 새 게임 세계를 만듭니다. seed 가 같으면 똑같은 사람들이 만들어집니다.
## city_limit > 0 이면 점검 도구용 시험장(data/testbed_cities.json)의 앞 번호 도시만 만듭니다.
## (예: 3 → Phase 1~3 때의 진류 5만·제남 3만·평원 1만)
## GameConfig.NO_COUNTIES 면 현을 나누지 않은 옛 18개 성 지도 (전쟁·외교 규칙 점검 도구가 씀)
static func create_new(seed: int, city_limit: int = 0) -> World:
	var w := World.new()
	w.rng.seed = seed
	w.cities = DataLoader.load_cities(city_limit)
	w.roads = DataLoader.load_roads(w.cities.size(), city_limit)
	if city_limit <= 0:
		w.waterways = DataLoader.load_waterways(w.cities.size())
	if city_limit == 0:
		w.roads = CountyLoader.merge_roads(w.roads, w.cities)
		w.waterways = CountyLoader.load_waterways()
		for t in CountyLoader.load_tracks():
			w.tracks[t] = true
	Waterways.link(w)
	Commandery.link(w)
	w.realms = DataLoader.load_realms(city_limit == 0)
	w.player_realm = DataLoader.load_player_realm()
	PopulationGenerator.generate(w)
	w.birthdays.rebuild(w.store)
	Realms.link_rulers(w)
	OfficerRanks.init(w)  # 병사의 계급과 처음 전투 경험 (2027-01-01)
	Loyalty.init(w)  # 처음 충성: 역사 인물은 주군이면 가득 (2026-12-22)
	MapGenerator.generate_all(w)
	NaturalGrowth.init_limits(w)
	Horses.give_start(w)
	EconomySystem.take_census(w)
	NaturalGrowth.anchor_to_history(w)  # 땅 한계를 140년 호구에 맞춤 (2026-12-21)
	if city_limit <= 0:
		SettleDays.assign(w)  # 성마다 월간 결산일을 나눔 (2026-12-23). 시험장은 모두 1일
	Taxation.init_rates(w)  # 성마다 백성이 딱 먹고살 만큼의 세율로 시작 (사용자 결정 2026-12-13)
	if city_limit <= 0:
		Taxation.init_lord_food(w)  # 군주 비축은 약 1년 반치로 시작 (2026-12-23)
	Governors.init(w)  # 성마다 지금 있는 사람 중에서 태수를 세우고 장부율을 맞춤 (2026-12-23)
	return w


## 새로 태어난 아이 등, 게임 도중 사람을 추가할 때는 이 함수를 씁니다.
## (저장소에 추가 + 생일 색인 등록을 한 번에 처리)
func add_person(p_name: String, p_gender: int, p_birth_day: int, p_city: int) -> int:
	var id := store.add_person(p_name, p_gender, p_birth_day, p_city)
	birthdays.add(id, p_birth_day)
	return id


## 성 번호 목록 → 성 목록. 비어 있으면 모든 성
func pick_cities(city_ids: PackedInt32Array) -> Array[CityData]:
	if city_ids.is_empty():
		return cities
	var out: Array[CityData] = []
	for id in city_ids:
		out.append(cities[id])
	return out


func get_year() -> int:
	return GameConfig.START_YEAR + today / GameConfig.DAYS_PER_YEAR


func get_month() -> int:
	return (today % GameConfig.DAYS_PER_YEAR) / GameConfig.DAYS_PER_MONTH + 1


func get_day_of_month() -> int:
	return today % GameConfig.DAYS_PER_MONTH + 1


## 화면 표시용 날짜 글자. 예) "190년 3월 12일"
func date_text() -> String:
	return "%d년 %d월 %d일" % [get_year(), get_month(), get_day_of_month()]


## 날짜와 때. 예) "190년 3월 12일 아침"
func time_text() -> String:
	return "%s %s" % [date_text(), GameConfig.QUARTER_NAMES[quarter]]


## 지금 시각을 날 수로. 예) 12일째 낮 = 12.5
func now() -> float:
	return today + float(quarter) / GameConfig.QUARTERS_PER_DAY
