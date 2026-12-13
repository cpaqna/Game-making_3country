class_name CityData
extends RefCounted
## 도시(성) 하나의 상태를 담는 데이터입니다.
##
## 사람 목록은 여기 두지 않습니다. 사람은 모두 PopulationStore 에 있고,
## 각 사람의 city_id 로 어느 도시에 사는지 구분합니다.
## (이렇게 해야 이주할 때 city_id 숫자 하나만 바꾸면 됩니다.)

var id := 0
var name := ""
var description := ""

# 물자 3종 (설계서 3-B)
var food := 0.0     # 식량: 1인당 하루 1단위 소비
var goods := 0.0    # 군수물자: 수레·토낭 제작
var gold := 0.0     # 재화(금): 급여·외교·첩보 비용

# 도시 상태 지표 (0~100)
var security := 50.0   # 치안: 결혼·출산·유민 발생에 영향
var base_security := 50.0  # 평소 치안 수준. 굶주림으로 떨어진 치안은 여기까지만 회복
var education := 0.0   # 학당 교화도: 14세 성인 발현 시 능력치·인재 출현 보정

## 인접 도시 ID 목록 (길로 바로 이어진 곳. 유민 이동·행군). cities.json 의 roads 로 채움
var neighbors: Array[int] = []

## 주인 세력 ID (RealmData). -1 = 주인 없는 공백지. 도시를 빼앗기면 이 값만 바뀜
var realm := RealmData.NONE
## 전국 지도 위 위치 (지도 좌표, 1칸 = 1.4km. cities.json 의 pos = 실제 경위도 lonlat 을 바꾼 값)
var world_pos := Vector2.ZERO

## 격자 지도 (MapGenerator 가 만듦). 성벽·해자·농지·건물이 여기 있음
var map: CityMap
## 지도 설정 (cities.json 의 map 항목): wall_radius, river, manors
var map_settings: Dictionary = {}

## 플레이어가 정한 직업 목표 비율 (성인 중 비율). 키: soldier(병사), official(문관). 나머지 성인은 모두 백성
## 내정 창에서 바꾸며, RoleAllocator 가 실제 인원을 맞춰 줍니다.
var role_targets := {"soldier": 0.0, "official": 0.0}

## 월간 인구 조사 결과 (EconomySystem 이 매달 1일 갱신). 매일 생산량 계산에 씀
## population(인구), adults(성인), farm_power(백성 농업력 합), commerce_power(백성 상업력 합), farmers(백성 수),
## soldiers(병사 수), officers(무관 = 백부장 이상 병사), officials(문관 수), official_admin(문관 행정력 합),
## refugees(유민 수), corvee(그달 노역에 나간 인원 어림), labor_power(노역 작업력 합, 공사에 씀),
## soldier_might(병사 평균 무력 = 훈련도), soldier_morale(병사 평균 사기, 100 = 보통)
var census := {"population": 0, "adults": 0, "farm_power": 0.0, "commerce_power": 0.0, "farmers": 0,
		"soldiers": 0, "officers": 0, "officials": 0, "official_admin": 0.0, "refugees": 0, "corvee": 0, "labor_power": 0.0,
		"soldier_might": 0.0, "soldier_morale": 100.0}

## 소 수레 수 (치중대·수송대용, Phase 4-⑤). 출정·수송 때 빠져나가고 돌아오면 다시 들어옴
var carts := 0
## 배 수 (강가 도시만, 물길 수송용)
var boats := 0
## 말 수 (기병용, 매우 비쌈). 말 산지(horse_land)는 처음 많고 매달 새끼를 침. 이번 달 시장에서 산 말 수
var horses := 0
## 성벽·성문 내구도(0~100%), 모자란 관리를 금으로 메울지, 성벽·성문 칸 수(매달 셈) (Walls)
var wall_condition := 100.0
var gate_condition := 100.0
var wall_upkeep_gold := false
var wall_tiles_cached := 0
## 땅과 장삿길 (cities.json 의 agri·commerce, 기본 1.0). 농업·상업 한계(NaturalGrowth.init_limits)에 곱함
var agri := 1.0
var commerce := 1.0
## 농경지·관시·나루터가 저절로 생길 수 있는 최대 칸, 농업 한계로 먹여 살릴 수 있는 인구 (NaturalGrowth)
var farm_limit := 0
var market_limit := 0
var dock_limit := 0
var pop_cap := 0
## 인구 정책 (PopulationPolicy): 유민 받기·출산 장려·세금 경감
var policy: Dictionary = PopulationPolicy.defaults()
## 땅만으로 먹여 살릴 수 있는 인구 (pop_cap = 이것 + 상단이 사 오는 곡식으로 먹이는 인구)
var land_cap := 0
## 상단이 사 오는 곡식: 이번 달 들여온 양, 최근 하루 평균 (Merchants, 사용자 결정 2026-12-12)
var imported_month := 0.0
var import_rate := 0.0
## 백성 한 사람이 하루 거두는 식량 (인구 한계 계산용, 천천히 따라가는 평균)
var farm_yield := 0.0
var horse_land := false
var horses_bought := 0

## 건물 효과 (Facilities.refresh 가 매달·완공 때 갱신). 농지·공방 가동률, 이방 수용 인원, 학당 교화도 목표 등
var facilities: Dictionary = Facilities.empty()

