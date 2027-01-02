class_name MapStage
extends Control
## 이 파일이 하는 일: 화면 왼쪽의 "지도 자리". 전국 지도(WorldView)와 입체 성 화면(IsoCityView)·
## 입체 들판 전투 화면(IsoFieldView)을 겹쳐 두고 오갑니다. (사용자 결정 2026-12-27: 입체가 도시의 기본 화면, 2026-12-28: 들판 전투도)
##
##   전국 지도 → 입체: 성 위에서 휠로 확대하거나, 성을 두 번 누르거나, 옆 패널의 도시 이름·공성전을 누름
##                    들판 전투도 똑같이: 그 자리에서 확대, ⚔ 를 두 번 누르기, 옆 패널의 전투 이름
##   입체 → 전국 지도: 휠로 끝까지 축소, Esc, [전국 지도로]
##   [평면 보기]: 예전처럼 위에서 내려다본 격자 지도 (멀리 물러나면 풀리고, 다시 확대하면 입체)
## 옆 정보창은 그대로 보이므로, 입체 화면을 보면서 전쟁 탭에서 전령 명령을 내릴 수 있습니다.
## 화면만 다루고 데이터는 바꾸지 않습니다. 건설은 BuildActions 에 요청만 합니다.

## 도시를 골랐을 때 / 전투를 골랐을 때
signal city_picked(city_id: int)
signal battle_picked(wb: WarBattle)
## 출정 목표를 지도에서 골랐을 때 (-1 = 취소)
signal target_picked(city_id: int)

## 두 지도 위치가 같은 곳인지 보는 거리 (지도 좌표)
const SAME_PLACE := 0.01
## 출정 목표를 고를 때 성들을 지도 가장자리의 명패·명령 단추에서 떼어 두는 여백 (픽셀)
const TARGET_MARGIN := Vector2(190, 170)

var world: World
var world_view: WorldView
var iso_view: IsoCityView
var field_view: IsoFieldView
## 백성의 보고 팝업 (지도 왼쪽 위, 어느 화면에서나 보임)
var report_toast: ReportToast
## 평면 지도의 건설 도구와 공사 현황 줄, 마우스 아래 정보
var palette: BuildPalette
var build_label: Label
var hover_label: Label
## 출정 목표를 지도에서 고르는 동안의 안내 (보이는 동안 = 고르는 중)
var target_overlay: TargetOverlay
var selected_city := 0
## 평면 지도를 쓰는 중 (성 위에서 확대해도 입체로 넘어가지 않음)
var flat_mode := false
## 전국 지도와 그 아래 줄들의 묶음 (입체 화면이 열리면 숨김)
var _flat: VBoxContainer
var _legend: MapLegend
var _build_message := ""


## 화면을 엮음 (Dashboard 가 한 번 부름)
func setup(game: GameLoop) -> void:
	clip_contents = true
	_flat = VBoxContainer.new()
	_flat.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_flat)
	world_view = WorldView.new()
	world_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_view.city_clicked.connect(func(c: int) -> void:
		if target_overlay.visible:
			_finish_pick(c)
		else:
			city_picked.emit(c))
	world_view.city_entered.connect(_on_city_entered)
	world_view.battle_entered.connect(_on_battle_entered)
	world_view.tile_clicked.connect(_on_tile_clicked)
	world_view.hover_changed.connect(_on_hover_changed)
	world_view.field_hovered.connect(_on_field_hovered)
	world_view.battle_clicked.connect(func(wb: WarBattle) -> void:
		if not target_overlay.visible:
			battle_picked.emit(wb)
		elif wb.kind == WarBattle.Kind.SIEGE:  # 공성전이 벌어지는 성을 목표로
			_finish_pick(wb.city))
	world_view.zoomed_out.connect(func() -> void:
		flat_mode = false
		drop_tools()
		_update_rows())
	_flat.add_child(world_view)
	palette = BuildPalette.new()
	_flat.add_child(palette)
	palette.setup(game.time)
	palette.tool_changed.connect(func(_t: int) -> void: update_build_label())
	# 범례: 칸 색깔이 무슨 건물인지 (이방·농경지 등 저절로 생기는 건물 포함)
	_legend = MapLegend.new()
	_flat.add_child(_legend)
	# 공사 현황은 한 줄만 (넘치면 잘리고, 마우스를 올리면 전체 글이 뜸)
	build_label = Label.new()
	build_label.clip_text = true
	build_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_flat.add_child(build_label)
	# 마우스 아래 칸 정보는 지도 왼쪽 아래 구석에 겹쳐 띄움
	hover_label = Label.new()
	hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_label.add_theme_stylebox_override("normal", UiTheme.float_box())
	hover_label.visible = false
	world_view.add_child(hover_label)
	target_overlay = TargetOverlay.new()
	world_view.add_child(target_overlay)
	target_overlay.setup(world_view)
	target_overlay.cancelled.connect(cancel_pick)

	iso_view = IsoCityView.new()
	add_child(iso_view)
	iso_view.setup(game.time)
	iso_view.tile_clicked.connect(_on_iso_tile_clicked)
	iso_view.leave_requested.connect(leave_iso)
	iso_view.flat_requested.connect(func(c: int) -> void: _show_flat(world.cities[c].world_pos))
	field_view = IsoFieldView.new()
	add_child(field_view)
	field_view.leave_requested.connect(leave_iso)
	field_view.flat_requested.connect(func(wb: WarBattle) -> void: _show_flat(wb.world_pos))
	report_toast = ReportToast.new()
	report_toast.fly_requested.connect(go_to_point)
	add_child(report_toast)
	_update_rows()


