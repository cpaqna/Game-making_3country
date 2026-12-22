extends SceneTree
## 외교(Phase 4-⑥ 2부) 점검 도구: 동맹 제안·예물·효과(위협·시야)·배신·파기·기한·신의, 포로(척후·몸값·교환·되찾기), 물자 교환
## 실행: godot --headless --path . --script res://tools/diplomacy_check.gd   (약 1분, 실패 시 종료코드 1)
## 플레이어 = 조조군(3, 진류·제남). 원소군(1)은 업(5)·남피(6)로 진류와 맞닿음, 유비군(9)은 평원(2)

const ME := 3
const YUAN := 1
const LIUBEI := 9
const DONG := 0
const JINLIU := 0
const YE := 5
const NANPI := 6
const LUOYANG := 3

var _failed := 0


func _init() -> void:
	_check_alliance()
	_check_betrayal()
	_check_break_and_expiry()
	_check_refusals()
	_check_prisoners()
	_check_prisoner_fate()
	_check_trade()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## realm 에게 보내는 식량 수송대에 실린 양의 합 (Treasury.send_food)
func _cargo_to(world: World, realm: int) -> float:
	var t := 0.0
	for a in world.war.armies:
		if a.is_convoy() and a.deliver_realm == realm and a.state != Army.State.DONE:
			t += a.cargo
	return t


func _logged(world: World, word: String) -> bool:
	for line in world.war.log:
		if line.find(word) >= 0:
			return true
	return false


func _new_world() -> Array:
	var world := World.create_new(190)
	world.player_realm = ME
	var sim := Simulation.new(world)
	sim.add_system(LifecycleSystem.new())
	sim.add_system(FamilySystem.new())
	sim.add_system(EconomySystem.new(world))
	sim.add_system(DiplomacySystem.new())
	sim.add_system(WarSystem.new())
	sim.step_days(2)
	return [world, sim]


## 동맹 제안 → 예물을 내고 맺음. 동맹의 국경은 위협이 아니고, 시야·정보를 나눔
func _check_alliance() -> void:
	print("[동맹]")
	var pair := _new_world()
	var world: World = pair[0]
	var offer := AiDiplomacy.ally_offer(world, ME, YUAN)
	_expect("원소군은 국경이 맞닿아 동맹할 뜻이 있음", offer.ok, str(offer.text))
	var threat0 := AiWar.threat_to(world, YE)
	var seen0 := Vision.sees(world, ME, world.cities[NANPI].world_pos + Vector2(3, 0))
	var food0 := Treasury.total_food(world, ME)
	var result := Alliances.propose(world, ME, YUAN)
	_expect("동맹을 맺음", world.diplomacy.allied(ME, YUAN), result)
	var cargo := _cargo_to(world, YUAN)
	_expect("예물 식량은 수송대로 떠남 (바로 옮기지 않음)", absf(cargo - offer.price) < 1.0 and food0 - Treasury.total_food(world, ME) > offer.price,
		"예물 %d, 실은 양 %d, 내 식량 -%d" % [int(offer.price), int(cargo), int(food0 - Treasury.total_food(world, ME))])
	pair[1].step_days(60)
	_expect("예물 수송대가 원소군 도읍에 닿음", _cargo_to(world, YUAN) == 0.0 and _logged(world, "도착"), "")
	_expect("업은 동맹(진류)을 위협으로 보지 않음 → 병력을 다른 곳에 씀", AiWar.threat_to(world, YE) < threat0,
		"%d → %d" % [int(threat0), int(AiWar.threat_to(world, YE))])
	_expect("동맹 도시 둘레가 보임 (시야 공유)", not seen0 and Vision.sees(world, ME, world.cities[NANPI].world_pos + Vector2(3, 0)))
	_expect("동맹 도시는 자세히 앎", Intel.knows_city(world, ME, NANPI))
	_expect("AI 는 동맹 도시를 노리지 않음 (공격 후보에서 빠짐)", world.diplomacy.friendly(world.cities[JINLIU].realm, YUAN))
	_expect("이미 동맹이면 다시 제안할 수 없음", not AiDiplomacy.ally_offer(world, ME, YUAN).ok)