## 어제 하루의 수입·지출 (화면 표시용)
## food_spoiled = 저장 한도를 넘어 썩은 식량
var daily := {"food_in": 0.0, "food_out": 0.0, "food_spoiled": 0.0, "goods_in": 0.0, "gold_in": 0.0, "gold_out": 0.0, "work": 0.0}
## 이번 달에 식량이 바닥났던 날 수
var starving_days := 0
## 지난달 굶은 날 비율 (0~1). 유민 발생·매력도 계산에 씀
var last_month_hunger := 0.0
## 지난달 기근 비율 (0~1): 인구가 땅이 먹일 수 있는 수를 넘어 백성이 굶은 몫 (NaturalGrowth.famine_share)
## 군창 식량은 세금으로 먼저 걷었으므로 병사·문관은 굶지 않고 백성만 굶음
var last_month_famine := 0.0
## 알림 종류별 마지막으로 알린 날 (FoodRelief, 같은 알림이 너무 자주 뜨지 않게)
var alert_days := {}

## 올해 집계 (매년 1월 1일에 last_year 로 옮기고 0부터 다시 셈)
## 키: births(출생), deaths(사망, 굶주림 포함), marriages(결혼한 쌍), adults(14세 성인 발현), starved(굶어 죽음),
## fled(유민이 되어 떠남), arrived(유민 유입), settled(유민이 정착해 농민이 됨), built(완공한 공사 칸 수),
## killed(전사. deaths 에도 포함), imported(상단이 사 온 곡식), robbed(약탈당한 상단 수)
var this_year := new_yearly_counts()
var last_year := new_yearly_counts()

## 시작 인구 수 (초기 생성에만 사용)
var start_population := 0
## 성인 중 직업 비율 (초기 생성에만 사용). 키: soldier, refugee (그 밖의 키는 무시. 문관은 START_OFFICIAL_SHARE)
var start_role_ratio: Dictionary = {}


## 지금 식량으로 며칠을 버틸 수 있는지 (어제 소비량 기준)
func food_reserve_days() -> float:
	var out: float = daily.food_out
	if out <= 0.0:
		out = maxf(census.population, 1) * GameConfig.FOOD_PER_PERSON_PER_DAY
	return food / out


## 백성이 겪는 어려움 (0~1): 군창이 빈 굶주림과 땅이 모자란 기근 중 큰 쪽. 유민 발생·매력도·정착에 씀
func hardship() -> float:
	return maxf(last_month_hunger, last_month_famine)


static func new_yearly_counts() -> Dictionary:
	return {"births": 0, "deaths": 0, "marriages": 0, "adults": 0, "starved": 0,
			"fled": 0, "arrived": 0, "settled": 0, "built": 0, "killed": 0, "imported": 0, "robbed": 0}


## 집계 하나를 1 올립니다. 예) count("births")
func count(key: String, amount: int = 1) -> void:
	this_year[key] += amount


## 새해가 되면 올해 집계를 작년으로 옮기고 새로 시작합니다.
func roll_yearly_counts() -> void:
	last_year = this_year
	this_year = new_yearly_counts()


## 실제 군 이름 (예: "남양군")과 140년 호구 조사 인구 (화면 표시용)
var commandery := ""
var historical_population := 0


## cities.json 의 도시 한 개 항목(Dictionary)으로부터 CityData 를 만듭니다.
## historical_population 이 있으면 인구 = 실제 인구 × scale (반올림), 없으면 population 값 그대로.
## food_per_person 등이 있으면 물자 = 인구 × 1인당 값, 없으면 food 등 값 그대로.
static func from_dict(d: Dictionary, scale: float = 1.0) -> CityData:
	var c := CityData.new()
	c.id = int(d.get("id", 0))
	c.name = str(d.get("name", "이름없음"))
	c.description = str(d.get("description", ""))
	c.commandery = str(d.get("commandery", ""))
	c.historical_population = int(d.get("historical_population", 0))
	if c.historical_population > 0:
		c.start_population = roundi(c.historical_population * scale)
	else:
		c.start_population = int(d.get("population", 0))
	c.food = float(d.get("food", 0)) if not d.has("food_per_person") else c.start_population * float(d.food_per_person)
	c.goods = float(d.get("goods", 0)) if not d.has("goods_per_person") else c.start_population * float(d.goods_per_person)
	c.gold = float(d.get("gold", 0)) if not d.has("gold_per_person") else c.start_population * float(d.gold_per_person)
	c.security = float(d.get("security", 50))
	c.base_security = c.security
	c.education = float(d.get("education", 0))
	c.realm = int(d.get("realm", RealmData.NONE))
	var pos: Array = d.get("pos", [0, 0])
	c.world_pos = Vector2(float(pos[0]), float(pos[1]))
	c.map_settings = d.get("map", {})
	c.start_role_ratio = d.get("role_ratio", {})
	c.role_targets["soldier"] = float(c.start_role_ratio.get("soldier", 0.0))
	c.role_targets["official"] = GameConfig.START_OFFICIAL_SHARE  # 문관은 모든 도시 같은 비율로 시작
	c.carts = int(c.start_population * GameConfig.CARTS_PER_PERSON)
	if str(c.map_settings.get("river", "none")) != "none":
		c.boats = int(c.start_population * GameConfig.BOATS_PER_PERSON)
	c.horse_land = bool(d.get("horse_land", false))
	c.agri = float(d.get("agri", 1.0))
	c.commerce = float(d.get("commerce", 1.0))  # 말 수는 병사가 정해진 뒤 Horses.give_start 가 채움
	return c
