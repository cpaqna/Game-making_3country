class_name MoverReport
extends RefCounted
## 이 파일이 하는 일: 지도의 군대 깃발·수송대·집결하는 병사·적 목격 느낌표에 커서를 대면 보일 내용을 만듭니다.
## (사용자 요청 2027-01-02, 화면 전용. 모양은 MoverTip)
##
## 내용 하나 = {"title": 제목, "color": 세력 색, "rows": [[이름, 값, 색조], ...], "note": 덧붙임 말}
## 내 군대는 모두 보이고, 남의 군대는 밖에서 눈에 보이는 것(수, 병종, 수레, 어느 쪽으로 가는지)만 보입니다.

const S := preload("res://scripts/view/report_style.gd")


static func army(world: World, a: Army) -> Dictionary:
	if a.is_convoy():
		return _convoy(world, a)
	var own := a.realm == world.player_realm
	var rows := [["병사", "%s명%s" % [S.comma(a.alive_count()), _kinds(a)]]]
	if not own:
		rows.append(["하는 일", _deed(world, a)])
		if a.is_on_road() and a.state == Army.State.MARCH:
			rows.append(["가는 쪽", "%s 쪽" % world.cities[a.to_city()].name])
		_carried(a, rows)
		return _tip(world, a, rows, "밖에서 보이는 것만 압니다. 군량과 사기는 알 수 없습니다.")
	var chief := _chief(world, a)
	if chief >= 0:
		rows.append(["지휘", "%s · 통솔 %d" % [world.store.names[chief], int(world.store.leadership[chief])]])
	rows.append(["하는 일", _deed(world, a)])
	if a.state == Army.State.MUSTER:
		rows.append(["집결", "%d일 뒤 떠남" % maxi(a.muster_until - world.today, 0)])
	if a.is_on_road() and a.state in [Army.State.MARCH, Army.State.MUSTER]:
		var left := SupplyRequest.days_left(world, a) + maxi(a.muster_until - world.today, 0)
		rows.append(["도착", "%s, 약 %s일 뒤" % [world.cities[a.path[-1]].name, S.days(left)]])
	rows.append(["군량", "%d일분" % int(a.food_days()), S.low(a.food_days(), 3, 7)])
	rows.append(["사기", str(int(a.avg_morale())), S.low(a.avg_morale(), 30, 50)])
	_carried(a, rows)
	return _tip(world, a, rows, SupplyReport.coming_text(world, a))


static func _convoy(world: World, a: Army) -> Dictionary:
	var own := a.realm == world.player_realm
	var rows := [["수송", "배 %d척" % a.boats if a.boats > 0 else "수레 %d대" % a.carts]]
	rows.append(["호위", "%s명" % S.comma(a.alive_count()) if a.alive_count() > 0 else "없음"])
	if not own:
		rows.append(["짐", "실었음" if a.cargo > 0.0 else "비었음"])
		if a.is_on_road():
			rows.append(["가는 쪽", "%s 쪽" % world.cities[a.to_city()].name])
		return _tip(world, a, rows, "")
	rows.append(["짐", "식량 %s" % S.comma(int(a.cargo)) if a.cargo > 0.0 else "비었음"])
	var to := world.war.find_army(a.supply_for) if a.supply_for >= 0 else null
	if a.mission == Army.Mission.SUPPLY and to != null:
		rows.append(["받는 쪽", to.label])
		rows.append(["도착", SupplyReport.when("", SupplyRequest.eta(world, a, to)).strip_edges()])
	else:
		rows.append(["돌아가는 곳" if a.mission == Army.Mission.RETURN else "가는 곳", world.cities[a.path[-1]].name])
		rows.append(["도착", "약 %s일 뒤" % S.days(SupplyRequest.days_left(world, a))])
	return _tip(world, a, rows, "")


## 집결지로 걸어오는 한 현의 병사들
static func muster(world: World, a: Army, part: Dictionary) -> Dictionary:
	return {"title": "집결하러 가는 병사", "color": Realms.realm_color(world, a.realm), "note": "", "rows": [
		["병사", "%s명" % S.comma(int(part.count))],
		["떠난 성", world.cities[int(part.city)].name],
		["모이는 곳", "%s, %d일 뒤" % [world.cities[a.path[0]].name, maxi(int(part.arrive) - world.today, 0)]]]}


## 백성이 알려 온 적의 자리 (FarmerWatch): 본 날의 자리이므로 그 뒤로는 모름
static func sighting(world: World, r: Dictionary) -> Dictionary:
	var ago := world.today - int(r.seen_day)
	var text := str(r.text)
	var cut := text.find(": ")
	var foe := int(r.get("foe", RealmData.NONE))
	return {"title": "적 목격 · %s" % Realms.realm_name(world, foe), "color": Realms.realm_color(world, foe), "rows": [
		["알린 곳", "%s 백성" % world.cities[int(r.city)].name],
		["본 것", text if cut < 0 else text.substr(cut + 2)],
		["본 날", "오늘" if ago <= 0 else "%d일 전" % ago]],
		"note": "그때 본 자리입니다. 지금은 다른 곳으로 옮겨 갔을 수 있습니다."}


static func _tip(world: World, a: Army, rows: Array, note: String) -> Dictionary:
	return {"title": a.label, "color": Realms.realm_color(world, a.realm), "rows": rows, "note": note}


## "낙양으로 공격하러 감" 처럼 지금 하는 일
static func _deed(world: World, a: Army) -> String:
	var goal := world.cities[a.target_city]
	match a.state:
		Army.State.BLOCKADE:
			return "%s 포위" % world.cities[a.anchor_city()].name
		Army.State.CAMP:
			return "영채 수비"
		Army.State.WAIT:
			return "%s에서 대기" % world.cities[a.anchor_city()].name
	if a.mission == Army.Mission.RETURN:
		return "돌아가는 중"
	if a.realm != world.player_realm:
		return "행군" if a.state == Army.State.MARCH else "병사를 모으는 중"
	if goal.realm == a.realm:
		return "%s에 병력 이동" % goal.name
	return "%s 공격" % goal.name


## " (창병 300 · 궁병 100)". 한 병종뿐이어도 적음
static func _kinds(a: Army) -> String:
	var n := {}
	for u in a.units:
		var k := "기병" if u.cavalry else u.kind_name()
		n[k] = int(n.get(k, 0)) + u.alive_count
	var parts := PackedStringArray()
	for k: String in n:
		if n[k] > 0:
			parts.append("%s %s" % [k, S.comma(n[k])])
	return "" if parts.is_empty() else " (%s)" % " · ".join(parts)


static func _carried(a: Army, rows: Array) -> void:
	var parts := PackedStringArray()
	if a.carts > 0:
		parts.append("수레 %d대" % a.carts)
	if a.hauled_carts > 0:
		parts.append("빼앗은 수레 %d대" % a.hauled_carts)
	if a.boats > 0 and a.aboard:
		parts.append("배 %d척" % a.boats)
	if not parts.is_empty():
		rows.append(["치중대", " · ".join(parts)])


## 이 군대의 으뜸 지휘관 (장군, 작은 군대면 천인장·백부장). 없으면 -1
static func _chief(world: World, a: Army) -> int:
	for g in BattleCommand.organize(world.store, a.units):
		if g.leader >= 0:
			return g.leader
	return a.units[0].commander_id() if not a.units.is_empty() else -1
