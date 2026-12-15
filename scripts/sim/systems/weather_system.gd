class_name WeatherSystem
extends SimSystem
## 매일 성마다 날씨(맑음·비·큰비·눈)를 정합니다. 규칙은 Weather 에 있습니다.


func get_system_name() -> String:
	return "날씨"


func on_day(world: World) -> void:
	Weather.daily(world)