func show_world(p_world: World) -> void:
	world = p_world
	flat_mode = false
	target_overlay.stop()
	leave_iso()
	world_view.show_world(world)
	world_view.fit_all()
	report_toast.reset(world)


## 옆 패널이 보여 줄 도시가 바뀜
func select_city(city_id: int) -> void:
	selected_city = city_id
	world_view.selected_city = city_id
	world_view.queue_redraw()
	update_build_label()


# ─────────────────────────────────────────────
# 전국 지도 ↔ 입체 화면 (성, 들판 전투)
# ─────────────────────────────────────────────

## 이 도시로: 전국 지도에서는 날아간 뒤 입체로, 이미 입체 화면이면 바로 그 도시로
func go_to_city(city_id: int) -> void:
	flat_mode = false
	if in_iso():
		enter_city(city_id)
	else:
		world_view.fly_to(city_id)


## 지도 위 한 점으로: 전투가 벌어지는 자리면 입체로, 아니면(군대·척후) 전국 지도에서 그 자리로
func go_to_point(p: Vector2) -> void:
	for wb in world.war.battles:
		if wb.world_pos.distance_to(p) >= SAME_PLACE:
			continue
		if wb.kind == WarBattle.Kind.SIEGE:
			go_to_city(wb.city)
			return
		if IsoFieldView.can_show(world, wb):
			flat_mode = false
			if in_iso():
				enter_battle(wb)
			else:
				world_view.fly_to_battle(wb)
			return
	leave_iso()
	world_view.fly_to_point(p)


func show_country() -> void:
	leave_iso()
	world_view.fit_all()


## 척후 보낼 자리 고르기: 전국 지도에서 고름
func pick_point() -> void:
	leave_iso()
	world_view.pick_point_mode = true


## 출정 목표 고르기: 전국 지도에서 떠나는 성 둘레를 보여 주고, 다음에 누르는 성을 target_picked 로 알림 (사용자 요청 2027-01-02)
func pick_target(from: int, near: PackedInt32Array) -> void:
	flat_mode = false
	drop_tools()
	leave_iso()
	_update_rows()
	# 떠나는 성과 가까운 적 성들이 한눈에 들어오게. 현 이름이 안 보일 만큼 물러나야 하면 거기까지만 담음
	var box := Rect2(world.cities[from].world_pos, Vector2.ZERO)
	var zoom := GameConfig.TARGET_PICK_ZOOM
	for c in near:
		var wider := box.expand(world.cities[c].world_pos)
		var room := (world_view.size - TARGET_MARGIN * 2.0) / wider.size.max(Vector2.ONE)
		if minf(room.x, room.y) < WorldView.COUNTY_LABEL_ZOOM:
			break
		box = wider
		zoom = minf(zoom, minf(room.x, room.y))
	world_view.look_at_point(box.get_center(), zoom * GameConfig.CITY_TILE_WORLD_UNITS)
	target_overlay.start(from)


## 목표 고르기를 그만둠. 고르는 중이었으면 true (우클릭·Esc·[취소]·[출정] 단추)
func cancel_pick() -> bool:
	if not target_overlay.visible:
		return false
	_finish_pick(-1)
	return true


func _finish_pick(city_id: int) -> void:
	if city_id == target_overlay.from:
		return  # 떠나는 성은 목표가 될 수 없음
	target_overlay.stop()
	target_picked.emit(city_id)


## 입체 화면(성 또는 들판 전투)을 보는 중인지
func in_iso() -> bool:
	return iso_view.visible or field_view.visible


## 입체 성 화면을 엶
func enter_city(city_id: int) -> void:
	drop_tools()
	field_view.close_view()
	world_view.look_at_city(city_id)  # 나올 때 이 성이 가운데에 보이게
	_flat.visible = false
	iso_view.open(world, city_id)
	city_picked.emit(city_id)
	var wb := iso_view.my_siege()
	if wb != null:
		battle_picked.emit(wb)  # 내 공성전이면 옆 패널에 전령 명령을 바로 보여 줌


## 입체 들판 전투 화면을 열고, 옆 패널에 그 전투(내 전투면 전령 명령도)를 보여 줌
func enter_battle(wb: WarBattle) -> void:
	drop_tools()
	iso_view.close_view()
	world_view.look_at_point(wb.world_pos)  # 나올 때 이 전장이 가운데에 보이게
	_flat.visible = false
	field_view.open(world, wb)
	battle_picked.emit(wb)