## 동맹 중에 상대 도시로 출정 = 배신: 신의 크게 깎이고, 원한 → 다시는 동맹·거래 안 함
func _check_betrayal() -> void:
	print("[배신]")
	var pair := _new_world()
	var world: World = pair[0]
	Alliances.make(world, ME, YUAN)
	var trust0 := world.realms[ME].trust
	var army := Expedition.dispatch(world, JINLIU, 300, YE, false)
	_expect("동맹 도시로 출정하면 동맹이 깨짐", army != null and not world.diplomacy.allied(ME, YUAN))
	_expect("신의가 크게 깎임", absf(trust0 - world.realms[ME].trust - GameConfig.TRUST_BETRAYAL_LOSS) < 0.01,
		"%d → %d" % [int(trust0), int(world.realms[ME].trust)])
	_expect("원소군은 다시는 동맹하지 않음", world.diplomacy.has_grudge(YUAN, ME) and not AiDiplomacy.ally_offer(world, ME, YUAN).ok,
		str(AiDiplomacy.ally_offer(world, ME, YUAN).text))
	_expect("원소군은 거래도 거절", not Trade.quote(world, ME, YUAN, "food", 1000, "horses").ok)
	var logged := false
	for line in world.war.log:
		if line.find("배신") >= 0:
			logged = true
	_expect("배신 소식", logged)


