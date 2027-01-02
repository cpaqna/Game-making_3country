class_name GameConfig
extends RefCounted
## 게임 전체에서 쓰는 "조정 가능한 숫자"를 한곳에 모아둔 설정 파일입니다.
##
## 설계서에 정확한 숫자가 없는 값은 일단 임시값을 넣어 두었습니다.
## 게임을 돌려 보면서 이 파일의 숫자만 바꾸면 밸런스를 조정할 수 있습니다.
## (코드 다른 곳에는 숫자를 직접 쓰지 않고 여기 값을 불러 씁니다.)


# ─────────────────────────────────────────────
# 달력
# ─────────────────────────────────────────────

## 게임 시작 연도 (서기). 설계서 Phase 4 기준 190년 군웅할거.
const START_YEAR := 190
## 1년 = 12달 × 30일 = 360일로 단순화합니다. (1일 = 1틱)
const DAYS_PER_MONTH := 30
const MONTHS_PER_YEAR := 12
const DAYS_PER_YEAR := DAYS_PER_MONTH * MONTHS_PER_YEAR


# ─────────────────────────────────────────────
# 연령 구간 (설계서 2-B)
# ─────────────────────────────────────────────

## 이 나이부터 성인(노동·징병 가능). 0~13세는 아동.
const ADULT_AGE := 14
## 청장년 마지막 나이 (14~45세가 육체 능력 전성기)
const PRIME_END_AGE := 45
## 중장년 마지막 나이 (46~59세)
const MIDDLE_END_AGE := 59
## 초기 인구를 만들 때 가장 나이 많은 사람의 나이
const MAX_START_AGE := 75
## 초기 연령 분포의 감소 속도. 숫자가 클수록 노인이 많아집니다.
## 30이면 아동(0~13세)이 전체의 약 40% 정도가 됩니다.
const AGE_DISTRIBUTION_SCALE := 30.0


# ─────────────────────────────────────────────
# 연령·성별 보정 배율 (설계서 2-B)
# 무력·역부·체력 같은 "몸으로 하는 능력"에 곱해집니다.
# ─────────────────────────────────────────────

const AGE_FACTOR_YOUTH := 1.0     # 14~19세: 아직 성장 중
const AGE_FACTOR_PEAK := 1.1      # 20~35세: 최전성기
const AGE_FACTOR_PRIME := 1.0     # 36~45세
const AGE_FACTOR_MIDDLE := 0.8    # 46~59세: 서서히 하락
const AGE_FACTOR_OLD := 0.45      # 60세 이상: 급감 (전투·공병 투입 불가)

## 성별 보정: 남성은 역부·전투, 여성은 농업 쪽에 우위
const MALE_PHYSICAL_FACTOR := 1.0
const FEMALE_PHYSICAL_FACTOR := 0.8
const MALE_FARMING_FACTOR := 1.0
const FEMALE_FARMING_FACTOR := 1.1


# ─────────────────────────────────────────────
# 초기 인구 생성 (임시값)
# ─────────────────────────────────────────────

## 평범한 사람의 잠재력 평균과 편차 (0~100 척도)
const POTENTIAL_MEAN := 40.0
const POTENTIAL_SPREAD := 12.0
const POTENTIAL_MIN := 5
const POTENTIAL_MAX_NORMAL := 85
## 무명 인재(잠재력 85~95)가 태어날 확률
const HIDDEN_TALENT_CHANCE := 0.003

## 성인이 될 때 능력치가 잠재력의 몇 % 수준에서 시작하는지 (최소~최대)
const START_STAT_RATIO_MIN := 0.3
const START_STAT_RATIO_MAX := 0.6
## 잠재력 총량(잠재력 × 능력치 수)을 능력치마다 나누는 몫의 고르기 (감마 분포 모양, 정수). 1 = 들쭉날쭉, 클수록 고름 (2026-12-22)
const STAT_SHARE_SHAPE := 2
## 역사 인물의 한계를 나눌 때 능력치마다 더하는 바닥 몫 (작을수록 지금 능력치 모양을 더 닮음)
const FAMOUS_CAP_SHARE_FLOOR := 10.0
## 바닥 몫의 기준 능력치 합 (능력치 합이 이만큼이면 바닥 몫 = FAMOUS_CAP_SHARE_FLOOR, 아이처럼 작으면 그만큼 작게)
const FAMOUS_CAP_FLOOR_REF := 300.0
## 직업에 종사한 1년마다 해당 능력치가 오르는 양 (초기 생성 때만 사용)
const YEARLY_ROLE_EXPERIENCE := 1.5

## 초기 인구 중 결혼한 성인 비율 (20세 이상 기준)
const START_MARRIAGE_RATE := 0.85
## 결혼 가능한 최소 나이 (설계서: 16~40세 미혼 남녀가 매칭)
const MARRIAGE_MIN_AGE := 16
## 출산 가능한 여성의 나이 (설계서: 16~42세)
const BIRTH_MIN_AGE := 16
const BIRTH_MAX_AGE := 42

## 노인(60세 이상)의 시작 체력
const OLD_START_STAMINA := 70
## 모든 사람의 시작 사기 (0~150, 100 = 보통)
const START_MORALE := 100

## 계급 부여 기준 (병사 몇 명당 지휘관 1명)
const SOLDIERS_PER_SQUAD_LEADER := 10
const SOLDIERS_PER_CENTURION := 100
const SOLDIERS_PER_CHILIARCH := 1000


# ─────────────────────────────────────────────
# 시간 흐름 (설계서 1장 Active Pause)
# ─────────────────────────────────────────────

## 시간이 나아가는 가장 작은 걸음 "때". 하루 = 4때 = 6시간씩 (사용자 요청 2027-01-02: 하루씩 지나가니 군대가 너무 빨리 움직임)
## 군대·수송대·척후·전투는 때마다, 경제·인구 같은 나머지는 하루에 한 번 (Simulation)
const QUARTERS_PER_DAY := 4
const QUARTER_NAMES := ["새벽", "아침", "낮", "저녁"]
## 1배속일 때 한 때(6시간)가 지나는 데 걸리는 실제 시간(초). 1.0 이면 4초에 하루
const SECONDS_PER_QUARTER_AT_1X := 1.0
## 선택할 수 있는 배속 목록 (4배 = 1초에 하루로 예전 1배, 16배 = 예전 4배)
const SPEED_LEVELS := [1, 2, 4, 8, 16]
## 컴퓨터가 잠깐 멈췄다가 돌아왔을 때 한 번에 몰아서 처리할 최대 때(6시간) 수
## (이 이상 밀린 때는 버려서 화면이 얼어붙지 않게 함)
const MAX_QUARTERS_PER_FRAME := 8
## 화면 한 장(프레임)을 그리는 사이에 시뮬레이션 계산에 쓸 시간(천분의 1초). 넘으면 나머지는 다음 프레임에 이어 함
## (그동안 달력이 조금 느려질 뿐 화면은 멈추지 않고, 결과도 같음. 2026-12-23)
const SIM_FRAME_BUDGET_MS := 10.0
## 대시보드 숫자를 다시 계산하는 최소 간격(초). 9만 명 통계 계산이 너무 잦지 않도록.
const DASHBOARD_REFRESH_INTERVAL := 0.5


# ─────────────────────────────────────────────
# 생애주기 (설계서 2-B 결혼과 출산, 노화와 사망) - 임시값
# ─────────────────────────────────────────────

## 나이대별 "그 한 해 동안 사망할 확률". [이 나이 이하까지, 확률] 순서로 위에서부터 찾습니다.
## 생일마다 "방금 보낸 한 해"(만 나이 - 1)로 검사하므로, 0세 줄 = 첫돌 전 영아 사망입니다.
## 사용자 결정 (2026-12-13): 어른이 된 사람은 60세 안팎까지 살아 장수가 오래 활약하게 하고,
## 인구 증가는 높은 영아·유아 사망으로 맞춤 (전근대 기록: 영아 사망 200~300‰, 15세까지 절반 남짓 생존).
##   영아 26%, 1~4세 해마다 6% → 15세까지 사는 아이 약 50%. 15세 어른은 평균 약 60세에 죽음.
## 사용자 결정 (2026-12-21): 평시 증가율 1년 약 1.5% (역사 장기 평균 1% 안팎에는 전쟁·기근 사망이 들어 있으므로 평시는 더 높음).
const YEARLY_DEATH_CHANCE := [
	[0, 0.26],    # 0세: 영아 (첫돌 전)
	[4, 0.06],    # 1~4세: 유아
	[13, 0.015],  # 5~13세
	[45, 0.008],  # 14~45세: 청장년
	[59, 0.015],  # 46~59세
	[69, 0.04],   # 60~69세
	[79, 0.10],   # 70~79세
	[999, 0.30],  # 80세 이상
]

## 결혼 가능한 최대 나이 (설계서: 16~40세 미혼 남녀가 매칭)
const MARRIAGE_MAX_AGE := 40
## 치안 100일 때 1년 동안 결혼 시장에 나오는 미혼자 비율 (실제로는 치안에 비례해 줄어듦)
const BASE_YEARLY_MARRIAGE_RATE := 0.6
## 기혼 여성(16~42세)이 1년 동안 아이를 낳을 기본 확률 (매달 1/12씩 나눠서 검사)
## 역사 기준: 전근대 여성은 평생 5~7명을 낳음 (16세에 결혼해 42세까지 26년 × 이 값 ≈ 평생 출산 수)
## 영아·유아 사망이 높아서, 평시에는 인구가 1년에 1% 안팎만 늘어남
const BASE_YEARLY_BIRTH_RATE := 0.21
## 치안이 출산율에 주는 영향: 배율 = 이 값 + 치안/100. 2026-12-22: 치안이 백성 곡식 일수가 되어 평시엔 100 가까이 차므로 0.5 → 0.2 (치안 100 → 1.2배)
const SECURITY_BIRTH_BASE := 0.2
## 아이 잠재력 중 부모 평균 잠재력을 물려받는 비중 (나머지는 무작위)
const POTENTIAL_INHERIT_WEIGHT := 0.4
## 14세 성인 발현 때 능력치 중 부모 평균 능력치를 물려받는 비중
const STAT_INHERIT_WEIGHT := 0.3
## 교화도 100일 때 14세 발현 능력치에 더해지는 보너스
const EDUCATION_STAT_BONUS := 5.0
## 교화도 100일 때 숨은 인재가 태어날 확률 배율 (교화도 0이면 1배)
const EDUCATION_TALENT_MULTIPLIER := 3.0


# ─────────────────────────────────────────────
# 내정: 생산과 소비 (설계서 3장) - 임시값
# ─────────────────────────────────────────────

## 1인당 하루 식량 소비 (설계서: 1단위)
const FOOD_PER_PERSON_PER_DAY := 1.0
## 농민의 실제 농업 능력 1점당 하루 식량 생산량
## (농민 1명이 농업 30이면 하루 약 2 → 자기 가족 몫과 아동·병사 몫을 겨우 넉넉히 대는 수준)
const FOOD_PER_FARMING_POINT := 0.072
## 노역(군역) (사용자 결정 2026-12-12: 공병 직종 없음). 백성 남자(CORVEE_MIN_AGE~CORVEE_MAX_AGE세)가
## 달마다 이 비율만큼 노역에 나감 (1~12월). 농번기(3~9월)는 적게, 휴농기(10~2월)는 많이
const CORVEE_SHARE_BY_MONTH := [0.35, 0.35, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.35, 0.35, 0.35]
const CORVEE_MIN_AGE := 14
const CORVEE_MAX_AGE := 55
## 문관 (장교): 성인 중 처음 문관 비율
const START_OFFICIAL_SHARE := 0.005
## 봉록 (2026-12-22: 금을 없애고 군주 식량으로 줌). 병사·문관 1명이 먹는 몫(FOOD_PER_PERSON_PER_DAY) 위에 하루 더 받는 식량
## (한대 녹봉도 곡식 석수로 매겼음: 병졸은 먹는 것 + 조금, 관리는 가족을 먹일 만큼)
const SOLDIER_PAY_FOOD_PER_DAY := 0.3
const OFFICIAL_PAY_FOOD_PER_DAY := 1.5

## 모병 (2026-12-24, Recruitment): 병사 봉록에 곱하는 배수 (1 ~ 최대, 한 번에 바꾸는 단위).
## 아래 효과는 배수가 최대일 때의 값이고 그 사이는 비례
const SOLDIER_PAY_MAX := 3.0
const SOLDIER_PAY_STEP := 0.5
const PAY_VOLUNTEER_SHARE := 0.8       # 호구 장부에 없는 백성 중 지원하는 몫
const PAY_FLIGHT_EASE := 0.08          # 과도한 징병으로 보는 병사 비율(FLIGHT_SOLDIER_RATIO)에 더함
const PAY_REFUGEE_ENLIST_RATE := 0.8   # 유민 남자가 한 달에 병사로 지원할 확률
## 군량 모으기 (2026-12-24, FoodRelief.stock_up): 묶음의 병사가 모두 나가 싸울 일수 / 남겨 둘 살림 일수
const STOCK_CAMPAIGN_DAYS := 90.0
const STOCK_RESERVE_DAYS := 120.0
## 구휼 (2026-12-24, RefugeeRelief): 비축이 이 일수보다 적으면 쉼 / 소문이 닿는 길(일) / 소문 들은 유민이 한 달에 걷는 길(일)
const RELIEF_MIN_RESERVE_DAYS := 180.0
const RELIEF_CALL_DAYS := 40
const RELIEF_WALK_DAYS := 20
## 소문이 가장 셀 때 한 달에 길을 나서는 유민 가구 비율 / 살기 어려운 백성이 떠날 확률에 더하는 배율
const RELIEF_ANSWER_SHARE := 0.6
const RELIEF_FLIGHT_BONUS := 0.5
## 정착 확률 배율 / 정착하는 사람마다 주는 밑천 (사람 하루 식량 단위: 씨앗 + 첫 수확까지)
const RELIEF_SETTLE_MULT := 2.0
const RELIEF_SEED_FOOD := 120.0

## 새 게임의 군주 비축 (사용자 결정 2026-12-23: 7년치 넘던 것을 1~2년치로). 병사·문관·말이 하루 먹는 양과 봉록 × 이 날 수
const START_LORD_FOOD_DAYS := 540.0

## 직업을 바꾼 뒤 적응 기간(일). 이 기간에는 생산량이 ADAPTING_EFFICIENCY 배
const ROLE_ADAPT_DAYS := 60
const ADAPTING_EFFICIENCY := 0.5

## 한 달 일한 경험으로 오르는 능력치 [직업별]. 잠재력 이상으로는 안 오름
const MONTHLY_XP_FARMING := 0.1     # 백성 → 농업
const MONTHLY_XP_LABOR := 0.1       # 백성 → 역부 (노역에 나간 비율만큼)
const MONTHLY_XP_MIGHT := 0.08      # 병사 → 무력
const MONTHLY_XP_LEADERSHIP := 0.04 # 병사 → 통솔
const MONTHLY_XP_ADMIN := 0.05      # 문관 → 행정
const MONTHLY_XP_POLITICS := 0.03   # 문관 → 모사

## 식량 여유도 → 결혼·출산 배율: 비축 일수가 이 값이면 1.0배 (0일이면 FOOD_FACTOR_MIN)
const FOOD_COMFORT_DAYS := 180.0
const FOOD_FACTOR_MIN := 0.2
const FOOD_FACTOR_MAX := 1.2

## 굶주림 효과 (그 달에 식량이 바닥났던 날의 비율만큼 적용)
const STARVE_STAMINA_LOSS := 30     # 한 달 내내 굶으면 체력 -30
const STARVE_MORALE_LOSS := 40      # 한 달 내내 굶으면 사기 -40
const STARVE_DEATH_CHANCE := 0.03   # 한 달 내내 굶으면 아동·노인·체력 낮은 사람 사망 확률
## 배불리 먹은 달의 회복량
const FED_STAMINA_RECOVERY := 10
const FED_MORALE_RECOVERY := 5
## 체력이 이 값 이하인 사람은 굶주림 사망 위험군
const WEAK_STAMINA := 40

## 내정 창에서 직업 비율을 한 번에 바꾸는 단위
const ROLE_RATIO_STEP := 0.01
## 문관 비율을 [−] [+] 한 번에 바꾸는 양
const OFFICIAL_RATIO_STEP := 0.001


# ─────────────────────────────────────────────
# 유민 (설계서 3-A 유민) - 임시값
# ─────────────────────────────────────────────

## 치안이 이 값보다 낮으면 백성이 떠나기 시작함 (낮을수록 많이)
const FLIGHT_SECURITY_THRESHOLD := 40.0
## 병사가 성인 중 이 비율을 넘으면 과도한 징병으로 보고 이탈 압력이 생김
const FLIGHT_SOLDIER_RATIO := 0.15
## 이탈 압력이 최대(1.0)일 때 한 달에 떠나는 가구 비율
const FLIGHT_MAX_MONTHLY_RATE := 0.05
## 이탈 압력 가중치: 치안 붕괴 / 굶주림 / 과도한 징병
const FLIGHT_WEIGHT_SECURITY := 1.0
const FLIGHT_WEIGHT_HUNGER := 1.0
const FLIGHT_WEIGHT_CONSCRIPTION := 2.0

## 도시 매력도 = 치안 + 식량 비축 점수 + 교화도 점수 − 굶주림 벌점
const ATTRACT_FOOD_POINTS := 30.0        # 비축 1년치 이상이면 +30
const ATTRACT_EDUCATION_WEIGHT := 0.2    # 교화도 100이면 +20 (학당: 유민 흡수율 증가)
const ATTRACT_HUNGER_PENALTY := 50.0
## 지금 도시보다 매력도가 이만큼 이상 높아야 옮겨 감
const MOVE_ATTRACT_MARGIN := 5.0

