class_name Weather
extends RefCounted
## 날씨 (2026-12-15, 사용자: "다 해줘" — 비 오는 날 활이 약해짐)
##
## 성마다 날마다 맑음·비·큰비·눈 중 하나 (World.weather, 매일 WeatherSystem).
## - 비 올 확률은 달마다 다름 (WEATHER_RAIN_BY_MONTH: 화북 기준, 여름 장마철 7·8월이 가장 잦고 겨울은 드묾)
##   남쪽(위도 WEATHER_SOUTH_LAT 아래) 성은 WEATHER_SOUTH_MULT 배 더 잦음
## - 날씨는 이어지는 성질이 있음: 어제 비가 왔으면 오늘도 WEATHER_PERSIST 확률로 옴 (평균 확률은 달 표대로 맞춤)
## - 비 중 WEATHER_HEAVY_SHARE 는 큰비, 겨울(11~2월) 북쪽에서는 눈
## 영향 (전투는 그 자리에서 가장 가까운 성의 날씨, WarSystem.battle_tick 이 Battle.weather 에 넣음):
## - 활: 젖은 활시위·화살깃 → 명중 × WEATHER_ARCHER_MULT (BattleArchery)
## - 땅이 질척함 → 전장 이동 × WEATHER_SPEED_MULT (Battle._speed_mult), 기병 돌격 × WEATHER_CHARGE_MULT 만큼만 (BattleCombat)
## - 성 밖 방화(청야): 비·큰비에는 불이 붙지 않음 (SiegeFire)
## - 행군: 길이 진창 → 하루 행군 × WEATHER_MARCH_MULT (WarSystem._march)

enum Kind { CLEAR, RAIN, HEAVY_RAIN, SNOW }
const NAMES := ["맑음", "비", "큰비", "눈"]


## 매일: 성마다 오늘 날씨를 정함
static func daily(world: World) -> void:
	var n := world.cities.size()
	if world.weather.size() != n:
		world.weather.resize(n)
		world.weather.fill(Kind.CLEAR)
	var month := world.get_month()
	var base: float = GameConfig.WEATHER_RAIN_BY_MONTH[month - 1]
	var winter := month >= 11 or month <= 2
	for c in world.cities:
		var lat := latitude(c)
		var p := minf(base * (GameConfig.WEATHER_SOUTH_MULT if lat < GameConfig.WEATHER_SOUTH_LAT else 1.0), 0.6)
		var was_wet := world.weather[c.id] != Kind.CLEAR
		# 이어지는 날씨: 젖은 다음 날 = PERSIST, 맑은 다음 날 = 평균이 p 가 되도록 맞춘 값
		var persist := maxf(GameConfig.WEATHER_PERSIST, p)
		var chance := persist if was_wet else p * (1.0 - persist) / maxf(1.0 - p, 0.01)
		var kind := Kind.CLEAR
		if world.rng.randf() < chance:
			if winter and lat >= GameConfig.WEATHER_SOUTH_LAT:
				kind = Kind.SNOW
			elif world.rng.randf() < GameConfig.WEATHER_HEAVY_SHARE:
				kind = Kind.HEAVY_RAIN
			else:
				kind = Kind.RAIN
		world.weather[c.id] = kind


## 성의 위도 (지도 좌표 y 를 거꾸로 바꿈. real-terrain 투영: y = (41.5 - 위도) × 79.51)
static func latitude(city: CityData) -> float:
	return GameConfig.MAP_LAT_TOP - city.world_pos.y / GameConfig.MAP_UNITS_PER_LAT


## 지도 위 한 자리의 날씨 (가장 가까운 성의 날씨. 날씨를 아직 안 정했으면 맑음)
static func at(world: World, pos: Vector2) -> int:
	if world.weather.size() != world.cities.size():
		return Kind.CLEAR
	var best := -1
	var best_d := INF
	for c in world.cities:
		var d := c.world_pos.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = c.id
	return world.weather[best] if best >= 0 else Kind.CLEAR


static func archer_mult(kind: int) -> float:
	return GameConfig.WEATHER_ARCHER_MULT[kind]


static func speed_mult(kind: int) -> float:
	return GameConfig.WEATHER_SPEED_MULT[kind]


static func charge_mult(kind: int) -> float:
	return GameConfig.WEATHER_CHARGE_MULT[kind]


static func march_mult(kind: int) -> float:
	return GameConfig.WEATHER_MARCH_MULT[kind]


## 불이 붙는 날씨인지 (비·큰비면 안 붙음)
static func fire_ok(kind: int) -> bool:
	return kind != Kind.RAIN and kind != Kind.HEAVY_RAIN
