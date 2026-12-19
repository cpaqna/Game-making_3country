class_name SiegeFront
extends RefCounted
## 이 파일이 하는 일: 공성전의 "면" 하나 — 성문 하나와 그 앞 해자, 양옆 성벽(수비 자리·사다리 자리)을 묶습니다.
## (2026-12-18 사용자: "기본적으로 공성전은 4개 문을 다 두들겨야 되지 않나?")
##
## 공격측은 바깥이 트인 성문마다 면을 열고(군대가 작으면 몇 면만), 백인단을 면마다 고루 나눕니다.
## 수비측 백인단도 면마다 나눠 그 성문 안쪽에 서고, 성벽 위 자리(posts)에 오릅니다.
## 면마다 따로: 해자 매립(moat_filled) → 성문 부수기 + 사다리 → 돌파(breached). 할 일 나누기는 SiegeAssault.

## 성벽 자리: 성문에서 옆으로 몇 칸째 성벽부터 (가까운 칸부터). 사다리는 성문 바로 옆(망루)을 빼고 그다음 칸들
const OFFSETS := [1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6]
const LADDER_OFFSETS := [2, -2, 3, -3, 4, -4, 5, -5]

var index := 0               # 면 번호 (SiegeBattle.fronts 안 순서)
var gate_index := 0          # SiegeMap.gates 안 번호
var gate := Vector2i.ZERO    # 성문 칸
var out := Vector2i.ZERO     # 성 밖 방향
var moat := Vector2i.ZERO    # 성문 앞 해자 칸 (메울 곳)
var moat_filled := false
var breached := false
var open_len := 0            # 성문 앞이 트인 길이 (칸)
var posts: Array[Vector2i] = []    # 수비가 오르는 성벽 칸
var ladders: Array[Vector2i] = []  # 사다리를 거는 성벽 칸
var climbers := {}                 # 사다리 칸 → 지금 오르는 십
var breach_tick := -1              # 성문이 뚫린 틱 (돌입 기다림을 셈)
var storming := false              # 뚫린 뒤 성문 앞에 모였다가 한꺼번에 밀고 들어가는 중


func perp() -> Vector2i:
	return Vector2i(out.y, out.x)


## 성문 바로 안쪽 칸 (수비가 모이고, 성안으로 내려간 공격측이 빗장을 여는 곳)
func gate_inner() -> Vector2i:
	return gate - out


## 사다리 밑 (성벽과 해자 사이 땅)
static func ladder_base(f: SiegeFront, wall: Vector2i) -> Vector2i:
	return wall + f.out


## 공격할 면들을 고름: 바깥이 트인 성문을 트인 순서로, 십 수가 모자라면 몇 면만
static func choose(b: SiegeBattle, attacker_squads: int) -> Array[SiegeFront]:
	var cands: Array[SiegeFront] = []
	for g in b.siege.gates.size():
		var f := SiegeFront.new()
		f.gate_index = g
		f.gate = b.siege.gates[g]
		f.out = b.siege.gate_dirs[g]
		f.moat = f.gate + f.out * (GameConfig.MOAT_GAP + 1)
		for k in range(1, 12):
			if b.siege.is_solid(f.moat + f.out * k):
				break
			f.open_len += 1
		cands.append(f)
	cands.sort_custom(func(x: SiegeFront, y: SiegeFront) -> bool: return x.open_len > y.open_len)
	var n := clampi(attacker_squads / GameConfig.SIEGE_SQUADS_PER_FRONT_MIN, 1, cands.size())
	var out: Array[SiegeFront] = [cands[0]]  # 가장 트인 성문은 언제나
	for i in range(1, cands.size()):
		if out.size() < n and cands[i].open_len >= GameConfig.SIEGE_FRONT_MIN_OPEN:
			out.append(cands[i])
	for i in out.size():
		out[i].index = i
		out[i]._find_walls(b)
	return out


## 성문 양옆의 수비 자리와 사다리 자리
func _find_walls(b: SiegeBattle) -> void:
	var m := b.siege.map
	for k in OFFSETS:
		var p: Vector2i = gate + perp() * k
		if not m.in_bounds(p.x, p.y) or m.get_structure(p.x, p.y) != CityMap.Structure.WALL:
			continue
		if b.siege.is_solid(p - out) or not b.siege.is_inside(p - out):
			continue  # 성벽 안쪽 계단 자리가 막혔으면 못 오름
		if posts.size() < GameConfig.WALL_POSTS_PER_FRONT:
			posts.append(p)
		if k in LADDER_OFFSETS and ladders.size() < GameConfig.LADDERS_PER_FRONT and not b.siege.is_solid(p + out):
			ladders.append(p)  # 사다리 밑(성벽과 해자 사이 땅)이 트였을 때만


## 백인단들을 면마다 차례로 나눔 (같은 백인단의 십은 같은 면)
static func assign(list: Array[BattleUnit], fronts: Array[SiegeFront]) -> void:
	for i in list.size():
		list[i].front = i % fronts.size()
		for sq: BattleUnit in list[i].squads:
			sq.front = list[i].front


## 면 하나의 상태 글 (화면용)
func status_text(sm: SiegeMap) -> String:
	if breached:
		return "돌파!"
	if not moat_filled:
		var fill: float = sm.moat_fill.get(sm.map.index(moat.x, moat.y), 0.0) / GameConfig.MOAT_FILL_WORK
		return "해자 %d%%" % int(clampf(fill, 0.0, 1.0) * 100)
	var hp: float = sm.gate_hp.get(sm.map.index(gate.x, gate.y), 0.0) / GameConfig.GATE_HP
	return "성문 %d%% · 사다리 %d" % [int(hp * 100), climbers.size()]
