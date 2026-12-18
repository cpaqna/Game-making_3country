# 작업 규칙 (Claude Code용)

삼국지 인구·성곽 시뮬레이션. 전체 설계는 `docs/DESIGN.md`가 기준이다.
개발자는 비개발자 1인이고, 대화와 주석은 모두 한국어로 한다.

## 기술 환경
- Godot 4.x (4.3 이상), GDScript만 사용. 대상 OS는 Windows.
- 렌더러는 GL Compatibility. 지금은 도형·글자 UI만 쓰고, 그림 리소스는 나중에 교체한다.

## 코드 규칙
- 모든 코드에 한국어 주석을 자세히 단다. 파일 맨 위에는 "이 파일이 하는 일"을 `##` 주석으로 쓴다.
- 기능별로 파일을 나누고 파일당 400줄을 넘기지 않는다.
- 로직과 화면을 분리한다.
  - `scripts/data/`: 순수 데이터 (인구 저장소, 도시, 세력, JSON 로더)
  - `scripts/sim/`: 데이터를 바꾸는 시뮬레이션 규칙 (생성, 생애주기, 경제 등)
  - `scripts/battle/`: 전투 엔진 (`Battle`, `BattleUnit`, `BattleCombat`, `BattleArchery`, `BattleTactics`, `BattleFormation`, `BattleSquads`, `BattlePursuit`, `ArmyBuilder`, 공성전 `SiegeBattle`·`SiegeMap`(AStarGrid2D 길찾기)). 화면과 무관하게 `step()` 한 틱씩 진행 (설계서 4-D 관찰자 효과 없음)
  - `scripts/view/`: 화면. World를 읽기만 하고 값을 바꾸지 않는다.
- 조정 가능한 숫자는 `scripts/core/game_config.gd` 또는 `data/*.json`에 모은다. 코드 중간에 숫자를 직접 쓰지 않는다.
- 변수와 함수 이름은 영어(snake_case), 화면 글자는 한국어.

## 인구 데이터 규칙 (중요)
- 모든 사람은 `PopulationStore`의 "열 단위 배열"에 한 줄씩 저장한다. 사람마다 Node나 Dictionary를 만들지 않는다.
- 줄 번호 = 사람 ID. 사람이 죽어도 줄을 지우지 않고 `alive = 0`으로 표시한다. ID는 재사용하지 않는다.
- 나이는 저장하지 않고 `birth_day`(생일)에서 계산한다. 1년 = 360일, 1일 = 1틱.
- 값을 바꿀 때는 `PopulationStore`의 set_/add_/marry/kill 함수를 쓴다.
  예외: 전체 인구를 훑는 월간 반복문은 속도를 위해 배열을 지역 변수로 꺼내 고친 뒤 마지막에 `store.xxx = 배열`로 돌려놓는다 (`EconomySystem._apply_month_end` 참고). 돌려놓기를 빠뜨리면 변경이 사라진다.
- 직업을 바꿀 때는 `RoleAllocator`를 거친다 (적응 기간 `role_since` 기록).
- 직업은 아동·백성(`Role.FARMER`)·문관·병사·유민·도적(`Role.BANDIT`, 2026-12-15)뿐 (사용자 결정 2026-12-12: 역부·상인 직종 없음. 상단은 `Merchants`가 상업력으로 움직이는 지도 위 행렬). 백성의 장사(`census.commerce_power`)와 노역(`census.labor_power`, `corvee`, 달마다 `CORVEE_SHARE_BY_MONTH`)은 `EconomySystem.take_census`가 나눠 셈. 장교 = 문관(`Role.OFFICIAL`, 계급 문관) + 무관(백부장 이상 병사).
- 사전(Dictionary) 안에 Packed 배열을 넣고 append하면 복사본에 추가되어 사라진다. 그런 곳에는 일반 Array를 쓴다.
- 무작위 계산은 반드시 `world.rng` 하나만 쓴다. 같은 seed면 같은 결과가 나와야 한다.

