class_name IsoCampLayer
extends IsoTroopLayer
## 이 파일이 하는 일: 입체 성 화면에서 성을 둘러싼 포위군과 그 막사, 성벽 위 수비를 보여 줍니다.
## (사용자 요청 2027-01-02: "포위중일 때 줌인 하면 그 군대도 나오게 해줘")
##
## 포위 중에는 전투(Battle)가 없어 병사들의 자리가 없습니다. 그래서 화면에서만 쓰는 "그림 전투"를 만들어
## 포위군의 실제 백인단을 십으로 나눠 성의 네 면 해자 바깥에 둘러 세우고, 병사 무리·깃발은 공통 층 IsoTroopLayer 가 그립니다.
##   - 살아 있는 병사 한 명 = 사람 하나 (병종·사기도 그대로). 군대가 작으면 백인단을 쪼개 네 면에 나눔
##   - 두 십마다 막사 하나(IsoTent)를 뒤에 침
##   - 성안을 아는 성(내 성·정보망 안)이면 성문 곁 성벽 위에 수비도 세우고, 가끔 서로 화살을 쏨 (그림일 뿐 결과와 무관)
## 사람이 죽거나 군대가 오가면 다시 세웁니다. 읽기만 하고 게임 데이터·world.rng 는 건드리지 않습니다.

const PICKET_GAP := 4       # 해자에서 첫 줄까지 (칸)
const BLOCK_WIDE := 4       # 부대 하나가 차지하는 옆 칸 수 (사이 길 한 칸 포함)
const BLOCK_DEEP := 4       # 앞뒤 칸 수 (병사 한 줄 + 막사 + 길)
const SIDES := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
const WALL_SHOWN := 6       # 면마다 성벽 위에 그리는 수비 십의 최대 수
const SQUADS_PER_TENT := 2
const MAX_ROWS := 12        # 줄을 이만큼까지 물려 가며 빈 자리를 찾음
## 화살이 오가는 간격과 날아가는 시간 (초)
const VOLLEY_EVERY := 2.5
const VOLLEY_SHOWN := 0.6

## 칸 좌표 → 그림 좌표에 쓰는 땅 층
var layer: TileMapLayer
var _city := -1
var _key := 0
var _paper: Battle
var _tents: Array[IsoTent] = []
var _walls: Array[BattleUnit] = []
var _army_names := {}  # 십 → 군대 이름
var _volley := 0.0


func stage_pos(p: Vector2) -> Vector2:
	return layer.map_to_local(Vector2i.ZERO) + IsoTroop.iso_vec(p.x - 0.5, p.y - 0.5)


func _place(u: BattleUnit, t: IsoTroop, _fresh: bool, _delta: float) -> void:
	t.position = stage_pos(u.pos)
	if u.on_wall:  # 성벽 그림보다 앞에 그려지게 (IsoBattleLayer 와 같은 셈)
		var center_y := layer.map_to_local(SiegeBattle.tile_of(u.pos)).y + 2.0
		t.lift = IsoBuildingArt.WALL_Z + (center_y - t.position.y)
		t.position.y = center_y


## 매 프레임: 이 성의 포위를 보여 줌 (b = null 이면 모두 치움)
func show_blockade(world: World, b: Blockade, delta: float) -> void:
	if b == null:
		clear_camp()
		return
	var key := _state_key(world, b)
	if b.city != _city or key != _key:
		_build(world, b)
		_city = b.city
		_key = key
	_arrows(delta)
	sync(_paper, delta)


func clear_camp() -> void:
	if _paper == null:
		return
	for c in _paper.companies:
		c.squads.clear()  # 백인단과 십이 서로를 붙들어 안 지워지는 일이 없게
	_paper = null
	_city = -1
	_army_names.clear()
	_walls.clear()
	for t in _tents:
		t.queue_free()
	_tents.clear()
	clear_troops()


## 포위군·수비 인원이 달라지면 바뀌는 지문
func _state_key(world: World, b: Blockade) -> int:
	var k := [world.cities[b.city].census.soldiers, _shows_inside(world, b.city)]
	for a in b.armies:
		k.append_array([a.id, a.state, a.alive_count()])
	return hash(k)


static func _shows_inside(world: World, city_id: int) -> bool:
	return world.cities[city_id].realm == world.player_realm or Intel.knows_city(world, world.player_realm, city_id)


# ─────────────────────────────────────────────
# 그림 전투 만들기
# ─────────────────────────────────────────────

func _build(world: World, b: Blockade) -> void:
	clear_camp()
	_paper = Battle.new()
	_paper.world = world
	var map := world.cities[b.city].map
	# 백인단을 네 면에 나눠 세울 덩어리로 (군대가 작으면 쪼갬)
	var total := 0
	for a in b.armies:
		total += ceili(a.alive_count() / float(GameConfig.SQUAD_SIZE))
	var most := clampi(total / SIDES.size(), 1, GameConfig.UNIT_SIZE / GameConfig.SQUAD_SIZE)
	var taken := {}
	var n := 0
	for a in b.armies:
		if a.state != Army.State.BLOCKADE:
			continue  # 구원군·출격대와 야전 중인 군대는 들판에 있음
		for c in a.units:
			var left := c.alive_count
			while left > 0:
				var men := mini(left, most * GameConfig.SQUAD_SIZE)
				left -= men
				_camp(map, _company(c, men, 0), a, n, taken, Realms.realm_color(world, a.realm))
				n += 1
	if _shows_inside(world, b.city):
		_man_walls(world.cities[b.city])


