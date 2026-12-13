class_name CaravanPainter
extends RefCounted
## 상단(상인 행렬)을 전국 지도 위에 그립니다. WorldView 안에서 부릅니다. (데이터는 읽기만 함)
## 금빛 짐 상자 + 세력 색 테두리. 곡식을 싣고 오는 중이면 "곡식", 사러 가는 중이면 "상단"이라 적음.
## 내 편 상단은 언제나, 남의 상단은 내 시야 안에 있을 때만 보입니다 (Vision).

const BOX_COLOR := Color(0.85, 0.68, 0.25)
const TEXT_COLOR := Color(1.0, 0.95, 0.75)


static func draw_all(v: WorldView, world: World) -> void:
	var me := world.player_realm
	for c in world.trade.caravans:
		if c.leg_state == Caravan.Leg.DONE:
			continue
		var pos := c.world_pos(world)
		if not Vision.friend(world, me, c.realm) and not Vision.sees(world, me, pos):
			continue
		_draw(v, world, c, v.to_screen(pos))


static func _draw(v: WorldView, world: World, c: Caravan, p: Vector2) -> void:
	var box := Rect2(p + Vector2(-8, -7), Vector2(16, 11))
	v.draw_rect(box, BOX_COLOR)
	v.draw_rect(box, Realms.realm_color(world, c.realm), false, 2.0)
	var text := "곡식" if c.leg_state == Caravan.Leg.RETURNING and c.food > 0.0 else "상단"
	v.draw_label(p + Vector2(10, 2), text, 12, TEXT_COLOR)
