class_name ArmyPainter
extends RefCounted
## 전국 지도 위에 군대·수송대·영채·척후·백성의 보고를 그립니다. (WorldView 가 부름, Phase 4-③·⑤·⑥)
## 그리기만 하고 값은 바꾸지 않습니다. 무엇을 그릴지(시야)는 WorldView 가 Vision 으로 정합니다.


## 행군 중인 군대: 세력 색 깃발 + 가는 쪽 화살표 + 인원 (수레가 있으면 "+수레"). 수송대는 작은 수레 모양
static func draw_army(v: WorldView, world: World, army: Army) -> void:
	var p := v.to_screen(army.world_pos(world))
	var color := Realms.realm_color(world, army.realm)
	if army.is_convoy() and army.boats > 0:
		_draw_way(v, world, army)
		_draw_boat(v, p, color)
		v.draw_label(p + Vector2(11, -2), SupplyReport.label(world, army), 12, Color(0.8, 0.95, 1.0))
		return
	if army.is_convoy():
		_draw_way(v, world, army)
		_draw_cart(v, p, color, army.has_load())
		v.draw_label(p + Vector2(15, -2), SupplyReport.label(world, army), 12, Color(1, 0.9, 0.7))
		return
	var dir := (world.cities[army.to_city()].world_pos - world.cities[army.from_city()].world_pos).normalized()
	if army.sails():  # 배를 탄 군대: 깃발 아래에 배, 강줄기 방향으로 화살표
		var ahead := Waterways.point_at(world, army.from_city(), army.to_city(), minf(army.progress + 0.03, 1.0)) - army.world_pos(world)
		dir = ahead.normalized() if ahead.length() > 0.001 else dir
		_draw_boat(v, p + Vector2(0, 6), color)
	if dir != Vector2.ZERO:
		v.draw_line(p, p + dir * 22.0, Color.WHITE, 2.0, true)
		v.draw_circle(p + dir * 22.0, 3.0, Color.WHITE)
	if army.carts > 0:  # 군대가 끌고 가는 치중대: 깃발 뒤에 수레
		_draw_cart(v, p + Vector2(-16, 2), color, true)
	v.draw_line(p, p + Vector2(0, -24), Color(0.2, 0.15, 0.1), 2.0)
	var flag := Rect2(p + Vector2(0, -24), Vector2(18, 12))
	v.draw_rect(flag, color)
	v.draw_rect(flag, Color.WHITE if army.realm == world.player_realm else Color(0, 0, 0, 0.7), false, 1.5)
	var text := "%d" % army.alive_count()
	if army.state == Army.State.MUSTER:
		text = _draw_muster(v, world, army, color)
	if army.carts > 0:
		text += "+수레 %d" % army.carts
	if army.boats > 0 and army.aboard:
		text += "+배 %d" % army.boats
	if army.hauled_carts > 0:
		text += " (약탈 수레 %d)" % army.hauled_carts
	if army.mission == Army.Mission.RETURN:
		text += " (귀환)"
	elif army.state == Army.State.WAIT:
		text += " (대기)"
	elif army.state == Army.State.CAMP:
		text += " (영채 수비)"
	elif army.state == Army.State.BLOCKADE:
		text += " (포위)"
	v.draw_label(p + Vector2(21, -14), text, 13, Color.WHITE)


## 소 수레: 짐칸(짐이 있으면 곡식 자루)과 바퀴. 세력 색 테두리
static func _draw_cart(v: WorldView, p: Vector2, color: Color, loaded: bool) -> void:
	if loaded:
		for x in [-5, 0, 5]:
			v.draw_circle(p + Vector2(x, -11), 3.6, Color(0.93, 0.82, 0.55))
	var box := Rect2(p + Vector2(-9, -10), Vector2(18, 8))
	v.draw_rect(box, Color(0.55, 0.38, 0.2))
	v.draw_rect(box, color, false, 2.0)
	for x in [-5, 5]:
		v.draw_circle(p + Vector2(x, 0), 3.6, Color(0.15, 0.1, 0.07))
		v.draw_circle(p + Vector2(x, 0), 1.4, Color(0.75, 0.6, 0.4))


## 내 수송대가 갈 남은 길: 점선
static func _draw_way(v: WorldView, world: World, convoy: Army) -> void:
	if convoy.realm != world.player_realm or not convoy.has_load():
		return
	var a := v.to_screen(convoy.world_pos(world))
	for i in range(convoy.leg + 1, convoy.path.size()):
		var b := v.to_screen(world.cities[convoy.path[i]].world_pos)
		if convoy.boats > 0 and i > convoy.leg + 1 and Waterways.has(world, convoy.path[i - 1], convoy.path[i]):
			var pts := Waterways.line(world, convoy.path[i - 1], convoy.path[i])
			for k in pts.size() - 1:
				v.draw_dashed_line(v.to_screen(pts[k]), v.to_screen(pts[k + 1]), Color(1, 0.9, 0.6, 0.8), 2.0, 6.0)
		else:
			v.draw_dashed_line(a, b, Color(1, 0.9, 0.6, 0.8), 2.0, 6.0)
		a = b


