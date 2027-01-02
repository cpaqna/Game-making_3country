extends RefCounted
## 이 파일이 하는 일: view_check 가운데 "출정 목표 고르기" 부분. view_check 가 출정 창을 연 채로 부릅니다. (혼자 돌리지 않음)


## 출정 목표 (사용자 요청 2027-01-02): 지도에서 고르기·취소, 빼앗은 성은 목록에서 빠지고 떠나는 성에 들어감
static func run(c, p: ExpeditionPanel) -> void:
	var board = c.board
	var stage: MapStage = c.stage
	var view: WorldView = c.view
	var world: World = c.world
	var window: PausingWindow = board.expedition_window
	var from := p.rally_pick.get_selected_id()
	var old := p.target_pick.city()
	var goal := p.target_pick._list.get_item_id(2)
	p.target_pick.map_requested.emit()
	await c._frames(3)
	c._expect("[지도에서 고르기]: 창이 물러나고 시간은 멈춘 채", not window.visible and stage.target_overlay.visible and board.game.time.is_paused(), "")
	await _move(c, view, view.to_screen(world.cities[goal].world_pos))
	c._expect("마우스를 올린 성까지의 길과 설명", stage.target_overlay._path.size() >= 2 and stage.target_overlay._text.text.contains(world.cities[goal].name), stage.target_overlay._text.text)
	await c._snap("8-target-map")
	board._on_expedition_pressed()
	c._expect("취소하면 전에 고른 목표 그대로", window.visible and p.target_pick.city() == old and not stage.target_overlay.visible, "")
	p.target_pick.map_requested.emit()
	await c._frames(2)
	await c._click(view, view.to_screen(world.cities[goal].world_pos), false)
	c._expect("지도에서 누른 성이 목표가 됨", window.visible and p.target_pick.city() == goal, TargetPick.title(world, goal))
	# 떠나는 성도 지도에서 (사용자 요청 2027-01-02): 남의 성은 안 골라지고, 다른 군의 내 성을 누르면 떠나는 군도 바뀌며 목표는 그대로
	var other := -1
	for id in Realms.cities_of(world, world.player_realm):
		if not Commandery.same_group(world, id, from) and world.cities[id].census.soldiers >= 10:
			other = id
	if other < 0:  # 군이 하나뿐인 세력이면 같은 군의 다른 현
		other = p.rally_pick.get_item_id(p.rally_pick.item_count - 1)
	p.depart_pick.map_requested.emit()
	await c._frames(3)
	c._expect("떠나는 성 [지도에서 고르기]: 창이 물러나고 안내가 뜸", not window.visible and stage.target_overlay._text.text.contains("떠날 내 성"), stage.target_overlay._text.text)
	stage._finish_pick(p.target_pick.listed()[1])
	c._expect("남의 성은 떠나는 성으로 안 골라짐", stage.target_overlay.visible, "")
	view.look_at_city(other)
	await c._frames(3)
	await _move(c, view, view.to_screen(world.cities[other].world_pos))
	await c._snap("8-depart-map")
	await c._click(view, view.to_screen(world.cities[other].world_pos), false)
	c._expect("지도에서 누른 내 성에서 떠남", window.visible and p._from() == other and p.target_pick.city() == goal
			and Commandery.same_group(world, p.attacker_pick.get_selected_id(), other), world.cities[other].name)
	await c._snap("8-depart-picked")
	p.pick_source(from)
	# 대상 성의 사정: 정보망 안이면 실제 값, 밖이면 어림
	var far := -1
	for city in world.cities:
		if not Intel.knows_city(world, world.player_realm, city.id) and Realms.route_days(world, from, city.id) > 0.0:
			far = city.id
			break
	var near := world.cities[p.target_pick.listed()[0]]
	var was := near.realm
	near.realm = world.player_realm
	var known := str(TargetReport.blocks(world, near.id, [from]))
	near.realm = was
	c._expect("아는 성은 병사·군량·훈련도·성벽이 보임", known.contains("일분") and known.contains("훈련도") and not known.contains("모름"), "")
	var hidden := str(TargetReport.blocks(world, far, [from]))
	c._expect("모르는 성은 군량·훈련도를 감춤", hidden.contains("모름") and not hidden.contains("일분"), TargetReport.line(world, far))
	await c._snap("8-target-info")
	# 도시 정보의 민병 (사용자 요청 2027-01-02): 병사 옆에 민병, 군사 묶음에 합계
	var hc: CityData = null  # 아는 남의 현 하나를 잠깐 한나라 땅으로 (한나라 성에는 민병이 모두 더해짐)
	for city in world.cities:
		if city.realm != world.player_realm and city.census.soldiers > 0 and city.census.population > 300 and Intel.knows_city(world, world.player_realm, city.id):
			hc = city
			break
	var lord := hc.realm
	hc.realm = RealmData.NONE
	var helpers := Militia.count(hc)
	var brief := str(CityReport.city_brief(world, hc.id))
	var army := str(CityReport._army(world, hc))
	c._expect("도시 정보에 병사와 민병이 함께 보임", helpers > 0 and brief.contains("+ 민병 %s" % ReportStyle.comma(helpers))
		and army.contains("%s명" % ReportStyle.comma(Militia.defenders(hc))), "%s: 병사 %d, 민병 %d" % [hc.name, hc.census.soldiers, helpers])
	c._expect("정보망 밖의 성은 민병도 어림", TargetReport.militia(world, far) <= 0 or str(CityReport.city_brief(world, far)).contains("약 "), world.cities[far].name)
	window.visible = false
	board.select_city(hc.id)
	await c._frames(5)
	await c._snap("8-militia")
	hc.realm = lord
	board.select_city(from)
	window.visible = true
	# 그 성을 빼앗은 것처럼 주인을 바꾸고 창을 다시 엶
	window.close_window()
	var owner := world.cities[goal].realm
	world.cities[goal].realm = world.player_realm
	world.groups.clear()
	board.selected_city = from
	board._on_expedition_pressed()
	c._expect("빼앗은 성은 목표 목록에서 빠짐", p.target_pick._list.get_item_index(goal) < 0 and p.target_pick.city() != goal, TargetPick.title(world, p.target_pick.city()))
	c._expect("빼앗은 성이 떠나는 군에 들어감", p.attacker_pick.get_item_index(Commandery.base(world, goal)) >= 0, "")
	window.close_window()
	world.cities[goal].realm = owner
	world.groups.clear()
	board.selected_city = from
	board._on_expedition_pressed()


## 마우스를 그 자리로 옮김 (누르지 않음)
static func _move(c, on: Control, pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = on.get_global_transform_with_canvas() * pos
	ev.global_position = ev.position
	c.root.push_input(ev)
	await c._frames(3)