## 정착 조건과 확률: 치안(= 백성 곡식 일수)이 이 이상인 도시에서 한 달에 SETTLE_MONTHLY_RATE 확률로 농민이 됨
## (군주 비축은 보지 않음, 2026-12-23: 백성은 군주 비축으로 먹지 않는데도 비축이 비면 유민이 영영 정착 못 하던 문제)
const SETTLE_SECURITY_MIN := 45.0
const SETTLE_MONTHLY_RATE := 0.25
## 치안이 SETTLE_SECURITY_MIN 아래이거나 백성이 굶는 성에서 정착 확률에 곱함 (빈 땅에 농사를 지어야 굶주림이 풀림)
const SETTLE_UNREST_MULT := 0.5
## 교화도 100이면 정착 확률이 이만큼 배가 됨
const SETTLE_EDUCATION_MULTIPLIER := 2.0

## 숨은 인재 잠재력: 85부터 시작해 높을수록 드물게 (값이 작을수록 고잠재력이 더 희귀)
const TALENT_POTENTIAL_BASE := 85
const TALENT_POTENTIAL_SCALE := 3.0
const TALENT_POTENTIAL_CAP := 97


# ─────────────────────────────────────────────
# 격자 지도 (설계서 4-A, Phase 2) - 임시값
# ─────────────────────────────────────────────

## 도시 지도 한 변의 최소 칸 수 (96 × 96, 1칸 ≈ 87m → 약 8.4km 사방). 성이 크면 WallSize.map_size 가 더 키움
const MAP_SIZE := 96
## 도시 지도 1칸의 실제 길이(m) = 전국 지도 1칸 1.4km ÷ 16
const CITY_TILE_METERS := 87.5
## 성벽 바깥으로 지도 가장자리까지 남길 칸 수 (농경지·관시·들판 자리)
const CITY_MAP_MARGIN := 28
## 고증 자료가 없는 성의 성벽 반지름(칸) = 이 값 × √(게임 속 인구), 최소·최대 (사용자 요청 2026-12-15)
## 맞춘 근거: 제남국 동평릉성(한 변 약 2km, 반지름 11칸)·위군 업성(동서 7리 남북 5리, 14칸)의 인구와 크기
const WALL_RADIUS_PER_SQRT_PEOPLE := 0.13
const WALL_RADIUS_MIN := 5
const WALL_RADIUS_MAX := 20
## 성벽과 해자 사이 빈 칸 수 (해자는 성벽에서 이만큼 + 1 떨어진 곳에 둘러짐)
const MOAT_GAP := 1
## 농경지 1칸을 일구는 농민 수 (처음 지도를 만들 때 농민 수 ÷ 이 값만큼 농지를 깜)
const FARMERS_PER_FARM_TILE := 100
## 처음 지도의 농지는 지금 농민의 이만큼 배를 받아 줄 만큼 깜 (자라나는 아이들 몫으로 10% 여유)
const START_FARM_HEADROOM := 1.1
## 병사 몇 명당 병영 1칸 (초기 지도)
const SOLDIERS_PER_BARRACKS_TILE := 400
## 교화도 몇 점당 학당 1칸
const EDUCATION_PER_SCHOOL_TILE := 20
## 군창 칸 수
const GRANARY_TILES := 4
## 관시(성문 앞 시장) 칸 수 = 인구 ÷ 이 값 (최소 2)
const PEOPLE_PER_MARKET_TILE := 5000
## 처음 지도의 이방(주거) 칸 수 = 인구 × 이 배율 ÷ PEOPLE_PER_HOUSING_TILE (20% 여유를 두고 시작)
## 남는 성안 빈칸은 빈터로 남겨 새 건물 자리로 씀
const START_HOUSING_HEADROOM := 1.2
## 숲·언덕이 생기는 정도 (0~1, 클수록 많음)
const FOREST_AMOUNT := 0.25
const HILL_AMOUNT := 0.12


# ─────────────────────────────────────────────
# 건설 (Phase 2-②) - 임시값
# ─────────────────────────────────────────────

## 역부의 실제 역부 능력 1점이 하루에 채우는 공사량
## (진류 역부 약 2,400명이면 하루 약 370 → 판축성벽 1칸 약 22일, 성벽 한 바퀴 넓히기는 몇 년 걸림)
const WORK_PER_LABOR_POINT := 0.005
## 한 도시에서 동시에 공사할 수 있는 현장 수 (역부를 이만큼에 나눠서 투입)
const MAX_ACTIVE_SITES := 5


# ─────────────────────────────────────────────
# 건물 효과 (Phase 2-③) - 임시값
# ─────────────────────────────────────────────

## 이방(주거) 1칸에 살 수 있는 인구 (성 밖 마을 몫 포함으로 침). 유민은 집 없이 떠돌므로 안 셈
const PEOPLE_PER_HOUSING_TILE := 300
## 집이 모자랄 때 결혼·출산 배율: 1 − (과밀률 − 1) × 기울기, 최소값 (과밀률 = 정착 인구 ÷ 수용 인원)
## 예) 수용 인원의 110%면 0.6배, 120% 이상이면 0.2배
const CROWDING_BIRTH_SLOPE := 4.0
const CROWDING_BIRTH_MIN := 0.2
## 집이 꽉 찬 도시의 매력도 벌점 (유민이 덜 몰려옴). 꽉 찬 순간부터 적용
const ATTRACT_CROWDING_PENALTY := 30.0
## 땅이 인구 한계의 90%를 넘게 찬 도시의 매력도 벌점 (꽉 차면 최대)
const ATTRACT_LAND_PENALTY := 40.0

## 농지가 없는 농민(농지 칸 × FARMERS_PER_FARM_TILE 을 넘는 농민)의 생산 효율
## (2026-12-22 사용자: 땅이 없으면 거두지 못함. 예전 0.3)
const LANDLESS_FARMER_EFFICIENCY := 0.0
## 목축지 (2026-12-22 사용자 결정: 북쪽 성은 농지 옆에 목축지도 운영. 백성이 운영하고 소출은 백성 곡식이 됨):
##   - 목축 적합도(cities.json horse_breed)가 PASTURE_MIN_BREED 이상인 성만 (중원·북방·서북, 강남은 없음)
##   - 목축지 한계 칸 = 농업 한계 × horse_breed × PASTURE_LIMIT_PER_BREED (장안·북평 약 30%, 업·남피 약 9%, 진류 약 3%)
##   - 농지를 얻지 못한 백성이 칸마다 HERDERS_PER_PASTURE_TILE 명씩 가축을 침 (목자는 농사짓지 않음)
##   - 목자 한 명의 소출 = 같은 솜씨 농민의 PASTURE_FOOD_EFFICIENCY 배. 세금을 매기지 않고 백성 곡식으로 바로 들어감
const PASTURE_MIN_BREED := 0.002
const PASTURE_LIMIT_PER_BREED := 15.0
const HERDERS_PER_PASTURE_TILE := 50
const PASTURE_FOOD_EFFICIENCY := 0.6

## 학당 1칸이 올려 주는 교화도 목표치는 EDUCATION_PER_SCHOOL_TILE (최대 100)
## 교화도는 목표치를 향해 한 달에 이만큼씩 천천히 움직임
const EDUCATION_DRIFT_PER_MONTH := 0.5

## 병영 1칸이 묵게 하고 훈련시키는 병사 수는 SOLDIERS_PER_BARRACKS_TILE
## 병영에 못 들어간 병사의 월간 훈련 경험치(무력·통솔) 배율
const NO_BARRACKS_XP_EFFICIENCY := 0.3

## 군창 1칸에 쌓을 수 있는 식량. 도시 전체 저장 한도 = 군창 칸 × 이 값 + 정착 인구 × HOME_FOOD_STORAGE_DAYS
const FOOD_PER_GRANARY_TILE := 1500000.0
## 군창 없이도 관아에 쌓아 둘 수 있는 군주 비축 (2026-12-22: 집 저장 공간을 군주 비축 한도에서 뺀 대신)
const LORD_FOOD_BASE_CAPACITY := 200000.0
## 백성 집 곡식(CityData.civil_food) 저장 한도 (1인당 며칠 치). 군주 비축 한도와는 따로 (2026-12-22)
const HOME_FOOD_STORAGE_DAYS := 180.0
## 치안 = 백성 곡식이 이 일수 이상이면 100 (CivilGranary, 2026-12-22 사용자: 치안도 대신 인당 백성 식량)
const SECURITY_FULL_DAYS := 120.0
## 내정 창 [징발]·[풀기] 한 번에 옮기는 양: 백성이 먹는 하루분 단위로 막대에서 고름. 처음 값 / 가장 많이 (2027-01-02)
const CIVIL_TRANSFER_DAYS := 5
const CIVIL_TRANSFER_MAX_DAYS := 60
## AI 징발: 비축이 이 일수 아래이고 백성 곡식이 AI_LEVY_CIVIL_KEEP_DAYS 넘으면 그 넘는 몫에서 거둠
const AI_LEVY_LORD_DAYS := 60.0
const AI_LEVY_CIVIL_KEEP_DAYS := 60.0
## AI 풀기: 백성 곡식이 이 일수 아래이고 비축이 AI_RELEASE_LORD_KEEP_DAYS 넘으면 그 넘는 몫을 풂
const AI_RELEASE_CIVIL_DAYS := 20.0
const AI_RELEASE_LORD_KEEP_DAYS := 180.0
## 저장 한도를 넘는 식량이 하루에 썩는 비율 (넘친 양 × 이 값. 한 달이면 넘친 양의 약 14%)
const FOOD_SPOIL_RATE_PER_DAY := 0.005

## 나루터: 강가 도시에 정착 인구 이만큼마다 1칸 (최대 DOCK_LIMIT_BASE 칸). 배를 만드는 곳 (Boats, 2026-12-22)
const PEOPLE_PER_DOCK_TILE := 10000
## 배 (2026-12-22 사용자: 배와 말은 비싼 자원): 한 척 값(군주 식량), 나루터 한 칸이 한 달에 만드는 척수
const BOAT_FOOD_COST := 5000.0
const BOATS_PER_DOCK_PER_MONTH := 2
## AI: 강가 성은 병사 수 × 이 값만큼 배를 가지려 함, 비축이 이 일수분을 넘을 때만 만듦
const AI_BOATS_PER_SOLDIER := 0.04
## AI: 묶음(군)의 남는 비축(AI_BOAT_FOOD_RESERVE_DAYS 일분 위)이 많을수록 실어 나를 배를 더 지음: 남는 식량의 이 몫을 한 번에
## 나를 만큼. 병사 1명당 AI_BOATS_PER_SOLDIER_MAX 척까지 (2026-12-24)
const AI_BOAT_SURPLUS_SHARE := 0.05
const AI_BOATS_PER_SOLDIER_MAX := 0.04
const AI_BOAT_FOOD_RESERVE_DAYS := 180.0


# ─────────────────────────────────────────────
# 전투 (설계서 4-B, Phase 3) - 임시값
# ─────────────────────────────────────────────

## 백인단 최대 인원과 십(10명)의 전열 인원 (전열이 먼저 싸우고 먼저 맞음. 2026-12-18 부터 전장의 부대는 십)
const UNIT_SIZE := 100
const FRONT_LINE_SIZE := 6
## 야전 전장 크기 (칸). 1칸 ≈ 백인단 하나가 서는 자리
const FIELD_WIDTH := 60
const FIELD_HEIGHT := 30
## 한 틱에 움직이는 칸 수 (전진 / 질서 후퇴 / 패주)
const MOVE_SPEED := 0.5
const RETREAT_SPEED := 0.3
const ROUT_SPEED := 0.6
## 이 거리 안이면 교전 (칸, 십 기준)
const ENGAGE_RANGE := 0.7
## 아군 십끼리 이 거리보다 가까우면 서로 밀어냄
const UNIT_SPACING := 0.42
## 적 십끼리 이보다 가까워지지 않음 (맞붙은 대열이 서로 뚫고 섞이지 않게)
const ENEMY_SPACING := 0.5
## 전열 1명이 한 번 칠 때 기본 피해 (체력). 무력이 같으면 이만큼
const HIT_DAMAGE := 5.0
## 충돌 각도 배율 (설계서: 정면 1.0, 측면 2.2, 후방 3.5)
const FRONT_MULT := 1.0
const FLANK_MULT := 2.2
const REAR_MULT := 3.5
## 체력이 이 값 이하면 탈진: 전투력 0.5배
const EXHAUSTED_STAMINA := 30.0
const EXHAUSTED_FACTOR := 0.5
## 교전 중인 병사가 한 틱에 잃는 체력 (피로)
const FATIGUE_PER_TICK := 0.15
## 사기: 부대원 1% 전사마다 / 측면·후방을 맞는 틱마다 / 지휘관 전사 시 잃는 양
const MORALE_LOSS_PER_PCT_DEAD := 1.5
const MORALE_LOSS_FLANKED := 1.0
const MORALE_LOSS_COMMANDER := 15.0
## 이 사기 이하면 패주 (명령 불복종, 등을 돌려 달아남)
const ROUT_MORALE := 20.0
## 평균 체력이 이 값 이하면 지휘관이 질서 후퇴를 명함
const RETREAT_STAMINA := 35.0
## 질서 후퇴 중에는 통솔 100 기준으로 받는 피해가 이만큼 줄어듦 (통솔 50이면 절반만큼)
const RETREAT_DAMAGE_CUT := 0.5
## 전투가 끝날 때 쫓기는 패주병(패주 백인단·흩어진 십)이 붙잡힐 확률 (붙잡히면 이긴 쪽 도시 농민이 됨, BattlePursuit)
const CAPTURE_CHANCE := 0.3
## 추격 (2026-12-15): 쫓기는 패주병이 베일 확률 (보병만으로 쫓을 때. 위 두 확률에 추격 세기를 곱함)
const PURSUIT_KILL := 0.1
## 이긴 쪽 살아남은 병사 중 기병 비율 1당 더하는 추격 세기 (기병 30% → 1 + 0.6)
const PURSUIT_CAVALRY := 2.0
## 말 탄 패잔병은 이만큼만 잡힘
const PURSUIT_MOUNTED_ESCAPE := 0.5
## 이긴 쪽에서 흩어졌던 십 병사가 전투 뒤 다시 대열로 돌아올 확률 (나머지는 고향으로)
const REGROUP_CHANCE := 0.6

# ─────────────────────────────────────────────
# 패잔병과 도적 (2026-12-15 사용자: "다 해줘". Bandits)
# ─────────────────────────────────────────────
## 쫓기지 않고 살아남은 흩어진 병사(이긴 쪽 중 대열로 못 돌아온 사람 포함)가 도적·유민이 될 확률 (나머지는 고향 성 병사로)
const STRAGGLER_BANDIT_CHANCE := 0.25
const STRAGGLER_REFUGEE_CHANCE := 0.35
## 도적 1명이 한 달에 성 비축에서 빼앗는 식량
const BANDIT_LOOT_FOOD := 10.0
## 토벌: 한 달에 잡히는 도적 비율 = 성에 남은 병사 ÷ 도적 × 이 값 (최대 BANDIT_SUPPRESS_MAX). 잡힌 도적 중 죽는 비율
const BANDIT_SUPPRESS_PER_RATIO := 0.02
const BANDIT_SUPPRESS_MAX := 0.3
const BANDIT_SUPPRESS_KILL := 0.5
## 귀순: 한 달에 도적질을 그만두고 유민이 되는 비율 (치안 100 기준, 치안에 비례)
const BANDIT_RETURN_RATE := 0.05
## 내 성 둘레 도적이 이만큼 이상이면 알림
const BANDIT_ALERT_COUNT := 20
## 한 번 칠 때마다 쌓이는 무력 경험치, 이긴 지휘관의 통솔 경험치
const HIT_XP_MIGHT := 0.02
const WIN_XP_LEADERSHIP := 1.0
## 전투가 이 틱 수를 넘으면 무승부로 끝냄 (안전장치)
const MAX_BATTLE_TICKS := 3000
## 전투 관전 화면: 1배속에서 1초에 진행하는 틱 수 (배속을 곱함)
const BATTLE_TICKS_PER_SECOND := 6.0
## 출정 창에서 병력을 고르는 단위
const EXPEDITION_STEP := 100
## 출정할 수 있는 가장 적은 병사 (십 하나). 현성 하나의 병사만으로도 떠날 수 있게 (2027-01-02)
const EXPEDITION_MIN := 10


# ─────────────────────────────────────────────
# 공성전 (설계서 4-A, 4-C, Phase 3-③) - 임시값
# ─────────────────────────────────────────────