## 시뮬레이션 구조
- `GameLoop`(노드)가 매 프레임 `TimeManager`에게 진행할 일수를 묻고 `Simulation.step_day()`를 부른다.
- 새 규칙(생애주기, 경제, 유민 등)은 `SimSystem`을 상속한 파일로 만들고 `GameLoop._register_systems()`에 등록한다.
- 게임 도중 사람을 추가할 때는 `world.add_person()`을 쓴다 (생일 색인 `BirthdayIndex`에도 등록됨).
- 도시별 연간 집계는 `CityData.count("births")` 등으로 올리고, 새해에 `LifecycleSystem`이 작년 칸으로 옮긴다.
- 시스템 실행 순서: 날씨 → 생애주기 → 결혼·출산 → 경제 → 말 → 자연 발생 → 식량 이송·알림 → 유민 → 도적 → 인재 → 건설(방어건물) → 외교 → AI 군주 → 전쟁 → 상인 행렬. 유민은 경제 결산(`last_month_hunger`, `census`)을 보고 판단한다.
- 도시 지도는 `CityData.map`(`CityMap`: 지형 + 구조물 두 겹, 칸 번호 = y*width+x). 처음 지도는 `MapGenerator`가 인구를 보고 만든다. 성 크기(사용자 요청 2026-12-15: 인구에 맞추고 고증이 있으면 고증)는 `WallSize`: cities.json map 의 `wall_radius`(칸, 시험장) → `wall_m`(실제 성벽 동서·남북 m, 낙양·장안·업·제남·성도) → 인구 어림(`WALL_RADIUS_PER_SQRT_PEOPLE`). 지도 한 변은 최소 `MAP_SIZE`(96칸, 1칸 = `CITY_TILE_METERS` 87.5m), 성이 크면 성벽 밖 `CITY_MAP_MARGIN`칸을 두도록 커짐(장안 130). 지도 아래 범례는 `MapLegend`. 이 지도가 Phase 3 공성전 전장이 된다.
- 건설 (사용자 결정 2026-12-12: 플레이어·AI 모두 방어건물만 지음. `data/buildings.json` = 판축성벽·해자): `ConstructionSystem.order()`로 착공(비용 선납, `CityMap.site_*`와 `site_queue`), 매일 `census.labor_power`로 진행. 건물 목록·비용은 `data/buildings.json`(`BuildingCatalog`).
- 성벽 내구도와 군역 (사용자 결정 2026-12-12): `CityData.wall_condition`·`gate_condition`(0~100%). 매일 `ConstructionSystem`이 노역 작업력을 방어건물 공사에 먼저 쓰고, 공사가 없으면 `Walls.daily`로 성벽 관리(성벽·성문 칸 × `WALL_UPKEEP_WORK_PER_TILE`). 모자라거나 공사 중이면 낡고(성문은 `GATE_DECAY_SHARE` 배), `wall_upkeep_gold`를 켜면 모자란 만큼 금. 공성전에서 성문 내구도·성벽 위 사격에 곱함(`Walls.gate_hp_share`·`shot_share`). 성벽 칸 수는 `wall_tiles_cached`(매달 `Walls.recount`).
- 내정 건물 자연 발생: 농경지·이방·관시·나루터·병영·군창은 짓지 않고 매달 `NaturalGrowthSystem`(`NaturalGrowth.monthly`)이 인구·병사 수에 맞춰 가까운 빈 칸에 조금씩 놓는다. 성마다 농업 한계 `farm_limit`·상업 한계 `market_limit`·`dock_limit`(처음 지도 × cities.json 의 `agri`·`commerce`, `NaturalGrowth.init_limits`), 인구 한계 `pop_cap`(농업 한계로 먹여 살릴 인구). 공방은 없앴다.
- 문화(교화) (사용자 결정 2026-12-12: 문화는 인구·상업으로 오르고 문화 건물은 저절로 생김): `Culture`(scripts/sim/culture.gd)를 `NaturalGrowthSystem`이 매달 부름. 학당은 성마다 한 달 확률 `CULTURE_SCHOOL_CHANCE` × 상업 점수(`Intel.commerce`)/`CULTURE_COMMERCE_REF` × 인구 배율로 생김(한계 = 인구 `PEOPLE_PER_SCHOOL_LIMIT`명당 1칸, 최대 `SCHOOL_LIMIT_MAX`, 백성이 굶으면 안 생김). 굶주림 `CULTURE_CLOSE_HUNGER` 이상·치안 `CULTURE_CLOSE_SECURITY` 미만이면 드물게 문을 닫음. 교화도는 학당 목표를 따라감(`Facilities.drift_education`). 세율 → 상업 발달 → 학당 → 교화도 → 인재(천거·급제자 능력치·14세 능력치)·유민 매력·정보망.
- 세금과 성 비축 (사용자 결정 2026-12-13): `Taxation`(scripts/sim/taxation.gd). 매일 백성이 거둔 식량·번 금에서 성마다 세율 `CityData.tax_rate`만큼 걷어 성 비축(`food`·`gold`)에 넣고, 비축에서 병사·문관이 먹고 봉록(`SOLDIER_PAY_PER_DAY`·`OFFICIAL_PAY_PER_DAY`)을 받음(말 먹이도). 백성(아동·유민 포함)은 세후 식량으로 삶(모자라면 상단이 사 온 `market_grain`). 시작 세율 = 성마다 "백성이 딱 먹고살 세율" `subsistence_tax`(`Taxation.init_rates`, 해마다 1월에 다시 어림). 매달 `month_end`: 백성 살림 `civil_food_ratio` → 모자라면 `civil_hunger`(치안·일손 `work_factor` 하락, 떠남 증가, `CIVIL_DEATH_START` 넘는 심한 굶주림에서만 조금 죽음), 출산은 `FamilySystem`이 살림 비율을 곱함. 비축 식량이 바닥(`starving_days`)·봉록 밀림(`unpaid_days`)·바닥이 보임 → `military_hardship` → 병사 사기 하락·탈영(`MigrationSystem._flee`). 세율이 먹고살 세율보다 낮으면 상업 발달 `commerce_dev`(상업력에 곱함)·유민 매력도(`attract_bonus`)↑, 떠날 압력(`flight_factor`)↓. `CityData.hardship()` = `civil_hunger`.
- 인재 (사용자 결정 2026-12-12): `Talent`(scripts/sim/talent.gd), 매달 `TalentSystem`. 잠재력(`potential`)은 성장 한계이자 속도(경험치 × `TALENT_GROWTH_MIN + 잠재력 × TALENT_GROWTH_PER_POTENTIAL`, `EconomySystem`·`add_stat_experience`)이고 화면에 보이지 않는다(인재 탭은 지금 능력치·출신만). 출신은 `PopulationStore.origin`(`Origin`: 문과·무과·특채). 과거는 해마다 `EXAM_MONTH` 1일 모든 성: 문과(20~50세 백성, 모사+행정+무작위 ≥ `EXAM_PASS_SCORE`) → 문관, 정원 = 문관 빈자리 + 성인 `EXAM_EXTRA_PER_ADULTS`명당 1; 무과(16~40세 백성·평병사, 무력+통솔) → 백부장, 정원 = 백부장 빈자리. 합격자는 교화도 × `EXAM_EDU_BONUS`만큼 능력치를 더 받음. 내 성은 정원의 `EXAM_SHORTLIST_FACTOR`배수 후보를 `CityData.exam_pending`에 두고 플레이어가 과거 창(`ExamPanel`, 석차·이름·나이·출신지 `PopulationStore.home_city`·아버지만 보임)에서 고름(`Talent.confirm_exam`), `EXAM_DECIDE_DAYS` 지나면 석차순(`auto_confirm`). `RealmData.auto_exam`을 켜면 내 성도 바로 석차순(사용자 결정 2026-12-13). 문관 빈자리는 과거·특채로만 채움(`RoleAllocator` 규칙 `exam_only`). 직업 배분에서 특채 출신은 `RECOMMENDED_KEEP_WEIGHT`, 과거 출신은 `EXAM_KEEP_WEIGHT`만큼 우대. 승진: 공적(`merits`, 이긴 지휘관) `PROMOTE_MERITS_*` → 백부장 → 천인장(병사 1000명당 1자리) → 장군. 특채: 성마다 한 달 확률 `RECOMMEND_BASE_CHANCE` × 교화도/`RECOMMEND_EDU_REF` × 세력 강함(`Talent.realm_strength`), 잠재력 `RECOMMEND_MIN_POTENTIAL` 이상 숨은 인재(역사 인물 포함)를 문관·백부장으로. 결과는 `CityData.last_exam`, 연간 집계 passed·recommended·promoted, 플레이어 성은 알림.
- 출생·사망 (역사 기준): 사망표 `YEARLY_DEATH_CHANCE`는 생일마다 "방금 보낸 한 해"(만 나이 - 1)로 검사(0세 줄 = 영아 사망 33%, 1~4세 8%), 어른은 60세 안팎까지 삶(사용자 결정 2026-12-13: 장수가 오래 활약), 출산 `BASE_YEARLY_BIRTH_RATE`(평생 약 6명). 평시 인구 1년 약 1%.
- 식량 자동 이송·징조 알림: `FoodReliefSystem`(`FoodRelief`)이 매달 같은 세력 안에서 식량이 `RELIEF_LOW_DAYS` 아래인 성에 넉넉한 성이 보냄(길에서 `RELIEF_LOSS`, 포위된 성 제외). 플레이어 성의 식량 감소·땅 빠듯함·기근·이송을 `FoodRelief.alert`로 `war.reports`(kind "domestic", 지도 표시 없음)와 전황 기록에 올림 → `ReportToast` 팝업.
- 상인 행렬 (사용자 결정 2026-12-12): `scripts/trade/`. `World.trade`(`TradeState`: 길 위 상단 `Caravan`, 세력 사이 교역액). 규칙은 `Merchants`, 매일·매달 `MerchantSystem`. 땅이 빠듯하거나(인구 ÷ `land_cap` ≥ `IMPORT_PRESSURE`) 식량이 모자란 성이 상업력 ÷ `COMMERCE_PER_CARAVAN` 개까지 금을 들려 보내 가장 가까운 곡식 남는 성에서 사 옴. 상인은 인구 명부의 사람이 아님(상업력을 묶어 나타냄). 전쟁 중이거나 `TRADE_WAR_MEMORY_DAYS` 안에 싸운 세력(`DiplomacyState.last_war`, `WarSystem`이 공성·야전 때 `mark_war`)과는 거래도 통과도 안 함(`Merchants.can_trade`), 그 세력 군대와 길에서 마주치면 약탈, 가는 길 도시가 그 세력 손에 넘어가면 되돌아옴. 동맹은 이윤 없이 거래. 들여온 곡식의 하루 평균 `CityData.import_rate`만큼 `pop_cap`이 `land_cap`보다 커짐. 교역액은 `AiDiplomacy.ally_offer`의 "교역의 이익" 까닭. 그림은 `CaravanPainter`.
- 성별 정책 (사용자 결정 2026-12-13: 출산 장려 없음): 세율(`PopulationPolicy.set_tax`, `TAX_MIN`~`TAX_MAX`)과 유민 받기(`CityData.policy.accept_refugees`, 받으면 치안 회복이 `POLICY_REFUGEE_SECURITY_RECOVERY` 배로 느림). 화면은 내정 창(`AdminPanel`), AI 는 `PopulationPolicy.plan_ai`(`AiDomestic`에서: 굶으면 세금 내림, 비축 모자라면 올림, 아니면 먹고살 세율 쪽).
- 건물 효과: `Facilities.refresh(city)`가 지도 칸 수로 `city.facilities`(농지 가동률, 이방 수용·과밀률, 학당 교화 목표)를 계산. 매달 인구 조사 끝과 완공 때 갱신. 경제(식량 효율), 결혼·출산(과밀 배율), 유민(매력도·빈집 수만큼 정착), 교화도(매달 목표 쪽으로), 병사 훈련 경험치(병영), 식량 부패(군창 한도), 세금(관시), 교역 수입(나루터)이 이 값을 읽는다. 철거는 `ConstructionSystem.demolish()`.
- 병장기 없음 (사용자 결정 2026-12-12): 무기·갑옷·군수품 개념이 없다. 대신 출정할 때 병사 1명당 금 `DISPATCH_GOLD_PER_SOLDIER`(기병은 `CAVALRY_GOLD_EXTRA` 더)를 쓴다(`Expedition.cost`, 모자라면 `Expedition.problem`이 막음).
- 병종 (사용자 결정 2026-12-13: 창병·궁병·기병): `BattleUnit.archer`(궁병)·`cavalry`(기병), 둘 다 아니면 창병(`kind_name`). 출정 때 `Expedition.arm_archers`가 뒤쪽 백인단부터 궁병으로(화살값 `ARCHER_GOLD_EXTRA`), AI 는 `AI_ARCHER_SHARE`. 야전에서 궁병은 뒷줄에 서고(`Battle._deploy`) 사거리 `ARCHER_RANGE` 안에서 멈춰 `BattleArchery`가 매 `ARCHER_VOLLEY_TICKS` 틱 일제 사격(전투마다 `ARCHER_VOLLEYS`번), 맞붙으면 `ARCHER_MELEE_MULT`. 창병 정면에는 기병 돌격이 안 먹히고(`BattleCombat.charge_works`) 창병은 기병을 `SPEAR_VS_CAVALRY`배로 침. 공성전(2026-12-15): 수비 병사의 `GARRISON_ARCHER_SHARE`는 궁병(성벽 위 사격에 먼저 오르고 `WALL_ARCHER_MULT`배), 공격측 궁병은 매립하지 않고 해자 바깥에 서서(`SiegeArchers.spot`) 사거리 `SIEGE_ARCHER_RANGE`로 쏘며 성문이 뚫리기 전 성안 수비병은 `SIEGE_WALL_COVER`배만 맞음(`Battle.cover_mult`).
- 장수 능력 (사용자 결정 2026-12-13): `BattleTactics`(scripts/battle/battle_tactics.gd). 백인단 지휘관 통솔 = 명령 속도(전령이 닿은 뒤 `pending_order`를 `ORDER_DELAY_MAX_TICKS`×(1-통솔/100) 틱 뒤에 따름, `BattleOrders.update`)·사기(잃는 사기 × (1 - `LEAD_MORALE_CUT`×통솔/100))·부대 지능(`pick_target`: 통솔이 높을수록 옆구리·궁병·무너지는 적을 고르고 기병은 창병 정면을 피함, `TACTIC_*`). 무력은 개인 전투력만.
- 10명 단위(什) 사기 (2026-12-15): `BattleSquads`(scripts/battle/battle_squads.gd). 백인단 병사를 `SQUAD_SIZE`명씩 묶어 단위별 사기 손실(`BattleUnit.squad_loss`)을 따로 셈: 동료가 죽으면 그 단위만 `SQUAD_LOSS_PER_DEATH`, 무력 `HERO_MIGHT` 이상 용사가 있는 단위는 `HERO_SQUAD_CUT`만큼 덜, 용사가 죽으면 `HERO_SQUAD_DEATH` 더. 백인단 사기 - 단위 손실이 `ROUT_MORALE` 이하인 단위는 흩어져 도망(`Battle.fled`, 전투 뒤 군대에서 빠짐)하고 백인단 사기 `SQUAD_FLEE_MORALE` 하락.
- 추격과 패잔병 수습 (2026-12-15): `BattlePursuit`(scripts/battle/battle_pursuit.gd), `Battle.finish`에서. 진 쪽 패주 백인단 병사와 흩어진 십 병사를 이긴 쪽이 쫓아 `PURSUIT_KILL`로 베고 `CAPTURE_CHANCE`로 사로잡음(둘 다 × 추격 세기 = 1 + `PURSUIT_CAVALRY` × 이긴 쪽 기병 비율, 말 탄 패잔병은 × `PURSUIT_MOUNTED_ESCAPE`). 이긴 쪽의 흩어진 병사는 `REGROUP_CHANCE`만큼 다시 대열로(군대에 남음, `Battle.regrouped`), 나머지·무승부는 고향으로. 추격에 베인 수는 `Battle.pursuit_killed`(killed 에 포함).
- 패잔병과 도적 (2026-12-15): `Bandits`(scripts/sim/bandits.gd), 매달 `BanditSystem`(유민 다음). 쫓기지 않고 남은 흩어진 병사는 `STRAGGLER_BANDIT_CHANCE`로 도적, `STRAGGLER_REFUGEE_CHANCE`로 유민, 나머지는 고향 성 병사로(`Battle.bandits`·`refugees`). 도적은 실제 사람(`Role.BANDIT`)으로 일·세금·결혼·징병·유민 발생에서 빠지고 먹는 것은 유민처럼 셈. 매달 성 둘레 도적 100명당 치안 `BANDIT_SECURITY_LOSS`, 1명당 비축 식량 `BANDIT_LOOT_FOOD` 노략(`CityData.bandits`·`bandit_loot`), 성에 남은 병사 ÷ 도적 × `BANDIT_SUPPRESS_PER_RATIO`(최대 `BANDIT_SUPPRESS_MAX`)만큼 토벌(반은 죽고 반은 백성), 치안 비례 `BANDIT_RETURN_RATE`로 귀순해 유민. 내 성은 `BANDIT_ALERT_COUNT` 이상이면 알림.
- 날씨 (2026-12-15): `Weather`(scripts/sim/weather.gd), 매일 `WeatherSystem`이 성마다 맑음·비·큰비·눈(`World.weather`, 비어 있으면 모두 맑음). 달마다 확률 `WEATHER_RAIN_BY_MONTH`(여름 장마), 남쪽(`WEATHER_SOUTH_LAT` 아래) × `WEATHER_SOUTH_MULT`, 이어짐 `WEATHER_PERSIST`, 큰비 `WEATHER_HEAVY_SHARE`, 북쪽 겨울엔 눈. 전투 날씨는 `WarSystem.battle_tick`이 가장 가까운 성 날씨를 `Battle.weather`에 넣음 → 궁병 명중 `WEATHER_ARCHER_MULT`, 전장 이동 `WEATHER_SPEED_MULT`, 기병 돌격 덤 `WEATHER_CHARGE_MULT`, 비에는 성 밖 방화 안 됨(`SiegeFire`). 행군은 `WEATHER_MARCH_MULT`. 화면은 도시 정보와 전쟁 탭 전투 줄.
- 진형 (2026-12-15, 들판 전투만): `BattleFormation`(scripts/battle/battle_formation.gd), `BattleUnit.formation`. 전령 명령 `FORM_LINE`·`FORM_SQUARE`·`FORM_WEDGE`는 진형만 바꾸고 돌격·사수·후퇴 명령은 그대로. 방진 = 느림·약하게 침·옆뒤를 맞아도 `SQUARE_SIDE_MULT`까지만·무너지지 않음·돌격 안 먹힘. 봉시진 = 조금 빠름·세게 침(`FORMATION_ATTACK`)·정면 `WEDGE_TAKEN`·옆뒤 `WEDGE_FLANK_EXTRA`배 더 맞음.
- 말·기병 (사용자 결정 2026-12-12: 말은 매우 비싸 따로 셈, 기병에 쓰고 수레는 소): 도시별 `CityData.horses`(마릿수만), 말 산지 `horse_land`(cities.json: 장안·북평). 규칙은 `Horses`(시작 수·번식·굶주림·시장 구매), 매달 `HorseSystem`. 말은 하루 식량 HORSE_FOOD_PER_DAY(도시 EconomySystem, 출정 중 `Army.daily_food`). 출정 때 `Expedition.mount`가 백인단 단위로 태움 → `BattleUnit.cavalry`/`horses`; 들판에서 속도·돌격 배율(공성전은 해당 없음), 쓰러지면 말도 확률로 죽음, 도시에 들어가면 말은 그 도시로. 물자 교환 종류 "horses".
- 전국 지도 (Phase 4): 도시 15곳·약 30만 명(cities.json 의 140년 군 인구 historical_population × 190년 난리 피해 어림 `loss_190` × population_scale 1/32, 사용자 결정 2026-12-15: 평원 등 청주·기주가 작아짐). 시험장 숫자는 data/testbed_cities.json 에 고정. 도시 주인은 `CityData.realm`(세력 ID, -1 = 공백지), 세력은 `World.realms`(`RealmData`, `data/realms.json`), 길은 `World.roads`와 `CityData.neighbors`(cities.json 의 roads 로 채움). 세력 계산은 `Realms`(도시 목록·합계·군주·행군 일수). 플레이어 세력은 `World.player_realm`; 내정·말·출정 창은 플레이어 도시만 보여 준다.
- 속도: 약 30만 명이라 매달 1일 계산이 무겁다(약 0.3초). 전체를 훑는 반복문은 반드시 지역 배열 사용, 함수 호출 최소화. 도시별 정보가 필요하면 인구 조사(`census`)에 모아 두고 재사용(예: 공방 책임자 `census.workshop_manager`). 화면 통계는 `PopulationStats.summarize(world, 도시ID)`로 한 도시만.
- 화면 (Phase 4-②): 화면은 하나. `WorldView`가 전국 지도와 도시 격자 지도를 한 좌표계로 그린다(도시 칸 = `CITY_TILE_WORLD_UNITS`, 도시 칸이 `CITY_DETAIL_MIN_TILE_PX`보다 크면 동그라미 대신 격자). 칸 그리기는 `CityTilePainter`(전투 화면도 같이 씀), 지형은 `TerrainPainter`가 `data/world_map.json`(지도 크기·경위도 투영·후한 시대 강줄기·호수·지명)과 바탕 그림 `assets/map/terrain.jpg`(실제 고도 음영, 후한 해안선)로 그림. 지도 1칸 = 1.4km, 도시 `pos`는 실제 경위도(`lonlat`)를 투영한 값. 바탕 그림·강 데이터는 저장소 밖 파이썬 스크립트로 만들었으니 손으로 고칠 땐 world_map.json 만 고친다. 전국 지형 칸(사용자 결정 2026-12-13): `WorldTerrain`(scripts/data/world_terrain.gd)이 `data/world_terrain.bin`(1315×1312, 칸마다 바다·평지·구릉·산·숲·늪·강호수 한 바이트, zlib; 저장소 밖 build_terrain_grid.py 가 실제 고도로 만듦, 숲·늪은 어림)을 읽음. 길 행군 일수는 지나는 칸의 `TERRAIN_ROAD_SPEED`로 늘어남(`Realms.travel_days` ← `WorldTerrain.road_factor`), 시야·농민 보고·척후 잡힘 거리에 `TERRAIN_HIDE`, 척후 들판 속도에 `TERRAIN_FIELD_SPEED`. 화면은 `TerrainPainter`가 확대 시 칸 색(`TERRAIN_TILE_MIN_PX`~)과 칸 선(`TERRAIN_GRID_PX`), 들판에 마우스를 올리면 지형 정보. 옆 패널(상태창)은 `SidePanel`, 패널 글자는 `CityReport`(도시)·`RealmReport`(세력·인재), 글자 모양은 `ReportStyle`(사용자 요청 2026-12-16 가독성: 금빛 묶음 제목 `section`, 이름은 흐리고 값은 밝은 `kv` 표, 비교 숫자는 `table`, 경고는 `alert`. 새 글자도 이 함수로).
- 전쟁 (Phase 4-③): `World.war`(`WarState`: 군대 `Army`, 전투 `WarBattle`, 소식). 규칙은 `scripts/war/` (`Expedition` 출정, `WarSystem` 행군·마주침·도착, `WarOutcome` 점령·퇴각). 출정한 사람은 `PopulationStore.army_id >= 0`이고 인구 조사·직업 배분·유민에서 빠진다. 전투는 하루에 정확히 `BATTLE_TICKS_PER_DAY` 틱 (평소엔 `Simulation.step_day`가 날짜 넘기기 전에 남은 틱을 돌리고, 내 전투 중엔 `GameLoop`가 프레임마다 틱을 나눠 돌림 → 결과 동일). 야전은 그 자리에 87m 상세 지형 `Battle.field_map`(`FieldMap`, scripts/battle/field_map.gd: 큰 지형 + 잔 지형·물줄기·길, `WarSystem.start_field`가 만듦)을 깔고 이동 속도(`FIELD_TILE_SPEED`, 길은 `TERRAIN_ROAD_SPEED`)·기병(평지·길만)·피해(`FIELD_TILE_DEFENSE`·`FIELD_TILE_ATTACK`·`FIELD_UPHILL_MULT`)에 씀(사용자 결정 2026-12-13). 전투 그림은 `BattlePainter`(WorldView 안), 목록·명령은 `WarPanel`(옆 패널 전쟁 탭).
- 보급 (Phase 4-⑤): `Supply`(scripts/war/supply.gd). 군대는 치중대(`Army.carts`, 수송인 `Army.crew` = 실제 사람, army_id 표시)를 데리고 다니며 수레가 있으면 `CART_SPEED_FACTOR`로 느려진다. 수송대는 `Army.kind = CONVOY`(병사 없음, `cargo` 운반, `supply_for` 군대). 도시 수레는 `CityData.carts`(매달 군수물자로 보충). 수치 근거(거연한간)는 game_config.gd 보급 구역 주석. 수송대 움직임·전달은 `Convoys`, 영채(`Depot`, `World.war.depots`)·둔전·현지 조달은 `Depots`, 시야는 `Vision`(화면이 플레이어 기준으로 거름), 물길은 `World.waterways`(data/waterways.json). 영채 수비대는 `Army.Mission.GUARD`/`State.CAMP`. 군대·영채 그림은 `ArmyPainter`.
- 정보와 척후 (Phase 4-⑥): `scripts/intel/`. `Intel`(정보망 거리 = 교화도 + 상업, `knows_city`로 화면이 자세한 숫자를 가림. 주인·대략 인구는 공개), `Scouts`/`Scout`(척후: 실제 병사, army_id 는 군대와 같은 번호 줄 `next_army_id`, `World.war.scouts`), `FarmerWatch`(성 밖 들판의 적을 농민이 늦게 보고 → `war.pending_reports` → `war.reports`·`report_serial`, 화면은 `ReportToast` 팝업). 도시 시야 VISION_CITY 는 성루 거리뿐. AI 도 같은 제한: `Intel.believed_soldiers`(모르는 성은 기억 `RealmData.known_soldiers` 또는 인구 어림), `Intel.sees_threat`(시야 또는 백성이 볼 거리 안의 적군만), 척후는 `AiScouts`(매달, 모르는 이웃 성으로).
- 외교 (Phase 4-⑥ 2부): `scripts/diplomacy/`. `World.diplomacy`(`DiplomacyState`: 동맹·원한·포로 명단), 신의는 `RealmData.trust`. `Alliances`(제안·배신·파기·기한), `AiDiplomacy`(상대가 이해관계로 판단, 이윤 배율), `Prisoners`(Battle.finish·Scouts 가 기록, 교환·몸값), `PrisonerFate`(2026-12-15 포로 처분: 그냥 풀어 주기 신의 +`PRISONER_RELEASE_TRUST`, 편입 = 붙잡힌 도시의 평병사·사기 `PRISONER_ENLIST_MORALE`, 처형 = 죽음·신의 -`PRISONER_EXECUTE_TRUST`·그 세력 원한; AI 는 `PRISONER_AI_ENLIST_DAYS` 넘은 포로를 편입), `Trade`(물자 교환), `Treasury`(세력 단위로 물자 내고 받기), `DiplomacySystem`(매달). 적인지 판단은 `world.diplomacy.friendly(a, b)`(같은 세력 또는 동맹)를 쓴다. 지금은 플레이어만 제안하고 AI 끼리는 동맹하지 않음. 화면은 `DiplomacyPanel`(옆 패널 외교 탭).
- AI 군주 (Phase 4-④): `scripts/ai/`. `AiLordSystem`이 매달 `AI_THINK_DAY`일에 플레이어 외 세력마다 `AiDomestic`(직업 목표 비율 `role_targets`)과 `AiWar`(이웃 도시 공격 판단 → `Expedition.dispatch`)를 부른다. AI 는 플레이어와 같은 규칙만 쓴다. 세력 성향은 `RealmData.aggression`(realms.json).
- 그래픽 (2026-12-15, 그림 파일 없이 도형): 화면 옷은 `UiTheme`(먹색 바탕·옻칠 버튼·금빛 강조, Dashboard 가 `apply`). 도시 칸 그림은 `CityTileIcons`가 종류(`V`)마다 한 번 `CityTileAtlas`(64px 아틀라스)에 그려 두고 칸마다 붙임, 칸이 `CityMapCache.CACHE_MAX_PX` 이하면 도시 지도를 통째로 한 장으로 미리 그려 씀(구조물 해시가 바뀌면 다시 그림, 공사 현장만 따로). 칸을 직접 매번 도형으로 그리면 느리니 새 그림도 이 경로로. 멀리서 도시는 `CityIconPainter`(성곽 모양). 나중에 그림 파일로 바꿀 땐 아틀라스 텍스처만 교체.
- 입체 성 화면 시험판 (2026-12-16, 사용자 요청: 비스듬히 내려다보는 아이소메트릭): 옆 패널 [입체 보기 (시험)] → `IsoCityView`(화면 전체 창, 시간은 안 멈춤)가 `CityMap`을 읽어 Godot `TileMapLayer` 두 겹(땅 + Y 정렬 물건)에 깖. 칸 그림 고르기는 `IsoSprites`(종류 `K`), 그림은 `IsoGroundArt`·`IsoBuildingArt`(도형, 도우미 `IsoDraw`), 종류마다 한 번 `IsoAtlas`가 두 배로 그려 줄인 아틀라스(칸 128×192, 틈 8)와 아이소메트릭 `TileSet`을 만듦. 그림 파일로 바꿀 땐 아틀라스 텍스처만 교체. 입체 화면 건설(2026-12-18): 창 아래 자체 `BuildPalette`로 착공·취소·철거(처리·현황 글자는 위 지도와 같은 `BuildActions`), 마우스 아래 칸 색·공사 진행 막대는 `IsoOverlay`, 공사 현장 그림(거푸집·도랑)은 `IsoSiteArt`(종류 `SITE_*`).
- 일시정지는 사유 이름으로 관리한다. 시간을 멈추는 창은 `PausingWindow`를 쓴다.

