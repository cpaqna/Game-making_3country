class_name SimSystem
extends RefCounted
## 모든 시뮬레이션 시스템(생애주기, 경제, 유민 이동 등)의 공통 틀입니다.
##
## 새 시스템을 만들 때는 이 파일을 상속(extends SimSystem)하고,
## 필요한 함수만 골라서 내용을 채우면 됩니다. 채우지 않은 함수는 아무 일도 하지 않습니다.
##
##   on_day(world)        : 매일 1번 (식량 소비, 경험치 누적 등)
##   on_month_start(world): 매달 1일에 1번 (월급, 월간 통계 등)
##   on_year_start(world) : 매년 1월 1일에 1번 (결혼 매칭 등)
##
## 호출 순서: 날짜가 하루 넘어간 뒤 → (새해면) on_year_start → (새 달이면) on_month_start → on_day

## 화면이나 기록에 쓰는 시스템 이름
func get_system_name() -> String:
	return "이름 없는 시스템"


func on_day(_world: World) -> void:
	pass


func on_month_start(_world: World) -> void:
	pass


func on_year_start(_world: World) -> void:
	pass
