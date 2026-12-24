extends SceneTree
## AI 출정 기회(2026-12-20, AiOpportunity) 점검 도구.
## 평소 기준·강할 때 큰 성·굶주린 성·빈집·너무 강한 세력은 안 침·커진 이웃은 바쁠 때만·강한 이웃이 바쁜 틈에 약소국
## + 여러 성 병력 모으기·갓 빼앗은 성의 빈 창고 채우기·안쪽 성 병력을 국경으로 재배치
## + 보급선이 먼 성이라도 수비가 아주 적으면 치중대만 끌고 가 바로 강습 (장안 문제)
## + 장기 판단(2026-12-21, AiStrategy): 세력 지력 가중 평균·지력이 낮으면 눈앞만·두 번째 전선·주적 집중·빈집 위험·방어선
## 실행: godot --headless --path . --script res://tools/opportunity_check.gd   (몇 초, 실패 시 종료코드 1)
##
## 전국 지도(seed 190). "나" = 진류(0)의 조조군, 목표 = 평원(2)의 유비군. 내 성 교화도를 아주 높여 모든 성을 안다고 둠.

const JINLIU := 0
const JENAN := 1
const PINGYUAN := 2
const NANPI := 6

var _failed := 0


func _init() -> void:
	_check_rules()
	_check_gather_and_capture()
	_check_deploy()
	_check_raid()
	_check_strategy()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 세력 r 의 모든 성 병사를 n 명씩으로
func _set_soldiers(world: World, r: int, n: float) -> void:
	for c in Realms.cities_of(world, r):
		world.cities[c].census.soldiers = n


## 시험용 군대를 모두 없애고 병사를 성으로 되돌림
func _clear(world: World) -> void:
	for a in world.war.armies:
		for pid in a.member_ids():
			world.store.set_army(pid, PopulationStore.NO_ID)
		for pid in a.crew:
			world.store.set_army(pid, PopulationStore.NO_ID)
	world.war.armies.clear()
	for c in world.cities:
		c.food = maxf(c.food, 100000.0)


func _fresh() -> World:
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var me := world.cities[JINLIU].realm
	for c in Realms.cities_of(world, me):
		world.cities[c].education = 100000.0  # 정보망이 온 나라를 덮음 → 병사 수를 정확히 앎
	return world


