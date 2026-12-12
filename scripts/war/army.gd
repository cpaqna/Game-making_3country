class_name Army
extends RefCounted
## 전국 지도 위를 움직이는 군대 하나 (Phase 4-③).
##
## 군대 = 백인단(BattleUnit) 묶음 + 길 위의 위치 + 군량.
## 출정할 때 ArmyBuilder 로 편성한 백인단을 그대로 들고 다니므로, 행군 중에도 사람·체력·병장기가 유지되고
## 길에서 적을 만나면 그 백인단 그대로 전투(Battle)에 들어갑니다.
## 부대원은 PopulationStore.army_id 에 이 군대 번호가 적혀 도시 인구 조사·직업 배분·유민에서 빠집니다.
##
## 위치: path(지나갈 도시 ID 목록)의 leg 번째 도시 → leg+1 번째 도시 사이, progress(0~1) 만큼 간 곳

enum State {
	MARCH,   # 길 위를 걷는 중
	BATTLE,  # 전투 중 (WarBattle 이 진행)
	WAIT,    # 목표 도시에서 다른 전투가 끝나기를 기다리는 중
	DONE,    # 도시로 들어갔거나 전멸 (곧 목록에서 지움)
}
const STATE_NAMES := ["행군", "전투", "대기", "끝"]

enum Mission {
	ATTACK,  # 목표 도시를 공격 (적 도시면 공성전, 내 도시면 들어가 주둔)
	RETURN,  # 싸움에 져서 고향으로 돌아가는 중
}
const MISSION_NAMES := ["공격", "귀환"]

var id := 0
var realm := RealmData.NONE
var home_city := 0
var target_city := 0
var mission := Mission.ATTACK
var state := State.MARCH
var units: Array[BattleUnit] = []
## 지나갈 도시 ID 목록 (처음 = 출발 도시, 끝 = 목적지)
var path: Array[int] = []
var leg := 0
var progress := 0.0
## 어제의 길 위 위치 (마주침 판정: 서로 지나쳤는지)
var prev_road_t := 0.0
## 들고 다니는 군량
var food := 0.0
## 이름표. 예) "조조군 진류 출진"
var label := ""


## 살아 있는 부대원 수
func alive_count() -> int:
	var n := 0
	for u in units:
		n += u.alive_count
	return n


## 지금 걷고 있는 길의 두 도시 (도착했으면 둘 다 같은 도시)
func from_city() -> int:
	return path[leg]


func to_city() -> int:
	return path[mini(leg + 1, path.size() - 1)]


func is_on_road() -> bool:
	return leg < path.size() - 1


## 전국 지도 위 위치
func world_pos(world: World) -> Vector2:
	var a := world.cities[from_city()].world_pos
	var b := world.cities[to_city()].world_pos
	return a.lerp(b, progress)


## 길 위 위치를 "번호가 작은 도시 → 큰 도시" 방향 0~1 로 (마주침 판정용. 두 군대가 같은 기준으로 비교)
func road_t() -> float:
	return progress if from_city() < to_city() else 1.0 - progress


## 길 하나를 나타내는 열쇠 (방향 상관없이 같은 값)
func road_key() -> Vector2i:
	return Vector2i(mini(from_city(), to_city()), maxi(from_city(), to_city()))


## 모든 부대원 ID (살아 있는 사람만)
func member_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for u in units:
		for i in u.members.size():
			if u.alive[i] == 1:
				out.append(u.members[i])
	return out


## 하루 군량 소비량
func daily_food() -> float:
	return alive_count() * GameConfig.FOOD_PER_PERSON_PER_DAY * GameConfig.MARCH_FOOD_MULTIPLIER


## 전투·자연사로 죽은 사람과 포로로 빠진 사람을 부대에서 정리하고, 빈 부대를 지움.
## (부대 안의 배열을 살아 있는 사람만 남기도록 새로 만듦)
func compact(store: PopulationStore) -> void:
	var kept: Array[BattleUnit] = []
	for u in units:
		var keep := PackedInt32Array()
		for i in u.members.size():
			var pid := u.members[i]
			if u.alive[i] == 1 and store.alive[pid] == 1 and store.army_id[pid] == id:
				keep.append(i)
		if keep.is_empty():
			continue
		var commander_pid := u.commander_id()
		var members := PackedInt32Array()
		var hp := PackedFloat32Array()
		var alive := PackedByteArray()
		var weapon := PackedByteArray()
		var armor := PackedByteArray()
		for i in keep:
			members.append(u.members[i])
			hp.append(u.hp[i])
			alive.append(1)
			weapon.append(u.weapon[i] if i < u.weapon.size() else 0)
			armor.append(u.armor[i] if i < u.armor.size() else 0)
		u.members = members
		u.hp = hp
		u.alive = alive
		u.weapon = weapon
		u.armor = armor
		u.hits = PackedInt32Array()
		u.hits.resize(members.size())
		u.alive_count = members.size()
		u.commander = maxi(members.find(commander_pid), 0)
		kept.append(u)
	units = kept
