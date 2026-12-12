class_name ArmsSystem
extends SimSystem
## 매달 1일, 공방이 군수물자로 병장기(무기·갑옷)를 만듭니다. 규칙은 Arms 에 있습니다.


func get_system_name() -> String:
	return "병장기"


func on_month_start(world: World) -> void:
	for city in world.cities:
		var made := Arms.produce_month(world, city)
		city.last_arms_made = made
