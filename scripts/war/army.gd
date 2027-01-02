class_name Army
extends RefCounted
## 전국 지도 위를 움직이는 군대 하나 (Phase 4-③).
##
## 군대 = 백인단(BattleUnit) 묶음 + 길 위의 위치 + 군량.
## 출정할 때 ArmyBuilder 로 편성한 백인단을 그대로 들고 다니므로, 행군 중에도 사람·체력·말이 유지되고
## 길에서 적을 만나면 그 백인단 그대로 전투(Battle)에 들어갑니다.
## 부대원은 PopulationStore.army_id 에 이 군대 번호가 적혀 도시 인구 조사·직업 배분·유민에서 빠집니다.
##
## 위치: path(지나갈 도시 ID 목록)의 leg 번째 도시 → leg+1 번째 도시 사이, progress(0~1) 만큼 간 곳
##
## 보급 (Phase 4-⑤): 군대는 치중대(소 수레 carts 대 + 수송인 crew)를 데리고 다닐 수 있습니다.
##   수레가 있으면 행군 속도가 수레 속도(CART_SPEED_FACTOR)로 묶입니다. 수송인은 싸우지 않고 먹기만 합니다.
##   기병 백인단(BattleUnit.cavalry)은 말을 데리고 다니고(말도 군량을 먹음), 수레 없이 모두 기병이면 더 빨리 걷습니다.
##   수송대(kind = CONVOY)는 병사 없이 수레·수송인·실어 나를 군량(cargo)만 있는 같은 Army 입니다.

enum State {
	MARCH,   # 길 위를 걷는 중
	BATTLE,  # 전투 중 (WarBattle 이 진행)
	WAIT,    # 목표 도시에서 다른 전투가 끝나기를 기다리는 중
	DONE,    # 도시로 들어갔거나 전멸 (곧 목록에서 지움)
	CAMP,    # 영채를 지키며 길 위에 머무는 중 (Phase 4-⑤ 영채 수비대)
	BLOCKADE,  # 적 성을 둘러싸고 굶기는 중 (Blockades, 2026-12-19 포위전)
	MUSTER,  # 여러 현의 병사가 집결지로 걸어오는 중 (Muster, 2026-12-23)
}
const STATE_NAMES := ["행군", "전투", "대기", "끝", "영채 수비", "포위", "집결"]

enum Mission {
	ATTACK,  # 목표 도시를 공격 (적 도시면 공성전, 내 도시면 들어가 주둔)
	RETURN,  # 싸움에 져서(또는 수송을 마치고) 고향으로 돌아가는 중
	SUPPLY,  # 수송대: supply_for 군대(또는 supply_depot 영채)에게 군량을 가져가는 중
	GUARD,   # 영채 수비대: guard_of 영채를 지킴
}
const MISSION_NAMES := ["공격", "귀환", "수송", "수비"]

## 적 수송대를 덮쳤을 때 어떻게 할지 (Phase 4-⑤)
enum RaidPolicy {
	HAUL,  # 수레째 끌고 감: 군량을 모두 차지하지만 수레 때문에 느려지고, 쫓아온 적에게 지면 되찾김
	SKIM,  # 일부만 챙김: 병사가 들 수 있는 만큼만 갖고 나머지는 불태움 (빠르게 빠짐)
	BURN,  # 모두 불태움: 아무것도 갖지 않고 바로 빠짐
}
const RAID_POLICY_NAMES := ["수레째 끌고 감", "일부만 챙기고 불태움", "모두 불태움"]

enum Kind {
	FIELD,   # 싸우는 군대 (백인단 + 치중대)
	CONVOY,  # 수송대 (수레 + 수송인 + 실어 나르는 군량)
}

