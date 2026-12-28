class_name IsoBattleLayer
extends IsoTroopLayer
## 이 파일이 하는 일: 입체 성 화면에서 이 도시의 공성전을 보여 줍니다. (입체 화면 공성전 2026-12-18)
##
##   - 병사 무리·깃발·화살·전령은 공통 층 IsoTroopLayer 가 그리고, 여기서는 설 자리만 정함
##     (성벽·성문 위 부대는 성벽 높이만큼, 사다리를 오르는 부대는 오른 만큼 올림)
##   - 그 위에 공성전에만 있는 것: 불길(방화), 해자 매립·성문 내구도 막대, 사다리
##   - 전투로 바뀐 칸(메운 해자·부서진 성문·불탄 자리)은 patch_cells 가 그림 칸을 바꿔 끼움
## 전투는 화면과 상관없이 GameLoop 가 진행하고, 이 노드는 매 프레임 그 상태를 읽어 그리기만 합니다.

const FLAME_COLORS := [Color(0.95, 0.35, 0.08, 0.9), Color(1.0, 0.65, 0.15, 0.9), Color(1.0, 0.9, 0.4, 0.85)]
const LADDER_HALF_W := 4.0      # 사다리 반 너비 (그림 픽셀)
const LADDER_RUNGS := 7          # 사다리 가로대 칸 수

## 칸 좌표 → 그림 좌표에 쓰는 땅 층
var layer: TileMapLayer


func stage_pos(p: Vector2) -> Vector2:
	return layer.map_to_local(Vector2i.ZERO) + IsoTroop.iso_vec(p.x - 0.5, p.y - 0.5)


func _place(u: BattleUnit, t: IsoTroop, _fresh: bool, _delta: float) -> void:
	var b := battle as SiegeBattle
	var foot := stage_pos(u.pos)
	var lift := 0.0
	var cell := SiegeBattle.tile_of(u.pos)
	if b.siege.map.in_bounds(cell.x, cell.y) and _on_wall(b, cell):
		# 성벽 위: 성벽 그림(칸 가운데 기준 정렬)보다 앞에 그려지도록 정렬 위치를 칸 가운데 조금 아래로
		var center_y := layer.map_to_local(cell).y + 2.0
		lift = IsoBuildingArt.WALL_Z + (center_y - foot.y)
		foot.y = center_y
	if u.climb > 0:  # 사다리를 오르는 중: 오른 만큼 올려 그림
		lift = IsoBuildingArt.WALL_Z * clampf(float(u.climb) / b.siege.ladder_ticks, 0.0, 1.0)
	t.position = foot
	t.lift = lift


## 성벽·부서지지 않은 성문 위인지
func _on_wall(b: SiegeBattle, cell: Vector2i) -> bool:
	var s := b.siege.map.get_structure(cell.x, cell.y)
	return s == CityMap.Structure.WALL or (s == CityMap.Structure.GATE and b.siege.is_intact_gate(cell))


## 부대 한 줄 정보 (마우스 아래)
static func unit_text(world: World, b: SiegeBattle, u: BattleUnit) -> String:
	var who := "공격" if u.side == 0 else "수비"
	var job: String = SiegeAssault.TASK_NAMES[u.task] if u.side == 0 else ("성벽 위" if u.on_wall else "")
	return "[%s] %s %s 백인단 %s · %d/%d명 · 사기 %d · %s%s" % [who, world.cities[b.side_city[u.side]].name, u.kind_name(),
		u.label, u.alive_count, u.start_count, roundi(u.morale), BattleUnit.STATE_NAMES[u.state], (" · " + job) if job != "" else ""]


## 전투 한 줄 요약 (창 위쪽)
static func battle_text(world: World, wb: WarBattle) -> String:
	var b := wb.battle as SiegeBattle
	var men := men_on_field(b)
	var stage := b.fronts_text()  # 면마다 매립·성문·사다리
	return "⚔ %s — %s · 공격 %s %d명 / 수비 %s %d명" % [wb.title(world), stage,
		world.cities[b.side_city[0]].name, men[0], world.cities[b.side_city[1]].name, men[1]]