func _check_rules() -> void:
	print("[출정 기회]")
	var world := _fresh()
	var me := world.realms[world.cities[JINLIU].realm]
	var tr := world.cities[PINGYUAN].realm
	var target := world.cities[PINGYUAN]
	# 평소: 비슷한 국력, 배부른 성, 군대 안 나감 → 기준 그대로
	_set_soldiers(world, me.id, 1000.0)
	_set_soldiers(world, tr, 1500.0)
	target.food = 1e9
	target.civil_hunger = 0.0
	var o := AiOpportunity.assess(world, me, PINGYUAN)
	_expect("평소에는 기준 그대로", not o.blocked and is_equal_approx(o.mult, 1.0), str(o.reasons))

	# ① 강할 때 큰 먹잇감
	_set_soldiers(world, tr, 300.0)
	target.census.population = GameConfig.AI_PRIZE_POPULATION + 1000
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("① 내가 훨씬 강하고 큰 성이면 기준을 낮춤", o.mult < 1.0 and "강한 국력·큰 성" in o.reasons, "×%.2f %s" % [o.mult, str(o.reasons)])
	target.census.population = 1000
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("① 작은 성이면 그 기회는 아님", not ("강한 국력·큰 성" in o.reasons))

	# ② 굶주린 성
	_set_soldiers(world, tr, 1500.0)
	target.civil_hunger = 0.5
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("② 굶주린 성이면 기준을 낮춤", "굶주린 성" in o.reasons and o.mult <= GameConfig.AI_OPP_HUNGER_MULT + 0.001, "×%.2f" % o.mult)
	target.civil_hunger = 0.0

	# ③ 빈집: 평원 병사 대부분을 내보냄
	var army := Expedition.dispatch(world, PINGYUAN, 400, NANPI)
	target.census.soldiers = 200.0  # 남은 병사
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("③ 성 군대가 나가 있으면 빈집으로 봄", army != null and "빈집" in o.reasons and o.defense_cap >= 0.0,
			"남은 병사 %d명" % int(o.defense_cap))
	army.state = Army.State.DONE
	_clear(world)

	# 너무 강한 세력: 빈집이라도 안 침
	_set_soldiers(world, tr, 1000.0 * GameConfig.AI_TOO_STRONG_RATIO * 3.0)
	target.census.soldiers = 4000.0
	_set_soldiers(world, me.id, 300.0)
	army = Expedition.dispatch(world, PINGYUAN, 3000, NANPI)
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("너무 강한 세력이면 빈집이라도 안 침", o.blocked, "국력 나 %d · 상대 %d" % [AiOpportunity.realm_power(world, me.id, me.id),
			AiOpportunity.realm_power(world, me.id, tr)])
	_clear(world)

	# 커진 이웃 (1.5배~2.5배): 혼자는 안 나섬, 다른 적과 싸우는 틈이면 나섬
	_set_soldiers(world, tr, 1000.0 * 2.0 / maxf(Realms.cities_of(world, tr).size(), 1))
	_set_soldiers(world, me.id, 1000.0 / Realms.cities_of(world, me.id).size())
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("커진 이웃에는 혼자 안 나섬", o.blocked, "국력 나 %d · 상대 %d" % [AiOpportunity.realm_power(world, me.id, me.id),
			AiOpportunity.realm_power(world, me.id, tr)])
	target.census.soldiers = 2000.0
	army = Expedition.dispatch(world, PINGYUAN, 600, NANPI)
	_set_soldiers(world, me.id, 1000.0 / Realms.cities_of(world, me.id).size())
	o = AiOpportunity.assess(world, me, PINGYUAN)
	_expect("커진 이웃이 다른 적과 싸우는 중이고 싸울 만하면 나설 수 있음", army != null and not o.blocked and AiOpportunity.is_busy(world, tr),
			"출정 %s, 국력 나 %d · 상대 %d %s" % [army != null, AiOpportunity.realm_power(world, me.id, me.id), AiOpportunity.realm_power(world, me.id, tr), str(o.reasons)])
	_clear(world)

	# ④ 강한 이웃이 바쁜 틈에 약소국: 평원(유비)이 강하고 바쁨 → 약한 하비를 노림
	world = _fresh()
	me = world.realms[world.cities[JINLIU].realm]
	tr = world.cities[PINGYUAN].realm
	var weak := 13  # 하비 (도겸군)
	var wr := world.cities[weak].realm
	_set_soldiers(world, me.id, 500.0)
	_set_soldiers(world, tr, 3000.0)
	_set_soldiers(world, wr, 200.0)
	world.cities[weak].food = 1e9
	o = AiOpportunity.assess(world, me, weak)
	var before: float = o.mult
	army = Expedition.dispatch(world, PINGYUAN, 1500, NANPI)
	o = AiOpportunity.assess(world, me, weak)
	_expect("④ 강한 이웃이 다른 적과 싸우는 틈에 약소국을 칠 기준을 낮춤", army != null and o.mult < before and "강한 이웃이 바쁜 틈" in o.reasons,
			"×%.2f → ×%.2f %s" % [before, o.mult, str(o.reasons)])


## 여러 성 병력을 모아 침, 갓 빼앗은 성의 빈 창고를 새 주인이 채움
func _check_gather_and_capture() -> void:
	print("[병력 모으기·빼앗은 성 창고]")
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var plan := AiWar._gather(world, {JINLIU: 500, JENAN: 200}, PINGYUAN)
	var srcs := []
	for item in plan:
		srcs.append(item[0])
	_expect("가까운 내 성 여러 곳에서 병력을 모음 (진류·제남 → 평원)", srcs.size() == 2 and JINLIU in srcs and JENAN in srcs, str(plan))
	plan = AiWar._gather(world, {JINLIU: 500, 4: 500}, PINGYUAN)  # 장안은 너무 멀어 같이 닿지 못함
	_expect("너무 먼 성은 함께 보내지 않음", plan.size() == 1 and plan[0][0] == JINLIU, str(plan))
	var me := world.cities[JINLIU].realm
	var pc := world.cities[PINGYUAN]
	pc.realm = me
	pc.food = 0.0
	for c in world.cities:
		c.daily["food_out"] = c.census.soldiers * GameConfig.FOOD_PER_PERSON_PER_DAY  # 평소처럼 성 창고는 병사만 먹임
	var donor_before := 0.0
	for c in Realms.cities_of(world, me):
		if c != PINGYUAN:
			donor_before += world.cities[c].food
	FoodRelief.after_capture(world, PINGYUAN)
	_expect("빼앗은 날에는 수송대가 떠날 뿐 창고는 아직 빔 (2026-12-22)", pc.food == 0.0 and ReliefConvoys.incoming(world, PINGYUAN) > 0.0,
			"%d, 길 위 %d" % [int(pc.food), int(ReliefConvoys.incoming(world, PINGYUAN))])
	var on_road := ReliefConvoys.incoming(world, PINGYUAN)
	for d in 120:
		for a in world.war.armies:
			if a.is_convoy() and a.state != Army.State.DONE and a.mission == Army.Mission.SUPPLY:
				Convoys.march(world, a)
	var donor_after := 0.0
	for c in Realms.cities_of(world, me):
		if c != PINGYUAN:
			donor_after += world.cities[c].food
	var want: float = pc.census.population * GameConfig.FOOD_PER_PERSON_PER_DAY * GameConfig.CAPTURE_RELIEF_DAYS
	_expect("수송대가 닿아 실은 곡식이 창고에 들어감 (수레가 실을 만큼)", pc.food >= on_road * 0.99 and pc.food > 0.0 and donor_after < donor_before,
			"%d (목표 %d, 수레 한계로 일부)" % [int(pc.food), int(want)])