## 미리 알리고 파기하면 조금만 깎이고 다시 맺을 수 있음. 기한을 지키면 신의가 오름
func _check_break_and_expiry() -> void:
	print("[파기·기한]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	Alliances.make(world, ME, LIUBEI)
	var trust0 := world.realms[ME].trust
	Alliances.break_alliance(world, ME, LIUBEI)
	_expect("파기하면 신의가 조금 깎임", not world.diplomacy.allied(ME, LIUBEI)
		and absf(trust0 - world.realms[ME].trust - GameConfig.TRUST_BREAK_LOSS) < 0.01)
	_expect("파기는 원한을 남기지 않음", not world.diplomacy.has_grudge(LIUBEI, ME))
	Alliances.make(world, ME, LIUBEI)
	world.diplomacy.alliances[0].until = world.today + 1
	var trust1 := world.realms[ME].trust
	sim.step_days(GameConfig.DAYS_PER_MONTH)
	_expect("기한이 다하면 동맹이 끝남", not world.diplomacy.allied(ME, LIUBEI))
	_expect("약속을 지키면 신의가 오름 (+ 매달 회복)", world.realms[ME].trust > trust1, "%.1f → %.1f" % [trust1, world.realms[ME].trust])


## 거절: 신의가 낮음 / 상대가 훨씬 강하고 호전적 / 득이 없음 / 싸우는 중
func _check_refusals() -> void:
	print("[거절]")
	var pair := _new_world()
	var world: World = pair[0]
	world.realms[ME].trust = GameConfig.ALLY_MIN_TRUST - 1.0
	_expect("신의가 낮으면 거절", not AiDiplomacy.ally_offer(world, ME, LIUBEI).ok, str(AiDiplomacy.ally_offer(world, ME, LIUBEI).text))
	world.realms[ME].trust = GameConfig.TRUST_START
	for id in Realms.cities_of(world, ME):
		world.cities[id].census.soldiers = 10
	world.realms[YUAN].aggression = 0.9
	_expect("상대가 훨씬 강하고 호전적이면 동맹 대신 치려 함", not AiDiplomacy.ally_offer(world, ME, YUAN).ok,
		str(AiDiplomacy.ally_offer(world, ME, YUAN).text))
	var pair2 := _new_world()
	var w2: World = pair2[0]
	Expedition.dispatch(w2, LUOYANG, 300, JINLIU, false)
	_expect("싸우는 중이면 거절", not AiDiplomacy.ally_offer(w2, ME, DONG).ok, str(AiDiplomacy.ally_offer(w2, ME, DONG).text))
	w2.realms[ME].trust = 40.0
	var o := AiDiplomacy.ally_offer(w2, ME, YUAN)
	_expect("신의가 낮을수록 예물이 비쌈", o.ok and float(o.price) > GameConfig.ALLY_BASE_PRICE * 0.5 * 1.5, "금 %d" % int(o.price))


## 포로: 잡힌 척후, 몸값 받고 풀어 주기, 맞교환, 몸값 내고 데려오기, 도시를 되찾으면 풀려남
func _check_prisoners() -> void:
	print("[포로]")
	var pair := _new_world()
	var world: World = pair[0]
	var sim: Simulation = pair[1]
	Scouts.send(world, ME, world.cities[LUOYANG].world_pos + Vector2(3, 0))
	for d in 40:
		sim.step_day()
		if world.war.scouts.is_empty():
			break
	var caught := Prisoners.held(world, DONG, ME)
	_expect("잡힌 척후병은 동탁군의 포로가 됨", caught.size() == GameConfig.SCOUT_SIZE, "%d명" % caught.size())
	if caught.is_empty():
		return
	var pid := int(caught[0].pid)
	_expect("포로는 낙양에서 농민으로 일함", world.store.city_id[pid] == LUOYANG and world.store.role[pid] == PopulationStore.Role.FARMER)
	# 우리도 동탁군 병사 몇을 붙잡았다고 치고 맞교환
	var theirs := _make_prisoners(world, LUOYANG, JINLIU, DONG, ME, 3)
	var r := Prisoners.swap(world, ME, DONG)
	_expect("맞교환: 서로 모두 돌아감", Prisoners.held(world, DONG, ME).is_empty() and Prisoners.held(world, ME, DONG).is_empty(), r)
	_expect("돌아온 척후병은 내 도시의 병사", world.cities[world.store.city_id[pid]].realm == ME
		and world.store.role[pid] == PopulationStore.Role.SOLDIER)
	_expect("돌아간 동탁군 병사는 동탁군 도시로", world.cities[world.store.city_id[theirs[0]]].realm == DONG)
	# 몸값 받고 풀어 주기
	_make_prisoners(world, LUOYANG, JINLIU, DONG, ME, 2)
	var price := Prisoners.value(Prisoners.held(world, ME, DONG)) * GameConfig.RANSOM_SHARE
	var inbound0 := _cargo_to(world, ME)
	var r2 := Prisoners.ransom_out(world, ME, DONG)
	_expect("몸값을 받고 풀어 줌 (몸값은 수송대로 옴)", Prisoners.held(world, ME, DONG).is_empty() and absf(_cargo_to(world, ME) - inbound0 - price) < 1.0,
		"식량 %d · %s" % [int(price), r2])
	# 몸값 내고 데려오기
	_make_prisoners(world, JINLIU, LUOYANG, ME, DONG, 2)
	var cost := Prisoners.ransom_in_price(world, ME, DONG)
	var food0 := Treasury.total_food(world, ME)
	var r3 := Prisoners.ransom_in(world, ME, DONG)
	_expect("몸값을 내고 데려옴", Prisoners.held(world, DONG, ME).is_empty() and food0 - Treasury.total_food(world, ME) >= cost - 1.0,
		"식량 %d · %s" % [int(cost), r3])
	# 포로가 있는 도시를 원래 세력이 되찾으면 풀려남
	var held := _make_prisoners(world, LUOYANG, JINLIU, DONG, ME, 2)
	world.cities[JINLIU].realm = DONG
	Prisoners.monthly(world)
	world.cities[JINLIU].realm = ME
	_expect("도시를 되찾으면 포로가 풀려 다시 병사", Prisoners.held(world, ME, DONG).is_empty()
		and world.store.role[held[0]] == PopulationStore.Role.SOLDIER)


## (보조) from_city 의 병사 n 명을 붙잡혀 to_city 로 끌려간 포로로 만듦
func _make_prisoners(world: World, from_city: int, to_city: int, origin: int, captor: int, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var store := world.store
	for id in store.size():
		if out.size() >= n:
			break
		if store.alive[id] == 1 and store.city_id[id] == from_city and store.army_id[id] < 0 and store.role[id] == PopulationStore.Role.SOLDIER:
			Prisoners.record(world, id, origin, captor, store.rank[id])
			store.set_city(id, to_city)
			store.set_role(id, PopulationStore.Role.FARMER, world.today)
			out.append(id)
	return out


## 포로 처분: 그냥 풀어 주기(신의 +), 편입(내 병사, 낮은 사기), 처형(죽음·신의 -·원한), AI 는 오래 잡은 포로를 편입
func _check_prisoner_fate() -> void:
	print("[포로 처분]")
	var pair := _new_world()
	var world: World = pair[0]
	var store := world.store
	var trust0 := world.realms[ME].trust
	var freed := _make_prisoners(world, LUOYANG, JINLIU, DONG, ME, 3)
	PrisonerFate.release(world, ME, DONG)
	_expect("그냥 풀어 주면 돌아가고 신의가 오름", Prisoners.held(world, ME, DONG).is_empty()
		and world.cities[store.city_id[freed[0]]].realm == DONG and store.role[freed[0]] == PopulationStore.Role.SOLDIER
		and is_equal_approx(world.realms[ME].trust, minf(trust0 + GameConfig.PRISONER_RELEASE_TRUST, 100.0)),
		"신의 %d → %d" % [int(trust0), int(world.realms[ME].trust)])
	var taken := _make_prisoners(world, LUOYANG, JINLIU, DONG, ME, 3)
	PrisonerFate.enlist(world, ME, DONG)
	_expect("편입하면 내 도시의 평병사, 사기 낮음", Prisoners.held(world, ME, DONG).is_empty() and store.city_id[taken[0]] == JINLIU
		and store.role[taken[0]] == PopulationStore.Role.SOLDIER and store.rank[taken[0]] == PopulationStore.Rank.COMMONER
		and store.morale[taken[0]] == int(GameConfig.PRISONER_ENLIST_MORALE), "사기 %d" % store.morale[taken[0]])
	var doomed := _make_prisoners(world, LUOYANG, JINLIU, DONG, ME, 3)
	var trust1 := world.realms[ME].trust
	PrisonerFate.execute(world, ME, DONG)
	_expect("처형하면 죽고 신의가 떨어지고 원한", store.alive[doomed[0]] == 0 and Prisoners.held(world, ME, DONG).is_empty()
		and world.realms[ME].trust < trust1 and world.diplomacy.has_grudge(DONG, ME),
		"신의 %d → %d" % [int(trust1), int(world.realms[ME].trust)])
	_expect("처형당한 세력은 동맹 거절", not AiDiplomacy.ally_offer(world, ME, DONG).ok, str(AiDiplomacy.ally_offer(world, ME, DONG).text))
	# AI(동탁군)가 붙잡은 내 병사: 오래 데리고 있으면 편입
	var mine := _make_prisoners(world, JINLIU, LUOYANG, ME, DONG, 2)
	PrisonerFate.monthly_ai(world)
	_expect("AI 는 잡은 지 얼마 안 된 포로는 그대로", Prisoners.held(world, DONG, ME).size() == 2)
	world.today += GameConfig.PRISONER_AI_ENLIST_DAYS
	PrisonerFate.monthly_ai(world)
	_expect("AI 는 오래 잡은 포로를 편입", Prisoners.held(world, DONG, ME).is_empty() and store.role[mine[0]] == PopulationStore.Role.SOLDIER
		and store.city_id[mine[0]] == LUOYANG)


## 물자 교환: 값어치 비율대로, 이윤만큼 덜 받음 (동맹이면 이윤 없음), 상대 비축 한도
func _check_trade() -> void:
	print("[물자 교환]")
	var pair := _new_world()
	var world: World = pair[0]
	var q := Trade.quote(world, ME, YUAN, "food", 9000, "horses")
	var fair := floorf(9000.0 * GameConfig.TRADE_VALUE.food / GameConfig.TRADE_VALUE.horses)
	_expect("이윤만큼 덜 받음", q.ok and float(q.amount) < fair, str(q.text))
	var food0 := world.cities[JINLIU].food
	var horses0 := world.cities[JINLIU].horses
	var r := Trade.execute(world, ME, YUAN, JINLIU, "food", 9000, "horses")
	_expect("진류 식량은 수송대로 나가고 말이 들어옴", food0 - world.cities[JINLIU].food >= 9000.0 - 1.0
		and _cargo_to(world, YUAN) >= 9000.0 - 1.0 and world.cities[JINLIU].horses - horses0 == int(q.amount), r)
	Alliances.make(world, ME, YUAN)
	var q2 := Trade.quote(world, ME, YUAN, "food", 9000, "horses")
	_expect("동맹이면 더 후하게 쳐 줌", float(q2.amount) > float(q.amount) and absf(float(q2.amount) - fair) < 1.0, str(q2.text))
	var huge := Trade.quote(world, ME, YUAN, "horses", 100000000, "food")
	_expect("상대 비축 한도를 넘으면 거절", not huge.ok, str(huge.text))
