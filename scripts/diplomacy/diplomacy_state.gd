class_name DiplomacyState
extends RefCounted
## 외교 상황 전체 (World.diplomacy, Phase 4-⑥). 그릇과 간단한 조회만 합니다.
## 규칙은 Alliances(동맹·신의), Prisoners(포로), Trade(물자 교환), AiDiplomacy(상대의 판단)에 있습니다.
## 세력의 신의는 RealmData.trust 에 있습니다.

## 동맹 목록. 사전: a, b (세력 ID, a < b), until (끝나는 날), since (맺은 날)
var alliances: Array[Dictionary] = []
## 원한: "배신당한 세력:배신한 세력" → 날짜. 배신당한 세력은 다시는 그 세력과 동맹하지 않음
var grudges: Dictionary = {}
## 최근에 싸운 날: "작은 세력 ID:큰 세력 ID" → 마지막으로 싸운 날 (공성·야전·점령). 상단 교역을 끊는 데 씀
var last_war: Dictionary = {}
## 포로 목록. 사전: pid (사람 ID), origin (원래 세력), captor (붙잡은 세력), rank (붙잡히기 전 계급), day
var prisoners: Array[Dictionary] = []


## 두 세력이 동맹인지
func allied(a: int, b: int) -> bool:
	return find_alliance(a, b) != null


func find_alliance(a: int, b: int) -> Variant:
	if a == b or a < 0 or b < 0:
		return null
	var lo := mini(a, b)
	var hi := maxi(a, b)
	for al in alliances:
		if int(al.a) == lo and int(al.b) == hi:
			return al
	return null


## 같은 세력이거나 동맹 (서로 싸우지 않고, 시야·정보를 나눔)
func friendly(a: int, b: int) -> bool:
	return a == b or allied(a, b)


## victim 이 traitor 에게 원한이 있는지
func has_grudge(victim: int, traitor: int) -> bool:
	return grudges.has("%d:%d" % [victim, traitor])


## a 와 b 가 오늘 싸웠다고 적음 (WarSystem 이 공성·야전·점령 때 부름). 주인 없는 도시는 적지 않음
func mark_war(a: int, b: int, day: int) -> void:
	if a == b or a < 0 or b < 0:
		return
	last_war["%d:%d" % [mini(a, b), maxi(a, b)]] = day


## a 와 b 가 마지막으로 싸운 날 (싸운 적 없으면 아주 옛날)
func last_war_day(a: int, b: int) -> int:
	return int(last_war.get("%d:%d" % [mini(a, b), maxi(a, b)], -1000000))
