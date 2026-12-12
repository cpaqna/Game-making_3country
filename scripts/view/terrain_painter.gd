class_name TerrainPainter
extends RefCounted
## 전국 지도의 땅 모양(지형)을 그리는 "붓"입니다. (Phase 4-⑥ 실제 지형)
##
## data/world_map.json 을 읽어 다음 순서로 그립니다.
##   1. 바탕 그림: 실제 고도 데이터로 만든 음영 기복 그림(산·평야·바다가 보임).
##      바다는 후한 시대 해안선으로 고쳐 두었습니다.
##   2. 호수: 후한 때 있던 호수(운몽택·거야택 등)
##   3. 강줄기: 황하·회수 하류는 후한 시대 물길, 사라진 제수·변수·사수 등도 포함
##   4. 지명 글자: 산·지역·바다·강·호수·관문 (확대 정도에 따라 일부만)
## 지도 좌표: 1칸 = 1.4km. 경위도 → 지도 좌표 계산식은 world_map.json 의 projection 참고.
## 이 파일은 그리기만 하고 게임 데이터를 바꾸지 않습니다.

## 바탕 그림이 없을 때 쓸 땅 색
const LAND_COLOR := Color(0.36, 0.42, 0.28)
const LAKE_COLOR := Color(0.24, 0.40, 0.58, 0.95)
const RIVER_COLOR := Color(0.28, 0.50, 0.82, 0.9)

## 지명 종류별 글자 모양: [글자 크기, 색, 이 확대 정도(지도 1칸당 픽셀) 이상에서 보임, 이 확대 정도 미만에서만 보임]
const LABEL_STYLES := {
	"region": [20, Color(1.0, 0.95, 0.85, 0.55), 0.0, 6.0],
	"sea": [20, Color(0.75, 0.88, 1.0, 0.8), 0.0, 1000.0],
	"mountain": [14, Color(1.0, 0.86, 0.62, 0.9), 0.0, 40.0],
	"river": [12, Color(0.75, 0.88, 1.0, 0.95), 1.0, 40.0],
	"lake": [12, Color(0.75, 0.88, 1.0, 0.95), 1.0, 40.0],
	"pass": [12, Color(1.0, 0.75, 0.70, 0.95), 1.0, 40.0],
}
const PASS_COLOR := Color(0.55, 0.12, 0.12)

## 지도 전체 크기 (지도 좌표)
var map_size := Vector2(1000, 700)

var _texture: Texture2D
## 강: [{name, width, points: PackedVector2Array, box: Rect2}]
var _rivers: Array = []
## 호수: [{name, points: PackedVector2Array}] (삼각형으로 나눌 수 있는 것만)
var _lakes: Array = []
## 지명: [{kind, name, pos: Vector2}]
var _labels: Array = []


## world_map.json 사전으로 준비합니다. (점 목록을 미리 Vector2 배열로 바꿔 두어 매 프레임 계산을 줄임)
func setup(terrain: Dictionary) -> void:
	var s: Array = terrain.get("size", [1000, 700])
	map_size = Vector2(float(s[0]), float(s[1]))
	var path: String = terrain.get("image", "")
	if path != "" and ResourceLoader.exists(path):
		_texture = load(path) as Texture2D
	for r in terrain.get("rivers", []):
		var pts := _to_points(r.points)
		if pts.size() < 2:
			continue
		_rivers.append({"name": r.name, "width": float(r.get("width", 1.0)), "points": pts, "box": _bounds(pts)})
	for l in terrain.get("lakes", []):
		var pts := _to_points(l.points)
		# 모양이 꼬인 다각형은 그릴 때 오류가 나므로 미리 걸러 냄
		if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
			_lakes.append({"name": l.name, "points": pts})
	for lb in terrain.get("labels", []):
		_labels.append({"kind": lb.kind, "name": lb.name, "pos": Vector2(lb.pos[0], lb.pos[1])})


## 지형 전체를 그립니다. origin = 지도 (0,0) 의 화면 위치, zoom = 지도 1칸당 픽셀
func draw(canvas: CanvasItem, origin: Vector2, zoom: float, view_size: Vector2, font: Font) -> void:
	var map_rect := Rect2(origin, map_size * zoom)
	if _texture != null:
		canvas.draw_texture_rect(_texture, map_rect, false)
	else:
		canvas.draw_rect(map_rect, LAND_COLOR)
	# 화면에 보이는 지도 영역 (보이지 않는 강은 건너뜀)
	var view := Rect2(-origin / zoom, view_size / zoom).grow(4.0)
	var xf := Transform2D(0.0, Vector2(zoom, zoom), 0.0, origin)
	for l in _lakes:
		canvas.draw_colored_polygon(xf * (l.points as PackedVector2Array), LAKE_COLOR)
	for r in _rivers:
		if not view.intersects(r.box):
			continue
		# 확대할수록 굵어짐 (큰 강 실제 폭 약 300m~1km)
		var w: float = r.width
		canvas.draw_polyline(xf * (r.points as PackedVector2Array), RIVER_COLOR, clampf(zoom * 0.25 * w, 1.0 * w, 40.0 * w), true)
	for lb in _labels:
		_draw_label(canvas, lb, origin + (lb.pos as Vector2) * zoom, zoom, font)


func _draw_label(canvas: CanvasItem, lb: Dictionary, p: Vector2, zoom: float, font: Font) -> void:
	var style: Array = LABEL_STYLES.get(lb.kind, LABEL_STYLES["region"])
	if zoom < style[2] or zoom >= style[3]:
		return
	var font_size: int = style[0]
	var text: String = lb.name
	if lb.kind == "pass":
		# 관문: 작은 세모 + 이름
		canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -6), p + Vector2(-6, 5), p + Vector2(6, 5)]), PASS_COLOR)
		canvas.draw_polyline(PackedVector2Array([p + Vector2(0, -6), p + Vector2(-6, 5), p + Vector2(6, 5), p + Vector2(0, -6)]), Color.WHITE, 1.0)
		p += Vector2(8, 5)
	else:
		# 글자 가운데가 지명 위치에 오도록
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		p += Vector2(-w / 2.0, font_size * 0.35)
	canvas.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.6))
	canvas.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, style[1])


static func _to_points(arr: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in arr:
		pts.append(Vector2(float(p[0]), float(p[1])))
	return pts


static func _bounds(pts: PackedVector2Array) -> Rect2:
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	return box
