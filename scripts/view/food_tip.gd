class_name FoodTip
extends RefCounted
## 이 파일이 하는 일: 식량에 커서를 올리면 뜨는 "왜 늘고 줄었나" 글을 만듭니다. (사용자 요청 2027-01-02, 화면 전용)
## 모양은 LedgerTip 의 규칙(탭 = 칸)을 따르고, 숫자는 식량 장부 FoodBook 에서 읽습니다.

const S := preload("res://scripts/view/report_style.gd")


## 성 하나의 군주 식량
static func city(world: World, c: CityData) -> String:
	var out := _ledger("%s 군주 식량 %s" % [c.name, S.comma(int(c.food))], FoodBook.sum(world, [c.id]))
	return out + "\n지금처럼 쓰면 쌓인 것만으로 %s일. 창고에는 %s까지 들어가고 넘치면 조금씩 썩습니다." % [
		S.comma(int(c.food_reserve_days())), S.short(float(c.facilities.get("food_capacity", 0.0)))]


## 함께 병사를 모으는 묶음 (내정 창)
static func group(world: World, city_id: int) -> String:
	var ids := Commandery.group(world, city_id)
	var title := world.cities[city_id].name + (" 등 %d곳" % ids.size() if ids.size() > 1 else "")
	return _ledger("%s 군주 식량 %s" % [title, S.comma(int(Commandery.food(world, city_id)))], FoodBook.sum(world, ids)) \
			+ "\n하루 칸은 지금의 세율, 병사 수, 녹봉, 말로 셈한 값이라 여기서 바꾸면 바로 달라집니다."


## 세력 전체
static func realm(world: World, realm_id: int) -> String:
	var ids := Realms.cities_of(world, realm_id)
	return _ledger("%s 군주 식량 %s" % [Realms.realm_name(world, realm_id), S.short(Realms.totals(world, realm_id).food)], FoodBook.sum(world, ids)) \
			+ "\n성 %d곳의 합계입니다. 성끼리 보낸 식량은 닿기 전까지 길 위에 있고, 짐꾼이 먹은 만큼 덜 닿습니다." % ids.size()


## 백성 곡식 (치안): 하루치만
static func civil(c: CityData) -> String:
	var d := c.daily
	var eaten := float(d.get("civil_need", 0.0))
	var got := [["세금 내고 남은 수확", float(d.get("civil_taxed", 0.0))], ["목축지 소출", float(d.get("pasture", 0.0))],
		["장부에 없는 백성의 몫", float(d.get("civil_hidden", 0.0))], ["포위 중 성 창고 배급", -c.food_day[FoodBook.Why.RATION]]]
	var out := "%s 백성 곡식 %s (%s일분)\n#까닭\t하루" % [c.name, S.comma(int(c.civil_food)), S.comma(int(CivilGranary.days(c)))]
	var net := -eaten
	for g: Array in got:
		net += g[1]
		if g[1] >= 0.5:
			out += "\n%s\t%s" % [g[0], S.signed(g[1])]
	out += "\n백성이 먹음\t%s\n=합계\t%s" % [S.signed(-eaten), S.signed(net)]
	if net > 0.0 and c.civil_food >= float(c.facilities.get("home_food_capacity", INF)) - 1.0:
		out += "\n집집의 곳간이 가득 차서 더는 쌓이지 않습니다."
	return out + "\n백성 곡식이 많을수록 치안이 높습니다. 내정 창의 징발과 풀기, 구휼로도 오르내립니다."


## 까닭마다 한 줄: 하루 · 이번 달 · 지난달. 모두 0인 까닭은 뺌
static func _ledger(title: String, b: Dictionary) -> String:
	var out := title + "\n#까닭\t하루\t이번 달\t지난달"
	for i in FoodBook.NAMES.size():
		if absf(b.day[i]) >= 0.5 or absf(b.month[i]) >= 0.5 or absf(b.last[i]) >= 0.5:
			out += "\n%s\t%s\t%s\t%s" % [FoodBook.NAMES[i], _cell(b.day[i]), _cell(b.month[i]), _cell(b.last[i])]
	return out + "\n=합계\t%s\t%s\t%s" % [S.signed(FoodBook.total(b.day)), S.signed(FoodBook.total(b.month)), S.signed(FoodBook.total(b.last))]


static func _cell(v: float) -> String:
	return "·" if absf(v) < 0.5 else S.signed(v)