## 안쪽 성의 병사를 국경 성으로 옮김 (원소군: 남피는 안쪽, 업은 국경)
func _check_deploy() -> void:
	print("[병력 재배치]")
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	var realm := world.realms[world.cities[NANPI].realm]
	world.cities[7].realm = realm.id  # 북평·평원도 원소 땅으로 → 남피는 안쪽 성
	world.cities[PINGYUAN].realm = realm.id
	for c in [15, 16, 17]:  # 청하·거록·중산도 (2026-12-22 하북 성: 남피와 길로 이어짐)
		world.cities[c].realm = realm.id
	_expect("남피는 안쪽 성, 업은 국경 성", not AiDeploy.is_frontier(world, NANPI) and AiDeploy.is_frontier(world, 5))
	var before: float = world.cities[NANPI].census.soldiers
	AiDeploy.plan(world, realm)
	var moving: Army = null
	for a in world.war.armies:
		if a.home_city == NANPI and a.realm == realm.id:
			moving = a
	_expect("안쪽 성 병사를 국경 성으로 보냄", moving != null and AiDeploy.is_frontier(world, moving.target_city)
			and moving.alive_count() >= int(before * (1.0 - GameConfig.AI_INTERIOR_KEEP)) - GameConfig.EXPEDITION_STEP,
			"%d명 → %s" % [moving.alive_count() if moving else 0, world.cities[moving.target_city].name if moving else "-"])


## 완 → 장안 (29일 길): 수송대로 포위를 이어 갈 수 없는 먼 길(reach_count 0)이라도 수비가 적으면 기습 강습 병력을 냄
func _check_raid() -> void:
	print("[먼 성 기습 강습]")
	var world := World.create_new(190, GameConfig.NO_COUNTIES)
	const WAN := 8
	const CHANGAN := 4
	var wc := world.cities[WAN]
	wc.realm = world.cities[JINLIU].realm
	wc.food = 2000000.0
	var reach := Supply.reach_count(world, WAN, CHANGAN, 1000)
	var plan := AiWar._raid(world, {WAN: 1000}, CHANGAN, 56.0)
	_expect("먼 길이라 오래 포위할 병력은 0", reach == 0, "reach %d" % reach)
	_expect("수비 56명이면 기습 강습 병력을 냄", plan.size() == 1 and plan[0][0] == WAN and plan[0][1] >= GameConfig.AI_MIN_ARMY,
			str(plan))
	plan = AiWar._raid(world, {WAN: 5000}, CHANGAN, GameConfig.AI_RAID_MAX_DEFENDERS + 100.0)
	_expect("수비가 많으면 기습 강습 안 함", plan.is_empty(), str(plan))
	var farmers: int = wc.census.farmers
	wc.census.farmers = 0  # 짐꾼으로 뽑을 백성이 없음 (2026-12-22: 수레 재고 대신 짐꾼 수)
	plan = AiWar._raid(world, {WAN: 1000}, CHANGAN, 56.0)
	_expect("짐꾼이 없으면 못 감", plan.is_empty(), str(plan))
	# 실제 출정: 닿자마자 강습하는 군대
	wc.census.farmers = farmers
	var army := Expedition.dispatch(world, WAN, 400, CHANGAN, true, -1, 0, 0, true)
	_expect("기습 강습 군대는 도착 즉시 강습", army != null and army.assault_on_arrival)


