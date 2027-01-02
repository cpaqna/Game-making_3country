class_name FoodBook
extends RefCounted
## 이 파일이 하는 일: 군주 식량이 왜 늘고 줄었는지 까닭별로 적는 "식량 장부" (사용자 요청 2027-01-02: 곡식의 +- 요인을 설명해 주는 창)
##
##   - 성마다 어제 하루(CityData.food_day, 화면은 지금 형편으로 셈한 pace 를 씀)·이번 달(food_month)·지난달(food_last)을 까닭(Why) 번호 순서의 배열로 가짐
##   - 군주 식량을 바꾸는 코드는 city.food 를 바로 더하고 빼지 말고 꼭 CityData.move_food(양, 까닭) 을 쓸 것.
##     그래야 까닭별 합이 실제 늘고 준 양과 맞음 (food_book_check 가 봄)
##   - 하루 칸은 날마다 되풀이되는 것(세금·밥·녹봉·말·배급·썩음)만. 출정·말 사기처럼 어쩌다 쓰는 것은 달 칸에만
##   - 적기만 하고 아무 규칙도 이 값을 읽지 않음 → 시뮬레이션 결과는 그대로
## 화면 글은 FoodTip 이 만듭니다.

enum Why { TAX, LEVY, RECEIVED, RETURNED, LOOT,
		SOLDIER_FOOD, SOLDIER_PAY, OFFICIALS, HORSES, RATION, SPOILED, SHORT,
		DISPATCH, ARMY, CONVOY, SENT, GIFT, RELIEF, HORSE_BUY, BOATS, BUILD, WALLS, ROBBED }

## 화면 이름 (Why 와 같은 순서)
const NAMES := ["세금", "백성 곡식 징발", "다른 성에서 받음", "돌아온 군대와 수송대", "적에게서 빼앗음",
		"병사 밥", "병사 녹봉", "문관 밥과 녹봉", "말 먹이", "포위 중 백성 배급", "창고가 넘쳐 썩음", "바닥나서 못 준 몫",
		"출정 채비", "떠난 군대의 군량", "군대에 보낸 보급", "다른 성에 보냄", "다른 세력에 보냄", "백성에게 풂 (구휼)", "말 사기", "배 만들기", "공사", "성벽 일꾼 품삯", "약탈당함"]

## 날마다 되풀이되는 까닭 (Taxation 이 하루에 한 번 적음)
const DAILY := [Why.TAX, Why.SOLDIER_FOOD, Why.SOLDIER_PAY, Why.OFFICIALS, Why.HORSES, Why.RATION, Why.SPOILED, Why.SHORT]


static func empty() -> PackedFloat64Array:
	var a := PackedFloat64Array()
	a.resize(NAMES.size())
	return a


## 매달 1일: 이번 달 칸을 지난달로 넘김
static func roll(world: World) -> void:
	for city in world.cities:
		city.food_last = city.food_month
		city.food_month = empty()


## 주인이 바뀐 성: 옛 주인의 장부는 버림
static func clear(city: CityData) -> void:
	city.food_day = empty()
	city.food_month = empty()
	city.food_last = empty()


## 이 성의 하루 변동, 까닭별: 지금 형편으로 셈한 것 + 어제 나간 포위 배급과 썩은 몫
static func pace(city: CityData) -> PackedFloat64Array:
	var out := Taxation.flow(city)
	for i: int in [Why.RATION, Why.SPOILED]:
		out[i] = city.food_day[i]
	return out


## 여러 성(성 번호 배열)의 장부를 더함. 반환: {"day", "month", "last"} (까닭별 배열)
static func sum(world: World, city_ids: Variant) -> Dictionary:
	var day := empty()
	var month := empty()
	var last := empty()
	for c in city_ids:
		var city := world.cities[c]
		var now := pace(city)
		for i in NAMES.size():
			day[i] += now[i]
			month[i] += city.food_month[i]
			last[i] += city.food_last[i]
	return {"day": day, "month": month, "last": last}


static func total(a: PackedFloat64Array) -> float:
	var t := 0.0
	for v in a:
		t += v
	return t
