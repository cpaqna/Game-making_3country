extends SceneTree
## 용인술과 아첨(2026-12-22, Patronage) + 잠재력 총량 배분 점검 도구.
## 능력치 한계 = 잠재력 총량을 무작위로 나눔·아첨이 높으면 다른 한계가 낮음·역사 인물은 지금 모양대로
## + 과거: 용인술 높은 군주는 능력자, 낮은 군주는 아첨꾼 · 참모 고르기 · 빼앗은 성 관리 계속 쓰기 · 공적 승진 · 천인장과 장군 빈자리 · 아첨꾼 특채
## 실행: godot --headless --path . --script res://tools/patronage_check.gd   (약 30초, 실패 시 종료코드 1)
##
## 전국 지도(seed 190). 조조군(진류·제남)과 원술군(완·수춘)의 군주 용인술을 바꿔 가며 봄.

const Stat := PopulationStore.Stat
const Role := PopulationStore.Role

var _failed := 0


func _init() -> void:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	world.player_realm = -5  # 모든 세력을 AI 로 (과거 후보를 플레이어가 고르지 않음)
	_check_caps(world)
	_check_exams(world)
	_check_council(world)
	_check_keep_and_promote(world)
	_check_seniors(world)
	_check_city_judgment(world)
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


func _set_judgment(world: World, realm: int, v: float) -> void:
	world.store.judgment[world.realms[realm].ruler_id] = v


func _check_caps(world: World) -> void:
	print("[능력치 한계 = 잠재력 총량의 배분]")
	var store := world.store
	var n := PopulationStore.STAT_COUNT
	var adults := 0
	var budget_ok := 0
	var spiky := 0
	var hi_flat_other := 0.0
	var hi_n := 0
	var lo_flat_other := 0.0
	var lo_n := 0
	for id in range(0, store.size(), 7):
		if store.alive[id] == 0 or store.get_age(id, world.today) < GameConfig.ADULT_AGE or world.bonds.has(id):
			continue
		adults += 1
		var total := 0.0
		var top := 0.0
		var low := 100.0
		for s in n:
			var c := store.stat_cap(id, s)
			total += c
			top = maxf(top, c)
			low = minf(low, c)
		if absf(total - store.potential[id] * n) <= n * 2 + 1 or top >= 100.0:
			budget_ok += 1
		if top >= low * 3.0:
			spiky += 1
		var others := (total - store.stat_cap(id, Stat.FLATTERY)) / (n - 1)
		var f := store.stat_cap(id, Stat.FLATTERY)
		var p := float(store.potential[id])
		if f >= p * 1.6:
			hi_flat_other += others / p
			hi_n += 1
		elif f <= p * 0.5:
			lo_flat_other += others / p
			lo_n += 1
	_expect("한계 합 = 잠재력 × 능력치 수 (100에 걸린 사람 빼고)", budget_ok >= adults * 0.97, "%d/%d명" % [budget_ok, adults])
	_expect("한두 능력에 몰린 사람도 꽤 있음 (가장 큰 한계 ≥ 가장 작은 한계 × 3)", spiky >= adults * 0.3, "%d/%d명" % [spiky, adults])
	_expect("아첨 한계가 높은 사람은 다른 능력 한계가 낮음", hi_n > 0 and lo_n > 0 and hi_flat_other / hi_n < lo_flat_other / lo_n,
		"아첨 높음 %.2f · 낮음 %.2f (잠재력 대비 평균)" % [hi_flat_other / maxi(hi_n, 1), lo_flat_other / maxi(lo_n, 1)])
	var gy := _find(world, "관우")
	var xy := _find(world, "순욱")
	_expect("역사 인물은 지금 모양대로 (관우는 무력 > 모사, 순욱은 모사 > 무력)",
		store.stat_cap(gy, Stat.MIGHT) > store.stat_cap(gy, Stat.POLITICS) and store.stat_cap(xy, Stat.POLITICS) > store.stat_cap(xy, Stat.MIGHT),
		"관우 무력 %d·모사 %d / 순욱 모사 %d·무력 %d" % [store.stat_cap(gy, Stat.MIGHT), store.stat_cap(gy, Stat.POLITICS),
			store.stat_cap(xy, Stat.POLITICS), store.stat_cap(xy, Stat.MIGHT)])
	var cao := world.realms[world.cities[0].realm]
	var yuan := world.realms[world.cities[8].realm]
	_expect("군주 용인술은 자료대로 (조조 > 원술)", store.judgment[cao.ruler_id] > store.judgment[yuan.ruler_id],
		"조조 %d · 원술 %d" % [store.judgment[cao.ruler_id], store.judgment[yuan.ruler_id]])
	# 경험이 쌓여도 그 능력치 한계를 넘지 않음
	var id := 0
	while store.alive[id] == 0 or store.get_age(id, world.today) < GameConfig.ADULT_AGE:
		id += 1
	for k in 500:
		store.add_stat_experience(id, Stat.ADMIN, 5.0)
	_expect("경험이 쌓여도 그 능력치 한계까지만", is_equal_approx(store.admin[id], store.stat_cap(id, Stat.ADMIN)),
		"행정 %.1f · 한계 %.0f" % [store.admin[id], store.stat_cap(id, Stat.ADMIN)])


