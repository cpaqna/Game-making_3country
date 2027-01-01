class_name BattleDeploy
extends RefCounted
## 이 파일이 하는 일: 들판 전투를 시작할 때 백인단들을 세울 자리를 정합니다. (2026-12-28 Battle 에서 떼어 냄)
##
##   - 가운데 앞줄: 창병, 그 뒤: 궁병 (한 줄 최대 LINE_COMPANIES 백인단)
##   - 양 날개: 기병을 반씩 (사용자 요청 2026-12-28: 가운데는 창병이 버티고 기병은 돌아서 뒤를 침. BattleCavalry)
##     가운데를 맡을 보병이 없는 군대는 기병이 앞줄에 섬

const LINE_COMPANIES := 10
## 줄 사이, 백인단 사이 간격 (칸)
const LINE_GAP := 2.0
const WIDE_GAP := 3.0
## 날개 기병이 보병 대열 끝에서 떨어지는 거리, 전장 가장자리에서 떨어지는 거리
const WING_GAP := 4.0
const EDGE := 1.5


static func side(b: Battle, all: Array[BattleUnit], x: float, face: Vector2) -> void:
	var melee: Array[BattleUnit] = []
	var archers: Array[BattleUnit] = []
	var wings: Array[BattleUnit] = []
	for u in all:
		if u.archer:
			archers.append(u)
		elif u.cavalry:
			wings.append(u)
		else:
			melee.append(u)
	if melee.is_empty():
		melee = wings
		wings = []
	# 앞줄은 궁병 줄만큼 넓게 벌려 섬 (2026-12-18 십 단위: 좁은 앞줄은 넓은 적 대열에 양옆을 감싸임)
	var width := mini(maxi(melee.size(), archers.size()), LINE_COMPANIES)
	var half := maxf(_lines(b, melee, x, face, 0, width), 0.0)
	half = maxf(half, _lines(b, archers, x, face, ceili(melee.size() / float(LINE_COMPANIES)), width))
	_wings(b, wings, x, face, half)


## list 를 first_line 번째 줄부터 세움 (한 줄 width 자리 너비에 고루). 가운데에서 가장 끝 백인단까지의 거리를 돌려줌
static func _lines(b: Battle, list: Array[BattleUnit], x: float, face: Vector2, first_line: int, width: int) -> float:
	var half := 0.0
	for i in list.size():
		var line := i / LINE_COMPANIES
		var slot := i % LINE_COMPANIES
		var in_line := mini(LINE_COMPANIES, list.size() - line * LINE_COMPANIES)
		var gap := LINE_GAP * maxf(float(width) / in_line, 1.0) if in_line > 1 else LINE_GAP
		var off := (slot - (in_line - 1) / 2.0) * minf(gap, WIDE_GAP)
		half = maxf(half, absf(off))
		_put(b, list[i], Vector2(x - face.x * (first_line + line) * LINE_GAP, b.height / 2.0 + off), face)
	return half


## 기병을 위아래 날개에 번갈아 세움. 많으면 뒤로 겹쳐 섬
static func _wings(b: Battle, list: Array[BattleUnit], x: float, face: Vector2, half: float) -> void:
	for i in list.size():
		var up := -1.0 if i % 2 == 0 else 1.0
		var y := clampf(b.height / 2.0 + up * (half + WING_GAP), EDGE, b.height - EDGE)
		_put(b, list[i], Vector2(x - face.x * (i / 2) * LINE_GAP, y), face)


static func _put(b: Battle, c: BattleUnit, at: Vector2, face: Vector2) -> void:
	b.companies.append(c)
	var sqs := BattleSquads.split(b.world.store, [c] as Array[BattleUnit])
	BattleSquads.place(c, at, face)
	c.anchor = at
	c.line_angle = face.angle()
	c.foe = null
	c.keep = BattleLine.discipline(b.world.store, c)
	c.swing = BattleCavalry.Stage.WAIT
	for sq in sqs:
		var d := sq.pos - at
		sq.place = Vector2(d.dot(face), d.dot(face.orthogonal()))  # 대열 안의 제자리 (앞, 옆)
		# 조금씩 흐트러지게 (두 편이 완전히 거울처럼 서면 거리 같음 판정이 목록 순서로 갈려 한쪽이 유리)
		sq.pos += Vector2(b.world.rng.randf_range(-0.05, 0.05), b.world.rng.randf_range(-0.05, 0.05))
	b.units.append_array(sqs)
