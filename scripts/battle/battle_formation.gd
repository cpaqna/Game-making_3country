class_name BattleFormation
extends RefCounted
## 진형 (2026-12-15): 전령으로 백인단의 진형을 바꿈. 들판 전투만 (공성전은 성문·해자 지형이 정함)
##
##   횡진 (LINE, 기본): 옆으로 넓게 선 보통 대열
##   방진 (SQUARE): 사방을 막는 네모. 느리고(FORMATION_SPEED) 치는 힘이 약하지만, 옆·뒤를 맞아도 SQUARE_SIDE_MULT 배를
##                  넘지 않고 대열이 무너지지 않으며 기병 돌격이 안 먹힘 → 기병에 둘러싸였을 때
##   봉시진 (WEDGE): 뾰족한 쐐기. 조금 빠르고 치는 힘이 세지만, 정면이 좁아 WEDGE_TAKEN 배, 옆·뒤는 WEDGE_FLANK_EXTRA 배 더 아픔 → 적 대열을 뚫을 때
## 진형을 바꿔도 돌격·사수·후퇴 명령(BattleUnit.order)은 그대로입니다.

enum Kind { LINE, SQUARE, WEDGE }
const NAMES := ["횡진", "방진", "봉시진"]


static func speed_mult(u: BattleUnit) -> float:
	return GameConfig.FORMATION_SPEED[u.formation]


static func attack_mult(u: BattleUnit) -> float:
	return GameConfig.FORMATION_ATTACK[u.formation]


## 맞는 쪽 진형으로 고친 충돌 각도 배율 (raw = BattleCombat.angle_multiplier)
static func angle_mult(def: BattleUnit, raw: float) -> float:
	if raw <= GameConfig.FRONT_MULT:
		return raw * (GameConfig.WEDGE_TAKEN if def.formation == Kind.WEDGE else 1.0)
	match def.formation:
		Kind.SQUARE:
			return minf(raw, GameConfig.SQUARE_SIDE_MULT)
		Kind.WEDGE:
			return raw * GameConfig.WEDGE_FLANK_EXTRA
	return raw


## 옆·뒤를 맞아 대열이 무너지는지 (방진은 무너지지 않음)
static func breaks(def: BattleUnit, raw: float) -> bool:
	return raw > GameConfig.FRONT_MULT and def.formation != Kind.SQUARE
