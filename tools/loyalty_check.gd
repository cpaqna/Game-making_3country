extends SceneTree
## 충성과 역사 상성(2026-12-22, Loyalty) 점검 도구.
## 처음 충성(주군이면 가득)·함락 때 주군을 따라감·꺼린 군주는 등용 거절(은거)·좋게 본 군주는 남음·보통 문관은 낮은 충성으로 남음
## + 낮은 충성 문관은 세력 지력에 안 셈·매달 충성 오름(좋게 본 군주는 빨리)·녹봉이 밀리면 떨어짐
## + 주군이 따로 살아 있으면 떠남·은거한 사람이 몇 해 뒤 다시 나옴(거절한 세력에는 안 나옴)
## + 후계(2026-12-22, Succession): 군주가 죽으면 맏아들이 잇고 상성이 이어짐·아들이 없으면 장수·문관·역사 인물 아이와 아버지
## 실행: godot --headless --path . --script res://tools/loyalty_check.gd   (약 30초, 실패 시 종료코드 1)
##
## 전국 지도(seed 190): 진류(0) 조조군, 평원(2) 유비군, 업(5)·남피(6) 원소군, 양양(11) 유표군, 영천(14) 공백지.

const Role := PopulationStore.Role
const Rank := PopulationStore.Rank
const TRIALS := 40

var _failed := 0


func _init() -> void:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	_check_start(world)
	_check_capture(world)
	_check_council(world)
	_check_monthly(world)
	_check_succession(world)
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


func _find(world: World, name: String) -> int:
	for id in range(world.store.size() - 1, -1, -1):
		if world.store.names[id] == name:
			return id
	return -1


## 한 사람을 그 성의 문관(또는 백부장)으로 앉힘
func _seat(world: World, id: int, city: int, civil: bool, loyalty: int) -> void:
	var store := world.store
	store.set_city(id, city)
	store.set_army(id, PopulationStore.NO_ID)
	store.set_role(id, Role.OFFICIAL if civil else Role.SOLDIER, world.today)
	store.set_rank(id, Rank.OFFICIAL if civil else Rank.CENTURION)
	store.set_loyalty(id, loyalty)
	world.recluses.erase(id)


## 한 사람만 놓고 함락을 TRIALS 번 되풀이: {"followed", "refused", "stayed", "loyalty"(남았을 때 마지막 충성)}
func _trials(world: World, id: int, city: int, old_realm: int, new_realm: int, civil: bool, loyalty: int) -> Dictionary:
	var out := {"followed": 0, "refused": 0, "stayed": 0, "loyalty": -1}
	var c := world.cities[city]
	var keep := c.realm
	# 다른 문관·장교는 잠시 그 성 밖으로 (한 사람만 봄)
	var others := []
	for pid in world.store.size():
		if pid != id and world.store.alive[pid] == 1 and world.store.city_id[pid] == city and Loyalty.is_officer(world.store, pid):
			others.append(pid)
			world.store.set_army(pid, 999999)
	for t in TRIALS:
		_seat(world, id, city, civil, loyalty)
		c.realm = new_realm
		var r := Loyalty.on_capture(world, city, old_realm, new_realm)
		for k in ["followed", "refused", "stayed"]:
			out[k] += int(r[k])
		if int(r.stayed) > 0:
			out.loyalty = world.store.loyalty[id]
	for pid in others:
		world.store.set_army(pid, PopulationStore.NO_ID)
	c.realm = keep
	_seat(world, id, city, civil, loyalty)
	return out


func _check_start(world: World) -> void:
	print("[처음 충성]")
	var store := world.store
	var xhd := _find(world, "하후돈")
	var kw := _find(world, "괴월")
	_expect("상성 자료를 읽음 (역사 인물 대부분)", world.bonds.size() >= 150, "%d명" % world.bonds.size())
	_expect("주군을 섬기는 역사 인물은 충성 가득 (하후돈)", store.loyalty[xhd] == GameConfig.MASTER_LOYALTY, str(store.loyalty[xhd]))
	_expect("주군이 없는 사람은 보통 충성 (괴월)", store.loyalty[kw] == GameConfig.START_LOYALTY, str(store.loyalty[kw]))


