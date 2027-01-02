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
var food := 0.0     # 군주의 식량(세금으로 걷은 비축): 1인당 하루 1단위. 봉록·출정·말·성벽·외교 값도 모두 이것으로 냄 (2026-12-22: 금·군수물자 없앰)

# 도시 상태 지표 (0~100)
var security := 50.0   # 치안: 결혼·출산·유민 발생에 영향. 2026-12-22부터 백성 곡식 일수로 매달 정함 (CivilGranary)
var education := 0.0   # 학당 교화도: 14세 성인 발현 시 능력치·인재 출현 보정
var bandits := 0       # 성 둘레의 도적 수 (매달 Bandits 가 셈)
var bandit_loot := 0.0  # 도적에게 빼앗긴 식량 누계

## 인접 도시 ID 목록 (길로 바로 이어진 곳. 유민 이동·행군). cities.json 의 roads 로 채움
var neighbors: Array[int] = []

## 이 성이 딸린 군의 치소(성 번호). 치소 자신은 제 번호. 군을 현으로 나누지 않은 성은 -1 (Commandery, 2026-12-23)
var seat := -1
## 한자 이름 (현만, 화면 표시용)
var hanja := ""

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

## 월간 인구 조사 결과 (EconomySystem 이 결산일마다 갱신). 매일 생산량 계산에 씀
## population(인구), adults(성인), farm_power(백성 농업력 합), farmers(백성 수),
## soldiers(병사 수), officers(무관 = 백부장 이상 병사), officials(문관 수), official_ids(문관들의 사람 ID, Registry·Governors 가 씀),
## refugees(유민 수), corvee(그달 노역에 나간 인원 어림), labor_power(노역 작업력 합, 공사에 씀),
## soldier_might(병사 평균 무력), soldier_xp(평균 전투 경험), soldier_morale(병사 평균 사기, 100 = 보통)
## corvee_men·labor_full·farm_of_corvee·farm_full: 노역 비율을 곱하기 전 값 (매달 1일 EconomySystem.apply_corvee 가 그달 비율을 곱함)
var census := {"population": 0, "adults": 0, "farm_power": 0.0, "farmers": 0,
		"soldiers": 0, "officers": 0, "officials": 0, "official_ids": PackedInt32Array(), "refugees": 0, "corvee": 0, "labor_power": 0.0,
		"farm_full": 0.0, "farm_of_corvee": 0.0, "corvee_men": 0, "labor_full": 0.0,
		"soldier_might": 0.0, "soldier_xp": 0.0, "soldier_morale": 100.0}

## 배 수 (강가 도시만, 물길 수송용). 군주 식량을 많이 들여 나루터에서 만듦 (Boats, 2026-12-22)
## 수레는 따로 세지 않음 (2026-12-22): 치중대·수송대는 성에서 데려가는 짐꾼(수송인) 수만큼 나름
var boats := 0
var boats_built := 0  # 이번 달 만든 배 (Boats, 한 달 한도)
## 태수 (사용자 결정 2026-12-23, Governors): 사람 ID, 없으면 -1. 다른 성에서 오면 governor_from 날짜에 부임
var governor := PopulationStore.NO_ID
var governor_from := 0
## 장부율 (0~1, Registry): 백성 중 호구 장부에 오른 비율. 이만큼만 세금을 내고 병사로 뽑힘. 매달 registry.target 쪽으로 움직임
var registered := 1.0
## 문관이 하는 일의 결과 (Registry.refresh): target 목표 장부율, graft 빼돌리는 세금 비율, posts 자리 수, filled 채운 자리, work 일솜씨
var registry: Dictionary = Registry.empty()
## 말 수 (기병용, 매우 비쌈). 말 산지(horse_land)는 처음 많음. 군주 말은 새끼를 치지 않고 사서 씀 (2026-12-22)
var horses := 0
## 성벽·성문 내구도(0~100%), 모자란 관리를 군주 식량으로 메울지(품삯), 성벽·성문 칸 수(매달 셈) (Walls)
var wall_condition := 100.0
var gate_condition := 100.0
var wall_upkeep_food := false
var wall_tiles_cached := 0
## 땅 (cities.json 의 agri, 기본 1.0). 농업 한계(NaturalGrowth.init_limits)에 곱함
var agri := 1.0
## 농경지·나루터가 저절로 생길 수 있는 최대 칸, 농업 한계로 먹여 살릴 수 있는 인구 (NaturalGrowth)
var farm_limit := 0
var dock_limit := 0
var pop_cap := 0
## 인구 정책 (PopulationPolicy): 유민 받기·출산 장려·세금 경감
var policy: Dictionary = PopulationPolicy.defaults()
## 이 날까지는 수송대를 덮치러 다시 나가지 않음 (ConvoyRaids)
var next_raid_day := 0
## 땅으로 먹여 살릴 수 있는 인구 (상단을 없앤 뒤로는 pop_cap 과 같음, 2026-12-22)
var land_cap := 0
## 백성 한 사람이 하루 거두는 식량 (인구 한계 계산용, 천천히 따라가는 평균)
var farm_yield := 0.0
var horse_land := false
var horse_breed := 0.0  # 목축 적합도 (cities.json, 북방·서북이 높고 강남은 0): 목축지 한계와 말 값에 씀 (2026-12-22)
var horse_price_mult := 1.0  # 말 값 배율 (말 산지에서 멀수록 큼, Horses.init_prices)
var horses_bought := 0
## 목축지 한계 칸 (농업 한계 × horse_breed × PASTURE_LIMIT_PER_BREED, NaturalGrowth.set_pasture_limit; 0 이면 목축 안 함)
var pasture_limit := 0

