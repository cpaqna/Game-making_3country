class_name RealmData
extends RefCounted
## 세력(군웅) 하나의 데이터입니다. (Phase 4 전국 지도)
##
## 세력은 "어느 도시가 누구 것인가"를 묶는 이름표일 뿐, 사람이나 도시를 직접 담지 않습니다.
## 도시의 주인은 CityData.realm (세력 ID) 에 적혀 있고, 이 세력의 도시 목록은
## Realms.cities_of(world, 세력ID) 로 그때그때 찾습니다. (도시를 빼앗기면 숫자 하나만 바뀜)

## 주인 없는 도시(공백지)를 뜻하는 세력 ID
const NONE := -1

var id := 0
var name := ""          # 예) "조조군"
var ruler_name := ""    # 군주 이름. 예) "조조"
## 군주 본인의 사람 ID (PopulationStore). 같은 이름의 역사 인물이 없거나 죽으면 -1
var ruler_id := PopulationStore.NO_ID
## 이 세력을 이어 온 군주 이름들 (처음 군주부터, 2026-12-22). 역사 상성은 이 집안 전체에 이어짐 (조조를 좋게 본 사람은 조비도)
var lineage: Array = []
## 깃발·명패에 쓰는 군주 집안의 성씨 한자 (2026-12-29). 예) "曹"
var mark := ""
var color := Color.GRAY # 전국 지도에서 이 세력 도시를 칠할 색
var description := ""
## AI 군주의 호전성 (0~1). 높을수록 병사를 늘리고, 더 자주·더 불리한 싸움에도 출정 (Phase 4-④)
var aggression := 0.5
## AI: 이 날짜 전에는 새로 출정하지 않음 (한 번 출정한 뒤 쉬는 기간)
var ai_next_war_day := 0
## AI: 세력 지력 (군주·높은 문관 모사의 가중 평균, 매달 AiStrategy.update_wisdom). 높을수록 출정을 멀리 내다봄
var ai_wisdom := 0.0
## AI 출정 준비 (2026-12-21, AiStrategy): 다음에 칠 성과 그 앞에서 병력·수레를 모을 내 성 (-1 = 없음)
var ai_stage_target := -1
var ai_stage_city := -1
## AI 가 기억하는 다른 성의 병사 수: 도시 ID → [병사 수, 알아낸 날] (Phase 4-⑥, Intel.remember)
var known_soldiers := {}
## AI 가 생각하는 동안만 쓰는 메모: 성마다 정보망 안인지 (1 = 앎). 생각이 끝나면 비움 (Intel.remember, 2026-12-23 속도)
var net_known := PackedByteArray()
## 우리 수송대를 덮친 성: 성 번호 → [잃은 식량, 마지막 날] (ConvoyRaids.remember, 2027-01-01)
var raided_by := {}
## 신의 (0~100, Phase 4-⑥ 외교). 동맹을 배신하면 크게 깎이고, 낮으면 아무도 동맹을 맺지 않거나 더 큰 예물을 요구
var trust := GameConfig.TRUST_START
## 과거 급제자를 시험관에게 맡김 (석차순 자동 선발). 플레이어가 과거 창에서 켬 (사용자 결정 2026-12-13). AI 는 늘 자동
var auto_exam := false
## 빈 태수 자리를 저절로 채움 (플레이어가 태수 창에서 켬, 처음엔 꺼짐). AI 는 늘 저절로 (Governors, 2026-12-23)
var auto_governor := false
## 비축 정책: 성 종류마다 군주 식량을 며칠분 쌓아 둘지 (StockPolicy, 2027-01-01)
var stock_days: Dictionary = GameConfig.STOCK_DAYS_START.duplicate()
## 매달 1일의 나라 식량 합계 (최근 것이 뒤)
var food_log: Array = []
## 대사농 (나라 곡식을 맡은 문관의 사람 ID, StockSteward)와 이미 알린 형편 (못 채우는 몫, -1 = 안 알림 / 곧 못 채움)
var steward := PopulationStore.NO_ID
var stock_warned := -1.0
var stock_soon := false


## realms.json 의 항목(Dictionary) 하나로 RealmData 를 만듭니다.
static func from_dict(d: Dictionary) -> RealmData:
	var r := RealmData.new()
	r.id = int(d.get("id", 0))
	r.name = str(d.get("name", "이름없는 세력"))
	r.ruler_name = str(d.get("ruler", ""))
	r.mark = str(d.get("mark", ""))
	if r.ruler_name != "":
		r.lineage = [r.ruler_name]
	r.color = Color.from_string(str(d.get("color", "#888888")), Color.GRAY)
	r.description = str(d.get("description", ""))
	r.aggression = clampf(float(d.get("aggression", 0.5)), 0.0, 1.0)
	return r
