class_name MapStage
extends Control
## 이 파일이 하는 일: 화면 왼쪽의 "지도 자리". 전국 지도(WorldView)와 입체 성 화면(IsoCityView)·
## 입체 들판 전투 화면(IsoFieldView)을 겹쳐 두고 오갑니다. (사용자 결정 2026-12-27: 입체가 도시의 기본 화면, 2026-12-28: 들판 전투도)
##
##   전국 지도 → 입체: 성 위에서 휠로 확대하거나, 성을 두 번 누르거나, 옆 패널의 도시 이름·공성전을 누름
##                    들판 전투도 똑같이: 그 자리에서 확대, ⚔ 를 두 번 누르기, 옆 패널의 전투 이름
##   입체 → 전국 지도: 휠로 끝까지 축소, Esc, [전국 지도로]
##   오른쪽 클릭: 바로 앞에 보던 화면으로 (back, 사용자 결정 2027-01-02). 지나온 화면은 _past 에 쌓고, 전국 지도로 나가면 비움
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
## 오른쪽 클릭으로 되짚어 갈 수 있는 화면 수
const PAST_MAX := 20

var world: World
var world_view: WorldView
var iso_view: IsoCityView
var field_view: IsoFieldView
## 백성의 보고 팝업 (지도 왼쪽 위, 어느 화면에서나 보임)
var report_toast: ReportToast
## 평면 지도의 건설 도구와 공사 현황 줄, 마우스 아래 정보
var palette: BuildPalette
var build_label: Label
var hover_label: MapHover
## 출정 목표를 지도에서 고르는 동안의 안내 (보이는 동안 = 고르는 중)
var target_overlay: TargetOverlay
var selected_city := 0
## 평면 지도를 쓰는 중 (성 위에서 확대해도 입체로 넘어가지 않음)
var flat_mode := false
## 전국 지도와 그 아래 줄들의 묶음 (입체 화면이 열리면 숨김)
var _flat: VBoxContainer
var _legend: MapLegend
var _build_message := ""
## 지나온 화면들 (_here 의 모양)
var _past: Array[Dictionary] = []
## true 면 화면을 옮겨도 _past 에 쌓지 않음 (이미 쌓았거나 되돌아가는 중)
var _quiet := false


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
	world_view.flying_off.connect(_remember)
	world_view.tile_clicked.connect(_on_tile_clicked)
	world_view.battle_clicked.connect(func(wb: WarBattle) -> void:
		if not target_overlay.visible:
			battle_picked.emit(wb)
		elif wb.kind == WarBattle.Kind.SIEGE:  # 공성전이 벌어지는 성을 목표로
			_finish_pick(wb.city))
	world_view.zoomed_out.connect(func() -> void:
		if flat_mode:
			_past.clear()  # 평면 보기에서 멀리 물러남 = 전국 지도로 나감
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
	hover_label = MapHover.new()
	world_view.add_child(hover_label)
	hover_label.setup(world_view)
	target_overlay = TargetOverlay.new()
	world_view.add_child(target_overlay)
	target_overlay.setup(world_view)
	target_overlay.cancelled.connect(cancel_pick)
	var mover_tip := MoverTip.new()
	world_view.add_child(mover_tip)
	mover_tip.setup(world_view, target_overlay)

	iso_view = IsoCityView.new()
	add_child(iso_view)
	iso_view.setup(game.time)
	iso_view.tile_clicked.connect(_on_iso_tile_clicked)
	iso_view.leave_requested.connect(_leave_all)
	iso_view.flat_requested.connect(func(c: int) -> void: _show_flat(world.cities[c].world_pos))
	field_view = IsoFieldView.new()
	add_child(field_view)
	field_view.leave_requested.connect(_leave_all)
	field_view.flat_requested.connect(func(wb: WarBattle) -> void: _show_flat(wb.world_pos))
	report_toast = ReportToast.new()
	report_toast.fly_requested.connect(go_to_point)
	add_child(report_toast)
	_update_rows()


func show_world(p_world: World) -> void:
	world = p_world
	flat_mode = false
	target_overlay.stop()
	_leave_all()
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
		if _here() != {"city": city_id}:
			_remember()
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
				if field_view.shown != wb or not field_view.visible:
					_remember()
				enter_battle(wb)
			else:
				world_view.fly_to_battle(wb)
			return
	_remember()
	_quiet = true  # 입체 화면을 떠나며 이미 적어 둠
	leave_iso()
	world_view.fly_to_point(p)
	_quiet = false


## 전국 지도에서 이 성을 가운데로. 성 안으로 들어가지 않음 (사용자 요청 2027-01-02: 세력 탭의 성과 세력을 누를 때)
func center_on_map(city_id: int) -> void:
	_remember()
	_quiet = true  # 떠난 화면은 위에서 이미 적어 둠
	drop_tools()
	flat_mode = false
	leave_iso()
	_update_rows()
	var zoom := clampf(world_view.zoom, GameConfig.MAP_CENTER_ZOOM_MIN, GameConfig.MAP_CENTER_ZOOM_MAX)
	world_view.fly_to_point(world.cities[city_id].world_pos, zoom * GameConfig.CITY_TILE_WORLD_UNITS)
	_quiet = false


func show_country() -> void:
	_leave_all()
	world_view.fit_all()


## 척후 보낼 자리 고르기: 전국 지도에서 고름
func pick_point() -> void:
	if in_iso():
		_remember()
	leave_iso()
	world_view.pick_point_mode = true


## 출정 목표 고르기: 전국 지도에서 떠나는 성 둘레를 보여 주고, 다음에 누르는 성을 target_picked 로 알림 (사용자 요청 2027-01-02)
## purpose 가 목표가 아니면 내 성을 고르는 것 (hint 를 안내로 보여 주고, 남의 성은 눌러도 그대로)
## around: 지도를 이 성 둘레로 (-1 이면 from). 떠나는 성을 고를 땐 from = 목표라 길이 목표까지 그려짐
func pick_target(from: int, near: PackedInt32Array, purpose := TargetOverlay.Purpose.TARGET, hint := "", around := -1) -> void:
	_remember()  # 오른쪽 클릭을 더 하면 고르기 전 화면으로
	flat_mode = false
	drop_tools()
	leave_iso()
	_update_rows()
	target_overlay.purpose = purpose
	target_overlay.hint = hint
	target_overlay.look_around(around if around >= 0 else from, near)
	target_overlay.start(from)


## 목표 고르기를 그만둠. 고르는 중이었으면 true (우클릭·Esc·[취소]·[출정] 단추)
func cancel_pick() -> bool:
	if not target_overlay.visible:
		return false
	_finish_pick(-1)
	return true


func _finish_pick(city_id: int) -> void:
	if city_id >= 0 and city_id == target_overlay.from:
		return  # 떠나는 성과 닿을 성은 같을 수 없음
	if city_id >= 0 and target_overlay.purpose != TargetOverlay.Purpose.TARGET and world.cities[city_id].realm != world.player_realm:
		return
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


## 전국 지도로 아주 나감 (되짚어 갈 화면도 비움)
func _leave_all() -> void:
	_past.clear()
	leave_iso()


# ─────────────────────────────────────────────
# 오른쪽 클릭 = 바로 앞 화면 (2027-01-02)
# ─────────────────────────────────────────────

## 지금 보는 화면: 성(city) / 들판 전투(battle) / 지도(camera 와 평면 보기인지)
func _here() -> Dictionary:
	if iso_view.visible:
		return {"city": iso_view._city_id}
	if field_view.visible:
		return {"battle": field_view.shown}
	return {"camera": world_view.camera(), "flat": flat_mode}


func _remember() -> void:
	if _quiet:
		return
	_past.append(_here())
	if _past.size() > PAST_MAX:
		_past.pop_front()


## 휠로 확대해 들어올 때: 돌아올 자리는 입체로 넘어가기 직전보다 한 걸음 물러난 지도 (날아온 것이면 떠난 자리가 이미 적혀 있음)
func _remember_zoom() -> void:
	if not world_view.flew:
		_past.append({})


## 한 단계 뒤로. 되돌릴 것이 없으면 false
func back() -> bool:
	if cancel_pick():  # 출정할 성을 지도에서 고르는 중이면 그것부터 그만둠
		return true
	if world_view.pick_point_mode:  # 척후 자리 고르기를 그만둠
		world_view.pick_point_mode = false
		return true
	if palette.tool != BuildPalette.NO_TOOL or iso_view.palette.tool != BuildPalette.NO_TOOL:
		drop_tools()
		return true
	if _past.is_empty():
		var inside := in_iso()
		leave_iso()
		return inside
	var to: Dictionary = _past.pop_back()
	if to.has("battle") and not (world.war.battles.has(to.battle) and IsoFieldView.can_show(world, to.battle)):
		return back()  # 그사이 끝나 사라진 전투는 건너뜀
	if to.has("city"):
		flat_mode = false
		enter_city(to.city)
	elif to.has("battle"):
		flat_mode = false
		enter_battle(to.battle)
	else:
		flat_mode = to.get("flat", false)
		leave_iso()
		if to.has("camera"):
			world_view.set_camera(to.camera)
		_update_rows()
	return true


## 성 위에서 확대했거나 성으로 날아가 닿음
func _on_city_entered(city_id: int) -> void:
	if not flat_mode and not in_iso() and not target_overlay.visible:
		_remember_zoom()
		enter_city(city_id)


## 들판 전투 자리에서 확대했거나 그 전투로 날아가 닿음 (날아가는 사이 끝나 사라졌으면 그대로 전국 지도)
func _on_battle_entered(wb: WarBattle) -> void:
	if not flat_mode and not in_iso() and not target_overlay.visible and world.war.battles.has(wb) and IsoFieldView.can_show(world, wb):
		_remember_zoom()
		enter_battle(wb)


## 입체 화면의 [평면 보기]
func _show_flat(at: Vector2) -> void:
	_remember()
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
