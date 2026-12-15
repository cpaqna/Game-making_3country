class_name DiplomacySystem
extends SimSystem
## 외교를 매달 정리합니다 (Phase 4-⑥ 2부): 기한이 다한 동맹, 신의 회복, 포로 명단.


func get_system_name() -> String:
	return "외교"


func on_month_start(world: World) -> void:
	Alliances.monthly(world)
	Prisoners.monthly(world)
	PrisonerFate.monthly_ai(world)  # AI 는 오래 데리고 있던 포로를 병사로 거둠