## 해자 한 칸을 메우는 데 드는 작업량 (2026-12-22: 군수물자 없앰. 흙·나무를 사람이 퍼 나르므로 인원과 역부 능력으로만 정함)
## 작업량은 매립 부대원의 실제 역부 능력 합 × MOAT_FILL_PER_LABOR 만큼 매 틱 채워짐
const MOAT_FILL_WORK := 2500.0
const MOAT_FILL_PER_LABOR := 0.01
## 4면 공격 (2026-12-18 사용자: "공성전은 4개 문을 다 두들겨야", 십 단위로 "보내고 죽으면 또 달라붙고")
## 성문 앞이 이만큼(칸) 이상 트였으면 공격할 수 있는 면. 한 면에 적어도 이만큼의 십이 있어야 그 면을 엶
const SIEGE_FRONT_MIN_OPEN := 4
const SIEGE_SQUADS_PER_FRONT_MIN := 15
## 한 면에서 해자를 메우는 십 / 성문을 치는 십 수 (나머지는 사다리·뒤에서 대기했다가 빈자리를 메움)
const SIEGE_FILL_SQUADS := 20
const SIEGE_RAM_SQUADS := 6
## 성문 내구도, 전열 1명의 실전 무력 1점이 한 틱에 깎는 양
const GATE_HP := 4000.0
const GATE_DAMAGE_PER_MIGHT := 0.05
## 성벽 위 수비군 사격: 사거리(칸), 한 발의 피해 배율(HIT_DAMAGE 기준). 공격측은 맞받아칠 수 없음
const WALL_SHOOT_RANGE := 6.0
const WALL_SHOT_FACTOR := 0.35
## 성벽 위 수비 한 사람이 한 틱에 쏘는 확률 (예전 백인단 100명 중 앞줄 6명 = 0.06 과 같은 화력)
const WALL_SHOT_PER_MAN := 0.06
## 수비 성벽 자리: 성문마다 양옆 성벽 칸 수, 한 칸에 서는 수비 십 수. 나머지는 성안에서 대기
const WALL_POSTS_PER_FRONT := 8
const WALL_SQUADS_PER_TILE := 3
## 성벽 위 싸움: 이 거리(칸) 안 성벽 위의 적에게 성벽을 따라 달려가 맞붙음. 공격측은 이 거리 안에 수비가 없으면 성안으로 내려감
const WALL_FIGHT_RANGE := 2.5
const WALL_CLEAR_RANGE := 1.5
## 사다리 (2026-12-18 사용자: "사다리로 성벽을 올라야"): 한 면에 거는 사다리 수, 사다리마다 밑에서 기다리는 십 수,
## 오르는 데 걸리는 틱. 오르는 동안 성벽 위 수비 십 하나마다 한 틱에 LADDER_PUSH_CHANCE 로 사다리를 밀어 넘어뜨림
## → 오르던 십은 LADDER_FALL_DEATH 확률로 죽고(나머지는 체력 LADDER_FALL_HP·사기 LADDER_FALL_MORALE 잃음) 줄 맨 뒤로
const LADDERS_PER_FRONT := 4
const LADDER_QUEUE := 2
const LADDER_CLIMB_TICKS := 6
const LADDER_PUSH_CHANCE := 0.025
## 사다리 하나를 밀어 넘어뜨리려 붙을 수 있는 수비 십 최대 수
const LADDER_PUSHERS_MAX := 2
const LADDER_FALL_DEATH := 0.35
const LADDER_FALL_HP := 30.0
const LADDER_FALL_MORALE := 12.0
## 사다리에 매달린 십은 성벽 위 사격을 이 배로 맞음 (피할 데가 없음)
const LADDER_EXPOSED_MULT := 2.0
## 성안으로 내려간 공격측이 성문 빗장을 열 때 성문 내구도를 깎는 배율 (밖에서 부수는 것보다 훨씬 쉬움)
const GATE_INSIDE_MULT := 6.0
## 성문이 뚫리기 전 수비 대기 십은 이 거리(칸) 안에 성안으로 들어온 적이 있으면 달려가 막음
const DEFENDER_REACT_RANGE := 10.0
## 뚫린 성문 둘레 이 거리(칸) 안의 부대는 통로 가운데 줄에 섬 (두 부대가 서로 밀어 성문에 끼는 일 막기, SiegeWallPosts.funnel_gate)
const GATE_FUNNEL_RADIUS := 1.6
## 한 줄 묶기는 통로 칸 안쪽 이 거리(칸)까지만. 빠져나온 십은 바로 펼침 (2026-12-19: 문 안에서 줄지어 둘러싸이던 문제)
const FUNNEL_INSIDE := 0.5
## 성벽 위 칼싸움: 한 십을 한 틱에 칠 수 있는 적 십 수 (성벽 길이 좁아 앞뒤 두 쪽에서만 붙음). 옆·뒤 배율도 없음
const WALL_MELEE_MAX_ATTACKERS := 2
## 성문이 뚫린 뒤 돌입: 성문 앞(메운 해자 바깥 2칸) 이 거리 안에 공격 십이 STORM_MIN_SQUADS 개 모이거나
## STORM_WAIT_TICKS 틱이 지나면 한꺼번에 밀고 들어감. 첫 BRIDGEHEAD_SQUADS 개는 성문 안쪽 양옆을 잡고 버팀
const STORM_GATHER_RANGE := 3.0
const STORM_MIN_SQUADS := 10
const STORM_WAIT_TICKS := 12
const BRIDGEHEAD_SQUADS := 4
## 모이는·거점 십이 자리에서 벗어나 맞붙으러 가는 거리 (칸, ENGAGE_RANGE 에 더함)
const HOLD_REACH := 0.5
## 성이 함락되면 이긴 쪽이 빼앗는 금·군수물자·식량 비율과, 함락된 도시의 치안 하락
const PLUNDER_RATIO := 0.3


# ─────────────────────────────────────────────
# 전령 명령 (설계서 4-C, Phase 3-④) - 임시값
# ─────────────────────────────────────────────

## 전령이 한 틱에 달리는 칸 수 (본진에서 각 백인단까지 가야 명령이 적용됨)
const MESSENGER_SPEED := 1.5
## 전군 돌격 명령을 받은 부대의 사기 상승
const CHARGE_MORALE_BOOST := 5.0
## 진형 사수 중인 부대가 받는 피해 배율 (대열을 굳게 지켜 덜 맞음)
const HOLD_DAMAGE_TAKEN := 0.8
## 해자 매립 명령을 받은 부대는 해자에서 이 거리 안이면 함께 매립 (교대로 토낭을 나름)
const FILL_REACH := 2.6
## 성 밖 방화(청야): 성 중심에서 (해자 반지름 + 이 값) 안의 성 밖 건물을 불태움
const BURN_RADIUS_EXTRA := 7
## 불이 타는 틱 수, 불 난 칸이나 그 옆에 있는 적 병사가 매 틱 잃는 체력과 부대 사기
const FIRE_TICKS := 15
const FIRE_DAMAGE := 1.5
const FIRE_MORALE_LOSS := 1.0


# ─────────────────────────────────────────────
# 출정 비용 (사용자 결정 2026-12-12: 병장기·군수품 개념 없이, 출정할 때 비용을 냄 = 병장기를 만들거나 사는 값) - 임시값
# 2026-12-22: 금을 없애고 군주 식량으로 냄 (행군 군량과 따로)
# ─────────────────────────────────────────────

## 출정하는 병사 1명당 드는 식량 (말 탄 기병은 CAVALRY_FOOD_EXTRA, 궁병은 화살값 ARCHER_FOOD_EXTRA 만큼 더)
const DISPATCH_FOOD_PER_SOLDIER := 15.0
const CAVALRY_FOOD_EXTRA := 10.0
## AI 출정 병력 한도: 성 비축 식량의 이 몫으로 낼 수 있는 출정비만큼 (병사를 다 데려가도 굶지 않게)
const AI_DISPATCH_FOOD_SHARE := 0.3


# ─────────────────────────────────────────────
# 전국 지도와 세력 (Phase 4-①)
# ─────────────────────────────────────────────

## 하루에 가는 거리 (km). 사용자 결정 2027-01-02: 실제 거리를 이 속도로 나눈 만큼 걸리고, 하루가 남으면 다음 길로 이어 걸음 (날수를 올림하지 않음)
## 근거: 한서 권72 "군대는 하루 30리"·후한서 권86 "군은 30리를 하루 길로", 당육전 권3 걸음 50리·수레 30리. 한나라 1리 ≈ 415m.
## 30리는 수레를 끄는 군대의 속도(약 12.5km)로 보고, 수레 없는 보병은 45리(약 19km), 말만 탄 군대는 70리(약 29km)로 어림
const KM_PER_MAP_UNIT := 1.4
const FOOT_KM_PER_DAY := 19.0
const CART_KM_PER_DAY := 12.5
const CAVALRY_KM_PER_DAY := 29.0
## 전국 지도 거리 몇 칸을 보병이 하루에 걷는지 (평지 길)
const MAP_UNITS_PER_MARCH_DAY := FOOT_KM_PER_DAY / KM_PER_MAP_UNIT
## 주인 없는 도시(공백지) 색
const NO_REALM_COLOR := Color(0.55, 0.55, 0.55)
## 점검 도구가 옛 3개 성 시험장(진류·제남·평원)만 만들 때 쓰는 도시 수
const TESTBED_CITY_COUNT := 3


# ─────────────────────────────────────────────
# 하나로 이어진 지도 (Phase 4-②)
# ─────────────────────────────────────────────

## 도시 격자 지도 한 칸이 전국 지도 좌표로 얼마인지. 64칸 도시 = 4칸 넓이
## (실제 비율보다 도시를 크게 그려서, 확대 단계가 너무 많지 않게 함)
const CITY_TILE_WORLD_UNITS := 0.0625
## 확대 한도: 지도 1칸이 화면 몇 픽셀까지 커질 수 있는지 (640 = 도시 칸 하나가 40픽셀)
const WORLD_ZOOM_MAX := 640.0
## 마우스 휠 한 칸당 확대 배율
const WORLD_ZOOM_STEP := 1.25
## 도시 칸 하나가 화면에서 이 픽셀보다 커지면 동그라미 대신 도시 안(격자)을 그림
const CITY_DETAIL_MIN_TILE_PX := 1.5
## 이 픽셀 이상이면 지도 칸을 눌러 건설할 수 있음
const BUILD_MIN_TILE_PX := 6.0
## 성 위에서 확대해 도시 칸이 이 픽셀보다 커지면 입체 성 화면으로 들어감 / 나올 때의 칸 크기 (2026-12-27: 입체가 기본)
const ISO_ENTER_TILE_PX := 4.0
const ISO_LEAVE_TILE_PX := 2.4
## 도시로 날아가기(두 번 클릭) 할 때 도시 칸 하나의 화면 크기와 걸리는 시간(초)
const FLY_TO_TILE_PX := 12.0
const FLY_TO_SECONDS := 0.6
## 정보창의 거느린 성·천하 세력을 눌러 전국 지도에서 그 성을 가운데로 볼 때의 확대 범위 (지도 1칸의 픽셀. 이 안이면 보던 확대를 그대로 둠)
const MAP_CENTER_ZOOM_MIN := 5.0
const MAP_CENTER_ZOOM_MAX := 16.0
## 인재 명단에 보여줄 최대 인원
const TALENT_SHOW_COUNT := 40


# ─────────────────────────────────────────────
# 실시간 군대 (Phase 4-③)
# ─────────────────────────────────────────────

## 전투 엔진 몇 틱이 하루인지. 전투는 언제나 하루에 이만큼 진행됩니다 (보든 안 보든 똑같음)
## 내 전투가 벌어지는 동안은 세상 전체가 BATTLE_TICKS_PER_SECOND 속도로 느려짐 → 1배속에서 하루 = 10초
const BATTLE_TICKS_PER_DAY := 60
## 한 때(6시간)에 진행하는 전투 틱
const BATTLE_TICKS_PER_QUARTER := BATTLE_TICKS_PER_DAY / QUARTERS_PER_DAY
## 한 프레임에 너무 많은 틱을 돌리지 않도록 (느린 컴퓨터 보호)
const MAX_TICKS_PER_FRAME := 30
## 행군 중 식량: 평소의 1.5배 (설계서)
const MARCH_FOOD_MULTIPLIER := 1.5
## 출정·수송 때 고향 식량에서 한 번에 덜어 갈 수 있는 최대 비율
const MARCH_FOOD_MAX_SHARE := 0.5
## 군량이 떨어지면 하루마다 사기·체력이 깎임
const NO_FOOD_MORALE_LOSS := 3.0
const NO_FOOD_STAMINA_LOSS := 2
## 같은 길 위 두 적군이 이 거리(길 길이 대비 비율) 안이면 마주침
const ENCOUNTER_RANGE := 0.04
## 들판에서 싸운 두 군대는 이 날수 동안 길에서 다시 마주쳐도 싸우지 않음 (2026-12-22: 무승부로 물러난 작은 군대 둘이
## 날마다 다시 맞붙어 한 해 야전 240번이 나던 문제)
const FIELD_REENGAGE_DAYS := 10
## 최근 소식(출발·전투·함락) 몇 줄을 기억할지
const WAR_LOG_SIZE := 12


# ─────────────────────────────────────────────
# 포위전 (2026-12-19, Blockades: 성은 굶겨서 떨어뜨림)
# ─────────────────────────────────────────────

## 포위된 성의 수확: 평소의 이만큼만 (성 밖 들판은 적 차지, 성안 텃밭만)
const BLOCKADE_HARVEST_SHARE := 0.1
## 포위된 성의 백성이 모자란 먹을 것 가운데 성 창고에서 배급받는 비율 (나머지는 굶주림 → 치안·일손·떠남)
const BLOCKADE_CIVIL_RATION := 1.0
## 성이 떨어질 압력 = 굶주림 × HUNGER_WEIGHT + 포위 기간 × LONG_WEIGHT
##   굶주림 = (HUNGER_DAYS - 남은 식량 일수) ÷ HUNGER_DAYS (0~1, 식량이 바닥나면 1)
##   포위 기간 = 포위 일수 ÷ LONG_DAYS (0~1)
const BLOCKADE_HUNGER_DAYS := 30.0
const BLOCKADE_HUNGER_WEIGHT := 0.85
const BLOCKADE_LONG_DAYS := 240.0
const BLOCKADE_LONG_WEIGHT := 0.25
## 병력 차 배율: (포위군 ÷ 성안 병사) ÷ RATIO_REF, MIN~MAX 사이
const BLOCKADE_RATIO_REF := 3.0
const BLOCKADE_RATIO_MULT_MIN := 0.5
const BLOCKADE_RATIO_MULT_MAX := 1.5
## 구원군이 오는 중이면 압력에 곱함 (버틸 희망)
const BLOCKADE_RELIEF_HOPE := 0.3
## 하루에 성이 떨어질 확률 = 압력² × 이 값 (압력 1이면 평균 약 12일 안에 떨어짐)
const BLOCKADE_FALL_CHANCE := 0.08
## 떨어질 때 "항복"일 확률 = 포위군 세력 신의 ÷ 100 (MIN~MAX), 아니면 "내응"(성문이 열린 채 강습)
const BLOCKADE_SURRENDER_MIN := 0.2
const BLOCKADE_SURRENDER_MAX := 0.8
## 내응으로 성문이 열리면 성안 수비 사기에 곱함
const BLOCKADE_BETRAY_MORALE := 0.6
## AI 포위군: 포위군 ÷ 성안 병사가 이 이상이면 바로 강습
const AI_ASSAULT_RATIO := 3.0
## AI 포위군: 이 일수를 넘게 포위했고 병력 비율이 LATE_ASSAULT_RATIO 이상이면 강습
const AI_BLOCKADE_PATIENCE_DAYS := 150
const AI_LATE_ASSAULT_RATIO := 1.5
## AI 포위군: 평균 사기가 이보다 떨어지면 포위를 풀고 물러남 (군량이 끊겨 굶을 때)
const AI_BLOCKADE_GIVEUP_MORALE := 25.0

# 민병 (사용자 결정 2026-12-23, Militia): 주인 없는 성은 언제나, 주인 있는 성은 병사가 없을 때 백성이 성을 지킴
## 민병 수 = 그 성 백성(농민, 남녀 모두) × 이 비율 (성인 남자의 약 4분의 1)
const MILITIA_SHARE := 0.1
## 인구가 이보다 적은 "거의 빈 성"에는 민병이 없음 (그냥 들어가지만 성벽·백성 곡식을 채워야 쓸모가 생김)
const MILITIA_MIN_POPULATION := 100
## 민병으로 나서는 남자 나이
const MILITIA_MIN_AGE := 16
const MILITIA_MAX_AGE := 50
## 민병 사기 (병사는 보통 70~100)
const MILITIA_MORALE := 50.0
## 포위 압력·AI 판단에서 민병 한 명 = 병사 이만큼
const MILITIA_STRENGTH := 0.5
## 병사 없이 민병만 있는 성: 공격군이 민병의 이 배수 이상이거나, 백성 굶주림이 이 이상이면 싸우지 않고 항복
const MILITIA_SURRENDER_RATIO := 3.0
const MILITIA_SURRENDER_HUNGER := 0.3

# 구원군과 출격 (2026-12-19 포위전 2단계, BlockadeBattles·AiRelief)
## 출격할 때 성안 병사 중 나가는 비율 / 들고 나가는 식량 일수
const SALLY_SHARE := 0.7
const SALLY_FOOD_DAYS := 3
## AI 성: 출격대 ÷ 포위군이 이 이상이면 출격
const AI_SALLY_RATIO := 1.2
## AI 성: 식량이 이 일수보다 적게 남았으면 출격대 ÷ 포위군이 DESPERATE_RATIO 만 넘어도 마지막으로 출격
const AI_SALLY_DESPERATE_DAYS := 15.0
const AI_SALLY_DESPERATE_RATIO := 0.6
## AI 성: 한 번 출격한 뒤 이 일수 동안은 다시 나가지 않음
const AI_SALLY_COOLDOWN_DAYS := 30
## AI 구원군: (구원군 + 성안 병사 × GARRISON_SHARE) ≥ 포위군 × 이 값이어야 보냄 (모자라면 보내지 않음)
const AI_RELIEF_RATIO := 1.2
## 노리던 성을 다른 세력이 먼저 둘러싸고 있을 때, AI 는 병사가 그 포위군의 이 배수 이상이면 싸우고 모자라면 돌아감 (2027-01-02)
const AI_CONTEST_RATIO := 0.7
const AI_RELIEF_GARRISON_SHARE := 0.5
## AI 구원군을 보낼 도시 수 최대 (가까운 도시부터)
const AI_RELIEF_MAX_CITIES := 3
## AI 출정: 수송대 한 대가 실제로 건네는 몫(나머지는 오가는 수송인이 먹음)이 이보다 적은 먼 곳에는 출정하지 않음
const AI_SUPPLY_MIN_NET := 0.35
## AI 기습 강습 (2026-12-20, 보급선이 길어 아무도 못 치던 장안 문제): 오래 포위할 수 없는 성이라도 수비가 이보다 적으면
## 치중대만 끌고 가 닿자마자 강습. 보내는 병력 = 수비 힘(병사 × AI_SIEGE_DEFENSE_FACTOR) × AI_RAID_RATIO (최소 AI_MIN_ARMY)
const AI_RAID_MAX_DEFENDERS := 300
const AI_RAID_RATIO := 2.0


