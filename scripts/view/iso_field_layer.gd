class_name IsoFieldLayer
extends IsoTroopLayer
## 이 파일이 하는 일: 입체 들판 전투에서 부대를 지형(IsoFieldTerrain) 높이에 맞춰 세웁니다. (2026-12-28)
##
## 전투는 1초에 몇 틱씩 뚝뚝 나아가므로, 병사 무리는 새 자리로 미끄러지듯 따라가게 해 부드럽게 보입니다.
## 부대가 선 숲은 비쳐 보이게 합니다. 읽기만 하고 전투 데이터는 바꾸지 않습니다.

## 새 자리로 따라가는 빠르기 (클수록 빨리 붙음), 이보다 멀면(칸) 미끄러지지 않고 바로 옮김
const FOLLOW := 7.0
const SNAP_TILES := 4.0

var terrain: IsoFieldTerrain
var _at := {}  # BattleUnit → 화면에 보이는 전장 좌표


func stage_pos(p: Vector2) -> Vector2:
	return terrain.ground_pos(p)


func _place(u: BattleUnit, t: IsoTroop, fresh: bool, delta: float) -> void:
	var p := u.pos
	if not fresh and _at.has(u) and _at[u].distance_to(u.pos) < SNAP_TILES:
		p = _at[u].lerp(u.pos, 1.0 - exp(-FOLLOW * delta))
	_at[u] = p
	t.position = terrain.flat_pos(p)
	t.turned = terrain.turned
	t.lift = terrain.height_at(p)


func sync(b: Battle, delta: float) -> void:
	if b != battle:
		_at.clear()
	super.sync(b, delta)
	if terrain.fm == null:
		return
	var cells := {}
	for u: BattleUnit in _troops:
		cells[terrain.fm.index_of(_at[u])] = true
	terrain.fade_props(cells)


## 부대 한 줄 정보 (마우스 아래)
static func unit_text(world: World, wb: WarBattle, u: BattleUnit) -> String:
	var fm := wb.battle.field_map
	var line := "" if u.parent == null else " · 진 유지력 %d%s" % [roundi(BattleLine.keep_now(u.parent, u) * 100), _doing(u.parent)]
	return "[%s] %s %s · %d/%d명 · 사기 %d%s · %s · %s · %s 위 (높이 %dm)" % [Realms.realm_name(world, wb.armies[u.side].realm), u.kind_name(), u.label,
		u.alive_count, u.start_count, roundi(u.morale), line, BattleUnit.STATE_NAMES[u.state], BattleFormation.NAMES[u.formation],
		"길" if fm.is_road(u.pos) else WorldTerrain.NAMES[fm.kind_at(u.pos)], roundi(fm.height_at(u.pos))]


## 백인단이 지금 하는 기동 (에워싸는 중·돌아가는 중)
static func _doing(c: BattleUnit) -> String:
	if c.state != BattleUnit.State.ADVANCE:
		return ""
	if c.wrapping:
		return " · 적 옆으로 도는 중"
	return " · 적 뒤로 도는 중" if c.cavalry and c.swing == BattleCavalry.Stage.SWING else ""


## 전장 칸 한 줄 정보: 지형과 그 효과 (평면 보기와 함께 씀)
static func tile_text(world: World, wb: WarBattle, cell: Vector2i) -> String:
	var fm := wb.battle.field_map
	var pos := Vector2(cell) + Vector2(0.5, 0.5)
	var k := fm.kind_at(pos)
	if fm.is_cliff(pos):
		return "%s 전장 (%d, %d) · 절벽 (지나갈 수 없음)" % [wb.title(world), cell.x, cell.y]
	return "%s 전장 (%d, %d) · %s%s · 높이 %dm · 이동 %d%% · 받는 피해 %d%%%s" % [wb.title(world), cell.x, cell.y,
		WorldTerrain.NAMES[k], " (길)" if fm.is_road(pos) else "", roundi(fm.height_at(pos)), roundi(fm.speed_mult(pos, false) * 100),
		roundi(GameConfig.FIELD_TILE_DEFENSE[k] * 100), "" if fm.cavalry_ground(pos) else (" · 기병은 내리막 돌격만" if k == WorldTerrain.Kind.HILLS or k == WorldTerrain.Kind.MOUNTAIN else " · 기병 돌격 불가")]


## 전투 한 줄 요약 (화면 위쪽)
static func battle_text(world: World, wb: WarBattle) -> String:
	var b := wb.battle
	if b.finished:
		return "⚔ 전투 끝: " + b.summary().replace(" | ", "\n")  # 편마다 한 줄
	var men := men_on_field(b)
	return "⚔ 빨강 %s %d명 (전사 %d)  대  파랑 %s %d명 (전사 %d) · %s · %d틱" % [Realms.realm_name(world, wb.armies[0].realm), men[0], b.killed[0],
		Realms.realm_name(world, wb.armies[1].realm), men[1], b.killed[1], Weather.NAMES[b.weather], b.tick]
