class_name CityTileAtlas
extends SubViewport
## 이 파일이 하는 일: 도시 칸 그림(CityTileIcons 의 종류 V)을 게임 시작 때 한 번만 그려 "그림 묶음"(아틀라스) 텍스처로 만듭니다.
##
## 칸마다 집·나무 도형을 매번 새로 그리면 확대했을 때 느려집니다. (2026-12-15 측정: 약 8배)
## 그래서 그림 종류마다 CELL 픽셀 칸에 한 번 그려 두고, 화면에서는 텍스처 조각 하나만 붙입니다.
## 나중에 진짜 그림 파일이 생기면 이 아틀라스를 그림 파일로 바꾸면 됩니다.
## WorldView 가 자식으로 하나 만들어 두면, 그려진 뒤 texture 가 채워지고 스스로 사라집니다.
## 텍스처가 아직 없으면(첫 한두 프레임, 명령줄 점검) CityTilePainter 는 그림 없이 바탕만 그립니다.

## 그림 한 종류의 크기(픽셀). 칸이 이보다 크게 보이면 조금 흐려짐
const CELL := 64
## 아틀라스 한 줄에 놓는 그림 수
const COLUMNS := 8

## 완성된 아틀라스 (없으면 null)
static var texture: Texture2D = null


func _ready() -> void:
	if texture != null:
		queue_free()
		return
	var rows := ceili(float(CityTileIcons.V.COUNT) / COLUMNS)
	size = Vector2i(CELL * COLUMNS, CELL * rows)
	transparent_bg = true
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	canvas.draw.connect(func() -> void:
		for v in CityTileIcons.V.COUNT:
			CityTileIcons.draw_variant(canvas, v, cell_rect(v), float(CELL)))
	add_child(canvas)
	await RenderingServer.frame_post_draw
	var image := get_texture().get_image()
	if image != null and not image.is_empty():
		image.generate_mipmaps()  # 작게 볼 때 자글거리지 않게
		texture = ImageTexture.create_from_image(image)
	queue_free()


## 그림 종류 v 가 아틀라스 안 어디에 있는지 (픽셀 네모)
static func cell_rect(v: int) -> Rect2:
	return Rect2(Vector2((v % COLUMNS) * CELL, floori(float(v) / COLUMNS) * CELL), Vector2(CELL, CELL))


## 칸(rect) 위에 그림 종류 v 를 붙임. 아틀라스가 아직 없으면 아무것도 안 함
static func blit(ci: CanvasItem, v: int, rect: Rect2) -> void:
	if texture == null or v < 0:
		return
	ci.draw_texture_rect_region(texture, rect, cell_rect(v))
