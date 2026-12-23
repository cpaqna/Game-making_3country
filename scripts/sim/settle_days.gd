class_name SettleDays
extends RefCounted
## 성마다 "월간 결산일"을 정합니다. (2026-12-23 사용자 승인: 매달 계산을 여러 날에 나눔)
##
## [왜 필요한가]
## 예전에는 매달 1일에 전국 백성을 한꺼번에 훑어서 (인구 조사·경험치·출산·유민 …) 화면이 잠깐 멈췄습니다.
## 이제 성마다 결산일(CityData.settle_day)이 달라서, 하루에 몇 곳씩만 결산합니다. 한 성으로 보면 예전처럼 한 달에 한 번입니다.
##
## [정하는 법] 사람이 많은 성부터, 그때까지 맡은 사람이 가장 적은 날에 넣습니다 → 날마다 계산량이 비슷해짐.
##   1일(전국 일: 식량 이송·외교·승진)과 AI 군주가 생각하는 날은 비워 둡니다.
## 옛 3개 성 시험장(점검 도구용)은 모두 1일에 결산합니다 (CityData.settle_day 기본값).


## 게임을 시작할 때 한 번 (World.create_new). 무작위를 쓰지 않으므로 같은 세계면 늘 같은 날
static func assign(world: World) -> void:
	var days: Array[int] = []
	var load_of: Array[int] = []  # 그날 결산할 사람 수
	for d in range(GameConfig.SETTLE_FIRST_DAY, GameConfig.DAYS_PER_MONTH + 1):
		if d != GameConfig.AI_THINK_DAY:
			days.append(d)
			load_of.append(0)
	# 사람 많은 성부터 (같으면 번호가 작은 성부터). 한 군의 현들은 병사를 함께 나누므로 한 덩어리로 같은 날에 넣음 (Commandery)
	var people := {}
	for city in world.cities:
		var key := city.seat if city.seat >= 0 else city.id
		people[key] = int(people.get(key, 0)) + int(city.census.population)
	var order: Array[Vector2i] = []
	for key in people:
		order.append(Vector2i(-int(people[key]), key))
	order.sort()
	for v in order:
		var best := 0
		for i in days.size():
			if load_of[i] < load_of[best]:
				best = i
		for c in world.commanderies.get(v.y, [v.y]):
			world.cities[c].settle_day = days[best]
		load_of[best] += maxi(-v.x, 1)


## 오늘이 결산일인 성들. 게임 첫 달에는 결산하지 않음 (아직 한 달이 지나지 않음)
static func due_today(world: World) -> PackedInt32Array:
	var out := PackedInt32Array()
	if world.today < GameConfig.DAYS_PER_MONTH:
		return out
	var day := world.get_day_of_month()
	for city in world.cities:
		if city.settle_day == day:
			out.append(city.id)
	return out
