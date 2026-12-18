class_name SiegeArchers
extends RefCounted
## 공성전의 궁병 (2026-12-15): 공격측 궁병이 설 자리와 성벽 뒤 수비병의 가림
##
## - 공격측 궁병 백인단은 해자 매립에 끼지 않고(해자 매립 명령을 받으면 가담), 해자 바깥 두 칸 뒤에 옆으로 늘어서
##   SIEGE_ARCHER_RANGE 안의 수비병을 쏨 (BattleArchery.shoot(battle, 0))
## - 성벽 위(성가퀴 뒤) 수비병, 그리고 성문이 뚫리기 전 성안의 수비병은 SIEGE_WALL_COVER 배만 맞음
## - 수비측 궁병(GARRISON_ARCHER_SHARE)은 SiegeBattle._wall_shooting 에서 성벽에 먼저 올라 WALL_ARCHER_MULT 배로 쏨

const OFFSETS := [0, 2, -2, 4, -4, 6, -6, 1, -1, 3, -3]


## 공격측 궁병 u 가 설 칸
static func spot(b: SiegeBattle, u: BattleUnit) -> Vector2i:
	var perp := Vector2i(b.out_dir.y, b.out_dir.x)
	var k := _index(b, u)
	return b.moat_tile + b.out_dir * (2 + k / OFFSETS.size()) + perp * OFFSETS[k % OFFSETS.size()]


## 공격측 궁병 중 몇 번째인지
static func _index(b: SiegeBattle, u: BattleUnit) -> int:
	var k := 0
	for o in b.units:
		if o == u:
			return k
		if o.side == 0 and o.archer:
			k += 1
	return k


## 화살에 맞는 배율: 성문이 뚫리기 전 성안의 수비병은 가려짐
static func cover_mult(b: SiegeBattle, target: BattleUnit) -> float:
	if target.on_wall or (not b.breached and target.side == 1 and b.siege.is_inside(SiegeBattle.tile_of(target.pos))):
		return GameConfig.SIEGE_WALL_COVER
	return 1.0
