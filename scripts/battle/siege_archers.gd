class_name SiegeArchers
extends RefCounted
## 공성전의 궁병 (2026-12-15): 공격측 궁병이 설 자리와 성벽 뒤 수비병의 가림
##
## - 공격측 궁병 십은 해자 매립에 끼지 않고(해자 매립 명령을 받으면 가담), 해자 바깥 두 칸 뒤에 옆으로 늘어서
##   SIEGE_ARCHER_RANGE 안의 수비병을 쏨 (BattleArchery.shoot(battle, 0))
## - 성벽 위(성가퀴 뒤) 수비병, 그리고 성문이 뚫리기 전 성안의 수비병은 SIEGE_WALL_COVER 배만 맞음
## - 수비측 궁병(GARRISON_ARCHER_SHARE)은 SiegeBattle._wall_shooting 에서 성벽에 먼저 올라 WALL_ARCHER_MULT 배로 쏨

const OFFSETS := [0, 2, -2, 4, -4, 6, -6, 1, -1, 3, -3]


## 공격측 궁병 십 u 가 설 칸: 자기 면(SiegeFront) 해자 바깥 두 칸 뒤에 옆으로 늘어섬 (한 칸에 SQUADS_PER_TILE 십)
static func spot(b: SiegeBattle, u: BattleUnit) -> Vector2i:
	var f: SiegeFront = b.fronts[u.front]
	var k := u.task_slot / GameConfig.SQUADS_PER_TILE
	return f.moat + f.out * (2 + k / OFFSETS.size()) + f.perp() * OFFSETS[k % OFFSETS.size()]


## 화살에 맞는 배율: 성문이 뚫리기 전 성안의 수비병은 가려짐
static func cover_mult(b: SiegeBattle, target: BattleUnit) -> float:
	if target.on_wall or (not b.breached and target.side == 1 and b.siege.is_inside(SiegeBattle.tile_of(target.pos))):
		return GameConfig.SIEGE_WALL_COVER
	return 1.0
