class_name GovernorSystem
extends SimSystem
## 태수 자리를 돌보는 시스템 (사용자 결정 2026-12-23). 규칙은 Governors 에 있습니다.
##   매일: 옮겨 간 인재가 새 성에 닿음 (TalentMoves), 죽거나 떠난 태수의 자리를 비움 (내 성이면 알림)
##   매달 1일: AI 세력(과 태수 맡기기를 켠 플레이어)이 빈자리를 채움. 1월에는 더 나은 사람으로 바꿀지도 봄


func get_system_name() -> String:
	return "태수"


func on_day(world: World) -> void:
	TalentMoves.daily(world)
	Governors.check_vacancies(world)


func on_month_start(world: World) -> void:
	Governors.monthly(world)