func _check_strategy() -> void:
	print("[장기 판단]")
	var world := _fresh()
	var me := world.realms[world.cities[JINLIU].realm]
	var enemy := world.cities[PINGYUAN].realm  # 유비군
	var other := world.cities[13].realm        # 하비 도겸군
	# 지력 가중 평균: 군주 80 × 군주 가중 + 문관 60·40 × 순서 가중
	var rid := me.ruler_id
	world.store.politics[rid] = 80
	var w := AiStrategy.wisdom_of(world, me, [40, 60])
	var cw: Array = GameConfig.AI_COUNCIL_WEIGHTS
	var want: float = (80.0 * GameConfig.AI_WISDOM_RULER_WEIGHT + 60.0 * cw[0] + 40.0 * cw[1]) / (GameConfig.AI_WISDOM_RULER_WEIGHT + cw[0] + cw[1])
	_expect("세력 지력 = 군주·높은 문관 순 가중 평균", is_equal_approx(w, want), "%.1f (기대 %.1f)" % [w, want])
	AiStrategy.update_wisdom(world)
	_expect("매달 모든 세력의 지력을 셈", me.ai_wisdom > 0.0, "%.1f" % me.ai_wisdom)

	_set_soldiers(world, me.id, 1000.0)
	_set_soldiers(world, enemy, 1500.0)
	_set_soldiers(world, other, 300.0)
	var plan := [[JINLIU, 400, 5]]
	# 지력이 아주 낮으면 장기 배율 없음 (눈앞 이득만)
	me.ai_wisdom = 0.0
	var a := AiStrategy.assess(world, me, 13, plan, 300.0)
	_expect("지력이 낮으면 눈앞 이득만 봄 (배율 1)", is_equal_approx(a.mult, 1.0), str(a.mult))
	# 지력이 아주 높으면(오차 없음) 유비와 싸우는 중에 도겸을 치는 것은 두 번째 전선
	me.ai_wisdom = 100.0
	world.diplomacy.mark_war(me.id, enemy, world.today)
	_expect("최근 싸운 가장 센 세력이 주적", AiStrategy.main_enemy(world, me.id) == enemy)
	var second := AiStrategy.assess(world, me, 13, plan, 300.0)
	var focus := AiStrategy.assess(world, me, PINGYUAN, plan, 300.0)
	_expect("주적과 싸우는 중 딴 세력을 치면 두 번째 전선 벌점", second.terms["두 번째 전선"] > 0.0, str(second.terms))
	_expect("주적의 성을 치는 편이 덜 꺼려짐", focus.terms["주적 집중"] > 0.0 and focus.mult < second.mult,
		"주적 ×%.2f · 딴 세력 ×%.2f" % [focus.mult, second.mult])
	var calm := AiStrategy.assess(world, me, 13, plan, 300.0)
	world.diplomacy.last_war.clear()
	calm = AiStrategy.assess(world, me, 13, plan, 300.0)
	_expect("주적이 없으면 두 번째 전선 벌점 없음", calm.terms["두 번째 전선"] == 0.0 and calm.mult < second.mult,
		"×%.2f" % calm.mult)
	# 빈집 위험: 센 이웃 옆 성의 병사를 거의 다 빼면 벌점
	_set_soldiers(world, enemy, 5000.0)
	var light := AiStrategy.assess(world, me, 13, [[JINLIU, 100, 5]], 300.0)
	var heavy := AiStrategy.assess(world, me, 13, [[JINLIU, 990, 5]], 300.0)
	_expect("센 이웃 옆 성을 비우면 빈집 위험이 큼", heavy.terms["빈집 위험"] > light.terms["빈집 위험"],
		"조금 %.2f · 거의 다 %.2f" % [light.terms["빈집 위험"], heavy.terms["빈집 위험"]])
	# 중간 지력: 배율이 1과 아주 높은 지력 사이 쪽으로 (오차가 있어 범위만 봄)
	me.ai_wisdom = (GameConfig.AI_WISDOM_MIN + GameConfig.AI_WISDOM_FULL) * 0.5
	var mid := AiStrategy.assess(world, me, 13, plan, 300.0)
	_expect("배율은 정한 범위 안", mid.mult >= GameConfig.AI_STRATEGY_MULT_MIN and mid.mult <= GameConfig.AI_STRATEGY_MULT_MAX, "×%.2f" % mid.mult)