## 짐 실은 배: 나무 배 몸통 + 세력 색 돛
static func _draw_boat(v: WorldView, p: Vector2, color: Color) -> void:
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(-9, -2), p + Vector2(9, -2), p + Vector2(6, 4), p + Vector2(-6, 4)]), Color(0.45, 0.3, 0.16))
	v.draw_line(p + Vector2(0, -2), p + Vector2(0, -15), Color(0.2, 0.15, 0.1), 1.5)
	v.draw_rect(Rect2(p + Vector2(-5, -14), Vector2(10, 9)), color)
	v.draw_rect(Rect2(p + Vector2(-5, -14), Vector2(10, 9)), Color(0, 0, 0, 0.6), false, 1.0)


## 뱃길: 강줄기를 따라 하늘색 점선. 양 끝이 모두 내 나루면 굵고 밝게 (수송선이 다닐 수 있는 구간)
static func draw_waterways(v: WorldView, world: World) -> void:
	var view := Rect2(Vector2.ZERO, v.size).grow(200.0)
	for key: Vector2i in world.waterways:
		if not view.has_point(v.to_screen(world.cities[key.x].world_pos)) and not view.has_point(v.to_screen(world.cities[key.y].world_pos)):
			continue
		var me := world.player_realm
		var mine := me != RealmData.NONE and world.cities[key.x].realm == me and world.cities[key.y].realm == me
		var pts := Waterways.line(world, key.x, key.y)
		for i in pts.size() - 1:
			v.draw_dashed_line(v.to_screen(pts[i]), v.to_screen(pts[i + 1]), Color(0.75, 0.97, 1.0, 0.95) if mine else Color(0.55, 0.8, 0.95, 0.5),
					3.0 if mine else 1.5, 7.0)


## 요충지 나루: 빼앗기면 보급로가 끊기거나 적의 배가 깊이 들어오는 곳에 금빛 마름모 (KeyPorts, 2026-12-26)
static func draw_key_ports(v: WorldView, world: World) -> void:
	var view := Rect2(Vector2.ZERO, v.size).grow(20.0)
	for r in world.realms:
		for c: int in KeyPorts.of_realm(world, r.id):
			var p := v.to_screen(world.cities[c].world_pos)
			if view.has_point(p):
				var m := 21.0
				v.draw_polyline(PackedVector2Array([p + Vector2(0, -m), p + Vector2(m, 0), p + Vector2(0, m), p + Vector2(-m, 0), p + Vector2(0, -m)]),
						Color(1.0, 0.72, 0.15), 3.0)


## 집결 중 (Muster): 현마다 집결지로 걸어오는 병사를 작은 깃발로. 돌려주는 값 = 집결지 깃발 글자 "모인 수/전체 (집결 n일 남음)"
static func _draw_muster(v: WorldView, world: World, army: Army, color: Color) -> String:
	var coming := 0
	for part in army.contingents:
		if int(part.arrive) <= world.today:
			continue
		coming += int(part.count)
		var q := v.to_screen(muster_pos(world, army, part))
		v.draw_line(q, q + Vector2(0, -12), Color(0.2, 0.15, 0.1), 1.5)
		v.draw_rect(Rect2(q + Vector2(0, -12), Vector2(9, 6)), color)
		if v.zoom >= WorldView.COUNTY_LABEL_ZOOM:
			v.draw_label(q + Vector2(11, -6), str(int(part.count)), 11, Color.WHITE)
	var all := army.alive_count()
	return "%d/%d (집결 %d일 남음)" % [maxi(all - coming, 0), all, maxi(army.muster_until - world.today, 0)]


## 집결지로 걸어오는 한 현 병사들의 지금 자리
static func muster_pos(world: World, army: Army, part: Dictionary) -> Vector2:
	var share := clampf(float(world.today - int(part.from)) / maxf(int(part.arrive) - int(part.from), 1.0), 0.0, 1.0)
	return world.cities[int(part.city)].world_pos.lerp(world.cities[army.path[0]].world_pos, share)


## 영채: 나무 울타리 네모 + 세력 색 테두리 + 창고 군량 (수비대가 없으면 회색)
static func draw_depot(v: WorldView, world: World, depot: Depot) -> void:
	var p := v.to_screen(depot.world_pos(world))
	var color := Realms.realm_color(world, depot.realm)
	var guarded := depot.guard(world) != null
	var box := Rect2(p + Vector2(-9, -9), Vector2(18, 18))
	v.draw_rect(box, Color(0.45, 0.32, 0.18) if guarded else Color(0.4, 0.4, 0.4))
	v.draw_rect(box, color, false, 2.5)
	for i in 4:
		v.draw_line(p + Vector2(-9 + i * 6, -12), p + Vector2(-9 + i * 6, -9), Color(0.3, 0.2, 0.1), 2.0)
	var text := "영채 %d일분" % int(depot.food / maxf(Depots.consumption(world, depot), 1.0)) if depot.realm == world.player_realm else "적 영채"
	v.draw_label(p + Vector2(12, 14), text, 11, Color(1, 0.9, 0.7))


