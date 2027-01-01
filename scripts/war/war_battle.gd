class_name WarBattle
extends RefCounted
## 전국 지도 위에서 벌어지는 전투 하나 (Phase 4-③). 전투 엔진(Battle/SiegeBattle)에 "어디서, 누구 군대끼리"를 붙인 것.
##
## - 야전(FIELD): 길 위에서 두 군대가 마주친 자리. armies = [0쪽 군대, 1쪽 군대]
## - 공성전(SIEGE): 군대가 적 도시에 닿은 자리. armies = [공격 군대], 수비는 그 도시 병사
## 전투는 하루에 GameConfig.BATTLE_TICKS_PER_DAY 틱씩, 화면을 보든 안 보든 똑같이 진행됩니다.

enum Kind { FIELD, SIEGE }

var kind := Kind.FIELD
var battle: Battle
var armies: Array[Army] = []
## 공성전이면 공격받는 도시 ID, 야전이면 -1
var city := -1
## 전국 지도 위치 (야전 = 마주친 곳, 공성전 = 도시)
var world_pos := Vector2.ZERO
## 수송대 호위와 습격대의 작은 싸움인지 (ConvoyRaids). 플레이어가 끼어도 세상이 전투 속도로 느려지지 않음
var raid := false
## 전투 결과를 군대·도시에 반영했는지
var resolved := false


## 이 전투에 이 세력이 끼어 있는지 (공격·수비 어느 쪽이든)
func involves_realm(world: World, realm_id: int) -> bool:
	for a in armies:
		if a.realm == realm_id:
			return true
	return city >= 0 and world.cities[city].realm == realm_id


## 이 세력이 몇 번 편인지 (0 = 공격·먼저 온 쪽, 1 = 수비·상대, -1 = 관계없음)
func side_of(world: World, realm_id: int) -> int:
	if not armies.is_empty() and armies[0].realm == realm_id:
		return 0
	if kind == Kind.FIELD and armies.size() > 1 and armies[1].realm == realm_id:
		return 1
	if kind == Kind.SIEGE and world.cities[city].realm == realm_id:
		return 1
	return -1


## 화면용 이름. 예) "영천 공성전", "조조군 대 동탁군 야전"
func title(world: World) -> String:
	if kind == Kind.SIEGE:
		return "%s 공성전" % world.cities[city].name
	if raid:
		return "%s 수송대를 덮친 %s" % [Realms.realm_name(world, armies[0].realm), armies[1].label]
	return "%s 대 %s 야전" % [Realms.realm_name(world, armies[0].realm), Realms.realm_name(world, armies[1].realm)]