# ─────────────────────────────────────────────
# AI 군주 (Phase 4-④)
# ─────────────────────────────────────────────

## AI 군주가 생각하는 날: 매달 이 날 (1일 인구 조사가 끝난 다음 날)
const AI_THINK_DAY := 2
## 성마다 다른 월간 결산일(SettleDays)이 시작되는 날. 이날부터 말일까지 성을 나눠 결산함 (2026-12-23 속도)
const SETTLE_FIRST_DAY := 3
## 게임 시작 후 이 일수 동안은 AI 가 출정하지 않음 (플레이어가 준비할 시간)
const AI_WAR_START_DAY := 90
## 한 곳에 보내는 병력 = 이길 만하다고 보는 병력 × 이 값 (나머지는 다른 곳을 치거나 성을 지킴, 2027-01-02)
const AI_SEND_MARGIN := 1.5
## AI 장기 판단 (사용자 결정 2026-12-21, AiStrategy). 세력 지력 = 군주 모사 × AI_WISDOM_RULER_WEIGHT + 모사 높은 문관 순서대로
## AI_COUNCIL_WEIGHTS 의 가중 평균. 지력 AI_WISDOM_MIN 이하면 눈앞 이득만, AI_WISDOM_FULL 이상이면 장기 점수를 다 봄
const AI_WISDOM_RULER_WEIGHT := 3.0
const AI_COUNCIL_WEIGHTS := [2.0, 1.5, 1.0, 1.0, 0.5]
const AI_WISDOM_MIN := 40.0
const AI_WISDOM_FULL := 80.0
## 지력이 낮을 때 장기 점수 항목마다 끼는 오차 (표준편차, × (1 - 내다보는 힘))
const AI_JUDGE_NOISE := 0.6
## 장기 점수 가중치: 방어선이 길어짐·두 번째 전선·주적 집중(덜어 줌)·회복 기간·빈집 위험·얻는 사람(덜어 줌)
const AI_W_FRONTIER := 0.5
const AI_W_SECOND_FRONT := 1.0
const AI_W_FOCUS := 0.3
const AI_W_RECOVERY := 0.5
const AI_W_HOME_RISK := 1.0
const AI_W_PRIZE := 0.5
## 주적 = 이 날수 안에 싸운 세력 중 가장 센 세력
const AI_MAIN_ENEMY_DAYS := 360
## 회복 기간: 잃을 병사 = 아는 수비 × AI_EXPECTED_LOSS_PER_DEFENDER, 한 해에 다시 뽑을 병사 = 인구 × AI_RECRUIT_PER_YEAR,
## AI_RECOVERY_REF_YEARS 년이면 항목 값 1
const AI_EXPECTED_LOSS_PER_DEFENDER := 0.8
const AI_RECRUIT_PER_YEAR := 0.02
const AI_RECOVERY_REF_YEARS := 2.0
## 장기 배율 범위 (기준 × 기회 배율에 곱함)
const AI_STRATEGY_MULT_MIN := 0.5
const AI_STRATEGY_MULT_MAX := 3.0
## AI 재배치: 안쪽 성(적과 맞닿지 않은 성)은 병사의 이 비율만 남기고 나머지를 국경 성으로 보냄 (AiDeploy, 2026-12-20)
const AI_INTERIOR_KEEP := 0.3
## AI 출정: 병력을 모을 내 성 수 최대 / 가장 가까운 성보다 이 일수 넘게 먼 성은 빼서 비슷한 때 닿게 함 (2026-12-20)
const AI_ATTACK_MAX_CITIES := 3
const AI_ATTACK_JOIN_DAYS := 13  # 하루 행군을 25km 에서 19km 로 고치며 10일에서 늘림 (2027-01-02, 같은 거리)
## AI 출정 기회 (2026-12-20 사용자 결정, AiOpportunity): 기준(AI_ATTACK_RATIO_*)에 곱해 낮춤
## ① 내 국력 ≥ 상대 세력 국력 × DOMINANT_RATIO 이고 목표 성 인구 ≥ PRIZE_POPULATION
const AI_DOMINANT_RATIO := 2.0
const AI_PRIZE_POPULATION := 15000
const AI_OPP_DOMINANT_MULT := 0.6
## ② 아는 성의 비축이 HUNGER_DAYS 일분 미만이거나 백성 굶주림 ≥ HUNGER_LEVEL
const AI_OPP_HUNGER_DAYS := 60.0
const AI_OPP_HUNGER_LEVEL := 0.2
const AI_OPP_HUNGER_MULT := 0.5
## ③ 그 성 병력의 EMPTY_SHARE 이상이 출정해 나가 있음 (빈집)
const AI_OPP_EMPTY_SHARE := 0.4
const AI_OPP_EMPTY_MULT := 0.6
## 상대 세력 국력이 내 국력 × 이 값을 넘으면 혼자서는 안 나섬 (그 세력이 다른 적과 싸우는 틈이면 예외)
const AI_BIG_NEIGHBOR_RATIO := 1.5
## 상대 국력이 내 국력 × 이 값을 넘으면 빈집이라도 치지 않음 (곧 다시 빼앗김)
const AI_TOO_STRONG_RATIO := 2.5
## ④ 강한 이웃이 다른 적과 싸우는 틈에 나보다 약한 세력을 칠 때
const AI_OPP_GAP_MULT := 0.7
## 출정할 때 도시에 남겨 두는 병사 비율 (위협받는 도시는 AI_GARRISON_KEEP_THREAT)
const AI_GARRISON_KEEP := 0.3
const AI_GARRISON_KEEP_THREAT := 0.6
## 이보다 적은 병력으로는 출정하지 않음
const AI_MIN_ARMY := 300
## 성을 지키는 쪽의 힘을 병사 수의 몇 배로 볼지 (성벽·해자 때문에 공성은 어려움)
const AI_SIEGE_DEFENSE_FACTOR := 2.0
## 내다보는 세력(AiStrategy.foresight)은 포위전이면 성벽이 싸우지 않고 성안 병사가 오히려 빨리 굶는 것을 앎:
## 수비 배수가 지력에 따라 AI_SIEGE_DEFENSE_FACTOR → 이 값으로 내려감 (2026-12-21, 장기 판단)
const AI_BLOCKADE_DEFENSE_FACTOR := 1.0
## 지력이 아주 낮은 세력의 수비 배수 (2026-12-22, AiStrategy.defense_factor). 성벽을 조금 더 두려워함
const AI_NAIVE_DEFENSE_FACTOR := 1.3
## 출정 조건: 보낼 병력 ÷ (수비 병사 × 위 배수) 가 (기준 - 호전성 × 감소폭) 이상
const AI_ATTACK_RATIO_BASE := 1.3
const AI_ATTACK_RATIO_AGGRESSION := 0.6
## 이웃 적 도시 병사 중 이만큼을 "우리 도시를 노리는 위협"으로 봄
const AI_NEIGHBOR_THREAT_SHARE := 0.5
## 출정 살림 (2026-12-23: 시작 비축을 1~2년치로 줄이자 AI 가 창고를 다 쏟아 출정해 나라가 굶던 문제).
## 비축에서 이 일수만큼은 성 살림으로 남기고(구원군은 급하니 덜 남김), 나머지로 AI_CAMPAIGN_DAYS 동안 먹일 수 있는 만큼만 보냄
const AI_WAR_RESERVE_DAYS := 90.0
const AI_RELIEF_RESERVE_DAYS := 45.0
const AI_CAMPAIGN_DAYS := 60.0
## 병사 비율 = 처음 비율 + 호전성 × AI_SOLDIER_AGGRESSION_BONUS (+ 위협받으면 AI_SOLDIER_THREAT_BONUS, 식량이 모자라면 - AI_SOLDIER_FAMINE_CUT)
const AI_SOLDIER_AGGRESSION_BONUS := 0.06
const AI_SOLDIER_THREAT_BONUS := 0.04
const AI_SOLDIER_FAMINE_CUT := 0.03
const AI_SOLDIER_MIN := 0.03
## 재력 쓰기 (2026-12-24, 사용자 결정: 쌓인 곡식을 사람과 병력으로): 비축이 AI_RICH_DAYS 일분을 넘으면 넉넉하다고 보고,
## 거기서 AI_RICH_SPAN_DAYS 일분이 더 쌓이면 가장 넉넉함(1.0). 넉넉한 만큼 병사 비율·녹봉·출정할 마음이 커지고,
## AI_RELIEF_POLICY_WEALTH 를 넘으면 구휼을 함
const AI_RICH_DAYS := 300.0
const AI_RICH_SPAN_DAYS := 1080.0
const AI_SOLDIER_WEALTH_BONUS := 0.10
const AI_WAR_WEALTH_WILL := 0.4
const AI_HOLD_RESERVE_DAYS := 180.0  # 안쪽 성도 비축이 이보다 넉넉하면 와 있는 병사를 백성으로 풀지 않음
const AI_STAGE_SOLDIER_MAX := 0.5  # 출정을 준비하는 성에 머물 수 있는 병사 비율 (뒤쪽에서 군량을 대므로 AI_SOLDIER_MAX 보다 높음)
const AI_READY_EXTRA := 0.5  # 평소보다 병사가 이 비율만큼 더 많으면 출정 준비가 다 된 것으로 봄
const AI_RELIEF_POLICY_WEALTH := 0.15
## 구휼로 부를 사람 자리: 인구 한계나 병사 목표가 지금보다 이 비율 넘게 남아야 함
const AI_RELIEF_ROOM_SHARE := 0.05
const AI_SOLDIER_MAX := 0.22
## 국경 성 병사 목표 ≥ 지금 병사 비율 × 이 값 (AiDeploy 로 옮겨 온 병사가 인구 조사 때 백성으로 돌아가지 않게, 2026-12-21)
const AI_FRONTIER_HOLD_MARGIN := 1.0
## 비축 식량이 이 일수보다 적으면 "식량 부족"으로 판단
const AI_FOOD_LOW_DAYS := 90


# ─────────────────────────────────────────────
# 보급: 치중대와 수송대 (Phase 4-⑤)
# 근거: 한나라 변경 목간(거연한간) — 병사 한 달 곡식 약 3석(하루 약 0.1석), 소 수레 한 대에 25석.
# 게임 단위 "1일분" = 사람 한 명 하루 식량(FOOD_PER_PERSON_PER_DAY) ≈ 0.1석
# ─────────────────────────────────────────────

## 소 수레 한 대에 싣는 군량 (일분). 25석 = 250일분
const CART_CAPACITY := 250.0
## 수레 한 대를 모는 수송인 수 (소 1마리 + 사람 2명)
const CART_CREW := 2
## 수레가 있는 군대·수송대의 속도 배율 (보병 = 1)
const CART_SPEED_FACTOR := CART_KM_PER_DAY / FOOT_KM_PER_DAY
## 병사가 각자 들고 가는 군량 (일수)
const SOLDIER_CARRY_DAYS := 10
## 치중대(수레)가 싣고 함께 떠나는 군량 (일수, 병사 휴대분과 별도)
const TRAIN_DAYS := 20
## 수송인이 하루 먹는 양 (행군 병사의 MARCH_FOOD_MULTIPLIER 와 달리 평소만큼)
const CREW_FOOD_MULTIPLIER := 1.0
## 짐꾼 한도 (2026-12-22: 수레 재고를 없앰): 한 성에서 치중대·수송대로 한꺼번에 내보낼 수 있는 짐꾼 = 백성 × 이 값.
## 수레 한 대 = 짐꾼 CART_CREW 명 (Supply.porter_carts). 예전 수레 한도(인구 × 0.025대)와 비슷하게 맞춤
const PORTER_MAX_SHARE := 0.1
## 군대의 군량이 이 일수보다 적게 남으면 고향(또는 가장 가까운 내 도시)에서 수송대를 보냄
const SUPPLY_REORDER_DAYS := 7
## 수송대 한 번에 보내는 양 (군대 소비 일수)
const SUPPLY_CONVOY_DAYS := 30
## 수송대 주문을 앞당기는 날의 최대치: 군량이 (SUPPLY_REORDER_DAYS + 가장 가까운 내 도시에서 수레로 닿는 날)보다 적으면 주문
const SUPPLY_LEAD_MAX_DAYS := 60
## 수송대를 나눠 보내는 성 수의 한도 / 첫 성보다 이 일수 넘게 늦게 닿는 성은 뺌 / 남은 양이 이 비율보다 적으면 그만 (2026-12-24)
const CONVOY_MAX_CITIES := 6
const CONVOY_JOIN_DAYS := 10.0
const CONVOY_ENOUGH_SHARE := 0.1
## 치중대는 목적지에 닿은 뒤에도 이 일수만큼 남도록 싣고 감 (먼 길이면 TRAIN_DAYS 보다 많이, Supply.train_days_for)
const SUPPLY_ARRIVE_SPARE_DAYS := 10
## 출정 군량을 직접 정할 때 가장 많은 일수 (이보다 길면 수송인이 먹는 몫이 너무 커짐, Provisions)
const PROVISION_MAX_DAYS := 90
## 추가 수레대 (SupplyRequest, 2027-01-02): 군량이 이보다 적고 제때 닿을 수레대가 없으면 알림 / 한 대가 싣는 양 중 닿아야 하는 최소 몫
const SUPPLY_LOW_DAYS := 7
const SUPPLY_MIN_NET := 0.1
## 보낼 성 목록: 가까운 성 수 / 그보다 멀어도 식량에 여유가 있으면 더 보여 줄 수
const SUPPLY_PICK_NEAR := 8
const SUPPLY_PICK_RICH := 8
## 출정 창 목표 목록에 넣는 가까운 적 성 수 (더 먼 곳은 지도에서 고름, 2027-01-02)
const TARGET_LIST_COUNT := 12
## 물자 수송 (Transport, 2027-01-02): 말을 몰고 가는 사람 하나가 돌보는 말 수 (어림) / 수송 창에 늘어놓는 성 수 (나머지는 지도에서 고름)
const HORSES_PER_HERDER := 10
const TRANSPORT_LIST_COUNT := 16
## 지도에서 목표를 고르기 시작할 때 가장 크게 확대하는 정도
const TARGET_PICK_ZOOM := 6.0


# ─────────────────────────────────────────────
# 보급 2부: 영채·시야·물길·현지 조달 (Phase 4-⑤)
# 길 위 거리 단위는 전국 지도 좌표 (보병 하루 행군 = MAP_UNITS_PER_MARCH_DAY)
# ─────────────────────────────────────────────

