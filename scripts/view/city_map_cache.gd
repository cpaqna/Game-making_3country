class_name CityMapCache
extends Node
## 이 파일이 하는 일: 도시 격자 지도 한 장을 통째로 그림 한 장(텍스처)으로 미리 그려 두는 "보관함"입니다. (그래픽 개선 2026-12-15)
##
## 칸이 몇천 개라 매 프레임 칸마다 그리면 느립니다. 그래서 지도 구조물이 바뀔 때만 다시 그리고,
## 평소에는 그림 한 장만 붙입니다. 공사 현장(진행 막대)은 날마다 바뀌므로 CityTilePainter 가 따로 위에 그립니다.
## 구조물이 바뀌었는지는 구조물 배열의 해시(지문)로 알아봅니다.
## 다시 그리는 동안(한 프레임)은 예전 그림을 그대로 보여 줍니다.
## WorldView 가 자식으로 하나 만들어 둡니다. 화면만 다루고 데이터는 바꾸지 않습니다.

## 칸이 이 픽셀 이하로 보일 때 미리 그린 그림을 씀 (더 크게 보면 칸마다 직접 그림: 그때는 보이는 칸이 적음)
const CACHE_MAX_PX := 32.0
## 미리 그린 그림의 가로·세로 최대 픽셀 (지도가 크면 칸당 픽셀을 줄임)
const MAX_TEXTURE_PX := 4096
## 칸 하나의 픽셀 (이보다 크게는 안 그림)
const CELL_PX := 32

## 지금 쓰는 보관함 (WorldView 가 정함)
static var instance: CityMapCache = null

## 다시 그린 그림이 준비되면 알림 (WorldView 가 화면을 다시 그림)
signal updated

## 지도 → { "key": 해시, "tex": 텍스처 }
var _entries := {}
## 지금 그리는 중인 지도 (한 번에 하나씩)
var _busy := false


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


## 이 지도의 미리 그린 그림. 아직 없으면 null (그 사이엔 칸마다 직접 그림)
func texture_for(map: CityMap) -> Texture2D:
	if CityTileAtlas.texture == null:
		return null  # 칸 그림 묶음이 아직 없으면 미리 그리지 않음
	var key := _key(map)
	var e: Dictionary = _entries.get(map, {})
	if e.get("key", -1) != key and not _busy:
		_render(map, key)
	return e.get("tex", null)


## 구조물·성안 표시가 바뀌면 달라지는 지문
func _key(map: CityMap) -> int:
	return hash(map.structure) ^ (hash(map.inside_wall) * 31) ^ map.width


## 보이지 않는 작은 화면(SubViewport)에 지도를 한 번 그리고 그림으로 떠 둠
func _render(map: CityMap, key: int) -> void:
	_busy = true
	var cell := clampi(floori(float(MAX_TEXTURE_PX) / maxi(map.width, map.height)), 4, CELL_PX)
	var vp := SubViewport.new()
	vp.size = Vector2i(map.width * cell, map.height * cell)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	canvas.draw.connect(func() -> void:
		for y in map.height:
			for x in map.width:
				CityTilePainter.draw_tile_static(canvas, map, x, y, Rect2(Vector2(x, y) * cell, Vector2(cell, cell)), float(cell)))
	vp.add_child(canvas)
	add_child(vp)
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	vp.queue_free()
	_busy = false
	if image == null or image.is_empty():
		return
	image.generate_mipmaps()  # 작게 줄여 볼 때 자글거리지 않게
	_entries[map] = {"key": key, "tex": ImageTexture.create_from_image(image)}
	updated.emit()
