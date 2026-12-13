class_name MerchantSystem
extends SimSystem
## 상인 행렬(상단)을 움직입니다. 규칙은 Merchants 에 있습니다.
## 매달 1일: 곡식이 필요한 성이 상단을 보냄 / 매일: 상단이 걷고 사고 내려놓고, 약탈·길 막힘을 겪음 / 새해: 교역액 정리


func get_system_name() -> String:
	return "상인 행렬"


func on_year_start(world: World) -> void:
	world.trade.roll_year()


func on_month_start(world: World) -> void:
	Merchants.monthly(world)


func on_day(world: World) -> void:
	Merchants.daily(world)
