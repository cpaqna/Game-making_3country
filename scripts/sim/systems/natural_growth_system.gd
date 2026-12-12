class_name NaturalGrowthSystem
extends SimSystem
## 매달 1일, 내정 건물(농경지·이방·관시·나루터·병영·군창)이 인구에 맞춰 저절로 생깁니다. 규칙은 NaturalGrowth 에 있습니다.


func get_system_name() -> String:
	return "자연 발생"


func on_month_start(world: World) -> void:
	NaturalGrowth.monthly(world)
