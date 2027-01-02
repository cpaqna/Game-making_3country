class_name ArmyPicker
extends RefCounted
## 이 파일이 하는 일: 출정할 병사를 고릅니다. 장교는 병력에 맞는 만큼만 따라갑니다. (사용자 지적 2027-01-02)
##
## "출정 시 1백명 보냈는데, 백인장이 거의 다 가버렸더라"
## 전에는 계급이 높은 사람부터 뽑아서 백 명만 보내도 그 성의 백부장과 십인장이 모두 따라갔음. 지금은
## 1. 지휘관은 부대마다 한 명: 백부장. 백인단이 많아 천인장·장군 자리가 필요한 군대(BattleCommand)에만 그 자리 수만큼 천인장·장군
##    (플레이어가 고른 총지휘·천인장·백부장은 늘 감, OfficerPlan). 그 성의 태수·현령은 다른 사람이 있으면 남음
## 2. 십인장은 열 명에 한 명
## 3. 나머지는 평병사 (무력·통솔이 좋은 사람부터). 평병사가 모자라면 남은 장교를 계급이 낮은 쪽부터 채움
## 들판·성 밖 출격·호위·습격대 모두, 플레이어와 AI 가 똑같은 규칙을 씀.

const Rank := PopulationStore.Rank


## here: 성 번호 → 그 성의 병사 ID 배열, takes: 성 번호 → 뽑을 인원, sizes: 부대마다 인원 (ArmyBuilder.unit_sizes), chosen: 꼭 데려갈 지휘관
static func pick(world: World, here: Dictionary, takes: Dictionary, sizes: PackedInt32Array, chosen: PackedInt32Array) -> Array[int]:
	var store := world.store
	var governors := {}
	var left := {}   # 성마다 더 뽑을 수 있는 인원
	var ranks := {}  # 계급 → 사람들
	for r in [Rank.COMMONER, Rank.SQUAD_LEADER, Rank.CENTURION, Rank.CHILIARCH, Rank.GENERAL]:
		ranks[r] = [] as Array[int]
	var out: Array[int] = []
	for c in here:
		left[c] = mini(int(takes[c]), here[c].size())
		governors[world.cities[c].governor] = true
		for id: int in here[c]:
			if left[c] > 0 and chosen.has(id):
				out.append(id)
				left[c] -= 1
			else:
				ranks[store.rank[id] if ranks.has(store.rank[id]) else Rank.COMMONER].append(id)
	for r in ranks:
		ranks[r].sort_custom(func(a: int, b: int) -> bool: return _before(store, governors, a, b))
	var need := posts(sizes)
	for id in out:  # 고른 사람마다 제 계급의 자리 하나를 채움 (그런 자리가 없으면 남은 자리 중 낮은 것)
		var open := [Rank.GENERAL, Rank.CHILIARCH, Rank.CENTURION].filter(func(k: int) -> bool: return need[k] > 0)
		var fit := open.filter(func(k: int) -> bool: return k <= store.rank[id])
		if not open.is_empty():
			need[fit[0] if not fit.is_empty() else open[-1]] -= 1
	for r in [Rank.GENERAL, Rank.CHILIARCH, Rank.CENTURION, Rank.SQUAD_LEADER]:
		need[r] -= _take(store, ranks[r], need[r], left, out)
		if need[r] > 0 and r == Rank.GENERAL or need[r] > 0 and r == Rank.CHILIARCH:
			need[r - 1] += need[r]  # 그 계급이 모자라면 백인단은 아래 계급이 이끎 (자리는 빔)
	var total := 0
	for c in left:
		total += left[c]
	for r in [Rank.COMMONER, Rank.SQUAD_LEADER, Rank.CENTURION, Rank.CHILIARCH, Rank.GENERAL]:
		if total <= 0:
			break
		total -= _take(store, ranks[r], total, left, out)
	return out


## 이 편성에 필요한 사람 수 (계급 → 명). 천인장·장군도 백인단 하나씩을 이끄므로 지휘관을 모두 더하면 부대 수
static func posts(sizes: PackedInt32Array) -> Dictionary:
	var n := sizes.size()
	var squads := 0
	for s in sizes:
		squads += ceili(float(s) / GameConfig.SQUAD_SIZE)
	var generals := ceili(float(n) / GameConfig.COMMAND_CORPS_COMPANIES) if n > GameConfig.COMMAND_CORPS_NEEDS else 0
	var chiliarchs := ceili(float(n) / GameConfig.COMMAND_REGIMENT_COMPANIES) if n > GameConfig.COMMAND_REGIMENT_NEEDS else 0
	return {Rank.GENERAL: generals, Rank.CHILIARCH: chiliarchs, Rank.CENTURION: n - generals - chiliarchs, Rank.SQUAD_LEADER: squads}


## list 앞에서부터 많아야 n 명을 out 에 담음 (성마다 left 한도 안에서). 담은 사람은 list 에서 빠짐. 돌려주는 값: 담은 수
static func _take(store: PopulationStore, list: Array[int], n: int, left: Dictionary, out: Array[int]) -> int:
	if n <= 0:
		return 0
	var got := 0
	var rest: Array[int] = []
	for id in list:
		var c := store.city_id[id]
		if got < n and left[c] > 0:
			out.append(id)
			left[c] -= 1
			got += 1
		else:
			rest.append(id)
	list.assign(rest)
	return got


## 같은 계급 안의 순서: 태수·현령은 뒤로 → 통솔 + 무력 → 번호
static func _before(store: PopulationStore, governors: Dictionary, a: int, b: int) -> bool:
	if governors.has(a) != governors.has(b):
		return governors.has(b)
	var x := store.leadership[a] + store.might[a]
	var y := store.leadership[b] + store.might[b]
	return x > y if x != y else a < b
