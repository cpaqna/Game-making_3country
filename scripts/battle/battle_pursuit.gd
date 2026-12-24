class_name BattlePursuit
extends RefCounted
## 추격과 패잔병 수습 (2026-12-15, 사용자: "그 다음도 진행하자")
##
## 옛 전투에서 사상자는 대부분 진형이 무너진 뒤 쫓길 때 났습니다. 전투가 끝나는 순간(Battle.finish):
## - 추격: 진 쪽의 패주 백인단 병사와 도중에 흩어져 달아난 십(BattleSquads)의 병사를
##   이긴 쪽이 쫓아 일부는 베고(PURSUIT_KILL) 일부는 사로잡음(CAPTURE_CHANCE).
##   이긴 쪽에 살아남은 기병이 많을수록 세게 쫓고(PURSUIT_CAVALRY), 말 탄 패잔병은 덜 잡힘(PURSUIT_MOUNTED_ESCAPE).
## - 수습: 이긴 쪽에서 달아났던 십은 REGROUP_CHANCE 만큼 다시 돌아와 대열에 섬(군대에 남음).
##   나머지 흩어진 병사는 군대를 떠나 일부는 도적·유민(Bandits.straggler_fate), 나머지는 고향 성 병사로.
## 붙잡힌 사람은 이긴 쪽 도시의 농민이 되고 외교 포로 명단에 오름 (Prisoners, Phase 4-⑥).


## 이긴 쪽의 추격 세기 (1 = 보병만, 기병 비율만큼 커짐)
static func power(battle: Battle) -> float:
	if battle.winner < 0:
		return 0.0
	var men := 0
	var riders := 0
	for u in battle.units:
		if u.side != battle.winner or not u.is_on_field():
			continue
		men += u.alive_count
		if u.cavalry:
			riders += u.alive_count
	return 1.0 + GameConfig.PURSUIT_CAVALRY * float(riders) / maxi(men, 1)


## 쫓기는 병사 한 명의 운명: 0 = 빠져나감, 1 = 베임, 2 = 붙잡힘
static func roll(battle: Battle, u: BattleUnit, p: float) -> int:
	if p <= 0.0:
		return 0
	var kill := minf(GameConfig.PURSUIT_KILL * p, 0.5)
	var take := minf(GameConfig.CAPTURE_CHANCE * p, 0.8 - kill)
	if u.cavalry:  # 말 탄 패잔병은 덜 잡힘
		kill *= GameConfig.PURSUIT_MOUNTED_ESCAPE
		take *= GameConfig.PURSUIT_MOUNTED_ESCAPE
	var r := battle.world.rng.randf()
	if r < kill:
		return 1
	if r < kill + take:
		return 2
	return 0


## 전투가 끝날 때 흩어진 십 처리 (Battle.finish 맨 앞에서 부름)
static func settle_fled(battle: Battle) -> void:
	var p := power(battle)
	var rng := battle.world.rng
	var store := battle.world.store
	for u in battle.units:
		for i in u.fled.size():
			if u.fled[i] == 0 or store.alive[u.members[i]] == 0 or u.militia:
				continue  # 흩어진 민병은 그대로 성의 백성 (Militia)
			if battle.winner >= 0 and u.side == battle.winner:
				if rng.randf() < GameConfig.REGROUP_CHANCE:
					# 이긴 쪽: 다시 돌아와 대열에 섬 → 살아 돌아온 병사로 셈 (아래 finish 루프가 처리)
					u.fled[i] = 0
					u.alive[i] = 1
					u.alive_count += 1
					battle.fled[u.side] -= 1
					battle.regrouped[u.side] += 1
					continue
			elif battle.winner >= 0:
				var fate := roll(battle, u, p)
				if fate != 0:
					u.fled[i] = 0
					battle.fled[u.side] -= 1
					if fate == 1:
						kill(battle, u, i)
					else:
						capture(battle, u, i)
					continue
			# 남은 사람은 군대를 떠남: 일부는 도적·유민이 되고 나머지는 고향 성 병사로 (Bandits)
			var id := u.members[i]
			var fate := Bandits.straggler_fate(battle.world)
			if fate == 2:
				Bandits.turn(battle.world, id, PopulationStore.Role.BANDIT)
				battle.bandits[u.side] += 1
			elif fate == 1:
				Bandits.turn(battle.world, id, PopulationStore.Role.REFUGEE)
				battle.refugees[u.side] += 1
			store.set_army(id, PopulationStore.NO_ID)
			store.set_stamina(id, maxi(int(u.hp[i]), 1))
			store.set_morale(id, int(GameConfig.ROUT_MORALE))


## 전장에 남은 진 쪽 패주병 한 명을 쫓음. 베이거나 붙잡혔으면 true
static func chase(battle: Battle, u: BattleUnit, i: int, p: float) -> bool:
	if battle.winner < 0 or u.side == battle.winner or u.state != BattleUnit.State.ROUT or u.militia:
		return false  # 민병은 성안 제집으로 흩어짐 (Militia)
	var fate := roll(battle, u, p)
	if fate == 1:
		u.alive[i] = 0
		u.alive_count -= 1
		kill(battle, u, i)
	elif fate == 2:
		capture(battle, u, i)
	return fate != 0


## 추격 중 베임 (전사로 셈)
static func kill(battle: Battle, u: BattleUnit, i: int) -> void:
	var id := u.members[i]
	battle.killed[u.side] += 1
	battle.pursuit_killed[u.side] += 1
	battle.world.cities[battle.world.store.city_id[id]].count("killed")
	LifecycleSystem.die(battle.world, id)
	horse_falls(battle, u)


## 기병이 쓰러지면(싸우다가든 쫓기다가든) 말도 HORSE_LOSS_ON_DEATH 확률로 함께 죽음. 살아남은 말은 부대가 데리고 감
static func horse_falls(battle: Battle, u: BattleUnit) -> void:
	if u.cavalry and u.horses > 0 and battle.world.rng.randf() < GameConfig.HORSE_LOSS_ON_DEATH:
		u.horses -= 1
		battle.horses_lost[u.side] += 1


## 붙잡힘: 이긴 쪽 도시의 농민 + 외교 포로 명단 (원래 세력·계급을 기억해 두었다가 교환·몸값으로 돌려보냄)
static func capture(battle: Battle, u: BattleUnit, i: int) -> void:
	var world := battle.world
	var store := world.store
	var id := u.members[i]
	var home: int = battle.side_city[battle.winner]
	battle.captured[u.side] += 1
	Prisoners.record(world, id, world.cities[u.city_id].realm, world.cities[home].realm, store.rank[id])
	store.set_army(id, PopulationStore.NO_ID)
	store.set_city(id, home)
	store.set_role(id, PopulationStore.Role.FARMER, world.today)
	store.set_rank(id, PopulationStore.Rank.COMMONER)
	store.set_stamina(id, maxi(int(u.hp[i]), 1))
