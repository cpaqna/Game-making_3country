class_name SuccessionSystem
extends SimSystem
## 매일: 군주가 죽은 세력에 후계자(아들 → 형제 → 가장 높은 장수·문관)를 세움. 규칙은 Succession 에 있습니다.


func get_system_name() -> String:
	return "후계"


func on_day(world: World) -> void:
	Succession.daily(world)
