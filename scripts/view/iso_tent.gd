class_name IsoTent
extends Node2D
## 이 파일이 하는 일: 포위군 막사 하나를 입체 화면에 그립니다. (2027-01-02, IsoCampLayer 가 병사 뒤에 세움)
##
## 노드 위치 = 막사 가운데 땅. Y 정렬 층의 자식이라 병사·성벽과 앞뒤가 맞게 가려집니다.

const HALF_U := 0.30      # 길이 반 (칸)
const HALF_V := 0.20      # 너비 반 (칸)
const HEIGHT := 20.0      # 꼭대기 높이 (그림 픽셀)
const CLOTH := Color(0.80, 0.72, 0.55)
const ROPE := Color(0.30, 0.22, 0.14)
const TRIM := 0.25        # 아랫단 세력 색 띠 폭 (옆면 높이의 몫)

var color := Color.WHITE  # 세력 색 (아랫단 띠)


func _draw() -> void:
	var a := IsoTroop.iso_vec(-HALF_U, HALF_V)
	var b := IsoTroop.iso_vec(HALF_U, HALF_V)
	var c := IsoTroop.iso_vec(HALF_U, -HALF_V)
	var back := IsoTroop.iso_vec(-HALF_U, 0) + Vector2(0, -HEIGHT)
	var front := IsoTroop.iso_vec(HALF_U, 0) + Vector2(0, -HEIGHT)
	var d := IsoTroop.iso_vec(-HALF_U, -HALF_V)
	draw_colored_polygon(PackedVector2Array([a + Vector2(3, 3), b + Vector2(5, 4), c + Vector2(8, 2), d]), Color(0, 0, 0, 0.25))
	draw_colored_polygon(PackedVector2Array([a, b, front, back]), CLOTH)                        # 왼쪽 옆면
	draw_colored_polygon(PackedVector2Array([a, b, b.lerp(front, TRIM), a.lerp(back, TRIM)]), color)
	draw_colored_polygon(PackedVector2Array([b, c, front]), CLOTH.darkened(0.25))                # 앞면
	var mid := b.lerp(c, 0.5)
	draw_colored_polygon(PackedVector2Array([b.lerp(mid, 0.55), c.lerp(mid, 0.55), mid.lerp(front, 0.7)]), ROPE)  # 드나드는 틈
	draw_line(back, front, ROPE, 1.2, true)