var id := 0
var realm := RealmData.NONE
var home_city := 0
## 고향을 떠난 날 (RoleAllocator: 막 떠난 군대의 자리는 바로 메우지 않음)
var left_on := 0
var target_city := 0
## 집결 중(State.MUSTER)일 때: 다 모이는 날, 걸어오는 현 병사들 [{"city", "count", "from": 떠난 날, "arrive": 닿는 날}]
var muster_until := 0
var contingents: Array[Dictionary] = []
var mission := Mission.ATTACK
## 도착하면 포위하지 않고 바로 강습할지 (기본은 포위, Blockades)
var assault_on_arrival := false
## 포위된 성에서 잠깐 나와 싸우는 출격대인지 (싸움이 끝나면 성으로 돌아감, BlockadeBattles)
var sally := false
var state := State.MARCH
var units: Array[BattleUnit] = []
## 지나갈 도시 ID 목록 (처음 = 출발 도시, 끝 = 목적지)
var path: Array[int] = []
var leg := 0
var progress := 0.0
## 지난 때(6시간 전)의 길 위 위치 (마주침 판정: 서로 지나쳤는지)
var prev_road_t := 0.0
## 이번 때에 끝까지 지나온 구간들 [떠난 성, 닿은 성, 배인지]. 한 번에 여러 구간을 가면 그 사이에 마주친 적을 찾는 데 씀 (passed, 2027-01-02)
var trail: Array[Vector3i] = []
## 들고 다니는 군량
var food := 0.0
## 이름표. 예) "조조군 진류 출진"
var label := ""
var kind := Kind.FIELD
## 치중대: 소 수레 수와 수송인 ID (수송인도 PopulationStore.army_id 에 이 군대 번호가 적힘)
var carts := 0
var crew := PackedInt32Array()
## 수송대가 실어 나르는 군량 (수송인 자신이 먹을 몫인 food 와 따로)
var cargo := 0.0
## 수송대가 몰고 가는 말 / 배 자체가 보낼 짐인지 (플레이어가 말과 배를 다른 성으로 옮길 때, Transport, 2027-01-02)
var herd := 0
var ferry := false
## 수송대가 군량을 가져다줄 군대 번호 (영채로 가면 -1)
var supply_for := 0
## 수송대가 군량을 가져다줄 영채 번호 (-1 = 영채 아님) / 수비대가 지키는 영채 번호
var supply_depot := -1
## 식량 지원 수송대가 식량을 가져다줄 성 번호 (-1 = 성 지원 아님, ReliefConvoys, 2026-12-22)
var supply_city := -1
## 식량을 넘겨받을 세력 (-1 = 보낸 세력 자신. 외교로 다른 세력에게 보내는 식량이면 그 세력, Treasury.send_food)
var deliver_realm := -1
## 마지막으로 들판에서 싸운 적 군대 번호와 날 (같은 두 군대가 FIELD_REENGAGE_DAYS 안에 길에서 다시 맞붙지 않게, 2026-12-22)
var last_foe := -1
var last_foe_day := -100000
var guard_of := -1
## 수송대가 수레 대신 배를 쓰는지 (물길로만 가는 길일 때)
var boats := 0
## 길 끝이 목적지가 아니라 배·수레를 갈아 싣는 나루인지 (SupplyRoute, ConvoyRelay)
var relay := false
## 병사가 배로 가는 구간 (RiverMarch, 2026-12-25): sail[i] = 1 이면 path 의 i 번째 구간은 뱃길. 비어 있으면 모두 땅의 길
var sail := PackedByteArray()
var port := -1  # 배를 타는 나루
var aboard := false  # 배에 올랐는지 (목적지 나루에 내려 싸우는 동안에도 배가 곁에 있으면 true)
var boats_ready := 0  # 배가 타는 나루에 다 모이는 날
var push_on := -1  # 막는 나루를 차지하며 가는 군대의 마지막 목적지 (-1 = 아님, 사용자 요청 2026-12-26, RiverMarch.go_on)
var rest_until := 0.0  # 배에 타거나 내리느라 이 시각(World.now)까지 움직이지 않음
## 이 군대에 수송대를 보낼 수 없다는 소식을 이미 남겼는지 (같은 소식 반복 방지)
var supply_warned := false
## 군량이 떨어져 가면 수송대를 저절로 부를지 / 군량이 바닥나 간다고 이미 알렸는지 / (수송대) 플레이어가 직접 보냈는지 (SupplyRequest, 2027-01-02)
var auto_supply := true
var food_warned := false
var by_hand := false
## 적 수송대를 덮쳤을 때의 방식
var raid_policy := RaidPolicy.HAUL
## 빼앗아 끌고 가는 적 수레 (병사들이 끌므로 수송인 없음, 행군이 느려짐) / 그 수레로 빼앗은 군량 / 원래 주인 세력
var hauled_carts := 0
var hauled_food := 0.0
var hauled_from := RealmData.NONE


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


