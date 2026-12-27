class_name CastleClass
extends RefCounted
## 이 파일이 하는 일: 현성(縣城)의 대·중·소 등급. (사용자 결정 2026-12-22: 현성은 대·중·소 틀로 나누고, 전투는 그 틀 위에서)
##
## 등급마다 성 크기만이 아니라 싸움의 모양이 다릅니다. (숫자는 GameConfig 의 CASTLE_*)
##   소: 한 변 약 600m. 성문 두 곳(강과 나란한 쪽, 강이 없으면 남북), 얕은 해자, 낮은 성벽
##   중: 한 변 약 960m. 성문 네 곳, 중간 해자와 성벽
##   대: 한 변 약 1.5km. 성문 네 곳, 깊은 해자와 높은 성벽 (군을 나누지 않은 옛 성들도 이 값으로 싸움)
## 성이 작으면 성문 옆 성벽도 짧아 성벽 위 수비 자리와 사다리 자리가 저절로 줄어듭니다 (SiegeFront).
##
## 크기 근거: 발굴된 한나라 현성은 둘레 1~3km 가 많음 (후난 索縣 옛 성 동쪽 성 600×600m·해자 폭 30m·성문 넷,
## 랴오둥 平郭縣 800×600m, 西安平縣 600×500m, 安市縣 322×364m). 관동의 큰 성은 평균 약 2㎢ (徐龍國 집계).
## 성문 수·해자 깊이·성벽 높이의 등급별 차이는 기록이 드물어 어림한 값.

enum { SMALL, MEDIUM, LARGE }
const NAMES := ["소", "중", "대"]


## 현의 등급: 대 = 큰 군의 치소이거나 140년 인구가 아주 많은 현, 중 = 나머지 치소·요충지·인구가 많은 현, 소 = 나머지
static func of_county(is_seat: bool, key_point: bool, people_140: int, commandery_140: int) -> int:
	if people_140 >= GameConfig.CASTLE_LARGE_PEOPLE or (is_seat and commandery_140 >= GameConfig.CASTLE_LARGE_COMMANDERY):
		return LARGE
	if is_seat or key_point or people_140 >= GameConfig.CASTLE_MEDIUM_PEOPLE:
		return MEDIUM
	return SMALL


static func radius(c: int) -> int:
	return GameConfig.CASTLE_RADIUS[c]


## 성문을 낼 방향. 소성은 두 곳만: 강과 나란한 쪽 (강가 쪽 성문은 드나들 데가 없음), 강이 없으면 남북
static func gate_dirs(c: int, river: String) -> Array[Vector2i]:
	var ns: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1)]
	var ew: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0)]
	if GameConfig.CASTLE_GATES[c] >= 4:
		return ns + ew
	return ew if river == "north" or river == "south" else ns


## 해자 한 칸을 메우는 작업량
static func moat_work(c: int) -> float:
	return GameConfig.MOAT_FILL_WORK * GameConfig.CASTLE_MOAT_SHARE[c]


## 온전한 성문의 내구도
static func gate_hp(c: int) -> float:
	return GameConfig.GATE_HP * GameConfig.CASTLE_GATE_SHARE[c]


## 사다리로 성벽을 오르는 데 걸리는 틱 (성벽이 낮으면 짧음)
static func ladder_ticks(c: int) -> int:
	return GameConfig.CASTLE_LADDER_TICKS[c]
