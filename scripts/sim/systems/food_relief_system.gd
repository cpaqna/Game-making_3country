class_name FoodReliefSystem
extends SimSystem
## 매달 1일, 같은 세력 안에서 식량이 바닥나 가는 성에 넉넉한 성이 식량을 보내고,
## 플레이어 성에 식량·땅이 빠듯해지는 징조가 보이면 알립니다. 규칙은 FoodRelief 에 있습니다.


func get_system_name() -> String:
	return "식량 이송·알림"


func on_month_start(world: World) -> void:
	FoodRelief.monthly(world)