## 영채 창고 한 곳에 쌓을 수 있는 군량 (일분). 1만 석
const DEPOT_CAPACITY := 100000.0
## 영채를 세울 때 남기는 수비대: 군대 백인단의 이 비율 (최소 1개)
const DEPOT_GUARD_SHARE := 0.2
## 영채에서 이 거리 안의 내 군대는 매일 군량을 DEPOT_TOPUP_DAYS 일분까지 채움 (약 2일 거리)
const DEPOT_DRAW_DISTANCE := 36.0
const DEPOT_TOPUP_DAYS := 15
## 영채 군량이 (근처 군대 하루 소비 × 이 일수)보다 적으면 뒤쪽 도시가 수송대를 보냄
const DEPOT_REORDER_DAYS := 20
## 둔전: 영채를 세우고 이 일수가 지나면 수비병이 농사지어 하루 이만큼씩 군량을 만듦 (자기 먹을 것보다 조금 많음)
const DUNTIAN_START_DAYS := 90
const DUNTIAN_FOOD_PER_GUARD := 1.8
## 시야 (지도 좌표 거리): 내 도시·군대·영채 둘레만 보임. 산 속에 있는 것은 이 배율만큼 가까이 가야 보임
## 도시 자체(큰 성)는 언제나 보임. 도시 시야는 성루에서 보이는 만큼(약 8km)뿐이고, 그 밖은 척후·백성 보고로 앎 (Phase 4-⑥)
const VISION_CITY := 6.0
const VISION_ARMY := 30.0
const VISION_DEPOT := 25.0
## (예전 산 다각형 배율. 이제 지형 칸 TERRAIN_HIDE 를 씀)
## 배: 한 척에 2,000일분(200석), 사공 5명. 물길(data/waterways.json)로만 이어진 수송은 배로 감 (수레보다 두 배 빠름)
const BOAT_CAPACITY := 2000.0
const BOAT_CREW := 5
const BOAT_SPEED_FACTOR := 1.0
## 뱃길 속도 (2026-12-24 사용자: "강을 통한 운항로도 활성화되어야 해"): 하루에 가는 거리 [거슬러 오를 때, 내려갈 때] (당나라 리).
## 근거 당육전 권3: 짐 실은 배는 황하를 거슬러 30리·강 40리·나머지 물 45리, 내려갈 때 150·100·70리, 수레는 30리
## → 수레(CART_SPEED_FACTOR)가 하루 30리인 것에 맞춰 바꿈 (Waterways). 물길마다 나눠 적지 않은 강은 "" 줄
const BOAT_LI := {"황하": [30.0, 150.0], "장강": [40.0, 100.0], "": [45.0, 70.0]}
const CART_LI := 30.0
## 큰 강은 여러 척이 함께 가고, 나머지 중간 강·운하는 좁고 얕아 수송대 하나에 MID_RIVER_FLEET 척까지만 감
## (사용자 결정 2026-12-25: 척당 짐은 같고 큰 강은 한 번에 여러 척이 움직임. 10척은 어림: 약 2,000석, 수레 80대 몫)
const BIG_RIVERS := ["장강", "한수", "황하", "회수", "상수", "원수", "감수"]
const MID_RIVER_FLEET := 10
## 병사도 배로 출정 (사용자 결정 2026-12-25, RiverMarch). 한 척(짐 200석, 약 6톤)에 무장한 병사와 제 군량까지 약 50명 (어림),
## 말 한 필은 사람 몇 명 자리인지, 치중대 수레(소·수송인·짐 포함)는 한 척에 몇 대인지
const TROOPS_PER_BOAT := 50
const HORSE_SEATS := 4
const CARTS_PER_BOAT := 5
## 배에 오르는 날, 내려서 대열을 갖추는 날, 중간 강에서 다음 배 무리(MID_RIVER_FLEET 척)가 뒤따르는 간격
const EMBARK_DAYS := 1.0
const LAND_DAYS := 1.0
const FLEET_GAP_DAYS := 0.5
## 막는 나루를 싸워 차지하며 갈 때(Army.push_on) 길을 고르면서 나루 하나를 뚫는 데 드는 것으로 치는 날 (비슷하면 덜 뚫는 길을 고르게 함)
const FORCE_PORT_DAYS := 3.0
## 막는 나루를 차지하고 계속 가는 군대가 나루마다 남기는 수비대 (백인단 하나 안팎)
const PUSH_ON_GARRISON := 100
## 막는 나루를 차지했을 때의 보급로가 지금보다 이 배 넘게 많은 병사를 먹이면 "나루부터 차지"가 낫다고 봄 (사용자 요청 2026-12-26)
const OPEN_ROUTE_GAIN := 1.5
## AI 보급로 작전 (AiOperation): 먼저 차지할 나루의 값어치에 진짜 목표 인구의 이 몫을 더하고, 나설 기준을 이 배로 낮춤
const AI_OP_WORTH_SHARE := 0.5
const AI_OP_BAR_MULT := 0.9
## 강을 따라 남의 나루 몇 곳 너머까지 목표로 볼지, 한 달에 견줄 목표 수
const AI_OP_MAX_PORTS := 4
const AI_OP_GOALS := 5
## 나루에서 배와 수레 사이에 짐을 옮겨 싣는 데 드는 날 (SupplyRoute)
const TRANSSHIP_DAYS := 1.0
## 짐을 배로 옮겨 실으려고 들르는 나루에는 배가 적어도 이만큼 있어야 함
const TRANSSHIP_MIN_BOATS := 2
## 식량 이송은 배가 수레보다 이 배수까지 늦어도 배로 보냄 (짐꾼이 적게 들고 덜 먹음. 급한 군대 보급은 빠른 쪽부터 둘 다 씀)
const BOAT_PREFER := 1.5
## 강가 도시(지도에 강이 있는 도시)가 가진 배 수 = 인구 × 이 값
const BOATS_PER_PERSON := 0.002
## 현지 조달: 적 도시 앞에 머무는 군대는 병사 1명당 하루 이만큼을 그 도시 들판에서 거둠 (도시 식량에서 빠짐)
## 단 하루에 그 도시 식량의 FORAGE_MAX_SHARE 까지만. 성 치안은 건드리지 않음 (사용자 결정 2026-12-21: 성 둘레 약탈은
## 성안 치안이 아니라 둘레 소성의 일 — 소성(현성)이 생기면 그쪽에 반영)
const FORAGE_PER_SOLDIER := 0.3
const FORAGE_MAX_SHARE := 0.002


# ─────────────────────────────────────────────
# 정보와 척후 (Phase 4-⑥)
# 거리는 전국 지도 좌표 (1칸 = 1.4km, 보병 하루 행군 = 18)
# ─────────────────────────────────────────────

## 정보망: 누구 땅인지·대략 인구는 누구나 알지만, 병력·군량 같은 자세한 숫자는 정보망 안의 도시만 앎.
## 도시 하나의 정보망 거리 = 기본 + 교화도 × 점수당 거리. 교화도는 0~100 (2026-12-22: 상업을 없애 문화로만)
## (예: 교화도 50 → 60 + 50 × 2.2 = 170 ≈ 길 두 번 거리, 교화도 20 → 이웃 도시 정도)
const INTEL_RANGE_BASE := 60.0
const INTEL_RANGE_PER_POINT := 2.2

## 척후: 내 도시의 병사 SCOUT_SIZE 명이 지도 위 한 자리로 가서 머물며 둘레를 봄 (샛길로 곧장 감)
const SCOUT_SIZE := 5
## 하루 이동 거리 (보병 행군의 1.5배) / 들고 가는 군량 일수 (돌아올 몫까지 남으면 돌아옴)
const SCOUT_SPEED := 27.0
const SCOUT_FOOD_DAYS := 60
## 척후 둘레 시야
const VISION_SCOUT := 40.0
## 적 군대·적 도시가 이 거리 안에 있으면 하루 SCOUT_CATCH_CHANCE 확률로 잡힘 (숲·산 속이면 지형 TERRAIN_HIDE 배)
const SCOUT_CATCH_RANGE := 10.0
const SCOUT_CATCH_CHANCE := 0.12

## 백성의 보고: 성 밖 들판(도시에서 이 거리 안)에 적군이 들어오면 농민이 보고 달려와 알림
## 숲·산 속이면 지형 TERRAIN_HIDE 배 가까이 와야 눈에 띔
const FARMER_WATCH_RANGE := 30.0
## 달려오는 속도 (하루 거리). 보고는 거리 ÷ 속도 만큼 (최소 1일) 늦게 닿음
const FARMER_RUN_SPEED := 30.0
## 같은 군대를 같은 도시가 다시 보고하기까지 걸리는 일수
const FARMER_REPORT_COOLDOWN := 5
## 보고받은 자리를 지도에 표시해 두는 일수
const REPORT_MARK_DAYS := 4

## AI 의 정보 (Phase 4-⑥): AI 도 정보망·시야 안의 성만 병력을 정확히 알고, 모르는 성은 기억해 둔 옛 숫자,
## 한 번도 본 적 없으면 인구 × AI_GUESS_SOLDIER_SHARE 로 어림잡음
const AI_GUESS_SOLDIER_SHARE := 0.05
## AI 가 한 번에 내보내는 척후 수 / 척후를 적 성에서 이만큼 떨어진 자리(잡히는 거리 밖, 시야 안)에 둠
const AI_SCOUT_MAX := 2
const AI_SCOUT_STANDOFF := 25.0

# ─────────────────────────────────────────────
# 외교 (Phase 4-⑥ 2부): 동맹·신의, 포로 교환, 물자 교환
# 동맹은 호감이 아니라 이해관계로 맺고, 가장 큰 쓸모는 그 국경의 병력을 빼 다른 전선에 쓰는 것
# ─────────────────────────────────────────────

## 신의 (0~100): 처음 값, 이보다 낮으면 어느 세력도 동맹을 맺지 않음
const TRUST_START := 60.0
const ALLY_MIN_TRUST := 25.0
## 신의 회복: 매달 이만큼씩 TRUST_START 까지 / 동맹 기한을 끝까지 지키면 더함
const TRUST_RECOVERY_PER_MONTH := 0.5
const TRUST_KEPT_BONUS := 5.0
## 동맹 중 상대를 치면(배신) 깎이는 신의 (상대는 다시는 동맹을 맺지 않음) / 미리 알리고 파기하면 깎이는 신의
const TRUST_BETRAYAL_LOSS := 40.0
const TRUST_BREAK_LOSS := 10.0
## 동맹 기한 (일). 끝나면 다시 맺어야 함
const ALLY_DAYS := 720
## 동맹 예물(군주 식량, 수송대로 보냄): 기본값 × (1 + 신의가 TRUST_START 보다 낮은 만큼 / ALLY_PRICE_TRUST_STEP). 상대가 동맹이 몹시 필요하면 절반
## (2026-12-22: 금을 없앰. 옛 값 금 2000 × 25)
const ALLY_BASE_PRICE := 50000.0
const ALLY_PRICE_TRUST_STEP := 20.0
## 상대가 동맹을 원하는 까닭: 다른 세력의 위협이 자기 병력의 이 비율을 넘음 / 내가 이 배 이상 강함(두려움)
## 상대가 나보다 ALLY_GREED_RATIO 배 이상 강하고 호전성이 ALLY_GREED_AGGRESSION 이상이면 동맹 대신 치려 함
const ALLY_THREAT_SHARE := 0.5
const ALLY_FEAR_RATIO := 1.5
const ALLY_GREED_RATIO := 2.0
const ALLY_GREED_AGGRESSION := 0.6

## 포로 한 명의 값어치(군주 식량, 옛 값 금 20 × 25). 계급이 높을수록 몇 배 (평민·십인장·백부장·천인장·장군·문관)
const PRISONER_VALUE := 500.0
const PRISONER_RANK_MULT := [1.0, 2.0, 5.0, 15.0, 50.0, 10.0]
## 몸값을 받고 풀어 줄 때 상대가 내는 비율 (값어치 × 이 비율)
const RANSOM_SHARE := 0.8
## 포로 처분 (2026-12-15, PrisonerFate): 그냥 풀어 주면 신의 +, 처형하면 신의 - (그 세력은 원한)
const PRISONER_RELEASE_TRUST := 5.0
const PRISONER_EXECUTE_TRUST := 15.0
## 편입한 포로 병사의 처음 사기 (낮아서 비축이 모자라면 먼저 탈영하고 전투에서 쉽게 무너짐)
const PRISONER_ENLIST_MORALE := 30.0
## AI 는 포로를 이 날수 넘게 데리고 있으면 편입함
const PRISONER_AI_ENLIST_DAYS := 180

## 다른 세력에게 식량을 보낼 수 있는지 볼 때: 세력 전체 식량이 보낼 양 × 이 값 이상이어야 함 (수송인 먹을 몫 여유)
const SEND_FOOD_RESERVE_MULT := 1.5
## 몸값을 주고받을 때 상대가 붙이는 이윤 (동맹이면 없음, 신의가 낮으면 더, AiDiplomacy.margin)
const DEAL_MARGIN := 0.25


# ─────────────────────────────────────────────
# 말과 기병 (사용자 결정 2026-12-12: 말은 매우 비싸고 기병에 씀. 수레는 소가 끔) - 임시값
# ─────────────────────────────────────────────

## 말 한 필 값: 군주 식량 (시장에서 살 때, 2026-12-22: 옛 값 금 30 × 25)
const HORSE_FOOD_COST := 750.0
## 말 한 필이 하루 먹는 양 (사람의 2배, 도시에 있든 출정 중이든)
const HORSE_FOOD_PER_DAY := 2.0
## 처음 말 수 = 병사 수 × 이 비율. 말 산지(cities.json 의 horse_land)는 HORSE_LAND_START_SHARE
const HORSE_START_SHARE := 0.03
const HORSE_LAND_START_SHARE := 0.3
## 군주의 말은 새끼를 치지 않음 (2026-12-22 사용자 결정: 목축은 백성이 목축지에서. 말은 사서 씀)
## 말의 자연 감소 (사용자 결정 2026-12-20: 말도 나이가 있음): 매달 가진 말의 이 비율이 늙어 죽거나 부릴 수 없게 됨.
## 군마로 부리는 기간을 약 12년(4~16살)으로 보고 한 해 약 7%. 전장에서 죽는 말은 따로(HORSE_LOSS_ON_DEATH)
const HORSE_AGING_PER_MONTH := 0.006
## AI 말 사기 (2026-12-22): 기병에 쓸 말 = 병사 × AI_HORSE_PER_SOLDIER ÷ 그 성 말 값 배율(비싼 남쪽은 적게),
## 비축이 AI_HORSE_BUY_RESERVE_DAYS 일분 넘을 때만 삼
const AI_HORSE_PER_SOLDIER := 0.3
const AI_HORSE_BUY_RESERVE_DAYS := 90.0
## 기병: 전장에서 움직이는 속도 배율, 교전을 시작한 뒤 CAVALRY_CHARGE_TICKS 틱 동안 돌격 배율
const CAVALRY_SPEED_MULT := 2.0
const CAVALRY_CHARGE_MULT := 1.6
const CAVALRY_CHARGE_TICKS := 6
## 돌격하려면 교전 전에 이만큼(틱) 달려와야 함 (2026-12-18 십 단위 전투: 바로 옆 십에 잇달아 돌격하지 못하게)
const CAVALRY_CHARGE_RUNUP := 4
## 기병이 전사하면 말도 이 확률로 죽음 (나머지는 살아서 부대에 남음)
const HORSE_LOSS_ON_DEATH := 0.6
## 수레 없이 기병만으로 된 군대의 행군 속도 배율
const CAVALRY_MARCH_FACTOR := CAVALRY_KM_PER_DAY / FOOT_KM_PER_DAY
## 말 시장: 한 도시에서 한 달에 살 수 있는 말 수
const HORSE_BUY_PER_MONTH := 50
## 말 값 (2026-12-22 사용자 결정: 말 산지에서 멀수록 비쌈, Horses.init_prices):
## 닿는 정도 = 산지의 목축 적합도(cities.json horse_breed) ÷ (1 + 거리km ÷ HORSE_PRICE_DISTANCE_KM), 가장 잘 닿는 산지 기준.
## 배율 = HORSE_PRICE_BREED_REF ÷ 닿는 정도 (1 ~ HORSE_PRICE_MAX_MULT). 장안·북평 1배, 중원 약 2.3배, 강남 약 3배
const HORSE_PRICE_DISTANCE_KM := 400.0
const HORSE_PRICE_BREED_REF := 0.02
const HORSE_PRICE_MAX_MULT := 4.0
## 전국 지도 1칸의 길이 (km)
const WORLD_TILE_KM := 1.4
## AI 군주: 출정 병력 중 이 비율까지 기병으로 (가진 말 한도 안에서)
const AI_CAVALRY_SHARE := 0.3
## 식량이 바닥난 채 달이 바뀌면 굶어 죽거나 팔려 나가는 말의 비율
const HORSE_STARVE_LOSS := 0.1


# ─────────────────────────────────────────────
# 내정 건물 자연 발생 (사용자 결정 2026-12-12: 농경지·집·시장·나루터는 짓지 않고 인구에 맞춰 저절로 생김) - 임시값
# ─────────────────────────────────────────────

## 한 달에 한 종류당 생기는 칸 = 모자란 칸 × 이 비율 (최소 1칸). 천천히 따라감
const NATURAL_GROWTH_SHARE := 0.25
## 성마다 농업 한계(농경지 최대 칸) = 처음 농경지 × cities.json 의 agri(기본 1.0) × 이 배율
## 1.2 이면 시작 인구가 땅 한계의 약 70% (190년은 황건적 난 뒤라 땅이 남음). 평시 1%씩 늘면 수십 년 뒤 기근
const FARM_LIMIT_FACTOR := 1.2
## 실제 인구(140년 호구)가 있는 성의 농업 한계 (사용자 결정 2026-12-21: 땅의 생산력 이상으로 인구가 늘면 안 됨).
## 후한 전성기 140년 인구를 그 땅이 먹여 살리는 한계에 가깝다고 보고, 한계 인구 = 140년 인구 × scale × 이 배율.
## 처음 농경지 칸을 (한계 인구 ÷ 시작 인구)배 함. 난리 피해가 큰 중원은 다시 늘 여지가 크고, 피해가 없던 성도는 한계 가까이에서 시작
## (이때는 agri 를 곱하지 않음: 땅의 넓이·비옥함은 이미 140년 인구에 들어 있음)
const LAND_CAP_HISTORY_FACTOR := 1.1
const LAND_CAP_MIN_START := 1.05
## 나루터 최대 칸 (강가 도시)
const DOCK_LIMIT_BASE := 4
## 이방(주거): 정착 인구 × 이 배율만큼 받아 줄 칸을 유지 (성안이 차면 성 밖에)
const NATURAL_HOUSING_HEADROOM := 1.1
## 군창: 인구가 이 일수만큼 먹을 식량을 쌓을 칸을 유지 (최소 GRANARY_TILES)
const GRANARY_STORAGE_DAYS := 120.0
## 인구 한계 계산의 땅 소출이 지금 백성 평균 농업력을 따라가는 속도 (인구 조사마다 이 비율만큼)
const FARM_YIELD_FOLLOW := 0.1


# ─────────────────────────────────────────────
# 성벽 내구도와 군역 (사용자 결정 2026-12-12) - 임시값
# ─────────────────────────────────────────────
# 평시 백성의 노역(군역)은 성벽 관리에 씀. 관리가 모자라면 성벽이 서서히 낡음.
# 방어건물을 짓는 동안은 노역이 모두 공사판에 가므로 성벽이 낡음. 성문은 최우선 관리라 거의 안 낡음.
# 노역 대신 일꾼을 사서 군주 식량으로 관리할 수도 있음 (내정 창의 "식량으로 관리", 2026-12-22: 금 없앰).

