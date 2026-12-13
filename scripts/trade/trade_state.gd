class_name TradeState
extends RefCounted
## 교역 상황 전체 (World.trade). 그릇만 합니다. 규칙은 Merchants 에 있습니다.

## 길 위의 상단 목록
var caravans: Array[Caravan] = []
var next_id := 1
## 세력 사이 올해·작년 교역액(금): "작은 세력 ID:큰 세력 ID" → 금. AI 가 동맹을 고를 때 씀 (AiDiplomacy)
var volume_this_year: Dictionary = {}
var volume_last_year: Dictionary = {}


## 두 세력 사이 교역액을 더함 (같은 세력 안 거래는 안 셈)
func add_volume(a: int, b: int, gold: float) -> void:
	if a == b or a < 0 or b < 0:
		return
	var key := "%d:%d" % [mini(a, b), maxi(a, b)]
	volume_this_year[key] = float(volume_this_year.get(key, 0.0)) + gold


## 두 세력 사이 최근 1년쯤의 교역액 (작년 + 올해)
func volume(a: int, b: int) -> float:
	var key := "%d:%d" % [mini(a, b), maxi(a, b)]
	return float(volume_last_year.get(key, 0.0)) + float(volume_this_year.get(key, 0.0))


func roll_year() -> void:
	volume_last_year = volume_this_year
	volume_this_year = {}


## 이 도시에서 나간 상단 수
func count_from(city_id: int) -> int:
	var n := 0
	for c in caravans:
		if c.home_city == city_id and c.leg_state != Caravan.Leg.DONE:
			n += 1
	return n