## 전국 지도로 돌아감 (입체 화면이 아니면 아무 일 없음)
func leave_iso() -> void:
	if not in_iso():
		return
	iso_view.close_view()
	field_view.close_view()
	_flat.visible = true
	_update_rows()
	world_view.queue_redraw()


## 성 위에서 확대했거나 성으로 날아가 닿음
func _on_city_entered(city_id: int) -> void:
	if not flat_mode and not in_iso() and not target_overlay.visible:
		enter_city(city_id)


## 들판 전투 자리에서 확대했거나 그 전투로 날아가 닿음 (날아가는 사이 끝나 사라졌으면 그대로 전국 지도)
func _on_battle_entered(wb: WarBattle) -> void:
	if not flat_mode and not in_iso() and not target_overlay.visible and world.war.battles.has(wb) and IsoFieldView.can_show(world, wb):
		enter_battle(wb)


## 입체 화면의 [평면 보기]
func _show_flat(at: Vector2) -> void:
	flat_mode = true
	leave_iso()
	world_view.look_at_point(at, GameConfig.FLY_TO_TILE_PX)


## 건설 도구·범례·공사 줄은 평면 지도로 성을 볼 때만 (전국 지도를 넓게)
func _update_rows() -> void:
	palette.visible = flat_mode
	_legend.visible = flat_mode
	build_label.visible = flat_mode


# ─────────────────────────────────────────────
# 건설
# ─────────────────────────────────────────────

## 들고 있던 건설 도구를 모두 내려놓음
func drop_tools() -> void:
	for p: BuildPalette in [palette, iso_view.palette]:
		if p.tool != BuildPalette.NO_TOOL:
			p.select_tool(BuildPalette.NO_TOOL)


func _on_tile_clicked(city_id: int, x: int, y: int) -> void:
	if palette.tool == BuildPalette.NO_TOOL:
		return
	if world_view.tile_px() < GameConfig.BUILD_MIN_TILE_PX:
		_build_message = "칸이 너무 작습니다. 조금 더 확대한 뒤 눌러 주세요."
	else:
		_build_message = BuildActions.apply(world, city_id, x, y, palette.tool)
	world_view.queue_redraw()
	update_build_label()


## 입체 성 화면에서 칸을 눌렀을 때 (입체 화면 자체 건설 도구 사용)
func _on_iso_tile_clicked(city_id: int, x: int, y: int) -> void:
	iso_view.show_build_message(BuildActions.apply(world, city_id, x, y, iso_view.palette.tool))


## 공사 현황 한 줄 (BuildActions.status_text)
func update_build_label() -> void:
	if world == null:
		return
	var text := BuildActions.status_text(world.cities[selected_city], palette.tool, _build_message,
			"건물 버튼을 고른 뒤 확대한 내 도시 칸을 누르면 착공 (건설 모드 동안 일시정지)")
	build_label.text = text
	build_label.tooltip_text = text


# ─────────────────────────────────────────────
# 마우스 아래 정보
# ─────────────────────────────────────────────

## 들판 위: 지형 칸 정보 한 줄 (사용자 결정 2026-12-13: 전국 1.4km 지형 칸)
func _on_field_hovered(cell: Vector2i) -> void:
	var wb := world_view.field_battle_at(world_view.hover_world)
	if wb != null:
		_set_hover(IsoFieldLayer.tile_text(world, wb, world_view.field_battle_tile(world_view.hover_world)))
		return
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	if cell.x < 0 or cell.y < 0 or cell.x >= WorldTerrain.WIDTH or cell.y >= WorldTerrain.HEIGHT:
		_set_hover("")
		return
	var k := WorldTerrain.at(p)
	_set_hover("들판 (%d, %d) · 지형 %s · 길 행군 속도 %d%% · 들판 이동 %d%% · 숨기 %s" % [cell.x, cell.y, WorldTerrain.NAMES[k],
		roundi(GameConfig.TERRAIN_ROAD_SPEED[k] * 100), roundi(GameConfig.TERRAIN_FIELD_SPEED[k] * 100),
		"좋음" if GameConfig.TERRAIN_HIDE[k] <= 0.6 else ("조금" if GameConfig.TERRAIN_HIDE[k] < 1.0 else "없음")])


## 마우스 아래 정보 한 줄
func _on_hover_changed(city_id: int, x: int, y: int) -> void:
	if city_id < 0:
		_set_hover("")
		return
	var city := world.cities[city_id]
	if x < 0:
		_set_hover("%s (%s)" % [city.name, Realms.realm_name(world, city.realm)])
		return
	_set_hover(BuildActions.tile_text(world, city_id, x, y))


## 지도 구석의 칸 정보 글자를 바꿈 (빈 글이면 숨김)
func _set_hover(text: String) -> void:
	hover_label.text = text
	hover_label.visible = text != ""
	# 글 길이가 바뀌면 크기를 다시 맞추고 지도 왼쪽 아래 구석에 붙임
	hover_label.reset_size()
	hover_label.position = Vector2(0, world_view.size.y - hover_label.size.y)