## 과거 급제자 평균 (시험 점수, 아첨)
func _passers(world: World, realm: int) -> Vector2:
	var store := world.store
	var sum := Vector2.ZERO
	var count := 0
	for c in Realms.cities_of(world, realm):
		var le: Dictionary = world.cities[c].last_exam
		for id in le.get("civil", []):
			sum += Vector2(store.politics[id] + store.admin[id], store.flattery[id])
			count += 1
	return sum / maxf(count, 1)


func _check_exams(world: World) -> void:
	print("[과거: 용인술대로 뽑음]")
	var cao := world.cities[0].realm
	var yuan := world.cities[8].realm
	_set_judgment(world, cao, 100.0)
	_set_judgment(world, yuan, 0.0)
	Talent.exams(world)
	var wise := _passers(world, cao)
	var fool := _passers(world, yuan)
	_expect("용인술 높은 군주의 급제자가 시험 점수 높음", wise.x > fool.x + 10.0, "조조(100) %.0f점 · 원술(0) %.0f점" % [wise.x, fool.x])
	_expect("용인술 낮은 군주의 급제자는 아첨꾼", fool.y > wise.y + 5.0, "아첨 원술 %.0f · 조조 %.0f" % [fool.y, wise.y])


func _check_council(world: World) -> void:
	print("[참모 고르기]")
	var yuan := world.realms[world.cities[8].realm]
	_set_judgment(world, yuan.id, 100.0)
	AiStrategy.update_wisdom(world)
	var wise := yuan.ai_wisdom
	_set_judgment(world, yuan.id, 0.0)
	AiStrategy.update_wisdom(world)
	_expect("용인술 낮으면 아첨꾼을 곁에 둬 세력 지력이 낮아짐", yuan.ai_wisdom < wise, "용인 100: %.1f → 0: %.1f" % [wise, yuan.ai_wisdom])


func _check_keep_and_promote(world: World) -> void:
	print("[빼앗은 성 관리·공적 승진]")
	var store := world.store
	var cao := world.cities[0].realm
	var id := 0
	while store.role[id] != Role.OFFICIAL or world.bonds.has(id):
		id += 1
	var keep := func(j: float, merit: float, flat: float) -> int:
		_set_judgment(world, cao, j)
		store.politics[id] = merit
		store.admin[id] = merit
		store.flattery[id] = flat
		var k := 0
		for t in 200:
			if Patronage.keeps(world, cao, id):
				k += 1
		return k
	var able_wise: int = keep.call(100.0, 70.0, 0.0)
	var dull_wise: int = keep.call(100.0, 15.0, 40.0)
	var dull_fool: int = keep.call(0.0, 15.0, 40.0)
	var able_fool: int = keep.call(0.0, 70.0, 0.0)
	_expect("용인술 높은 군주: 유능한 관리는 쓰고 무능한 아첨꾼은 내침", able_wise >= 190 and dull_wise <= 10, "%d · %d /200" % [able_wise, dull_wise])
	_expect("용인술 낮은 군주: 아첨꾼을 더 쓰고 유능한 사람도 운에 맡김", dull_fool > able_fool, "아첨꾼 %d · 유능 %d /200" % [dull_fool, able_fool])
	# 공적 승진: 용인술 낮은 군주는 아첨 없는 사람을 잘 안 올려 줌
	store.judgment.fill(10.0)  # 태수와 군주 모두
	store.flattery[id] = 0.0
	var plain := 0
	for t in 200:
		if Patronage.promotes(world, id):
			plain += 1
	store.flattery[id] = GameConfig.PATRON_PROMOTE_FLATTERY_REF
	var liked := 0
	for t in 200:
		if Patronage.promotes(world, id):
			liked += 1
	_expect("용인술 낮은 군주는 공이 있어도 아첨꾼부터 올림", liked > plain + 100, "아첨꾼 %d · 보통 %d /200" % [liked, plain])
	# 특채가 아첨꾼에게 감
	_set_judgment(world, cao, 0.0)
	var flat := 0
	for t in 20:
		var pick := Talent.recommend_in(world, world.cities[0])
		if pick >= 0 and store.flattery[pick] >= GameConfig.PATRON_FLATTERER_MIN:
			flat += 1
	_expect("용인술 낮은 군주에게는 아첨꾼이 천거됨", flat >= 6, "%d/20번" % flat)