## 지금 구간이 병사가 배로 가는 뱃길인지
func sails() -> bool:
	return leg < sail.size() and sail[leg] == 1 and is_on_road()


## 이번 때에 밟은 구간 전부 (다 지난 것 + 지금 있는 것)
func legs_now() -> Array[Vector3i]:
	var out := trail.duplicate()
	if is_on_road():
		out.append(_leg_key())
	return out


func _leg_key() -> Vector3i:
	return Vector3i(from_city(), to_city(), 1 if sails() else 0)


## 지금 구간을 다 가서 다음 성에 닿음
func finish_leg() -> void:
	trail.append(_leg_key())
	leg += 1
	progress = 0.0
	prev_road_t = road_t()


## 두 군대가 이번 때에 같은 길을 마주 걸었고 어느 한쪽이 그 길을 끝까지 지났으면, 가는 사이에 마주친 것
static func passed(a: Army, b: Army) -> bool:
	if a.trail.is_empty() and b.trail.is_empty():
		return false
	var theirs := b.legs_now()
	for e in a.legs_now():
		var back := Vector3i(e.y, e.x, e.z)
		if theirs.has(back) and (a.trail.has(e) or b.trail.has(back)):
			return true
	return false


## 전국 지도 위 위치
func world_pos(world: World) -> Vector2:
	if (sails() or (is_convoy() and boats > 0)) and Waterways.has(world, from_city(), to_city()):
		return Waterways.point_at(world, from_city(), to_city(), progress)  # 배는 강줄기를 따라감
	var a := world.cities[from_city()].world_pos
	var b := world.cities[to_city()].world_pos
	return a.lerp(b, progress)


## 길 위 위치를 "번호가 작은 도시 → 큰 도시" 방향 0~1 로 (마주침 판정용. 두 군대가 같은 기준으로 비교)
func road_t() -> float:
	return progress if from_city() < to_city() else 1.0 - progress


## 길 하나를 나타내는 열쇠 (방향 상관없이 같은 값). 배를 탄 군대는 앞뒤를 뒤집은 값 → 같은 두 성 사이 땅의 길과 구별됨
func road_key() -> Vector2i:
	var k := pair_key()
	return Vector2i(k.y, k.x) if sails() else k


## 지금 구간의 두 성 (땅의 길인지 뱃길인지 가리지 않음)
func pair_key() -> Vector2i:
	return Vector2i(mini(from_city(), to_city()), maxi(from_city(), to_city()))


## 모든 부대원 ID (살아 있는 사람만, 수송인 제외)
func member_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for u in units:
		for i in u.members.size():
			if u.alive[i] == 1:
				out.append(u.members[i])
	return out


## 죽은 수송인을 빼고, 수송인이 줄면 몰 수 없는 수레도 버림
func compact_crew(store: PopulationStore) -> void:
	var keep := PackedInt32Array()
	for pid in crew:
		if store.alive[pid] == 1 and store.army_id[pid] == id:
			keep.append(pid)
	crew = keep
	carts = mini(carts, crew.size() / GameConfig.CART_CREW)
	boats = mini(boats, (crew.size() - carts * GameConfig.CART_CREW) / GameConfig.BOAT_CREW)