## 건물 효과 (Facilities.refresh 가 매달·완공 때 갱신). 농지·공방 가동률, 이방 수용 인원, 학당 교화도 목표 등
var facilities: Dictionary = Facilities.empty()

## 어제 하루의 수입·지출 (화면 표시용)
## food_spoiled = 저장 한도를 넘어 썩은 식량
var daily := {"food_in": 0.0, "food_out": 0.0, "food_spoiled": 0.0, "work": 0.0}
## ── 세금과 비축 (사용자 결정 2026-12-13, 규칙: Taxation) ──
## food = 성 비축 (세금으로 걷은 식량). 병사·문관(장교)의 식량과 봉록(식량)이 여기서 나감.
## 백성은 거둔 것에서 세금을 내고 남은 몫으로 먹고 삶.
## 세율 (0~1, 백성이 거둔 식량에 붙음). 성마다 정함 (내정 창, AI 는 AiDomestic)
var tax_rate := GameConfig.TAX_DEFAULT
## 병사 녹봉 배수 (1 = 보통, 후할수록 병사가 잘 모임. Recruitment 2026-12-24)
var soldier_pay := 1.0
## 균형세율 (사용자가 지은 이름 2027-01-02, 전에는 먹고살 세율): 백성이 딱 먹고살 만큼 남기는 세율 (시작 세율, 세율 효과의 기준. Taxation)
var subsistence_tax := GameConfig.TAX_DEFAULT
## 월간 결산일 (1~30): 이 성의 인구 조사·경험치·출산·유민 등을 하는 날 (SettleDays 가 정함)
var settle_day := 1
## 지난 결산을 한 날짜 (굶은 날 비율을 셀 때 며칠 만의 결산인지 알려고)
var settled_on := 0
## 이번 달(지난 결산 뒤)에 비축 식량이 바닥났던 날 수 (병사·문관이 굶고 봉록도 못 받음)
var starving_days := 0
## 지난달 비축 식량이 바닥난 날 비율 (0~1). 병사·문관이 굶음
var last_month_hunger := 0.0
## 백성 살림: 세후 식량 ÷ 백성이 먹을 양 (이번 달 합계·날 수 → 지난달 평균)
var civil_ratio_sum := 0.0
var civil_ratio_days := 0
var civil_food_ratio := 1.0
## 지난달 백성 굶주림 (0~1): 세후 식량이 모자란 정도. 덜 먹으니 치안·생산이 떨어지고 떠남
var civil_hunger := 0.0
## 백성 일손 (1.0 = 보통): 덜 먹으면 농사를 덜 함
var work_factor := 1.0
## 병사의 어려움 (0~1): 비축 식량이 바닥나거나(봉록도 밀림) 비축이 줄어 듦. 사기 하락·탈영
var military_hardship := 0.0
## 적에게 둘러싸여 있는지 (포위·강습 중). Blockades 가 매일 적어 둠 → Taxation 이 성 밖 수확을 끊고 백성도 비축을 나눠 먹음
var blockaded := false
## 지난 결산일의 비축 식량 (비축이 줄고 있는지 보려고)
var last_month_food := 0.0
## 백성 집집의 곡식 (성마다 한 값, 2026-12-22 사용자: 군주의 비축(food)과 백성의 식량을 나눔).
## 세후 식량이 남으면 쌓이고(집 저장 한도 home_food_capacity) 모자라면 먼저 꺼내 먹음. 군주 비축이 바닥나도 백성은 이것으로 먹음
var civil_food := 0.0
## 알림 종류별 마지막으로 알린 날 (FoodRelief, 같은 알림이 너무 자주 뜨지 않게)
var alert_days := {}
## 지난 과거 결과 (Talent.exams): {"year", "civil": 합격자 ID 배열, "military": 합격자 ID 배열}
var last_exam := {}
## 내 성의 과거 후보 명단 (플레이어가 급제자를 고르기 전): {"day", "year", "civil", "civil_seats", "military", "military_seats"}
var exam_pending := {}

## 올해 집계 (매년 1월 1일에 last_year 로 옮기고 0부터 다시 셈)
## 키: births(출생), deaths(사망, 굶주림 포함), marriages(결혼한 쌍), adults(14세 성인 발현), starved(굶어 죽음),
## fled(유민이 되어 떠남), arrived(유민 유입), settled(유민이 정착해 농민이 됨), built(완공한 공사 칸 수),
## killed(전사. deaths 에도 포함), imported(상단이 사 온 곡식), robbed(약탈당한 상단 수),
## enlisted(유민이 병사로 지원), relief_food(구휼에 쓴 군주 식량), raided_food(길목에서 적 수송대에게 빼앗은 식량),
## bandits_new(패잔병이 도적이 됨), bandits_caught(토벌), bandits_returned(귀순해 유민이 됨)
var this_year := new_yearly_counts()
var last_year := new_yearly_counts()

