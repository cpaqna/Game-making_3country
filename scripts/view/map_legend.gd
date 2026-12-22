class_name MapLegend
extends HFlowContainer
## 지도 아래의 "범례" 한 줄입니다. (2026-12-15)
##
## 도시 격자 지도에서 칸 색깔이 무슨 건물인지 색 네모 + 이름으로 보여 줍니다.
## 이방(주거)·농경지·관시 같은 내정 건물은 플레이어가 짓지 않고 인구에 맞춰 저절로 생기므로
## 건설 버튼에는 없고, 여기서 색으로만 알아봅니다.
## 색은 CityTilePainter.STRUCTURE_COLORS 를 그대로 읽으므로, 그쪽 색을 바꾸면 범례도 따라 바뀝니다.
## 이 파일은 화면만 만들고 게임 데이터를 읽거나 바꾸지 않습니다.

const S := CityMap.Structure

## 범례에 보여 줄 구조물 순서 (성안 → 성 밖 → 방어시설)
const ORDER := [S.GOVERNOR, S.HOUSING, S.BARRACKS, S.GRANARY, S.SCHOOL,
		S.FARMLAND, S.PASTURE, S.MARKET, S.DOCK, S.MANOR, S.WALL, S.GATE, S.MOAT, S.ROAD]
## 색 네모 한 변 (픽셀)
const SWATCH_PX := 12


func _ready() -> void:
	add_theme_constant_override("h_separation", 10)
	var title := Label.new()
	title.text = "범례:"
	add_child(title)
	for s in ORDER:
		add_child(_make_item(s))


## 색 네모 + 이름 한 쌍
func _make_item(s: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var swatch := ColorRect.new()
	swatch.color = CityTilePainter.STRUCTURE_COLORS.get(s, Color.WHITE)
	swatch.custom_minimum_size = Vector2(SWATCH_PX, SWATCH_PX)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(swatch)
	var label := Label.new()
	# "이방(주거)" 처럼 괄호가 붙은 이름도 그대로 보여 줌
	label.text = CityMap.STRUCTURE_NAMES[s]
	box.add_child(label)
	return box
