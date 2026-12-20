extends SceneTree
## AI 출정 기회(2026-12-20, AiOpportunity) 점검 도구.
## 평소 기준·강할 때 큰 성·굶주린 성·빈집·너무 강한 세력은 안 침·커진 이웃은 바쁠 때만·강한 이웃이 바쁜 틈에 약소국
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
		c.gold = 100000.0


func _fresh() -> World:
	var world := World.create_new(190)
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