func _check_capture(world: World) -> void:
	print("[함락 때 문관·장교의 선택]")
	var store := world.store
	var cao := world.cities[0].realm
	var yuan := world.cities[6].realm
	var liu := world.cities[2].realm
	# 순욱(주군 조조): 조조군 성이 남아 있으면 거의 다 따라감
	var xy := _find(world, "순욱")
	var r := _trials(world, xy, 0, cao, yuan, true, 100)
	_expect("주군의 성을 빼앗기면 주군에게 감 (순욱)", r.followed >= TRIALS * 0.75, str(r))
	_seat(world, xy, 0, true, 100)
	# 서서(유비를 좋게 봄, 조조를 꺼림): 공백지 영천을 조조가 얻으면 대부분 거절하고 은거
	var xs := _find(world, "서서")
	r = _trials(world, xs, 14, RealmData.NONE, cao, true, 80)
	_expect("꺼린 군주에게는 등용을 거절 (서서 → 조조)", r.refused >= TRIALS * 0.7, str(r))
	_trials(world, xs, 14, RealmData.NONE, cao, true, 80)
	# 괴월(조조를 좋게 봄): 양양을 조조가 얻고 유표군에 성이 없다고 보면 거의 다 남고 충성도 높음
	var kw := _find(world, "괴월")
	r = _trials(world, kw, 11, RealmData.NONE, cao, true, 80)
	_expect("좋게 본 군주는 섬김 (괴월 → 조조)", r.stayed >= TRIALS * 0.85 and r.loyalty == GameConfig.LIKED_LORD_LOYALTY, str(r))
	# 같은 괴월이라도 유비가 얻으면 보통 사람처럼: 일부 거절, 남으면 낮은 충성
	r = _trials(world, kw, 11, RealmData.NONE, liu, true, 80)
	_expect("상성이 없는 군주: 일부 거절, 남으면 충성 낮음", r.refused > 0 and r.stayed > 0 and r.loyalty == GameConfig.CAPTURED_LOYALTY, str(r))
	# 주군이 따로 살아 있는 사람(관우, 백부장으로)은 거의 다 거절
	var gy := _find(world, "관우")
	r = _trials(world, gy, 14, RealmData.NONE, cao, false, 80)
	_expect("주군이 살아 있으면 남을 섬기지 않음 (관우)", r.refused >= TRIALS * 0.85, str(r))
	_seat(world, gy, 2, false, 100)
	# 보통 문관: 충성 높을수록 옛 주인에게 감
	var plain := _plain_official(world, 0)
	var hi := _trials(world, plain, 0, cao, yuan, true, 100)
	var lo := _trials(world, plain, 0, cao, yuan, true, 10)
	_expect("충성이 높을수록 옛 주인을 따라감", hi.followed > lo.followed, "충성100 %d번 · 충성10 %d번" % [hi.followed, lo.followed])
	# 실제 함락 기록
	var found := false
	for line in world.war.log:
		if str(line).contains("등용을 거절"):
			found = true
	_expect("함락 때 전황 기록에 남음", found)


func _plain_official(world: World, city: int) -> int:
	var store := world.store
	for id in store.size():
		if store.alive[id] == 1 and store.city_id[id] == city and store.role[id] == Role.OFFICIAL and not world.bonds.has(id):
			return id
	return -1


func _check_council(world: World) -> void:
	print("[세력 지력은 마음을 연 문관만]")
	var store := world.store
	var cao := world.realms[world.cities[0].realm]
	var id := _plain_official(world, 0)
	store.politics[id] = 100
	store.set_loyalty(id, 90)
	AiStrategy.update_wisdom(world)
	var with_him := cao.ai_wisdom
	store.set_loyalty(id, GameConfig.CAPTURED_LOYALTY)
	AiStrategy.update_wisdom(world)
	_expect("충성 낮은 모사는 지력에 안 셈", cao.ai_wisdom < with_him, "충성 90: %.1f → 충성 20: %.1f" % [with_him, cao.ai_wisdom])


