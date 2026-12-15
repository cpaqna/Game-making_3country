class_name BattleSquads
extends RefCounted
## 십(什): 백인단 안의 10명 단위 사기 (2026-12-15)
##
## 백인단 부대원을 순서대로 SQUAD_SIZE(10)명씩 묶어 십으로 봅니다. (앞쪽 세 십이 전열)
## - 백인단 사기(BattleUnit.morale)는 그대로 부대 전체의 사기 (측면 피습·지휘관 전사·전령 돌격 등)
## - 그 위에 십마다 손실(squad_loss): 같은 십의 동료가 쓰러질 때마다 SQUAD_LOSS_PER_DEATH 씩 더 잃음
##     · 그 십에 살아 있는 용사(무력 HERO_MIGHT 이상)가 있으면 손실이 HERO_SQUAD_CUT 만큼 줄어듦
##     · 용사가 쓰러지면 그 십만 HERO_SQUAD_DEATH 더 잃음 (사용자 결정: 용사는 가장 작은 단위 사기에만)
## - 십의 사기(백인단 사기 - 손실)가 ROUT_MORALE 이하가 되면 그 십은 대열을 버리고 달아남:
##     전장에서 빠지고(fled) 전투가 끝나면 군대를 떠나 고향 도시로 (BattleSquads.finish_fled)
##     남은 백인단은 SQUAD_FLEE_MORALE 만큼 사기를 잃음
## - 백인단 사기 자체가 ROUT_MORALE 이하면 예전처럼 백인단 전체가 패주


## 전투를 시작할 때 십 손실·달아남 표시를 비움
static func init(u: BattleUnit) -> void:
	u.squad_loss = PackedFloat32Array()
	u.squad_loss.resize(squad_count(u))
	u.squad_loss.fill(0.0)
	u.fled = PackedByteArray()
	u.fled.resize(u.members.size())
	u.fled.fill(0)


static func squad_count(u: BattleUnit) -> int:
	return ceili(u.members.size() / float(GameConfig.SQUAD_SIZE))


## 그 십의 사기 (백인단 사기 - 십 손실)
static func squad_morale(u: BattleUnit, s: int) -> float:
	return u.morale - u.squad_loss[s]


## 그 십에 살아 있는 용사가 있는지
static func has_hero(store: PopulationStore, u: BattleUnit, s: int) -> bool:
	var start := s * GameConfig.SQUAD_SIZE
	for i in range(start, mini(start + GameConfig.SQUAD_SIZE, u.members.size())):
		if u.alive[i] == 1 and store.might[u.members[i]] >= GameConfig.HERO_MIGHT:
			return true
	return false


## 부대원 i 가 쓰러졌을 때: 그 십의 손실
static func on_killed(battle: Battle, u: BattleUnit, i: int) -> void:
	if u.squad_loss.is_empty():
		return
	var store := battle.world.store
	var s := i / GameConfig.SQUAD_SIZE
	var loss := GameConfig.SQUAD_LOSS_PER_DEATH
	if has_hero(store, u, s):
		loss *= 1.0 - GameConfig.HERO_SQUAD_CUT
	if store.might[u.members[i]] >= GameConfig.HERO_MIGHT:
		loss += GameConfig.HERO_SQUAD_DEATH  # 용사가 쓰러짐 → 그 십만 크게 흔들림
	u.squad_loss[s] += loss


## 매 틱: 사기가 무너진 십은 달아남 (백인단 전체가 패주 중이면 따로 셈하지 않음)
static func update(battle: Battle) -> void:
	for u in battle.units:
		if not u.is_fighting() or u.squad_loss.is_empty():
			continue
		for s in u.squad_loss.size():
			if squad_morale(u, s) > GameConfig.ROUT_MORALE:
				continue
			var n := _flee(u, s)
			if n == 0:
				continue
			battle.fled[u.side] += n
			u.morale -= GameConfig.SQUAD_FLEE_MORALE
			if u.commander >= 0 and u.alive[u.commander] == 0:
				BattleCombat.choose_successor(battle.world, u)
			if u.alive_count == 0:
				u.state = BattleUnit.State.GONE


## 십 s 의 살아 있는 사람을 전장에서 뺌. 뺀 수
static func _flee(u: BattleUnit, s: int) -> int:
	var n := 0
	var start := s * GameConfig.SQUAD_SIZE
	for i in range(start, mini(start + GameConfig.SQUAD_SIZE, u.members.size())):
		if u.alive[i] == 1:
			u.alive[i] = 0
			u.fled[i] = 1
			u.alive_count -= 1
			n += 1
	return n


## 전투가 끝나면 달아난 사람은 군대를 떠나 고향 도시로 (군대 명부에서 빠짐, 체력·사기는 낮은 채로)
static func finish_fled(battle: Battle) -> void:
	var store := battle.world.store
	for u in battle.units:
		for i in u.fled.size():
			if u.fled[i] == 0:
				continue
			var id := u.members[i]
			if store.alive[id] == 0:
				continue
			store.set_army(id, PopulationStore.NO_ID)
			store.set_stamina(id, maxi(int(u.hp[i]), 1))
			store.set_morale(id, int(GameConfig.ROUT_MORALE))