## 성벽·성문 1칸을 하루 관리하는 데 드는 노역 작업량 (WORK_PER_LABOR_POINT 를 곱한 작업력 단위)
const WALL_UPKEEP_WORK_PER_TILE := 0.6
## 노역이 모자란 작업량 1을 일꾼 품삯으로 메울 때 드는 군주 식량
const WALL_UPKEEP_FOOD_PER_WORK := 3.0
## 관리가 전혀 안 될 때 하루에 줄어드는 성벽 내구도(%). 성문은 GATE_DECAY_SHARE 배만 줄어듦
const WALL_DECAY_PER_DAY := 0.15
const GATE_DECAY_SHARE := 0.1
## 관리가 다 될 때 하루에 회복되는 내구도(%)
const WALL_REPAIR_PER_DAY := 0.3
## 공성전: 성문 내구도 = GATE_HP × 성문 내구도%. 성벽 위 사격 = WALL_SHOT_FACTOR × (WALL_SHOT_MIN_SHARE + 나머지 × 성벽 내구도%)
const WALL_SHOT_MIN_SHARE := 0.5
const GATE_HP_MIN_SHARE := 0.1
## AI 군주: 비축 식량이 이 일수분을 넘으면 성벽을 식량 품삯으로도 관리함
const AI_WALL_FOOD_RESERVE_DAYS := 120.0


# ─────────────────────────────────────────────
# 식량 자동 이송과 징조 알림 (사용자 결정 2026-12-12) - 임시값
# ─────────────────────────────────────────────

## (얼마나 떨어지면 받고 얼마나 남기고 보내는지는 비축 정책 StockPolicy, 파일 끝의 STOCK_*)
## 수송인이 오가며 먹고 남는 몫이 수레 한 대 짐의 이 몫보다 적으면 너무 멀어 보내지 않음 (ReliefConvoys, 2026-12-22;
## 예전의 "길에서 10% 줄어듦" RELIEF_LOSS 대신 수송인이 실제로 먹음)
const RELIEF_MIN_NET_SHARE := 0.3
## 이보다 적은 양은 보내지 않음: 수레 한 대 짐 (2027-01-01 1000 → 250: 작은 현은 몇 달분이 천 남짓이라, 모자라도 아무도 안 보내던 문제)
const RELIEF_MIN_AMOUNT := 250.0
## 성을 빼앗은 날 새 주인이 곡식을 보내 채우는 양: 온 성 사람이 이 일수만큼 먹을 만큼 (FoodRelief.after_capture)
const CAPTURE_RELIEF_DAYS := 90.0
## 알림: 식량이 줄고 있고 남은 식량이 이 일수 아래면 "식량이 줄고 있음"
const FOOD_ALERT_DAYS := 90.0
## 알림: 인구가 인구 한계의 이만큼 이상이면 "땅이 빠듯함"
const LAND_ALERT_SHARE := 0.95
## 같은 알림은 이 일수에 한 번만
const ALERT_COOLDOWN_DAYS := 90


# ─────────────────────────────────────────────
# 성마다 인구 정책 (사용자 결정 2026-12-12) - 임시값
# ─────────────────────────────────────────────

## AI: 땅 압박이 이 값 이상이면(또는 백성이 굶으면) 유민을 막음
const AI_POLICY_REFUSE_PRESSURE := 0.95
## AI 세율: 치안이 이 값 미만이면(또는 백성이 굶으면) 내림 / 비축 식량이 이 일수 미만이면 올림
## / 평소엔 균형세율 쪽으로 / 이 세율보다 높이지는 않음
const AI_TAX_CUT_SECURITY := 30.0
const AI_TAX_RAISE_FOOD_DAYS := 120.0
const AI_TAX_MAX := 0.35


# ─────────────────────────────────────────────
# 세금과 성 비축, 백성 살림 (사용자 결정 2026-12-13) - 임시값 (규칙: Taxation)
# ─────────────────────────────────────────────
# 세금은 백성이 거둔 식량에서 걷어 성 비축으로 (2026-12-22: 금 없앰). 병사·문관의 식량·봉록은 비축에서. 백성은 세후 몫으로 먹고 삶.
# 한대에는 전조(땅세)가 소출의 1/30 로 낮았지만 산부·구부(인두세)와 경부(요역 대납)가 따로 있어
# 실제 부담은 소출의 1~2할쯤으로 봄 → 보통 세율 20%

## 세율: 시작 세율은 성마다 "백성이 딱 먹고살 만큼"(Taxation.init_rates). TAX_DEFAULT 는 그 전에 쓰는 기본값
## / 가장 낮게 / 가장 높게 / AI 가 한 번에 바꾸는 폭 (내정 창은 1%씩)
const TAX_DEFAULT := 0.2
const TAX_MIN := 0.05
const TAX_MAX := 0.6
const TAX_STEP := 0.05
## 백성 살림(세후 식량 ÷ 먹을 양)을 하루 평균에 넣을 때 이 값까지만 셈 (남는 건 남는 것)
const CIVIL_RATIO_CAP := 1.5
## 세후 식량이 이만큼(50%) 모자라면 백성 굶주림 최대(1.0)
const CIVIL_SHORTFALL_FULL := 0.5
## 백성 굶주림 1.0 일 때 일손(농사) 감소 비율
const CIVIL_HUNGER_WORK_LOSS := 0.3
## 백성은 굶주림이 이 값을 넘을 때만 약한 사람이 죽기 시작함 (덜 먹는 정도로는 죽지 않음)
const CIVIL_DEATH_START := 0.6
## 병사의 어려움: 비축 식량이 이 일수 아래로 줄면 불안 (가중치 MIL_LOW_WEIGHT, 다시 늘고 있으면 절반)
const MIL_LOW_DAYS := 90.0
const MIL_LOW_WEIGHT := 0.6
## 병사의 어려움 1.0 일 때 한 달 사기 하락과 병사 가구의 한 달 탈영률
const MIL_MORALE_LOSS := 15.0
const DESERTION_MAX_MONTHLY_RATE := 0.1
## 세율이 보통보다 낮은 만큼 유민 매력도 + (0.1 낮으면 +10), 떠날 압력 배율 = 1 − 이 값 × (보통 − 세율)
const TAX_ATTRACT_SLOPE := 100.0
const TAX_FLIGHT_SLOPE := 3.0
const TAX_FLIGHT_MIN := 0.4
const TAX_FLIGHT_MAX := 2.0


# ─────────────────────────────────────────────
# 인재: 과거·승진·특채 (사용자 결정 2026-12-12)
# ─────────────────────────────────────────────
## 잠재력이 능력치 성장 속도도 정함: 경험치 배율 = TALENT_GROWTH_MIN + 잠재력 × TALENT_GROWTH_PER_POTENTIAL
## (잠재력 50 → 1배, 95 → 약 1.7배, 20 → 약 0.5배)
const TALENT_GROWTH_MIN := 0.2
const TALENT_GROWTH_PER_POTENTIAL := 0.016
## 과거는 해마다 이 달 1일 (3월, 봄 시험)
const EXAM_MONTH := 3
## 응시 나이: 문과 20~50세 백성, 무과 16~40세 백성·평병사 (남성)
const EXAM_CIVIL_MIN_AGE := 20
const EXAM_CIVIL_MAX_AGE := 50
const EXAM_MILITARY_MIN_AGE := 16
const EXAM_MILITARY_MAX_AGE := 40
## 시험 점수 = 두 능력치 합 + 무작위(±EXAM_NOISE). 이 점수 아래는 자리가 비어도 떨어뜨림
const EXAM_NOISE := 8.0
const EXAM_PASS_SCORE := 55.0
## 문과 정원 = 문관 빈자리 + 성인 EXAM_EXTRA_PER_ADULTS 명마다 1명(최소 1). 넘치는 만큼은 가장 못한 문관이 물러남(세대교체)
const EXAM_EXTRA_PER_ADULTS := 10000
## 내 성은 정원의 이 배수를 후보로 올리고 플레이어가 최종 급제자를 고름 (사용자 결정 2026-12-13). 이 일수 안에 안 고르면 점수순
const EXAM_SHORTLIST_FACTOR := 2
const EXAM_DECIDE_DAYS := 30
## 합격자는 교화도(학당)만큼 시험 능력치를 조금 더 받음: + 교화도/100 × EXAM_EDU_BONUS (잠재력 넘지 않음)
const EXAM_EDU_BONUS := 4.0
## 직업 배분(문관이 넘칠 때 누가 물러날지) 때 더하는 점수: 과거 출신은 조금, 특채는 크게
## (특채된 사람은 지금 능력치가 낮아도 군주가 직접 발탁했으므로 물러나지 않음)
const EXAM_KEEP_WEIGHT := 10.0
const RECOMMENDED_KEEP_WEIGHT := 500.0
## 무관 승진: 공적이 이만큼 쌓이면 한 계급 위로 (천인장은 병사 SOLDIERS_PER_CHILIARCH 명마다 한 자리)
const PROMOTE_MERITS_CHILIARCH := 3
const PROMOTE_MERITS_GENERAL := 6
## 특채(천거): 성마다 한 달 확률 = 기본 × (교화도 / RECOMMEND_EDU_REF) × 세력 강함(세력 인구 ÷ 세력 평균, 0.5~2배)
const RECOMMEND_BASE_CHANCE := 0.01
const RECOMMEND_EDU_REF := 50.0
const RECOMMEND_STRENGTH_MIN := 0.5
const RECOMMEND_STRENGTH_MAX := 2.0
## 천거되는 사람: 잠재력이 이 값 이상인 숨은 인재 (16~60세, 백성·평병사). 잠재력이 높을수록 잘 뽑힘
const RECOMMEND_MIN_POTENTIAL := 85
const RECOMMEND_MIN_AGE := 16
const RECOMMEND_MAX_AGE := 60


# ─────────────────────────────────────────────
# 충성과 역사 상성 (사용자 결정 2026-12-22: 빼앗은 성의 문관이 곧바로 새 주인을 돕지 않음, 역사 상성 반영. Loyalty)
# ─────────────────────────────────────────────
## 처음 충성 (모든 사람). 역사 인물이 주군을 섬기고 있으면 MASTER_LOYALTY
const START_LOYALTY := 80
const MASTER_LOYALTY := 100
## 과거·특채로 지금 군주에게 뽑힌 사람의 충성
const APPOINTED_LOYALTY := 70
## 성을 빼앗긴 뒤 남아서 새 주인을 섬기는 사람의 처음 충성 (좋게 본 군주면 LIKED_LORD_LOYALTY)
const CAPTURED_LOYALTY := 20
const LIKED_LORD_LOYALTY := 60
## 한 달에 오르는 충성 (좋게 본 군주 × LOYALTY_LIKE_MULT, 꺼린 군주 × LOYALTY_DISLIKE_MULT). 20 → 50 약 2년 반
const LOYALTY_GAIN_PER_MONTH := 1.0
const LOYALTY_LIKE_MULT := 2.0
const LOYALTY_DISLIKE_MULT := 0.25
## 성 비축이 바닥나 녹봉·군량이 밀리면(military_hardship) 한 달에 이만큼 × 고생 정도 떨어짐
const LOYALTY_HARDSHIP_LOSS := 3.0
## 세력 지력(AiStrategy)에 넣는 문관의 충성 하한: 마음을 연 사람만 계책을 냄
const LOYALTY_COUNCIL_MIN := 50
## 성이 함락될 때 문관·장교의 선택: ① 옛 주인에게 감 = 옛 세력에 성이 남아 있으면 충성/100 × CAPTURE_FOLLOW_BASE
## (주군이면 CAPTURE_FOLLOW_MASTER, 꺼리던 옛 주인이면 0) ② 남지 않으면 등용 거절(은거) 확률 = CAPTURE_REFUSE_BASE
## (새 군주를 꺼리면 CAPTURE_REFUSE_DISLIKE, 좋게 보면 CAPTURE_REFUSE_LIKE, 주군이 따로 살아 있으면 CAPTURE_REFUSE_MASTER) ③ 나머지는 남아서 섬김
const CAPTURE_FOLLOW_BASE := 0.5
const CAPTURE_FOLLOW_MASTER := 0.9
const CAPTURE_REFUSE_BASE := 0.3
const CAPTURE_REFUSE_DISLIKE := 0.85
const CAPTURE_REFUSE_LIKE := 0.05
const CAPTURE_REFUSE_MASTER := 0.95
## 은거한 사람이 한 달에 다시 나와 지금 성 주인을 섬길 확률 (꺼리는 군주·주군이 따로 살아 있으면 안 나옴). 1년 약 11%
const RECLUSE_RETURN_PER_MONTH := 0.01
## 용인술과 아첨 (사용자 결정 2026-12-22, Patronage): 기용 점수 = 용인 × 능력 + (1 - 용인) × (아첨 × PATRON_FLATTERY_SCALE ± PATRON_NOISE)
const PATRON_DEFAULT_JUDGMENT := 1.0     # 군주가 없을 때(공백지·시험장)의 용인: 아첨할 군주가 없으니 능력대로
const PATRON_FLATTERY_SCALE := 2.0       # 아첨 1이 능력 몇 점으로 보이는지 (아첨 30 → 60점)
const PATRON_NOISE := 30.0               # 눈에 드는 데 섞이는 운 (±)
const PATRON_KEEP_SCORE := 20.0          # 빼앗은 성의 남은 관리를 계속 쓰는 기용 점수 하한 (능력은 두 능력치 평균)
const PATRON_PROMOTE_FLATTERY_REF := 40.0  # 용인술 낮은 군주가 공적 찬 사람을 올려 줄 때: 아첨 이만큼이면 반드시
const PATRON_RULER_SHARE := 0.3         # 성 안 인사(요직·과거 석차·천거)와 천인장·장군 승진에서 군주 용인술의 몫. 나머지는 태수 (사용자 결정 2027-01-01: 둘을 합침)
const PATRON_MERITS_WORTH := 10.0        # 천인장·장군을 고를 때 공적 1이 실력(통솔·무력·전투 경험 평균) 몇 점인지 (OfficerRanks.favored)
const PATRON_FLATTERER_RECOMMEND := 0.6  # 특채가 아첨꾼에게 갈 확률 = (1 - 용인) × 이 값
const PATRON_FLATTERER_MIN := 30.0       # 특채로 뽑힐 만한 아첨꾼의 아첨 하한
## 태수 (사용자 결정 2026-12-23: 성마다 태수만 직접 임명하고 나머지 문관은 저절로 일함, 태수의 용인술이 중요. Governors)
const GOVERNOR_VACANT_JUDGMENT := 0.5     # 태수가 없는 성의 용인 = 멀리 있는 군주의 용인 × 이 값 (군주가 그 성에 있으면 직접 다스려 그대로)
const GOVERNOR_REVIEW_MARGIN := 15.0      # AI(와 태수 맡기기): 해마다 1월, 기용 점수가 지금 태수보다 이만큼 높은 사람이 그 성에 있으면 바꿈
const GOVERNOR_FAR_PENALTY := 0.5         # AI 가 다른 성에서 태수를 데려올 때 행군 하루마다 깎는 점수
const GOVERNOR_LIST_COUNT := 40           # 태수 창에 보이는 후보 수 (행정·용인 합이 높은 순)
## 문관의 일 = 호구 조사와 세금 (Registry). 장부에 오른 백성에게서만 세금을 걷고 병사를 뽑음
const REGISTRY_PEOPLE_PER_POST := 400     # 백성 이만큼마다 문관 자리(직무) 하나. 문관이 모자라면 빈자리는 일이 안 됨
const REGISTRY_KEY_POST_SHARE := 0.2      # 자리 중 요직의 비율 (태수가 고른 순서대로 요직부터 앉음)
const REGISTRY_KEY_WORK_SHARE := 0.5      # 문관이 하는 일 중 요직이 맡는 몫 → 태수가 요직에 누굴 앉히느냐가 중요
const REGISTRY_GOVERNOR_SHARE := 0.25     # 성 전체 일 중 태수(또는 직접 다스리는 군주) 본인의 행정이 맡는 몫
const REGISTRY_FULL_WORK := 50.0          # 평균 행정이 이만큼이면 장부율 100%
const REGISTRY_MIN := 0.3                 # 문관이 하나도 없어도 남는 장부율 (성 안과 큰 마을)
const REGISTRY_UP_PER_MONTH := 0.015      # 장부율이 한 달에 오르는 폭 (호구 조사는 오래 걸림)
const REGISTRY_DOWN_PER_MONTH := 0.03     # 내리는 폭 (도망·누락은 금방 늘어남)
const REGISTRY_HIDDEN_HOME_SHARE := 0.5   # 장부에서 빠진 백성이 안 낸 세금 중 백성 집에 남는 몫 (나머지는 숨겨 준 호족의 몫)
const REGISTRY_GRAFT_PER_FLATTERY := 0.5  # 빼돌리는 세금 비율 = 맡은 일의 몫으로 평균한 아첨 ÷ 100 × 이 값
## 후계 (2026-12-22): 아들·형제가 없을 때 장수·문관 중 고르는 점수 = 계급 × 이 값 + 충성 + 통솔 + 모사
const HEIR_RANK_WEIGHT := 40.0
## 주군이 다른 세력의 군주로 살아 있는데 남을 섬기고 있으면 한 달에 이 확률로 주군에게 떠남 (관우처럼, 1년 안에 약 70%)
const MASTER_CALL_PER_MONTH := 0.1


# ─────────────────────────────────────────────
# 문화(교화) 발달 (사용자 결정 2026-12-12, 2026-12-22 고침: 문화는 인구와 백성 곡식(= 치안)으로 오르고 문화 건물은 저절로 생김)
# ─────────────────────────────────────────────
## 학당 한계 = 인구 PEOPLE_PER_SCHOOL_LIMIT 명마다 1칸 (최소 1, 최대 SCHOOL_LIMIT_MAX = 교화도 100)
const PEOPLE_PER_SCHOOL_LIMIT := 4000
const SCHOOL_LIMIT_MAX := 5
## 새 학당이 생길 한 달 확률 = 기본 × (치안(백성 곡식 일수) / CULTURE_SECURITY_REF) × 인구 배율(인구 / CULTURE_POP_REF, 0.5~2배)
## 백성이 굶으면 생기지 않음. 세금을 낮추면 백성 곡식이 쌓여 학당이 잘 생김 (세율 → 백성 곡식 → 문화 → 인재)
const CULTURE_SCHOOL_CHANCE := 0.03
const CULTURE_SECURITY_REF := 50.0
const CULTURE_POP_REF := 20000.0
## 백성 굶주림이 이 값 이상이거나 치안이 CULTURE_CLOSE_SECURITY 아래면 한 달에 이 확률로 학당 하나가 문을 닫음
const CULTURE_CLOSE_HUNGER := 0.3
const CULTURE_CLOSE_SECURITY := 30.0
const CULTURE_SCHOOL_CLOSE_CHANCE := 0.05


