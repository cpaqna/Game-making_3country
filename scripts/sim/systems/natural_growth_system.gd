class_name NaturalGrowthSystem
extends SimSystem
## 매달 1일, 내정 건물(농경지·이방·관시·나루터·병영·군창)이 인구에 맞춰 저절로 생깁니다. 규칙은 NaturalGrowth 에 있습니다.
## 학당(문화)은 Culture 가 상업·인구에 따라 드물게 생기게 합니다.


func get_system_name() -> String:
	return "자연 발생"


func on_month_start(world: World) -> void:
	NaturalGrowth.monthly(world)
	Culture.monthly(world)  # 학당이 상업·인구 따라 드물게 생기고, 굶주림·치안 붕괴 때 문을 닫음