## 그림 백인단 하나: men 명을 십으로 나눔 (c = 병종·사기를 베낄 실제 백인단, 없으면 창병)
func _company(c: BattleUnit, men: int, side: int) -> BattleUnit:
	var out := BattleUnit.new()
	out.side = side
	while men > 0:
		var sq := BattleUnit.new()
		sq.side = side
		sq.parent = out
		sq.state = BattleUnit.State.HOLD
		sq.alive_count = mini(men, GameConfig.SQUAD_SIZE)
		sq.start_count = sq.alive_count
		if c != null:
			sq.cavalry = c.cavalry
			sq.archer = c.archer
			sq.morale = c.morale
			sq.label = c.label
		out.squads.append(sq)
		men -= sq.alive_count
	_paper.companies.append(out)
	return out


## 그림 백인단을 n 번째 자리(네 면을 돌아가며)에 세우고 뒤에 막사를 침
func _camp(map: CityMap, c: BattleUnit, army: Army, n: int, taken: Dictionary, color: Color) -> void:
	var need := ceili(c.squads.size() / float(GameConfig.SQUADS_PER_TILE))
	for turn in SIDES.size():
		var out: Vector2i = SIDES[(n + turn) % SIDES.size()]
		var cells := _find_block(map, out, need, taken)
		if cells.is_empty():
			continue  # 이 면은 강이나 지도 끝으로 막힘 → 다음 면
		for k in c.squads.size():
			var sq: BattleUnit = c.squads[k]
			sq.pos = SiegeBattle.center_of(cells[k / GameConfig.SQUADS_PER_TILE]) + SiegeBattle.slot_offset(k)
			sq.facing = -Vector2(out)
			_paper.units.append(sq)
			_army_names[sq] = army.label
		for k in ceili(c.squads.size() / float(SQUADS_PER_TENT)):
			var along := Vector2(out.y, out.x) * ((k % 3) * 0.95)
			_pitch(map, Vector2(cells[0]) + Vector2(0.5, 0.5) + along + Vector2(out) * (1.3 + 0.9 * (k / 3)), color)
		return


## 면 out 에서 옆으로 need 칸이 이어져 빈 자리. 가운데부터, 앞줄부터 (없으면 빈 배열)
func _find_block(map: CityMap, out: Vector2i, need: int, taken: Dictionary) -> Array[Vector2i]:
	var perp := Vector2i(out.y, out.x)
	var first := map.wall_radius + GameConfig.MOAT_GAP + 1 + PICKET_GAP
	var wide := maxi((map.wall_radius + PICKET_GAP) / BLOCK_WIDE, 1)
	for row in MAX_ROWS:
		for k in range(0, wide * 2 + 1):
			var at := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
			var key := [out, row, at]
			if taken.has(key):
				continue
			var cells: Array[Vector2i] = []
			for i in BLOCK_WIDE - 1:
				var p := map.center + out * (first + row * BLOCK_DEEP) + perp * (at * BLOCK_WIDE + i - 1)
				if _open(map, p):
					cells.append(p)
			if cells.size() >= need:
				taken[key] = true
				return cells
	return []


## 병사가 설 수 있는 들판 칸: 물·숲·건물이 아니고 지도 안
static func _open(map: CityMap, p: Vector2i) -> bool:
	return map.in_bounds(p.x, p.y) and map.get_terrain(p.x, p.y) != CityMap.Terrain.RIVER and IsoSprites.object_kind(map, p.x, p.y) < 0 \
			and map.get_structure(p.x, p.y) != CityMap.Structure.MOAT


func _pitch(map: CityMap, p: Vector2, color: Color) -> void:
	if not _open(map, SiegeBattle.tile_of(p)):
		return
	var t := IsoTent.new()
	t.color = color
	t.position = stage_pos(p)
	troop_parent.add_child(t)
	_tents.append(t)


## 성문 곁 성벽 위의 수비 (병사와 민병을 네 면에 고루, 면마다 WALL_SHOWN 십까지)
func _man_walls(city: CityData) -> void:
	var map := city.map
	var squads := ceili(Militia.defenders(city) / float(GameConfig.SQUAD_SIZE))
	for s in SIDES.size():
		var here := mini((squads + SIDES.size() - 1 - s) / SIDES.size(), WALL_SHOWN)
		if here <= 0:
			continue
		var out: Vector2i = SIDES[s]
		var c := _company(null, here * GameConfig.SQUAD_SIZE, 1)
		for k in c.squads.size():
			var sq: BattleUnit = c.squads[k]
			var side := (k / 2 + 1) * (1 if k % 2 == 0 else -1)
			sq.pos = SiegeBattle.center_of(map.center + out * map.wall_radius + Vector2i(out.y, out.x) * side)
			sq.facing = Vector2(out)
			sq.on_wall = true
			sq.archer = true
			_paper.units.append(sq)
			_walls.append(sq)


## 가끔 성벽 위 십 하나와 가장 가까운 포위군이 서로 화살을 쏨 (그림만)
func _arrows(delta: float) -> void:
	_volley += delta
	if _volley >= VOLLEY_SHOWN:
		for u in _paper.units:
			u.shot_target = null
	if _volley < VOLLEY_EVERY or _walls.is_empty():
		return
	_volley = 0.0
	var from: BattleUnit = _walls[randi() % _walls.size()]
	var best: BattleUnit = null
	for u in _paper.units:
		if u.side == 0 and (best == null or u.pos.distance_squared_to(from.pos) < best.pos.distance_squared_to(from.pos)):
			best = u
	if best == null:
		return
	from.shot_target = best
	if best.archer:
		best.shot_target = from


## 부대 한 줄 정보 (마우스 아래)
func unit_text(u: BattleUnit) -> String:
	if u.side == 1:
		return "[수비] 성벽을 지키는 병사와 민병"
	return "[포위군] %s · %s %d명 · 사기 %d" % [_army_names.get(u, ""), u.kind_name(), u.alive_count, roundi(u.morale)]