# ─────────────────────────────────────────────
# 전국 지형 칸 (사용자 결정 2026-12-13: 큰 지도 전체에 1.4km 지형 칸, WorldTerrain)
# ─────────────────────────────────────────────
## 지형 순서: 바다, 평지, 구릉, 산, 숲, 늪, 강·호수 (WorldTerrain.Kind)
## 길 위 행군 속도 배율 (길이 닦여 있어 들판보다 덜 느림. 강·호수 = 나루로 건넘)
const TERRAIN_ROAD_SPEED := [1.0, 1.0, 0.85, 0.6, 0.85, 0.7, 0.8]
## 들판(길 밖) 이동 속도 배율 (척후)
const TERRAIN_FIELD_SPEED := [0.3, 1.0, 0.85, 0.6, 0.75, 0.6, 0.5]
## 벌판의 들길(도로가 없는 평지를 가로질러 감)에서의 행군 속도 (도로 = 1, 사용자 결정 2027-01-02. 값은 어림).
## 바꾸면 저장소 밖 build_tracks.py 로 들길을 다시 골라야 함 (도로보다 빠른 곳에만 들길이 있음)
const TRACK_SPEED := 0.8
## 숨기 좋은 정도: 시야·농민 눈·척후 잡힐 거리에 곱함 (작을수록 더 가까이 와야 보임)
const TERRAIN_HIDE := [1.0, 1.0, 0.8, 0.6, 0.5, 0.7, 1.0]
## 길의 지형을 이 거리(지도 칸)마다 하나씩 살펴 평균 냄
const TERRAIN_ROAD_SAMPLE := 1.0
## 화면: 지도 1칸이 이 픽셀 이상이면 지형 칸 색을 겹쳐 그림 (TERRAIN_TILE_FULL_PX 에서 가장 진함), 칸 선은 TERRAIN_GRID_PX 이상
const TERRAIN_TILE_MIN_PX := 3.0
const TERRAIN_TILE_FULL_PX := 8.0
const TERRAIN_GRID_PX := 14.0

# ─────────────────────────────────────────────
# 들판 전투 자리의 상세 격자 (사용자 결정 2026-12-13: 전투 자리만 87m 상세 격자, FieldMap)
# ─────────────────────────────────────────────
## 지형 순서는 위와 같음: 바다, 평지, 구릉, 산, 숲, 늪, 강·호수
## 전장 칸의 이동 속도 배율 (길 밖). 길 칸은 TERRAIN_ROAD_SPEED 를 씀
const FIELD_TILE_SPEED := [0.2, 1.0, 0.8, 0.5, 0.7, 0.5, 0.35]
## 그 칸에 선 부대가 받는 피해 배율 (구릉·산·숲은 덜 맞고, 늪·물속은 더 맞음)
const FIELD_TILE_DEFENSE := [1.2, 1.0, 0.9, 0.8, 0.9, 1.1, 1.2]
## 그 칸에 선 부대가 주는 피해 배율 (발이 빠지는 늪·물속에서는 제대로 못 침)
const FIELD_TILE_ATTACK := [0.7, 1.0, 1.0, 0.9, 0.9, 0.8, 0.7]
## 낮은 곳에서 높은 곳의 적을 칠 때 피해 배율 (높은 곳이 유리). FIELD_UPHILL_FULL m 넘게 높으면 이만큼, 그 아래는 비례
const FIELD_UPHILL_MULT := 0.8
const FIELD_UPHILL_FULL := 10.0
## 기병이 빨리 달리고 돌격할 수 있는 칸 (평지와 길뿐. 숲·늪·구릉에서는 보병처럼 움직임. 돌격은 구릉·산도 내리막이면 됨)
const FIELD_CAVALRY_KINDS := [1]
## 큰 지형 칸 경계를 이만큼(지도 칸) 구불구불하게 흐트림, 흐트림 무늬의 촘촘함 (전장 칸 기준)
const FIELD_WARP := 0.45
const FIELD_WARP_FREQ := 0.05
## 작은 숲·언덕·빈터를 흩뿌리는 무늬의 촘촘함과 문턱
const FIELD_DETAIL_FREQ := 0.11
const FIELD_DETAIL_HIGH := 0.5
const FIELD_DETAIL_LOW := -0.55
## 큰 지도의 강·호수 칸 안에서 실제 물줄기로 남길 폭(무늬 값)과 물줄기 무늬의 촘촘함
const FIELD_STREAM_WIDTH := 0.12
const FIELD_STREAM_FREQ := 0.04
## 길 폭 (전장 칸)
const FIELD_ROAD_HALF_WIDTH := 0.7

## 전장의 땅 높이와 절벽 (사용자 요청 2026-12-28: 산·언덕 근처는 큰 경사, 험지는 절벽. FieldRelief)
## 지형별 바탕 높이(m)와 험한 정도(0~1, 지형 순서는 위와 같음). 이웃으로 번지게 하는 횟수가 많을수록 비탈이 길어짐
const FIELD_KIND_HEIGHT := [-12.0, 0.0, 45.0, 130.0, 8.0, -5.0, -12.0]
const FIELD_KIND_ROUGH := [0.0, 0.05, 0.45, 1.0, 0.18, 0.0, 0.0]
const FIELD_RELIEF_BLUR := 5
## 험한 곳에 얹는 산줄기 높이(m)와 촘촘함, 잔 굴곡의 촘촘함
const FIELD_RIDGE_HEIGHT := 330.0
const FIELD_RIDGE_FREQ := 0.03
const FIELD_BUMP_FREQ := 0.16
## 층층이 끊기: 한 층 높이(m), 험한 정도가 [0] 부터 끊기 시작해 [1] 에서 다 끊김
const FIELD_TERRACE_STEP := 120.0
const FIELD_TERRACE_ROUGH := [0.30, 0.55]
## 한 칸(87m)에 오르내리는 높이(m) 한도: 뒤쪽 비탈, 걸을 수 있는 앞쪽 비탈, 절벽. 이보다 더 떨어지는 칸이 절벽
const FIELD_BACK_SLOPE_MAX := 22.0
const FIELD_SLOPE_MAX := 34.0
const FIELD_CLIFF_MAX := 150.0
const FIELD_CLIFF_DROP := 40.0
## 길이 지나는 골짜기: 폭(칸), 바닥 높이 비율, 길 높이를 고르는 횟수, 길 둘레·진 치는 양 끝에 절벽을 두지 않는 폭(칸)
const FIELD_VALLEY_WIDTH := 6.0
const FIELD_VALLEY_FLOOR := 0.45
const FIELD_ROAD_BLUR := 12
const FIELD_ROAD_CLEAR := 1.8
const FIELD_CAMP_WIDTH := 12
## 높은 데서 쏘기 (사용자 결정 2026-12-28): 이만큼(m) 높을 때마다 사거리 +1칸, 늘고 줄어드는 한도(칸)
const FIELD_SHOT_METERS_PER_TILE := 40.0
const FIELD_SHOT_BONUS_MAX := 2.5
const FIELD_SHOT_LOSS_MAX := 1.0
## 내리막 기병 돌격 (사용자 결정 2026-12-28): 달려온 거리(칸) 동안 내려온 높이만큼 돌격 덤이 커짐
## (FIELD_CHARGE_DROP_FULL m 내려오면 덤 +100%, 올라가면 줄어듦, 배율 한도). 구릉·산비탈에서는 이만큼(m) 넘게 내려올 때만 돌격
const FIELD_CHARGE_RUN := 3.0
const FIELD_CHARGE_DROP_FULL := 40.0
const FIELD_CHARGE_MIN := 0.3
const FIELD_CHARGE_MAX := 2.5
const FIELD_CHARGE_HILL_DROP := 10.0
## 가장 가파른 오르막에서 느려지는 정도, 절벽에 막혔는지 살피는 간격(칸)
const FIELD_CLIMB_SLOW := 0.35
const FIELD_LINE_STEP := 0.4

# ─────────────────────────────────────────────
# 병종: 창병·궁병·기병 (사용자 결정 2026-12-13: 병종을 나눔)
# ─────────────────────────────────────────────
## 궁병: 이 거리(전장 칸, 1칸 ≈ 87m) 안의 적에게 화살을 쏨. 이 틱마다 한 번 일제 사격, 한 전투에 쏠 수 있는 일제 사격 횟수
const ARCHER_RANGE := 4.0
const ARCHER_VOLLEY_TICKS := 1
const ARCHER_VOLLEYS := 40
## 화살 한 발이 맞을 확률 (가까울수록 잘 맞음: 사거리 끝에서는 ARCHER_FAR_HIT 배), 맞으면 피해 (실력 비율과 지형·사수 배율을 곱함)
const ARCHER_HIT_CHANCE := 0.07
const ARCHER_FAR_HIT := 0.4
const ARCHER_DAMAGE := 80.0
## 아군과 맞붙어 싸우는 적에게 쏠 때 맞을 확률 배율 (2026-12-18 십 단위: 뒷줄 궁병 십이 난전에 쏨)
const ARCHER_INTO_MELEE := 1.0
## 궁병이 맞붙어 싸울 때 실력 배율 (치는 쪽·맞는 쪽 모두)
const ARCHER_MELEE_MULT := 0.7
## 궁병 출정에 더 드는 식량 (화살값, 1명당)
const ARCHER_FOOD_EXTRA := 5.0
## 창병이 기병을 칠 때 피해 배율 (창벽). 기병 돌격은 창병의 정면에는 먹히지 않음 (옆·뒤·궁병·기병에게만)
const SPEAR_VS_CAVALRY := 1.3
## AI 군대의 궁병 비율 (백인단 단위로 반올림)
const AI_ARCHER_SHARE := 0.3

# ─────────────────────────────────────────────
# 장수 능력 (사용자 결정 2026-12-13: 통솔 = 부대 사기·부대 지능, 무력 = 개인 전투력, 용사는 자기 백인단 사기만)
# ─────────────────────────────────────────────
## 통솔 100 일 때 잃는 사기가 줄어드는 비율 (통솔 50 이면 절반만큼)
const LEAD_MORALE_CUT := 0.5
## 천인장·장군 (사용자 결정 2027-01-01, BattleCommand): 천인대 = 백인단 최대 10개, 군 = 최대 50개(5천 명)
const COMMAND_REGIMENT_COMPANIES := 10
const COMMAND_CORPS_COMPANIES := 50
## 부대에 미치는 지휘력의 몫 (사용자 결정 2027-01-01): 십인장(무력과 통솔의 평균)·백부장·천인장·장군(통솔)
## 개인 전투력·사기 유지·대열 유지(통솔과 경험)·판단력에 모두 이 몫으로 섞어 씀
const COMMAND_SHARES := [0.05, 0.5, 0.3, 0.15]
## 자격 있는 사람이 없어 빈 자리는 이만한 통솔로 셈
const COMMAND_VACANT := 0.0
## 백인단이 이보다 많으면 장군 / 천인장이 있어야 함 (이하면 없어도 지휘력이 깎이지 않음)
const COMMAND_CORPS_NEEDS := 10
const COMMAND_REGIMENT_NEEDS := 5
## 지휘력이 병사 개인의 전투력에 곱하는 배율: 지휘력 0일 때 ~ 100일 때
const LEAD_POWER := [0.75, 1.25]
## 전투 경험이 XP_FULL 이 되어야 제 무력이 다 나옴. 경험 0이면 무력의 XP_RAW 만큼만 (사용자 결정 2027-01-01)
const XP_FULL := 50.0
const XP_RAW := 0.55
## 전투 경험 쌓기. 훈련은 조금씩, 한계도 낮음 (한 달, 병영 효율을 곱함). 실전이 훨씬 중요:
## 전투에 나가 살아남으면 SURVIVE, 한 번 칠 때마다 HIT (한 전투에 BATTLE_XP_MAX 까지)
const MONTHLY_BATTLE_XP := 0.5
const TRAIN_BATTLE_XP_CAP := 20.0
const SURVIVE_BATTLE_XP := 5.0
const HIT_BATTLE_XP := 1.0
const BATTLE_XP_MAX := 20.0
## 시작할 때 병사의 경험: 성인이 된 지 FULL_YEARS 넘은 병사의 평균이 MEAN 인 지수 분포 (갓 들어온 병사는 × ROOKIE), 최대 MAX
const START_XP_MEAN := 18.0
const START_XP_FULL_YEARS := 10.0
const START_XP_ROOKIE := 0.3
const START_XP_MAX := 80.0
## 시작할 때 십인장·백부장·천인장·장군이 적어도 갖춘 경험 (황건의 난을 겪은 고참)과 사람마다 다른 정도(±)
const START_OFFICER_XP := [30.0, 40.0, 50.0, 60.0]
const START_OFFICER_XP_SPREAD := 0.25
## 백부장 자리 중 매달 십인장을 올려 채우는 몫 (나머지는 무과·특채)
const CENTURION_FROM_RANKS := 0.7
## 천인장·장군 자리가 비면 한 세력이 한 달에 올리는 사람 수 (계급마다)
const SENIOR_PROMOTE_PER_MONTH := 1
## 십인장이 병사 10명당 1명의 이 배수를 넘으면 넘는 만큼 평병사로 돌아감
const SQUAD_LEADER_SURPLUS := 1.3
## 천인장 / 장군이 쓰러지거나 무너져 달아나면 거느린 백인단이 모두 잃는 사기 (제 백인단은 MORALE_LOSS_COMMANDER 도)
const MORALE_LOSS_CHILIARCH := 3.0
const MORALE_LOSS_GENERAL := 5.0
## 지휘관 창(OfficerWindow)에서 한 자리에 보여 주는 후보 수
const OFFICER_LIST_COUNT := 40
## 용사: 무력이 이 이상인 병사. 자기 십(10명)의 사기만 받침 (아래 십 구역 HERO_SQUAD_*)
const HERO_MIGHT := 80.0
## 부대 지능: 통솔 100 일 때 이만큼(칸) 더 멀어도 노릴 만한 상대 (다른 아군과 싸우는 적의 옆구리 / 궁병 / 무너져 가는 적)
## 기병은 창병 정면을 이만큼 꺼림
const TACTIC_FLANK_BONUS := 4.0
const TACTIC_ARCHER_BONUS := 3.0
const TACTIC_WEAK_BONUS := 2.0
const TACTIC_SPEAR_FRONT_PENALTY := 6.0

# ─────────────────────────────────────────────
# 공성전의 궁병 (2026-12-15 사용자: "쭉쭉 진행")
# ─────────────────────────────────────────────
## 공성전 사거리 (성벽 위·성 밖 모두. 성벽 위 사격 WALL_SHOOT_RANGE 와 같게)
const SIEGE_ARCHER_RANGE := 6.0
## 성문이 뚫리기 전 성벽 뒤 수비병이 성 밖 화살에 맞는 배율 (성가퀴에 숨음)
const SIEGE_WALL_COVER := 0.2
## 수비 병사 중 궁병 비율 (도시 병사는 성을 지키려 활을 익힘, 백인단 단위로 반올림)
const GARRISON_ARCHER_SHARE := 0.3
## 성벽 위 사격에서 궁병 부대가 쏘면 이만큼 더 셈
const WALL_ARCHER_MULT := 2.0

# ─────────────────────────────────────────────
# 진형 (2026-12-15: 전령으로 진형을 바꿈. 들판 전투만)
# ─────────────────────────────────────────────
## 진형 순서: 횡진(기본), 방진(사방을 막는 네모), 봉시진(뾰족한 쐐기)
## 이동 속도 배율, 치는 힘 배율
const FORMATION_SPEED := [1.0, 0.5, 1.15]
const FORMATION_ATTACK := [1.0, 0.8, 1.15]
## 방진: 옆·뒤를 맞아도 이 배율을 넘지 않고 대열이 무너지지 않음, 기병 돌격도 안 먹힘
const SQUARE_SIDE_MULT := 1.2
## 봉시진: 옆·뒤를 맞으면 이만큼 더 아픔 (앞으로 쏠린 대열), 정면도 좁아서 이만큼 더 맞음
const WEDGE_FLANK_EXTRA := 1.3
const WEDGE_TAKEN := 1.1