## 확인 방법
- 명령줄 점검: `godot --headless --path . --script res://tools/headless_check.gd` (전국 인구 생성, 도시 지도)
  `godot --headless --path . --script res://tools/world_check.gd` (전국 지도: 도시·세력·길·군주·속도·1년 진행·시험장. 실패 시 종료코드 1)
  나머지 점검 도구는 빠르고 결과가 변하지 않도록 옛 3개 성 시험장(`World.create_new(seed, GameConfig.TESTBED_CITY_COUNT)`)을 쓴다.
  `godot --headless --path . --script res://tools/time_check.gd` (시간 흐름, 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/lifecycle_check.gd` (20년 인구·식량 추이, 무결성, 인구 절벽 실험. 약 1분)
  `godot --headless --path . --script res://tools/economy_check.gd` (직업 비율, 기근. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/migration_check.gd` (유민 정착·기근 탈출·징병 이탈·잠재력 분포. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/construction_check.gd` (착공 규칙·완공·휴농기 노역과 공사 속도·취소. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/facility_check.gd` (농지·학당·이방·병영·군창·관시 효과와 내정 건물 자연 발생·농업 한계·인구 한계. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/battle_check.gd` (백인단 전투: 편성·전사·병력·사기·각도·승계·재현성. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/orders_check.gd` (전령 명령: 도착 시간차·사수·후퇴·매립·방화. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/horse_check.gd` (말·기병과 출정 비용: 산지·번식·굶주림·구매 한도·기병 출정·행군 속도·말 귀환·교환·돌격 효과. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/wall_check.gd` (성벽 내구도: 평시 노역 관리·회복, 공사 중 낡음, 성문은 거의 안 낡음, 금으로 관리, 공성전 효과. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/famine_check.gd` (출생·사망 역사 기준, 평시 인구 증가, 무거운 세금에 백성 살림 부족(치안·일손·떠남, 적은 사망), 식량 자동 이송·징조 알림. 약 30초. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/merchant_check.gd` (상인 행렬: 사러 갔다 오기·인구 한계 증가·전쟁 중 거래 끊김·동맹 값·약탈·길 막힘·AI 교역 까닭·1년. 전국 지도 사용. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/policy_check.gd` (세금·정책: 성마다 다른 시작 세율·유민 막기·유민 받을 때 치안·낮은 세금 효과·비축 바닥 시 사기·탈영·AI 세율. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/talent_check.gd` (인재: 잠재력 성장 속도·문관은 과거로만·3월 과거 2배수 후보·직접 고르기·기한·자동 선발·AI 석차순·특채 우대·교화도 보너스·공적 승진·천거 확률·역사 인물 천거. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/culture_check.gd` (문화: 상업·인구에 따른 학당 확률·한계·굶주림 때 안 생김·3년 학당 증가와 교화도·굶주림에 문 닫음. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/troop_check.gd` (병종: 궁병 사격·뒷줄·상성 창병>기병>궁병·섞은 군대·출정 편성과 화살값. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/commander_check.gd` (장수 능력: 통솔별 명령 속도·사기·10명 단위 사기·용사·부대 지능·통솔 높은 쪽이 이김. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/pursuit_check.gd` (추격: 패주병 베임·붙잡힘·기병 추격·말 탄 패잔병·흩어진 십 수습과 귀향·합계. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/bandit_check.gd` (패잔병과 도적: 도적·유민 비율·치안·노략·토벌·귀순·직업 배분에서 빠짐. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/weather_check.gd` (날씨: 계절·이어짐·눈·비 오는 날 활·진창 이동·돌격·방화·행군. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/formation_check.gd` (진형: 전령으로 바꾸기·공성전엔 없음·방진/봉시진 규칙·기병 앞 방진·정면 봉시진. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/field_check.gd` (야전 상세 지형: 큰 지형을 따름·잔 지형·길·재현성·이동 속도·기병·언덕 방어. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/siege_check.gd` (공성전: 함락·수비 성공·군수 없을 때 매립 속도·성벽 차단. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/war_check.gd` (실시간 군대: 행군·공성·빈 도시 점령·길 위 야전·퇴각·시계 하나 재현성. 전국 지도 사용. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/supply_check.gd` (보급: 치중대 수레 수·수송인·수레 속도·수송대 전달·약탈·수레 만들기. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/depot_check.gd` (보급 2부: 영채·꺼내기·영채 수송대·수비대 야전·빼앗김·둔전·배·현지 조달·시야. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/intel_check.gd` (정보와 척후: 정보망 거리·척후 다녀오기·잡힘·군량·백성의 보고. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/diplomacy_check.gd` (외교: 동맹·예물·위협·시야 공유·배신·파기·기한·거절·포로·포로 처분·물자 교환. 실패 시 종료코드 1)
  `godot --headless --path . --script res://tools/ai_check.gd` (AI 군주 3년: 플레이어 도시 불간섭·직업 조정·내정 건물 자연 발생·출정 시점·재현성. 약 1분. 실패 시 종료코드 1)
  (처음 한 번은 `godot --headless --editor --quit --path .`로 클래스 목록을 만들어야 한다)
- 화면 확인: Godot 에디터에서 프로젝트를 열고 F5.
