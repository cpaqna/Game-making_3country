class_name IsoAtlas
extends Node
## 이 파일이 하는 일: 입체 성 화면의 그림 종류(IsoSprites.K)를 한 번만 그려 그림 묶음(아틀라스)과 타일셋(TileSet)을 만듭니다.
## (입체 성 화면 시험판 2026-12-16)
##
## 두 배 크기로 그린 뒤 반으로 줄여(슈퍼샘플링) 가장자리를 매끄럽게 합니다.
## 그림 칸마다 SEP 픽셀 틈을 두어, 멀리서 볼 때(밉맵) 옆 그림 색이 번지지 않게 합니다.
## 만들어진 tile_set 은 Godot 의 TileMapLayer 가 아이소메트릭 마름모 칸으로 바로 씁니다.
## 나중에 진짜 그림 파일이 생기면 texture 를 그 그림으로 바꾸면 됩니다 (칸 크기 128×192, 틈 8).

## 그림 칸 크기 (픽셀): 가로 = 마름모 가로, 세로 = 마름모 + 건물 높이
const CELL := Vector2i(128, 192)
## 그림 칸 사이 틈
const SEP := 8
## 한 줄에 놓는 그림 수
const COLUMNS := 8
## 그릴 때 배율 (2 = 두 배로 그려서 반으로 줄임)
const SUPERSAMPLE := 2

## 완성된 타일셋 (없으면 null). 그림 칸 좌표 = (종류 % COLUMNS, 종류 / COLUMNS)
static var tile_set: TileSet = null
## 그림 묶음 텍스처 (들판 지형·병사 무리는 타일셋 없이 이 그림에서 바로 오려 씀)
static var texture: Texture2D = null

## 준비되면 알림
signal ready_to_use


## 아직 없으면 그리기 시작 (한 프레임 걸림). 이미 있으면 바로 알림
func build() -> void:
	if tile_set != null:
		ready_to_use.emit.call_deferred()
		return
	var rows := ceili(float(IsoSprites.K.COUNT) / COLUMNS)
	var stride := Vector2(CELL.x + SEP, CELL.y + SEP)
	var vp := SubViewport.new()
	vp.size = Vector2i(stride.x * COLUMNS, stride.y * rows) * SUPERSAMPLE
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	canvas.scale = Vector2(SUPERSAMPLE, SUPERSAMPLE)
	canvas.draw.connect(func() -> void:
		for k in IsoSprites.K.COUNT:
			var cell := Vector2(k % COLUMNS, floori(float(k) / COLUMNS)) * stride
			IsoSprites.draw_kind(canvas, k, cell + IsoDraw.GROUND_CENTER))
	vp.add_child(canvas)
	add_child(vp)
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	vp.queue_free()
	if image == null or image.is_empty():
		return
	# 투명한 바탕(검정) 색이 줄일 때 가장자리에 섞여 검은 테두리가 생기지 않게, 투명 칸에 옆 색을 채워 둠
	image.fix_alpha_edges()
	image.resize(image.get_width() / SUPERSAMPLE, image.get_height() / SUPERSAMPLE, Image.INTERPOLATE_LANCZOS)
	image.fix_alpha_edges()
	image.generate_mipmaps()  # 멀리서 볼 때 자글거리지 않게
	texture = ImageTexture.create_from_image(image)
	tile_set = make_tile_set(texture)
	ready_to_use.emit()


## 그림 묶음 텍스처로 아이소메트릭 타일셋을 만듦
static func make_tile_set(atlas_texture: Texture2D) -> TileSet:
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN  # 지도 x → 오른쪽 아래, y → 왼쪽 아래
	ts.tile_size = Vector2i(int(IsoDraw.W), int(IsoDraw.H))
	var src := TileSetAtlasSource.new()
	src.texture = atlas_texture
	src.texture_region_size = CELL
	src.separation = Vector2i(SEP, SEP)
	ts.add_source(src, 0)
	# 그림 칸 가운데보다 마름모 가운데가 아래에 있으므로 그만큼 그림을 위로 올림
	var lift := int(IsoDraw.GROUND_CENTER.y - CELL.y * 0.5)
	for k in IsoSprites.K.COUNT:
		var coords := atlas_coords(k)
		src.create_tile(coords)
		src.get_tile_data(coords, 0).texture_origin = Vector2i(0, lift)
	return ts


## 그림 종류 → 타일셋 안 칸 좌표
static func atlas_coords(k: int) -> Vector2i:
	return Vector2i(k % COLUMNS, floori(float(k) / COLUMNS))


## 그림 종류 → 텍스처 안 그림 칸 네모 (픽셀)
static func region(k: int) -> Rect2:
	return Rect2(Vector2(atlas_coords(k) * (CELL + Vector2i(SEP, SEP))), Vector2(CELL))
