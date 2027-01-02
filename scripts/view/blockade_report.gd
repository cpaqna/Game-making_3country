class_name BlockadeReport
extends RefCounted
## 전쟁 탭의 "포위 중인 성" 내용 조각 (2026-12-19 포위전). 화면 전용: World 를 읽기만 합니다.
##
## 카드 하나 = 포위 하나: 둘러싼 세력·병력·며칠째, 성안 병사·남은 식량(아는 성만)·성이 떨어질 압력·구원군 소식.
## 내가 둘러싼 포위에는 [강습]·[포위 풀기] 버튼을 붙입니다 (누르면 WarPanel 이 Blockades 에 요청).
##   버튼 이름: "k도시ID" = 강습, "l도시ID" = 포위 풀기, "o도시ID" = 출격 (내 성이 포위당했을 때)

const S := preload("res://scripts/view/report_style.gd")


## 이 포위를 내가 알 수 있는지: 내가 둘러쌌거나, 내 성이거나, 시야 안의 군대
static func seen(world: World, b: Blockade) -> bool:
	var me := world.player_realm
	return b.realm == me or world.cities[b.city].realm == me \
			or b.armies.any(func(a: Army) -> bool: return Vision.sees_army(world, me, a))


## 입체 성 화면 위쪽의 포위 한 줄 (포위가 없거나 모르면 빈 글)
static func line(world: World, city_id: int) -> String:
	var b := world.war.blockade_at(city_id)
	if b == null or not seen(world, b):
		return ""
	return "포위 중 — %s %d명이 둘러쌈 · %d일째 · 함락 압력 %d%%" % [Realms.realm_name(world, b.realm), b.soldiers(),
		b.days(world), int(b.pressure * 100.0)]


## 포위 카드들 (없으면 빈 목록)
static func cards(world: World) -> Array:
	var me := world.player_realm
	var out := []
	for b in world.war.blockades:
		if not seen(world, b):
			continue
		var city := world.cities[b.city]
		var theirs := city.realm == me
		var info := "성안 병사 %d명" % int(city.census.soldiers)
		info += " · 식량 %d일분" % int(city.food_reserve_days()) if theirs or Intel.knows_city(world, me, b.city) else " · 식량은 모름"
		var lines: Array = ["%s %d명이 둘러싼 지 %d일째" % [Realms.realm_name(world, b.realm), b.soldiers(), b.days(world)], info]
		if Blockades.relief_coming(world, b.city):
			lines.append(["구원군이 오고 있습니다", "good" if theirs else "warn"])
		var opt := {"link": "c%d" % b.city, "tip": "함락 압력: 높을수록 성이 항복하거나 안에서 문을 열기 쉽습니다"}
		if b.fighting():
			lines.append(["포위군이 구원군·출격대와 야전 중입니다", "warn"])
		elif b.realm == me:
			opt["actions"] = [{"t": "강습", "link": "k%d" % b.city}, {"t": "포위 풀기", "link": "l%d" % b.city}]
		elif theirs:
			var problem := BlockadeBattles.sally_problem(world, b)
			if problem == "":
				opt["actions"] = [{"t": "출격 %d명" % BlockadeBattles.sally_count(world, b), "link": "o%d" % b.city,
						"tip": "성안 병사 %d%%가 성문을 열고 나가 싸웁니다" % int(GameConfig.SALLY_SHARE * 100.0)}]
			else:
				lines.append(["출격 못 함: " + problem, "warn"])
		out.append(S.card(Realms.realm_color(world, b.realm), city.name, "압력 %d%%" % int(b.pressure * 100.0), lines, opt.merged({"mark": Realms.realm_mark(world, b.realm)})))
	return out
