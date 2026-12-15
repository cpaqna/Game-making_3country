class_name BanditSystem
extends SimSystem
## 매달 1일, 성 둘레 도적이 치안을 떨어뜨리고 식량을 노략하며, 성의 병사가 토벌하고 일부는 귀순합니다. 규칙은 Bandits 에 있습니다.


func get_system_name() -> String:
	return "도적"


func on_month_start(world: World) -> void:
	Bandits.monthly(world)
