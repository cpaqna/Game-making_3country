class_name TalentSystem
extends SimSystem
## 매달 1일: 과거(해마다 3월)·공적 승진·특채(Talent)와 문관·장교의 충성(Loyalty).


func get_system_name() -> String:
	return "인재"


func on_month_start(world: World) -> void:
	Talent.monthly(world)
	Loyalty.monthly(world)  # 충성 오르내림·주군에게 떠남·은거한 사람이 다시 나옴 (2026-12-22)
