class_name HorseSystem
extends SimSystem
## 매달 1일, 말 산지의 말이 새끼를 치고 굶은 말이 줄어듭니다. 규칙은 Horses 에 있습니다.


func get_system_name() -> String:
	return "말"


func on_month_start(world: World) -> void:
	Horses.monthly(world)
