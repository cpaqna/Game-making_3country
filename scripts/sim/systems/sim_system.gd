class_name SimSystem
extends RefCounted
## 모든 시뮬레이션 시스템(생애주기, 경제, 유민 이동 등)의 공통 틀입니다.
##
## 새 시스템을 만들 때는 이 파일을 상속(extends SimSystem)하고,
## 필요한 함수만 골라서 내용을 채우면 됩니다. 채우지 않은 함수는 아무 일도 하지 않습니다.
##
##   on_day(world)        : 매일 1번 (식량 소비, 경험치 누적 등)
##   on_quarter(world)    : 날이 바뀌지 않는 6시간마다 (하루 3번, 네 번째는 on_day). 군대처럼 하루보다 잘게 움직이는 것만
##   on_month_start(world): 매달 1일에 1번 (가벼운 월간 일: 식량 이송, 외교, 승진 등)
##   on_city_month(world, city_ids): 성마다 한 달에 1번, 그 성의 "결산일"에 (사람을 훑는 무거운 월간 일: 인구 조사, 출산 등)
##                          city_ids = 오늘이 결산일인 성들. 결산일은 SettleDays 가 성마다 다르게 정해 계산을 여러 날에 나눔
##   on_year_start(world) : 매년 1월 1일에 1번 (결혼 매칭 등)
##
## 호출 순서: 날짜가 하루 넘어간 뒤 → (새해면) on_year_start → (새 달이면) on_month_start → (결산일인 성이 있으면) on_city_month → on_day

## 화면이나 기록에 쓰는 시스템 이름
func get_system_name() -> String:
	return "이름 없는 시스템"


func on_day(_world: World) -> void:
	pass


func on_quarter(_world: World) -> void:
	pass


func on_month_start(_world: World) -> void:
	pass


func on_city_month(_world: World, _city_ids: PackedInt32Array) -> void:
	pass


func on_year_start(_world: World) -> void:
	pass