func _check_monthly(world: World) -> void:
	print("[매달 충성 변화·떠남·은거]")
	var store := world.store
	var cao := world.cities[0].realm
	for c in world.cities:
		c.military_hardship = 0.0
	var plain := _plain_official(world, 0)
	_seat(world, plain, 0, true, GameConfig.CAPTURED_LOYALTY)
	var kw := _find(world, "괴월")
	_seat(world, kw, 0, true, GameConfig.CAPTURED_LOYALTY)  # 조조를 좋게 봄
	var jz := _find(world, "저수")
	_seat(world, jz, 0, true, GameConfig.CAPTURED_LOYALTY)  # 조조를 꺼림 (주군 원소는 살아 있음 → 떠날 수 있음)
	var gy := _find(world, "관우")
	_seat(world, gy, 0, false, 50)
	# 은거한 보통 사람 10명: 조조군 진류에 사는데 거절한 세력은 원소군 → 다시 나옴. 5명은 조조군을 거절 → 안 나옴
	var hermits := []
	var refusers := []
	var n := 0
	for id in store.size():
		if n >= 15:
			break
		if store.alive[id] == 1 and store.city_id[id] == 0 and store.role[id] == Role.FARMER and store.gender[id] == PopulationStore.Gender.MALE \
				and store.army_id[id] < 0 and not world.bonds.has(id):
			world.recluses[id] = {"civil": true, "refused": world.cities[6].realm if n < 10 else cao}
			(hermits if n < 10 else refusers).append(id)
			n += 1
	for m in 24:
		Loyalty.monthly(world)
	_expect("남은 문관의 충성이 해마다 오름 (2년)", store.loyalty[plain] >= GameConfig.CAPTURED_LOYALTY + 20, str(store.loyalty[plain]))
	_expect("좋게 본 군주면 더 빨리 오름", store.loyalty[kw] > store.loyalty[plain], "괴월 %d · 보통 %d" % [store.loyalty[kw], store.loyalty[plain]])
	for m in 120:
		Loyalty.monthly(world)
	_expect("관우는 주군 유비에게 떠남", world.cities[store.city_id[gy]].realm == world.cities[2].realm, world.cities[store.city_id[gy]].name)
	var back := 0
	for id in hermits:
		if store.role[id] == Role.OFFICIAL and not world.recluses.has(id):
			back += 1
	var stubborn := 0
	for id in refusers:
		if world.recluses.has(id) or store.alive[id] == 0:
			stubborn += 1
	_expect("은거한 사람이 몇 해 뒤 다시 나옴 (10년)", back >= 3, "%d/%d명" % [back, hermits.size()])
	_expect("거절한 세력에는 다시 나오지 않음", stubborn == refusers.size(), "%d/%d명" % [stubborn, refusers.size()])
	# 녹봉·군량이 밀리면 떨어짐
	_seat(world, plain, 0, true, 80)
	world.cities[0].military_hardship = 1.0
	for m in 6:
		Loyalty.monthly(world)
	_expect("성 창고가 바닥나 녹봉이 밀리면 충성이 떨어짐", store.loyalty[plain] < 80, str(store.loyalty[plain]))
	world.cities[0].military_hardship = 0.0


func _check_succession(world: World) -> void:
	print("[후계와 역사 인물]")
	var store := world.store
	_expect("역사 인물이 200명 넘음", _count_famous(world) >= 200, "%d명" % _count_famous(world))
	var cc := _find(world, "조조")
	var cp := _find(world, "조비")
	var zl := _find(world, "제갈량")
	_expect("아버지가 이어짐 (조비 → 조조)", store.father_id[cp] == cc)
	_expect("역사 인물 아이는 아동이고 자랄 방향이 정해짐 (제갈량 모사 한계 > 무력 한계)",
		store.role[zl] == Role.CHILD and store.stat_cap(zl, PopulationStore.Stat.POLITICS) > store.stat_cap(zl, PopulationStore.Stat.MIGHT) + 20,
		"모사 %d · 무력 %d" % [store.stat_cap(zl, PopulationStore.Stat.POLITICS), store.stat_cap(zl, PopulationStore.Stat.MIGHT)])
	# 조조가 죽으면 맏아들(조앙)이 잇고, 조조를 주군으로 둔 하후돈은 그대로 충성 가득
	var cao := world.realms[world.cities[0].realm]
	var za := _find(world, "조앙")
	store.set_city(za, 0)
	store.set_city(cp, 0)
	LifecycleSystem.die(world, cc)
	Succession.daily(world)
	_expect("군주가 죽으면 맏아들이 이음 (조앙)", cao.ruler_id == za and cao.ruler_name == "조앙", cao.ruler_name)
	_expect("군주 집안에 쌓임", cao.lineage == ["조조", "조앙"], str(cao.lineage))
	var xhd := _find(world, "하후돈")
	store.set_loyalty(xhd, 50)
	_seat(world, xhd, 0, false, 50)
	Loyalty.monthly(world)
	_expect("상성이 아들에게 이어짐 (하후돈 충성 가득)", store.loyalty[xhd] == GameConfig.MASTER_LOYALTY, str(store.loyalty[xhd]))
	_expect("용인술도 새 군주 것", is_equal_approx(Patronage.judgment(world, cao.id), store.judgment[za] / 100.0))
	# 유비는 아들이 없음 → 유비군의 장수·문관 중 하나
	var liu := world.realms[world.cities[2].realm]
	LifecycleSystem.die(world, liu.ruler_id)
	Succession.daily(world)
	_expect("아들이 없으면 장수·문관이 이음", liu.ruler_id >= 0 and store.alive[liu.ruler_id] == 1, liu.ruler_name)


func _count_famous(world: World) -> int:
	return DataLoader.load_famous_people().size()
