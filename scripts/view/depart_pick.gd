class_name DepartPick
extends HBoxContainer
## 이 파일이 하는 일: 출정 창의 [떠나는 성] 칸. 그 군의 현성 목록에서 고르거나, [지도에서 고르기]로 내 성을 지도에서 누릅니다.
## (사용자 요청 2027-01-02: "출정 시 떠나는 성도 고를 수 있게 해줘", "아 지도에서 고를 수 있게")
##
## 목록에는 [떠나는 군]의 현성만 있지만, 지도에서는 어느 군의 내 성이든 누를 수 있고 [떠나는 군]도 따라 바뀝니다.
## 고르기만 합니다. 지도 위의 안내는 TargetOverlay, 창을 감추고 되돌리는 일은 Dashboard 가 합니다.

## 목록에서 떠나는 성을 바꿈
signal changed
## [지도에서 고르기]를 누름
signal map_requested

var list: OptionButton


func _init() -> void:
	add_theme_constant_override("separation", 8)
	list = OptionButton.new()
	list.focus_mode = Control.FOCUS_NONE
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.tooltip_text = "기본은 이 성의 병사만 떠납니다. 다른 현성의 병사도 데려가려면 아래 [집결]을 누르세요"
	list.item_selected.connect(func(_i: int) -> void: changed.emit())
	add_child(list)
	var on_map := Button.new()
	on_map.text = "지도에서 고르기"
	on_map.tooltip_text = "지도에서 내 성을 누르면 그 성에서 떠납니다"
	on_map.focus_mode = Control.FOCUS_NONE
	on_map.pressed.connect(func() -> void: map_requested.emit())
	add_child(on_map)


## 그 묶음의 현들 (치소가 맨 앞, 나머지는 치소에서 가까운 순). 고르던 곳이 아직 있으면 그대로
func fill(world: World, base: int) -> void:
	var before := list.get_selected_id()
	list.clear()
	for c in Muster.by_distance(world, Commandery.group(world, base), base):
		list.add_item("%s · 병사 %d" % [world.cities[c].name, int(world.cities[c].census.soldiers)], c)
	list.select(maxi(list.get_item_index(before), 0))


## 지도에서 고를 때 함께 보일 내 성: 지금 떠나는 성에서 가까운 차례
func near(world: World) -> PackedInt32Array:
	var from := list.get_selected_id()
	var days := world.routes.days_within(world, from, world.player_realm)
	var out := Realms.cities_of(world, world.player_realm).filter(func(c: int) -> bool: return c != from and days[c] >= 0)
	out.sort_custom(func(a: int, b: int) -> bool: return days[a] < days[b] if days[a] != days[b] else a < b)
	return PackedInt32Array(out.slice(0, GameConfig.TARGET_LIST_COUNT))
