class_name TalentSystem
extends SimSystem
## 매달 1일: 공적 승진·특채(Talent)와 문관·장교의 충성(Loyalty).
## 성마다 결산일: 과거(해마다 3월)와 기한이 지난 급제자 선발 (Talent.city_month).


func get_system_name() -> String:
	return "인재"


func on_city_month(world: World, city_ids: PackedInt32Array) -> void:
	Talent.city_month(world, city_ids)


func on_month_start(world: World) -> void:
	Talent.monthly(world)
	OfficerRanks.fill(world)  # 십인장·백부장 빈자리 (2027-01-01)
	Loyalty.monthly(world)  # 충성 오르내림·주군에게 떠남·은거한 사람이 다시 나옴 (2026-12-22)