## 데리고 다니는 말 수 (기병 백인단들의 말 합)
func horses() -> int:
	var n := 0
	for u in units:
		n += u.horses
	return n


## 기병 부대원 수
func cavalry_count() -> int:
	var n := 0
	for u in units:
		if u.cavalry:
			n += u.alive_count
	return n


## 백인단 평균 사기 (인원 가중)
func avg_morale() -> float:
	var n := 0
	var sum := 0.0
	for u in units:
		sum += u.morale * u.alive_count
		n += u.alive_count
	return sum / maxi(n, 1)


## 하루 군량 소비량 (병사는 행군 배율, 수송인은 평소만큼, 말은 HORSE_FOOD_PER_DAY)
func daily_food() -> float:
	return GameConfig.FOOD_PER_PERSON_PER_DAY * (alive_count() * GameConfig.MARCH_FOOD_MULTIPLIER
			+ crew.size() * GameConfig.CREW_FOOD_MULTIPLIER) + (horses() + herd) * GameConfig.HORSE_FOOD_PER_DAY


## 남은 군량으로 버틸 수 있는 일수
func food_days() -> float:
	return food / maxf(daily_food(), 0.001)


## 행군 속도 배율: 수레(내 치중대든 빼앗은 수레든)가 있으면 수레 속도.
## 수레 없이 모두 기병이면 CAVALRY_MARCH_FACTOR 배 빠름
func speed_factor() -> float:
	if carts > 0 or hauled_carts > 0:
		return GameConfig.CART_SPEED_FACTOR
	if boats > 0 and is_convoy():
		return GameConfig.BOAT_SPEED_FACTOR
	var n := alive_count()
	return GameConfig.CAVALRY_MARCH_FACTOR if n > 0 and cavalry_count() == n else 1.0


func is_convoy() -> bool:
	return kind == Kind.CONVOY


## 건네줄 짐(식량·말·배)을 지닌 수송대인지
func has_load() -> bool:
	return cargo > 0.0 or herd > 0 or ferry


## 수송대가 찾아갈 도시: 길 위면 가고 있는 도시(곧 닿을 곳), 도시에 있으면 그 도시
## (같은 길 위에서 가까워지면 그 자리에서 건넴: Convoys.find_meetings)
func anchor_city() -> int:
	return from_city() if at_city() else to_city()


## 성 앞에 서 있는지: 길 끝이거나, 가던 길 가운데 성에서 포위·대기·전투 중 (배로 가다 막는 나루에 선 군대)
func at_city() -> bool:
	return not is_on_road() or (progress <= 0.0 and (state == State.BLOCKADE or state == State.WAIT or state == State.BATTLE))


## 전투·자연사로 죽은 사람과 포로로 빠진 사람을 부대에서 정리하고, 빈 부대를 지움.
## (부대 안의 배열을 살아 있는 사람만 남기도록 새로 만듦)
func compact(store: PopulationStore) -> void:
	compact_crew(store)
	var kept: Array[BattleUnit] = []
	for u in units:
		var keep := PackedInt32Array()
		for i in u.members.size():
			var pid := u.members[i]
			if u.alive[i] == 1 and store.alive[pid] == 1 and store.army_id[pid] == id:
				keep.append(i)
		if keep.is_empty():
			continue  # 부대원이 모두 사라진 백인단의 말은 흩어져 잃음
		var commander_pid := u.commander_id()
		var members := PackedInt32Array()
		var hp := PackedFloat32Array()
		var alive := PackedByteArray()
		for i in keep:
			members.append(u.members[i])
			hp.append(u.hp[i])
			alive.append(1)
		u.members = members
		u.hp = hp
		u.alive = alive
		u.hits = PackedInt32Array()
		u.hits.resize(members.size())
		u.alive_count = members.size()
		u.commander = maxi(members.find(commander_pid), 0)
		u.chief = u.chief and members.has(commander_pid)
		u.regent = u.regent and members.has(commander_pid)
		kept.append(u)
	units = kept
