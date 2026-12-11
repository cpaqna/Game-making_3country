class_name CityData
extends RefCounted
## 도시(성) 하나의 상태를 담는 데이터입니다.
##
## 사람 목록은 여기 두지 않습니다. 사람은 모두 PopulationStore 에 있고,
## 각 사람의 city_id 로 어느 도시에 사는지 구분합니다.
## (이렇게 해야 이주할 때 city_id 숫자 하나만 바꾸면 됩니다.)

var id := 0
var name := ""
var description := ""

# 물자 3종 (설계서 3-B)
var food := 0.0     # 식량: 1인당 하루 1단위 소비
var goods := 0.0    # 군수물자: 병장기·공성병기·토낭 제작
var gold := 0.0     # 재화(금): 급여·외교·첩보 비용

# 도시 상태 지표 (0~100)
var security := 50.0   # 치안: 결혼·출산·유민 발생에 영향
var education := 0.0   # 학당 교화도: 14세 성인 발현 시 능력치·인재 출현 보정

## 인접 도시 ID 목록 (유민이 이동할 수 있는 곳)
var neighbors: Array[int] = []

## 시작 인구 수 (초기 생성에만 사용)
var start_population := 0
## 성인 중 직업 비율 (초기 생성에만 사용). 키: soldier, laborer, artisan, refugee
var start_role_ratio: Dictionary = {}


## cities.json 의 도시 한 개 항목(Dictionary)으로부터 CityData 를 만듭니다.
static func from_dict(d: Dictionary) -> CityData:
	var c := CityData.new()
	c.id = int(d.get("id", 0))
	c.name = str(d.get("name", "이름없음"))
	c.description = str(d.get("description", ""))
	c.food = float(d.get("food", 0))
	c.goods = float(d.get("goods", 0))
	c.gold = float(d.get("gold", 0))
	c.security = float(d.get("security", 50))
	c.education = float(d.get("education", 0))
	for n in d.get("neighbors", []):
		c.neighbors.append(int(n))
	c.start_population = int(d.get("population", 0))
	c.start_role_ratio = d.get("role_ratio", {})
	return c