## 천인장·장군 빈자리는 태수와 군주를 합친 용인술대로 (사용자 결정 2027-01-01)
func _check_seniors(world: World) -> void:
	print("[천인장·장군 빈자리]")
	var store := world.store
	var rulers0 := store.judgment.duplicate()
	var rank0 := store.rank.duplicate()
	var found := {}  # 용인술 → [(실력 평균, 아첨 평균), 사람 수]
	for j in [95.0, 10.0]:
		store.rank = rank0.duplicate()
		store.judgment.fill(j)  # 태수와 군주 모두 (한 세력에는 천인장이 두엇뿐이라 모든 세력을 함께 봄)
		for id in store.special_ids():  # 모든 세력의 백부장 이상을 모두 비우고 처음부터 다시 채움
			if store.alive[id] == 1 and store.role[id] == Role.SOLDIER and world.cities[store.city_id[id]].realm >= 0 \
					and store.rank[id] >= PopulationStore.Rank.CENTURION and store.rank[id] <= PopulationStore.Rank.GENERAL:
				store.set_rank(id, PopulationStore.Rank.SQUAD_LEADER)
		for t in 12:
			OfficerRanks.fill(world)
		var sum := Vector2.ZERO
		var n := 0
		for id in store.special_ids():
			if store.alive[id] == 0 or store.role[id] != Role.SOLDIER or world.cities[store.city_id[id]].realm < 0:
				continue
			var r := store.rank[id]
			if r == PopulationStore.Rank.CHILIARCH or r == PopulationStore.Rank.GENERAL:
				sum += Vector2((store.leadership[id] + store.might[id] + store.experience[id]) / 3.0, store.flattery[id])
				n += 1
		found[j] = [sum / maxi(n, 1), n]
	store.rank = rank0
	store.judgment = rulers0
	var wise: Vector2 = found[95.0][0]
	var fool: Vector2 = found[10.0][0]
	_expect("용인술이 높으면 실력자를 천인장·장군으로", found[95.0][1] > 0 and wise.x > fool.x + 5.0, "실력 %.0f 대 %.0f (%d명)" % [wise.x, fool.x, found[95.0][1]])
	_expect("용인술이 낮으면 아첨꾼을 천인장·장군으로", fool.y > wise.y + 5.0, "아첨 %.0f 대 %.0f" % [fool.y, wise.y])


## 성 안 인사는 태수와 군주의 용인술을 합침 (사용자 결정 2027-01-01)
func _check_city_judgment(world: World) -> void:
	print("[태수와 군주를 합친 용인]")
	var store := world.store
	var city: CityData = null
	for c in world.cities:
		if city == null and c.realm >= 0 and c.governor >= 0 and Governors.head(world, c) == c.governor:
			city = c
	store.judgment[city.governor] = 80.0
	_set_judgment(world, city.realm, 20.0)
	var want := 0.8 * (1.0 - GameConfig.PATRON_RULER_SHARE) + 0.2 * GameConfig.PATRON_RULER_SHARE
	var got := Patronage.city_judgment(world, city)
	_expect("태수 80·군주 20 → 태수 쪽에 가깝게 합침", absf(got - want) < 0.001 and got > 0.5, "%.2f" % got)
