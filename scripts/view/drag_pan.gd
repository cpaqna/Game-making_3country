class_name DragPan
extends RefCounted
## 이 파일이 하는 일: 왼쪽 버튼 하나로 "누르기"와 "끌어서 화면 옮기기"를 가려 줍니다. (사용자 결정 2027-01-02: 왼쪽 버튼으로 끌기)
##
## 버튼을 누른 채 START 픽셀 넘게 움직이면 끌기, 그 전에 떼면 누른 것으로 칩니다.
## 그래서 지도 위의 일(성 고르기, 착공)은 버튼을 누를 때가 아니라 뗄 때 합니다. 전국 지도와 입체 화면이 같이 씁니다.

## 이만큼 움직여야 끌기로 침 (손이 조금 떨린 것은 누르기)
const START := 6.0

var _from := Vector2.ZERO
var _down := false
## 지금 화면을 끌고 있는지
var dragging := false


func press(pos: Vector2) -> void:
	_from = pos
	_down = true
	dragging = false


## 마우스가 움직임. 화면을 옮길 만큼을 돌려줌 (끌기가 아니면 0). 끌기가 시작될 때는 그동안 움직인 몫까지 한 번에
func move(pos: Vector2, relative: Vector2) -> Vector2:
	if not _down:
		return Vector2.ZERO
	if dragging:
		return relative
	if pos.distance_to(_from) < START:
		return Vector2.ZERO
	dragging = true
	return pos - _from


## 버튼을 뗌. 끌지 않고 뗐으면(= 누르기) true
func release() -> bool:
	var clicked := _down and not dragging
	cancel()
	return clicked


func cancel() -> void:
	_down = false
	dragging = false