## 시작 인구 수 (초기 생성에만 사용)
var start_population := 0
## 성인 중 직업 비율 (초기 생성에만 사용). 키: soldier, refugee (그 밖의 키는 무시. 문관은 START_OFFICIAL_SHARE)
var start_role_ratio: Dictionary = {}

## 식량 장부: 군주 식량이 늘고 준 까닭별 양 (FoodBook.Why 순서). 어제 하루·이번 달·지난달 (2027-01-02)
var food_day := FoodBook.empty()
var food_month := FoodBook.empty()
var food_last := FoodBook.empty()

## 이 성만 따로 정한 비축 일수 (-1 = 세력의 비축 정책을 따름, StockPolicy, 2027-01-01)
var stock_days := -1.0

## 군주 식량을 늘리거나(+) 줄이고(-) 까닭을 장부에 적음. 군주 식량은 늘 이 함수로 바꿀 것
func move_food(amount: float, why: FoodBook.Why) -> void:
	food += amount
	food_month[why] += amount


## 지금 식량으로 며칠을 버틸 수 있는지 (어제 소비량 기준)
func food_reserve_days() -> float:
	var out: float = daily.food_out
	if out <= 0.0:  # 비축을 먹는 사람은 병사·문관 (2026-12-22: 예전엔 온 성 인구로 어림)
		out = maxf(census.get("soldiers", 0) + census.get("officials", 0), 1) * GameConfig.FOOD_PER_PERSON_PER_DAY
	return food / out


## 백성이 겪는 어려움 (0~1): 세후 식량이 모자란 굶주림. 유민 발생·매력도·정착에 씀
func hardship() -> float:
	return civil_hunger


static func new_yearly_counts() -> Dictionary:
	return {"births": 0, "deaths": 0, "marriages": 0, "adults": 0, "starved": 0,
			"fled": 0, "arrived": 0, "settled": 0, "built": 0, "killed": 0, "imported": 0, "robbed": 0, "bandits_new": 0, "bandits_caught": 0, "bandits_returned": 0,
			"passed": 0, "recommended": 0, "promoted": 0, "enlisted": 0, "relief_food": 0, "raided_food": 0}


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
## 그 군에 딸린 현(성) 수. 140년 인구는 이 현들을 모두 합친 수입니다. (화면 표시용)
var counties := 0
## 190년까지 난리(황건적·동탁)로 남은 비율 (어림값, 1.0 = 그대로). 시작 인구에 곱합니다.
var loss_190 := 1.0


## cities.json 의 도시 한 개 항목(Dictionary)으로부터 CityData 를 만듭니다.
## historical_population 이 있으면 인구 = 실제 인구 × 190년 피해 배율(loss_190) × scale (반올림),
## 없으면 population 값 그대로.
static func from_dict(d: Dictionary, scale: float = 1.0) -> CityData:
	var c := CityData.new()
	c.id = int(d.get("id", 0))
	c.name = str(d.get("name", "이름없음"))
	c.description = str(d.get("description", ""))
	c.commandery = str(d.get("commandery", ""))
	c.historical_population = int(d.get("historical_population", 0))
	c.counties = int(d.get("counties", 0))
	c.loss_190 = float(d.get("loss_190", 1.0))
	if c.historical_population > 0:
		c.start_population = roundi(c.historical_population * c.loss_190 * scale)
	else:
		c.start_population = int(d.get("population", 0))
	c.food = float(d.get("food", 0))  # 시험장만 적혀 있음. 전국 지도는 Taxation.init_lord_food 가 채움
	c.security = float(d.get("security", 50))  # 시작 백성 곡식을 이 값에 맞춤 (CivilGranary.init_start)
	c.education = float(d.get("education", 0))
	c.realm = int(d.get("realm", RealmData.NONE))
	var pos: Array = d.get("pos", [0, 0])
	c.world_pos = Vector2(float(pos[0]), float(pos[1]))
	c.map_settings = d.get("map", {})
	c.start_role_ratio = d.get("role_ratio", {})
	c.role_targets["soldier"] = float(c.start_role_ratio.get("soldier", 0.0))
	c.role_targets["official"] = GameConfig.START_OFFICIAL_SHARE  # 문관은 모든 도시 같은 비율로 시작
	if str(c.map_settings.get("river", "none")) != "none":
		c.boats = int(c.start_population * GameConfig.BOATS_PER_PERSON)
	c.horse_land = bool(d.get("horse_land", false))
	c.horse_breed = float(d.get("horse_breed", 0.0))
	c.agri = float(d.get("agri", 1.0))
	# 말 수는 병사가 정해진 뒤 Horses.give_start 가 채움
	return c
