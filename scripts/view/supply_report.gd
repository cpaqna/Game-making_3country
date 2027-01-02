class_name SupplyReport
extends RefCounted
## 이 파일이 하는 일: 군대로 오고 있는 수레대를 화면 글로 만듭니다 (전쟁 탭·추가 수레대 창·지도, 2027-01-02). 읽기만 합니다.


## "수레대 2개 오는 중 · 군량 18일분 · 첫 도착 3일 뒤". 없으면 빈 글자
static func coming_text(world: World, army: Army) -> String:
	var list := SupplyRequest.incoming(world, army)
	if list.is_empty():
		return ""
	var food := 0.0
	var first := INF
	for c in list:
		food += c.cargo
		first = minf(first, SupplyRequest.eta(world, c, army))
	return "수레대 %d개 오는 중 · 군량 %d일분 · %s" % [list.size(), int(food / maxf(army.daily_food(), 0.001)), when("첫 도착", first)]


## 수송대의 짐: "식량 1,200" / "말 30필" / "배 5척"
static func load_text(convoy: Army) -> String:
	return "식량 %s" % ReportStyle.comma(int(convoy.cargo)) if convoy.cargo > 0.0 else Transport.load_text(convoy)


static func when(what: String, days: float) -> String:
	if days == INF:
		return "길이 막힘"
	return "%s %s" % [what, "오늘내일" if days <= 1.0 else "%d일 뒤" % ceili(days)]


## 지도의 수송대 이름표: 무엇을 얼마나, 며칠 뒤 닿는지 (내 것만 도착일)
static func label(world: World, convoy: Army) -> String:
	var text := "%s %d" % ["배" if convoy.boats > 0 else "수레대", convoy.boats if convoy.boats > 0 else convoy.carts]
	if convoy.alive_count() > 0:
		text += " · 호위 %d" % convoy.alive_count()
	if convoy.herd > 0:
		text = text.replace("수레대 0", "말 %d필" % convoy.herd)
	elif not convoy.has_load():
		return text + " (빈 수레)" if convoy.boats <= 0 else text + " (빈 배)"
	if convoy.ferry:
		text += " (빈 배 옮김)"
	if convoy.realm == world.player_realm:
		text += " · %d일 뒤" % maxi(ceili(SupplyRequest.days_left(world, convoy)), 1)
	return text