## 전투로 바뀐 칸의 그림을 바꿔 끼움 (거둔 다리 = 물, 메운 해자 = 흙, 부서진 성문 = 무너진 문, 불탄 자리 = 잿더미)
static func patch_cells(b: SiegeBattle, ground: TileMapLayer, objects: TileMapLayer) -> void:
	var sm := b.siege
	var m := sm.map
	for i in sm.raised_bridges:  # 적이 오면 거둬들인 해자 다리 = 물
		var c := Vector2i(i % m.width, i / m.width)
		ground.set_cell(c, 0, IsoAtlas.atlas_coords(IsoSprites.K.WATER_0))
	for i in sm.moat_fill:
		if sm.moat_fill[i] >= sm.moat_work:
			var c := Vector2i(i % m.width, i / m.width)
			ground.set_cell(c, 0, IsoAtlas.atlas_coords(IsoSprites.K.MOAT_FILLED))
			objects.erase_cell(c)
	for g in sm.gates:
		if not sm.is_intact_gate(g):
			var along_v := m.get_structure(g.x, g.y - 1) == CityMap.Structure.WALL
			objects.set_cell(g, 0, IsoAtlas.atlas_coords(IsoSprites.K.GATE_BROKEN_V if along_v else IsoSprites.K.GATE_BROKEN_U))
	for i in b.fire_tiles:
		var c := Vector2i(i % m.width, i / m.width)
		objects.set_cell(c, 0, IsoAtlas.atlas_coords(IsoSprites.K.RUINS))


## 바뀐 칸 지문 (달라지면 칸을 다시 깖)
static func patch_key(b: SiegeBattle) -> int:
	var filled := 0
	for i in b.siege.moat_fill:
		if b.siege.moat_fill[i] >= b.siege.moat_work:
			filled += 1
	var broken := 0
	for g in b.siege.gates:
		if not b.siege.is_intact_gate(g):
			broken += 1
	return filled * 10007 + broken * 101 + b.fire_tiles.size()


func _draw() -> void:
	if battle == null:
		return
	var b := battle as SiegeBattle
	if b.fire_left > 0:
		for i in b.fire_tiles:
			_flames(layer.map_to_local(Vector2i(i % b.siege.map.width, i / b.siege.map.width)), i)
	super()
	# 면마다(4개 성문): 해자 매립 진행, 성문 내구도, 걸어 둔 사다리
	var m := b.siege.map
	for f: SiegeFront in b.fronts:
		if f.breached:
			continue
		if not f.moat_filled:
			var fill: float = b.siege.moat_fill.get(m.index(f.moat.x, f.moat.y), 0.0) / b.siege.moat_work
			_bar(layer.map_to_local(f.moat) + Vector2(0, -30), clampf(fill, 0.0, 1.0), Color(0.85, 0.75, 0.35), "매립")
			continue
		var hp: float = b.siege.gate_hp.get(m.index(f.gate.x, f.gate.y), 0.0) / b.siege.gate_full
		_bar(layer.map_to_local(f.gate) + Vector2(0, -IsoBuildingArt.WALL_Z - 50), clampf(hp, 0.0, 1.0), Color(0.9, 0.3, 0.2), "성문")
		for l in f.ladders:
			_ladder(layer.map_to_local(SiegeFront.ladder_base(f, l)), layer.map_to_local(l) + Vector2(0, -IsoBuildingArt.WALL_Z))


## 사다리: 성벽 밑 땅에서 성벽 위까지 두 기둥과 가로대
func _ladder(foot: Vector2, top: Vector2) -> void:
	var side := Vector2(LADDER_HALF_W, 0)
	var wood := Color(0.62, 0.45, 0.24)
	draw_line(foot - side, top - side, wood, 2.0)
	draw_line(foot + side, top + side, wood, 2.0)
	for k in range(1, LADDER_RUNGS):
		var p := foot.lerp(top, float(k) / LADDER_RUNGS)
		draw_line(p - side, p + side, wood, 1.5)


## 불길: 칸 가운데에 흔들리는 불꽃 몇 개 (seed 로 칸마다 다르게)
func _flames(c: Vector2, seed_i: int) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for k in 5:
		var off := Vector2(((seed_i * 7 + k * 13) % 9 - 4) * 9.0, ((seed_i * 3 + k * 5) % 5 - 2) * 5.0)
		var h := 22.0 + 8.0 * sin(t * 6.0 + k + seed_i)
		var base := c + off
		for j in 3:
			var s := 1.0 - j * 0.3
			draw_colored_polygon(PackedVector2Array([base + Vector2(-7 * s, 0), base + Vector2(0, -h * s), base + Vector2(7 * s, 0)]), FLAME_COLORS[j])


## 진행 막대 + 이름
func _bar(center: Vector2, ratio: float, color: Color, text: String) -> void:
	var w := 64.0
	var pos := center - Vector2(w * 0.5, 0)
	draw_rect(Rect2(pos - Vector2(1, 1), Vector2(w + 2, 9)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(pos, Vector2(w * ratio, 7)), color)
	var font := ThemeDB.fallback_font
	draw_string_outline(font, pos + Vector2(0, -3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
	draw_string(font, pos + Vector2(0, -3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
