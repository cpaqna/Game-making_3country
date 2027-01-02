class_name TargetPick
extends HBoxContainer
## 이 파일이 하는 일: 출정 창의 [목표] 칸. 지도에서 고르거나([지도에서 고르기] → TargetOverlay), 가까운 적 성 목록에서 고릅니다.
## (사용자 요청 2027-01-02: "내가 양하를 점령했는데, 여전히 출정대상으로 양하가 나오네. 그리고 출정대상을 고를 때는 지도에서 고를 수 있게 하자")
##
## 전에는 게임을 시작할 때 만든 전국 성 목록을 계속 써서, 빼앗은 성이 옛 주인 이름으로 남아 있었습니다.
## 이제 창을 열 때마다 떠나는 성에서 가까운 차례로 다시 만들고, 내 성과 동맹의 성은 넣지 않습니다.
## 내 성으로 병력을 옮길 때는 지도에서 그 성을 누릅니다.

const S := preload("res://scripts/view/report_style.gd")

## 목표가 바뀜
signal changed
## [지도에서 고르기]를 누름
signal map_requested

var _list: OptionButton
var _from := -1


func _init() -> void:
	add_theme_constant_override("separation", 8)
	_list = OptionButton.new()
	_list.focus_mode = Control.FOCUS_NONE
	_list.tooltip_text = "떠나는 성에서 가까운 적 성입니다. 더 먼 성이나 내 성은 지도에서 고르세요"
	_list.item_selected.connect(func(_i: int) -> void: changed.emit())
	add_child(_list)
	var on_map := Button.new()
	on_map.text = "지도에서 고르기"
	on_map.focus_mode = Control.FOCUS_NONE
	on_map.pressed.connect(func() -> void: map_requested.emit())
	add_child(on_map)


## 고른 목표 (없으면 -1)
func city() -> int:
	return _list.get_selected_id() if _list.item_count > 0 else -1


## 목록에 있는 성들 (지도에서 고를 때 이 성들이 한눈에 보이게)
func listed() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in _list.item_count:
		out.append(_list.get_item_id(i))
	return out


## 떠나는 성에서 가까운 적 성들로 목록을 다시 채움. 고르던 목표가 목록에 없어도 남겨 두되,
## opening(창을 새로 여는 때)이면 그사이 내 성이 된 목표는 버리고 가장 가까운 적 성을 고름
func fill(world: World, from: int, opening := false) -> void:
	if from == _from and not opening:
		return
	_from = from
	var before := city()
	if before >= world.cities.size() or (opening and before >= 0 and world.cities[before].realm == world.player_realm):
		before = -1
	_list.clear()
	var near: Array = []
	for c in world.cities:
		if c.realm == world.player_realm or (c.realm != RealmData.NONE and world.diplomacy.friendly(c.realm, world.player_realm)):
			continue
		var days := Realms.route_days(world, from, c.id)
		if days >= 0.0:
			near.append([days, c.id])
	near.sort()
	for item: Array in near.slice(0, GameConfig.TARGET_LIST_COUNT):
		_add(world, item[1])
	if before >= 0 and before != from:
		choose(world, before)
	elif _list.item_count > 0:
		_list.select(0)


## 이 성을 목표로 (지도에서 고른 먼 성이면 목록에 더함)
func choose(world: World, city_id: int) -> void:
	if _list.get_item_index(city_id) < 0:
		_add(world, city_id)
	_list.select(_list.get_item_index(city_id))


func _add(world: World, city_id: int) -> void:
	_list.add_item(title(world, city_id), city_id)


## "진국 양하 (원소군)". 내 성이면 병력 이동
static func title(world: World, city_id: int) -> String:
	var c := world.cities[city_id]
	var place := c.name if c.seat < 0 else "%s %s" % [c.commandery, c.name]
	return "%s (%s)" % [place, "내 성으로 이동" if c.realm == world.player_realm else Realms.realm_name(world, c.realm)]