## 척후: 작은 눈 모양 + 시야 둘레 점선 + 가는 쪽 선 (내 척후만 그림)
static func draw_scout(v: WorldView, scout: Scout) -> void:
	var p := v.to_screen(scout.pos)
	var r := GameConfig.VISION_SCOUT * v.zoom
	v.draw_arc(p, r, 0, TAU, 48, Color(1, 1, 0.8, 0.35), 1.5, true)
	if scout.state == Scout.State.GO:
		v.draw_dashed_line(p, v.to_screen(scout.target), Color(1, 1, 0.8, 0.6), 1.5, 6.0)
	v.draw_circle(p, 6.0, Color(0.15, 0.15, 0.15))
	v.draw_circle(p, 3.0, Color(1, 1, 0.7))
	v.draw_label(p + Vector2(8, -6), "척후 (%s)" % Scout.STATE_NAMES[scout.state], 11, Color(1, 1, 0.8))


## 백성이 알려 온 적의 자리: 붉은 느낌표 (본 날의 자리라 지금은 옮겨 갔을 수 있음)
static func draw_report(v: WorldView, world: World, report: Dictionary) -> void:
	var p := v.to_screen(report.pos)
	v.draw_circle(p, 9.0, Color(0.75, 0.1, 0.1, 0.85))
	v.draw_arc(p, 9.0, 0, TAU, 24, Color.WHITE, 1.5, true)
	v.draw_label(p + Vector2(-3, 5), "!", 15, Color.WHITE)
	var ago := world.today - int(report.seen_day)
	v.draw_label(p + Vector2(12, 4), "적 목격 (%s)" % ("오늘" if ago <= 0 else "%d일 전" % ago), 11, Color(1, 0.8, 0.8))


## 멀리서 본 전투: 빨간 동그라미 + ⚔ (끝난 전투는 회색)
static func draw_battle_icon(v: WorldView, world: World, wb: WarBattle, p: Vector2) -> void:
	var color := Color(0.85, 0.2, 0.15) if not wb.battle.finished else Color(0.5, 0.5, 0.5)
	v.draw_circle(p, 12.0, color)
	v.draw_arc(p, 12.0, 0, TAU, 24, Color.WHITE, 2.0, true)
	v.draw_string(v.get_theme_default_font(), p + Vector2(-8, 6), "⚔", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	v.draw_label(p + Vector2(15, 5), wb.title(world), 13, Color(1, 0.85, 0.8))


## 길 위의 군대(내 시야 안), 내 척후, 백성이 알려 온 적의 자리
static func draw_movers(view: WorldView, world: World) -> void:
	for army in shown_armies(world):
		draw_army(view, world, army)
	for scout in world.war.scouts:
		if scout.realm == world.player_realm:
			draw_scout(view, scout)
	for r in shown_reports(world):
		draw_report(view, world, r)


## 지도에 깃발로 나오는 군대: 내 편이거나 내 시야 안 (커서 설명 MoverTip 도 이것만 봄)
static func shown_armies(world: World) -> Array[Army]:
	return world.war.armies.filter(func(a: Army) -> bool:
		return a.state in [Army.State.MARCH, Army.State.WAIT, Army.State.CAMP, Army.State.BLOCKADE, Army.State.MUSTER] \
				and Vision.sees_army(world, world.player_realm, a))


## 지도에 느낌표로 나오는 보고. 식량·기근 알림은 적 표시가 아니므로 뺌
static func shown_reports(world: World) -> Array[Dictionary]:
	return world.war.reports.filter(func(r: Dictionary) -> bool: return r.get("kind", "") != "domestic")


## 내 시야 안의 전투: 멀리서는 ⚔ 표시, 가까이(평면 보기)서는 블록
static func draw_battles(v: WorldView, world: World, detailed: bool) -> void:
	for wb in world.war.battles:
		if not Vision.sees_battle(world, world.player_realm, wb):
			continue
		if not detailed:
			draw_battle_icon(v, world, wb, v.to_screen(wb.world_pos) + WorldView._BATTLE_ICON_OFFSET)
			continue
		var top_left := v.to_screen(v.battle_origin(wb))  # 화면 밖 전투는 그리지 않음 (좌표가 너무 커서 작은 도형이 깨짐)
		if Rect2(top_left, Vector2(wb.battle.width, wb.battle.height) * v.tile_px()).intersects(Rect2(Vector2.ZERO, v.size)):
			BattlePainter.draw_battle(v, wb.battle, top_left, v.tile_px())
