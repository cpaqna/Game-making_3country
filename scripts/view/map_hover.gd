class_name MapHover
extends Label
## 이 파일이 하는 일: 전국 지도 왼쪽 아래 구석에 마우스 아래 칸(성·들판 지형·전장)의 정보 한 줄을 띄웁니다.
## 보여 주기만 하고 값을 바꾸지 않습니다.

var view: WorldView


func setup(p_view: WorldView) -> void:
	view = p_view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("normal", UiTheme.float_box())
	visible = false
	view.hover_changed.connect(_on_hover_changed)
	view.field_hovered.connect(_on_field_hovered)


## 들판 위: 지형 칸 정보 한 줄 (사용자 결정 2026-12-13: 전국 1.4km 지형 칸)
func _on_field_hovered(cell: Vector2i) -> void:
	var wb := view.field_battle_at(view.hover_world)
	if wb != null:
		_set_hover(IsoFieldLayer.tile_text(view.world, wb, view.field_battle_tile(view.hover_world)))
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
	var city := view.world.cities[city_id]
	if x < 0:
		_set_hover("%s (%s)" % [city.name, Realms.realm_name(view.world, city.realm)])
		return
	_set_hover(BuildActions.tile_text(view.world, city_id, x, y))


## 지도 구석의 칸 정보 글자를 바꿈 (빈 글이면 숨김)
func _set_hover(info: String) -> void:
	text = info
	visible = info != ""
	# 글 길이가 바뀌면 크기를 다시 맞추고 지도 왼쪽 아래 구석에 붙임
	reset_size()
	position = Vector2(0, view.size.y - size.y)
