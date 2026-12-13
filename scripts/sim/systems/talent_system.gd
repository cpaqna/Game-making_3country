class_name TalentSystem
extends SimSystem
## 매달 1일: 과거(해마다 3월)·공적 승진·특채. 규칙은 Talent 에 있습니다.


func get_system_name() -> String:
	return "인재"


func on_month_start(world: World) -> void:
	Talent.monthly(world)
