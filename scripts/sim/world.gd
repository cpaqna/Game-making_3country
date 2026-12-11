class_name World
extends RefCounted
## 게임 세계 전체의 "데이터"를 담는 그릇입니다.
##
## - store: 모든 사람 (PopulationStore)
## - cities: 모든 도시 (CityData 배열, 배열 번호 = 도시 ID)
## - today: 오늘 날짜 (게임 시작일 = 0, 하루 지날 때마다 1 증가)
##
## 화면(View) 코드는 World 를 "읽기만" 하고, 값을 바꾸는 일은 sim 폴더의 시스템들이 합니다.

var store := PopulationStore.new()
var cities: Array[CityData] = []
var today := 0
## 모든 무작위 계산은 이 rng 하나를 씁니다. 같은 seed 면 언제나 같은 결과가 나옵니다.
var rng := RandomNumberGenerator.new()


## 새 게임 세계를 만듭니다. seed 가 같으면 똑같은 9만 명이 만들어집니다.
static func create_new(seed: int) -> World:
	var w := World.new()
	w.rng.seed = seed
	w.cities = DataLoader.load_cities()
	PopulationGenerator.generate(w)
	return w


func get_year() -> int:
	return GameConfig.START_YEAR + today / GameConfig.DAYS_PER_YEAR


func get_month() -> int:
	return (today % GameConfig.DAYS_PER_YEAR) / GameConfig.DAYS_PER_MONTH + 1


func get_day_of_month() -> int:
	return today % GameConfig.DAYS_PER_MONTH + 1


## 화면 표시용 날짜 글자. 예) "190년 3월 12일"
func date_text() -> String:
	return "%d년 %d월 %d일" % [get_year(), get_month(), get_day_of_month()]
