class_name FarmerWatch
extends RefCounted
## 백성의 보고 (Phase 4-⑥)
##
## 성 밖 들판은 성루에서 보이지 않지만(VISION_CITY 는 성루 거리뿐), 들에서 일하는 농민이 적군을 보면
## 성으로 달려와 알립니다. 보고는 달려온 거리만큼 늦게 닿으며(FARMER_RUN_SPEED, 최소 1일),
## 닿을 때 적군은 이미 다른 곳에 있을 수 있습니다. 보고에는 "본 때의 자리"와 대략의 숫자만 담깁니다.
##   - 도시에서 FARMER_WATCH_RANGE 안 (산 속이면 VISION_MOUNTAIN_FACTOR 배 가까이) 의 적 군대·수송대
##   - 그 도시에 농민이 있어야 함
##   - 이미 내 시야(Vision)에 보이는 적은 보고하지 않음
##   - 같은 군대를 같은 도시가 FARMER_REPORT_COOLDOWN 일 안에 다시 보고하지 않음
## 플레이어 세력만 계산합니다 (AI 군주는 지금은 정보 제한 없이 판단).

const DIRECTION_NAMES := ["동", "남동", "남", "남서", "서", "북서", "북", "북동"]


## 하루 진행 (WarSystem.on_day 가 부름): 새로 본 적을 보고 길에 올리고, 오늘 닿는 보고를 알림
static func daily(world: World) -> void:
	_spot(world, world.player_realm)
	_deliver(world)


static func _spot(world: World, realm: int) -> void:
	var war := world.war
	for a in war.armies:
		if world.diplomacy.friendly(a.realm, realm) or a.state == Army.State.DONE:
			continue
		var pos := a.world_pos(world)
		var reach := GameConfig.FARMER_WATCH_RANGE
		if Vision.in_mountain(pos):
			reach *= GameConfig.VISION_MOUNTAIN_FACTOR
		var seen := false  # Vision 계산은 무거우니 처음 필요할 때 한 번만
		var checked := false
		for c in world.cities:
			if c.realm != realm or c.census.farmers <= 0:
				continue
			var d := c.world_pos.distance_to(pos)
			if d > reach:
				continue
			var key := "%d:%d" % [a.id, c.id]
			if world.today - int(war.last_sighting.get(key, -100000)) < GameConfig.FARMER_REPORT_COOLDOWN:
				continue
			if not checked:
				checked = true
				seen = Vision.sees(world, realm, pos)
			if seen:
				break
			war.last_sighting[key] = world.today
			war.pending_reports.append({
				"day": world.today + maxi(ceili(d / GameConfig.FARMER_RUN_SPEED), 1),
				"city": c.id, "realm": realm, "pos": pos, "seen_day": world.today,
				"text": _report_text(world, a, c, pos)})


## 오늘 닿는 보고를 소식에 올리고 reports 로 옮김
static func _deliver(world: World) -> void:
	var war := world.war
	var keep: Array[Dictionary] = []
	for r in war.pending_reports:
		if int(r.day) > world.today:
			keep.append(r)
			continue
		if int(r.realm) != world.player_realm:
			continue  # 그사이 플레이어 세력을 바꿨으면 버림
		war.reports.push_front(r)
		war.report_serial += 1
		war.add_log(world, r.text)
	war.pending_reports = keep
	# 오래된 보고는 지도에서 내림
	war.reports = war.reports.filter(func(r: Dictionary) -> bool:
		return world.today - int(r.day) < GameConfig.REPORT_MARK_DAYS)
	# 지난 기록 정리 (기억할 필요가 없어진 것)
	for key in war.last_sighting.keys():
		if world.today - int(war.last_sighting[key]) >= GameConfig.FARMER_REPORT_COOLDOWN:
			war.last_sighting.erase(key)


## 예) "진류 백성의 보고: 북동쪽 반나절 거리에 원소군 약 3천 (어제 봄)"
static func _report_text(world: World, a: Army, c: CityData, pos: Vector2) -> String:
	var what: String
	if a.is_convoy():
		what = "보급 수레 행렬"
	else:
		what = "군사 %s" % Intel.rough_count(a.alive_count())
	var days := c.world_pos.distance_to(pos) / GameConfig.MAP_UNITS_PER_MARCH_DAY
	var far := "성 바로 앞" if days < 0.25 else ("반나절 거리" if days < 0.75 else "약 %d일 거리" % maxi(int(round(days)), 1))
	return "%s 백성의 보고: %s쪽 %s에 %s %s" % [c.name, direction(c.world_pos, pos), far,
			Realms.realm_name(world, a.realm), what]


## from 에서 to 쪽 방향 (8방위, 지도 위쪽 = 북)
static func direction(from: Vector2, to: Vector2) -> String:
	var ang := (to - from).angle()  # 오른쪽 = 0, 아래쪽 = +90도
	var i := posmod(int(round(ang / (PI / 4.0))), 8)
	return DIRECTION_NAMES[i]