# ─────────────────────────────────────────────
# 십(什): 10명 단위 사기 (2026-12-15 사용자: "쭉쭉 진행". 무력 높은 용사는 가장 작은 단위 사기에만 영향)
# ─────────────────────────────────────────────
## 십 하나의 인원 (백인단 부대원 순서대로 10명씩. 앞쪽 십이 전열)
const SQUAD_SIZE := 10
## 같은 십의 동료가 한 명 쓰러질 때마다 그 십만 더 잃는 사기
const SQUAD_LOSS_PER_DEATH := 6.0
## 살아 있는 용사가 있는 십은 위 사기 손실이 이만큼 줄어듦, 용사가 쓰러지면 그 십만 이만큼 더 잃음
const HERO_SQUAD_CUT := 0.5
const HERO_SQUAD_DEATH := 20.0
## 백인단 사기 - 십의 손실이 ROUT_MORALE 이하가 되면 그 십은 대열을 버리고 달아남 (살아서 고향으로)
## 십 하나가 무너질 때 형제 십(같은 백인단)이 잃는 사기
const SQUAD_FLEE_MORALE := 3.0
## 전장의 십 (2026-12-18 사용자 결정 "모든 전투를 10인단으로"): 백인단의 십을 한 줄에 몇 개씩, 십 사이 간격(칸)
const SQUAD_ROW := 5
const SQUAD_GAP := 0.45
## 십 하나가 옆·뒤를 맞으면 형제 십도 그 사기 손실의 이 배만큼 흔들림
const SQUAD_FLANK_SPREAD := 0.3
## 공성전: 한 칸(87.5m)에 서는 십 수 (자리 배치·성벽 위 자리)
const SQUADS_PER_TILE := 4
## 가까운 적을 칸 묶음(BattleGrid)으로 찾는 최대 반경(칸). 더 멀면 백인단 단위로 찾음
const GRID_SEARCH := 6.0
## 통솔 100 지휘관의 십이 가장 가까운 적보다 이만큼(칸) 더 먼 적까지 골라 볼 수 있음 (BattleTactics.pick_target)
const TACTIC_SCAN := 6.0
## 전진하는 십이 노릴 적을 다시 고르는 간격(틱). 그사이 노리던 적이 사라지면 바로 다시 고름
const RETARGET_TICKS := 3


# ─────────────────────────────────────────────
# 날씨 (2026-12-15 사용자: "다 해줘" — 비 오는 날 활 약화. Weather)
# ─────────────────────────────────────────────
## 달마다 비(눈) 올 확률 (1~12월). 화북(낙양) 한 달 강수일 약 3·4·6·7·8·9·13·12·9·7·5·3일 ÷ 30
const WEATHER_RAIN_BY_MONTH := [0.10, 0.13, 0.20, 0.23, 0.27, 0.30, 0.43, 0.40, 0.30, 0.23, 0.17, 0.10]
## 이 위도 아래(대략 회수 남쪽)는 비가 더 잦고 겨울에도 눈 대신 비
const WEATHER_SOUTH_LAT := 33.0
const WEATHER_SOUTH_MULT := 1.4
## 어제 비가 왔으면 오늘도 올 확률 (날씨가 며칠 이어짐)
const WEATHER_PERSIST := 0.5
## 비 중 큰비의 비율
const WEATHER_HEAVY_SHARE := 0.25
## 지도 좌표 → 위도 (real-terrain 투영: y = (41.5 - 위도) × 79.51)
const MAP_LAT_TOP := 41.5
const MAP_UNITS_PER_LAT := 79.51
## 날씨별 배율 [맑음, 비, 큰비, 눈]: 궁병 명중 / 전장 이동 / 기병 돌격 효과 / 하루 행군
const WEATHER_ARCHER_MULT := [1.0, 0.6, 0.35, 0.8]
const WEATHER_SPEED_MULT := [1.0, 0.9, 0.75, 0.85]
const WEATHER_CHARGE_MULT := [1.0, 0.8, 0.5, 0.7]
const WEATHER_MARCH_MULT := [1.0, 0.8, 0.5, 0.7]


# ─────────────────────────────────────────────
# 현 (2026-12-23, 1단계 하북·중원. CountyLoader·Commandery·Muster)
# ─────────────────────────────────────────────

## World.create_new 에 넘기면 현을 나누지 않은 옛 18개 성 지도 (전쟁·외교 규칙 점검 도구용)
const NO_COUNTIES := -1
## 현의 교화도 = 물려받을 성의 교화도 × 이 비율 (학당은 대개 군치소에 있음)
const COUNTY_EDUCATION_SHARE := 0.5
## 군웅이 차지하지 않은 현은 아직 망하지 않은 한나라 관리가 지킴 (사용자 결정 2027-01-02: "일정수의 수비병력은 있는거지").
## 한나라 수비병 (성인 중 비율): 군치소 / 딸린 현. 모자라면 군주의 성처럼 결산일에 백성에서 채우고, 백성도 민병으로 거듦 (Militia)
const HAN_SEAT_SOLDIERS := 0.06
const HAN_COUNTY_SOLDIERS := 0.03
## 매달 병사를 현마다 나눌 때, 제 몫과 이 비율(과 최소 인원) 넘게 차이 나는 현만 옮김
const SPREAD_TOLERANCE := 0.1
const SPREAD_MIN_MOVE := 5

## 요충지 나루 (KeyPorts, 사용자 요청 2026-12-26: 빼앗기면 보급로가 끊기는 나루에는 병력을 늘려 둠). 숫자는 모두 어림
const KEY_PORT_REACH := 4  # 적이 이 나루 수 안에 있으면 위험하다고 보고, 빼앗기면 이만큼 안쪽까지 뱃길이 열린다고 봄 (AI_OP_MAX_PORTS 와 같은 눈)
const KEY_PORT_OPEN_SHARE := 0.5  # 적에게 뱃길이 열리는 사람은 우리 뱃길이 끊기는 사람의 반만큼 침
const KEY_PORT_MIN_PEOPLE := 5000.0  # 걸린 사람이 이보다 적으면 요충지로 보지 않음
const KEY_PORT_GARRISON_SHARE := 0.02  # 걸린 사람 50명에 수비병 1명
const KEY_PORT_GARRISON_MAX := 500
const KEY_PORT_REALM_SHARE := 0.25  # 세력 병사 가운데 요충지에 붙박아 두는 한도
const KEY_PORT_GROUP_SHARE := 0.5  # 그 군(묶음) 병사 가운데 한도
const AI_SOLDIER_KEY_PORT_BONUS := 0.03  # 요충지가 있는 군은 병사 비율을 이만큼 더 둠
## 현을 점령한 군대가 남기는 수비대 (그 현 성인 중 비율, 최소 백인단 하나). 나머지는 고향으로 돌아감
const COUNTY_GARRISON_SHARE := 0.3
## 큰 현이라도 이보다 많이 남기지는 않음 (2026-12-24: 외진 큰 현 하나에 원정군이 통째로 눌러앉던 문제)
const COUNTY_GARRISON_MAX := 400
## AI 출정 판단: 치려는 현과 같은 군에 있는 적 병사 중 이만큼은 모여서 구하러 온다고 봄
const AI_SIBLING_HELP_SHARE := 0.5
## AI "큰 먹잇감" 인구 기준 (AI_PRIZE_POPULATION)을 현에 쓸 때의 값 (군치소쯤 되는 현)
const AI_PRIZE_POPULATION_COUNTY := 3000
## 현성 대·중·소 등급 (CastleClass, 2026-12-27). 배열은 [소, 중, 대] 순서. 등급이 없는 옛 성은 대와 같은 값으로 싸움
## 등급 기준: 140년 인구가 CASTLE_LARGE_PEOPLE 이상이거나 인구 CASTLE_LARGE_COMMANDERY 이상인 군의 치소 = 대
const CASTLE_LARGE_PEOPLE := 100000
const CASTLE_LARGE_COMMANDERY := 500000
const CASTLE_MEDIUM_PEOPLE := 50000
## 성벽 반지름(칸): 한 변 7·11·17칸 = 약 610m·960m·1,490m
const CASTLE_RADIUS := [3, 5, 8]
const CASTLE_GATES := [2, 4, 4]
## 해자 매립 작업량(MOAT_FILL_WORK)·성문 내구도(GATE_HP) 배율, 사다리를 오르는 틱
const CASTLE_MOAT_SHARE := [0.4, 0.7, 1.0]
const CASTLE_GATE_SHARE := [0.5, 0.75, 1.0]
const CASTLE_LADDER_TICKS := [4, 5, LADDER_CLIMB_TICKS]
## 현 지도 틀(MapTemplates)을 같은 크기·같은 강 방향마다 몇 가지 모양으로 만들지
const COUNTY_MAP_VARIANTS := 3
## AI 가 현을 치러 갈 때 최소 병력 (군을 나누지 않은 성은 AI_MIN_ARMY)
const AI_MIN_ARMY_COUNTY := 100
## 현의 특채 확률 = 보통 확률 × 인구 ÷ 이 값 (최대 1배). 옛 18개 성의 평균 인구쯤
const RECOMMEND_COUNTY_POP_REF := 15000.0


# ─────────────────────────────────────────────
# 들판 대열과 기병 우회 (사용자 요청 2026-12-28: 통솔·훈련에 따라 진 유지, 망치와 모루. BattleLine·BattleCavalry)
# ─────────────────────────────────────────────

## 진 유지력(0~1): 십인장~장군의 통솔과 전투 경험(COMMAND_SHARES 로 섞음)을 [0점, 만점] 사이로 재서 LINE_LEAD_SHARE : 나머지로 더함
const LINE_LEAD_RANGE := [20.0, 85.0]
const LINE_XP_RANGE := [10.0, 70.0]
const LINE_LEAD_SHARE := 0.6
## 사기가 이보다 낮으면 그만큼 진 유지력도 떨어짐. 진 유지력이 LINE_BROKEN 보다 낮으면 저마다 돌격
const LINE_FULL_MORALE := 70.0
const LINE_BROKEN := 0.12
## 맡을 적을 다시 고르는 간격(틱). 옆으로 벗어난 적을 꺼리는 정도, 아군 하나가 이미 붙은 적을 꺼리는 거리(칸), 맡은 적을 지키는 정도(칸), 기병을 쫓지 않는 정도(칸)
const LINE_REPLAN_TICKS := 8
const LINE_LANE_WEIGHT := 1.0
const LINE_CROWD := 4.0
const LINE_STICK := 2.0
const LINE_AVOID_CAVALRY := 6.0
## 한 틱에 대열을 돌리는 각도(라디안): 보통 / 맞붙은 뒤
const LINE_TURN := 0.12
const LINE_TURN_ENGAGED := 0.02
## 줄 맞추기: 평균보다 이만큼(칸) 앞서면 거의 멈춤. 적이 LINE_RUSH_RANGE 칸 안이면 맞추지 않고 달려듦. 궁병은 창병보다 이만큼 뒤
const LINE_WAIT_TILES := 1.5
const LINE_RUSH_RANGE := 3.0
const LINE_ARCHER_BEHIND := 1.8
## 십들이 대열 중심에서 이만큼 뒤처지면 기다림, 맞붙은 뒤 밀고 나가는 속도 배율, 제자리로 돌아가는 십의 속도 배율
const LINE_LAG := 1.2
const LINE_PUSH_SPEED := 0.3
const LINE_CATCH_UP := 1.25
## 십이 제자리를 떠나 적에게 달려드는 거리(칸): 진 유지력 0 / 1. 진 유지력이 낮을 때 제자리에서 벗어나는 정도(칸)
const LINE_LEASH := [7.0, 1.4]
const LINE_RAGGED := 1.6
## 제자리(LINE_COVER_TILES 칸 안)를 지키는 십이 정면에서 덜 맞는 정도 (진 유지력 1일 때)
const LINE_COVER := 0.25
const LINE_COVER_TILES := 0.8
## 에워싸기: 아군이 정면을 붙든 적 백인단의 가운데에서 옆으로 이만큼(칸) 떨어진 곳으로 돌아 들어감
const LINE_WRAP_TILES := 3.0
## 방진: 적이 이 거리(칸) 안이면 멈춰 섬. 제자리를 지키는 십이 사방에서 덜 맞는 정도 (진 유지력 1일 때)
const SQUARE_STAND_RANGE := 8.0
const SQUARE_COVER := 0.6
## 기병: 진 유지력이 이보다 높아야 돌아서 뒤를 침. 적 기병이 이 거리(칸) 안이면 달려듦
const CAVALRY_SWING_KEEP := 0.3
const CAVALRY_MEET_RANGE := 8.0
## 기다리는 동안 보병 대열보다 이만큼(칸) 뒤에 있다가, 보병과 적의 거리가 이만큼(칸)이 되면 돌기 시작
const CAVALRY_WAIT_BEHIND := 2.5
const CAVALRY_GO_RANGE := 12.0
## 적 대열 끝에서 이만큼 바깥으로, 이만큼 뒤로 돌고, 모퉁이에 이만큼 가까우면 들이침 (칸)
const CAVALRY_SWING_WIDE := 5.0
const CAVALRY_SWING_DEEP := 3.0
const CAVALRY_SWING_NEAR := 1.5
## 들이칠 상대를 고를 때 궁병·맞붙은 창병을 이만큼(칸) 가깝게 침
const CAVALRY_WANT_ARCHER := 5.0
const CAVALRY_WANT_PINNED := 4.0


# ─────────────────────────────────────────────
# 지나친 현성의 습격 (사용자 결정 2027-01-01, ConvoyRaids·ConvoyEscort). 숫자는 모두 어림
# ─────────────────────────────────────────────

## 성에서 이 거리(지도 칸, 18 = 약 25km, 병사가 하루에 걷는 거리) 안을 지나는 적 수송대를 덮침. 숲·산이면 줄어듦
const RAID_REACH := 18.0
## 수송대 편 성을 거쳐 가도 곧장 가는 것보다 이 배를 넘지 않으면 그 성이 길목을 막은 것 (18칸 떨어진 수송대면 사이 좌우 약 7칸, ConvoyRaids.screened)
const RAID_SCREEN_DETOUR := 1.25
## 닿는 거리 안에 있는 동안 하루에 덮칠 확률 / 강 위의 배는 이 배로 줄어듦
const RAID_CHANCE := 0.3
const RAID_BOAT_MULT := 0.3
## 성안 병사 중 습격에 나오는 비율 (평균. 그때그때 ± SPREAD 만큼 다름 → 호위가 넉넉하지 않으면 안심할 수 없음), 최소·최대 인원
const RAID_PARTY_SHARE := 0.5
const RAID_PARTY_SPREAD := 0.2
const RAID_PARTY_MIN := 15
const RAID_PARTY_MAX := 300
## 습격대가 호위의 이 배는 되어야 덤빔 / 한 번 나온 성이 쉬는 날
const RAID_DARE_RATIO := 1.0
const RAID_COOLDOWN_DAYS := 10
## 호위가 적의 이 비율보다 적으면 싸우지 않고 짐을 버리고 달아남
const ESCORT_STAND_RATIO := 0.5
## 호위로 딸려 보내는 병사: 그 성 병사의 이 비율까지, 이 인원보다 적으면 안 보냄
const ESCORT_MAX_SHARE := 0.4
const ESCORT_MIN := 10
## 습격당한 것을 기억하는 날. AI 는 잃은 식량 1마다 그 성의 값어치를 사람 이만큼(최대 MAX) 더 치고, 나설 기준을 이 배로 낮춤
const RAID_MEMORY_DAYS := 360
const AI_RAIDER_WORTH_PER_FOOD := 0.2
const AI_RAIDER_WORTH_MAX := 3000.0
const AI_RAIDER_BAR_MULT := 0.85


# ─────────────────────────────────────────────
# 국경 방어선 (사용자 결정 2027-01-01, BorderGuard·FoodRelief). 숫자는 모두 어림
# ─────────────────────────────────────────────

## 같은 군 안에서 적과 맞닿은 현 / 그 바로 뒷줄 현이 안쪽 현보다 (백성 어른 수에 비해) 병사를 더 두는 배수
const BORDER_FRONT_WEIGHT := 3.0
const BORDER_SECOND_WEIGHT := 1.5
## 맞닿은 현의 병사가 그 현 백성 어른의 이 비율을 넘게 되면, 넘는 병사는 사람 수대로 나눔
const BORDER_MAX_SHARE := 0.35
## 출정할 때도 국경에 남겨 두는 병사: 병사 목표만큼 찼을 때 그 현의 몫 중 이만큼 (맞닿은 현 / 뒷줄 현, 사용자 요청 2027-01-02)
const BORDER_HOLD_FRONT := 0.5
const BORDER_HOLD_SECOND := 0.25


# ─────────────────────────────────────────────
# 비축 정책 (사용자 결정 2027-01-01, StockPolicy·StockSteward). 숫자는 모두 어림
# ─────────────────────────────────────────────

## 처음 비축 일수: 국경 현성 / 안쪽 현성 / 중성 / 대성 (플레이어는 비축 창에서, AI 는 나라 식량을 보고 바꿈)
const STOCK_DAYS_START := {"border": 180.0, "small": 120.0, "medium": 120.0, "large": 150.0}
const STOCK_DAYS_MAX := 720.0
const STOCK_DAYS_STEP := 10.0
## 목표의 이 몫 아래로 떨어진 성이 받고, 목표의 이 배를 넘게 가진 성이 넘는 몫을 보냄 (그 사이면 그대로 둠)
const STOCK_REFILL := 0.7
const STOCK_KEEP := 1.1
## 대사농의 알림: 이 달 수 안에 목표를 못 채울 것 같으면 미리, 못 채우는 몫이 이만큼 더 나빠지면 다시
const STOCK_WARN_MONTHS := 3.0
const STOCK_WARN_DROP := 0.15
const STOCK_LOG_MONTHS := 13
## AI: 가진 식량의 이 몫이 비축 목표가 되게 함 (나머지는 출정·말·배). 처음 일수의 최소·최대 배
const AI_STOCK_SHARE := 0.7
const AI_STOCK_MIN_MULT := 0.5
const AI_STOCK_MAX_MULT := 2.5

# ─────────────────────────────────────────────
# 저장과 불러오기 (2027-01-02, SaveGame)
# ─────────────────────────────────────────────
## 직접 저장하는 자리 수 / 자동 저장이 돌아가며 쓰는 자리 수
const SAVE_SLOTS := 10
const SAVE_AUTO_SLOTS := 3
## 자동 저장 간격: 시간이 흐른 실제 시간(초). 저장할 때마다 화면이 1~2초 멈춤
const AUTOSAVE_SECONDS := 300.0
