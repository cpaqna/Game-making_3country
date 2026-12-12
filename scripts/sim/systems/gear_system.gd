class_name GearSystem
extends SimSystem
## 매달 1일, 군수품을 닳게 하고 공방이 군수물자로 새 군수품을 갖춰 줍니다. 규칙은 Gear 에 있습니다.


func get_system_name() -> String:
	return "군수품"


func on_month_start(world: World) -> void:
	Gear.monthly(world)
