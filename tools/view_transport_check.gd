extends RefCounted
## 이 파일이 하는 일: view_check 가운데 "물자 수송 창" 부분 (2027-01-02). view_check 가 부릅니다. (혼자 돌리지 않음)


static func run(c) -> void:
	var board = c.board
	var stage: MapStage = c.stage
	var view: WorldView = c.view
	var world: World = c.world
	var w: TransportWindow = board.transport_window
	var mine := Realms.cities_of(world, world.player_realm)
	board.selected_city = mine[0]
	w.toggle_for(mine[0])
	await c._frames(4)
	c._expect("수송 창: 보고 있던 성에서 보냄", w.visible and w.from == mine[0] and w.to >= 0 and w.to != w.from, w._facts.text)
	await c._snap("transport-1")
	# 막대를 움직이면 두 성의 보낸 뒤 모습이 바뀜
	var before := w._from_meter.value
	w._slider.value = maxf(w._slider.max_value * 0.2, 1.0)
	c._expect("막대를 움직이면 보낸 뒤 모습이 바뀜", w._from_meter.value != before, w._from_meter.value)
	# 받을 성을 지도에서
	var old := w.to
	var goal: int = w._by_distance(world, w.from)[2]
	w._pick_on_map(false)
	await c._frames(3)
	c._expect("지도에서 고르는 동안 창이 물러나고 시간은 멈춤", not w.visible and stage.target_overlay.visible and board.game.time.is_paused(), stage.target_overlay._text.text)
	for city in world.cities:
		if city.realm != world.player_realm:
			stage._finish_pick(city.id)
			break
	c._expect("남의 성은 눌러도 안 골라짐", stage.target_overlay.visible, "")
	await c._snap("transport-map")
	stage.back()
	c._expect("오른쪽 클릭이면 고르기 전 그대로", w.visible and w.to == old, "")
	w._pick_on_map(false)
	await c._frames(2)
	await c._click(view, view.to_screen(world.cities[goal].world_pos), false)
	c._expect("지도에서 누른 성이 받을 성이 됨", w.visible and w.to == goal and not board.expedition_window.visible, world.cities[w.to].name)
	# 말과 배로 바꿔 봄
	for g in [Transport.Goods.HORSES, Transport.Goods.BOATS, Transport.Goods.FOOD]:
		w._kinds[g].button_pressed = true
		w._kinds[g].pressed.emit()
		await c._frames(3)
		await c._snap("transport-goods%d" % g)
		c._expect("%s 보내기 칸" % Transport.NAMES[g], w.goods == g and w._big.text != "", "%s · %s" % [w._big.text, w._note.text])
	var food := world.cities[w.from].food
	w._on_go()
	var convoy: Army = world.war.armies[-1]
	c._expect("[보내기]: 수송대가 떠남", world.cities[w.from].food < food and convoy.by_hand and convoy.supply_city == goal, w._coming.text)
	await c._frames(3)
	await c._snap("transport-sent")
	w.close_window()
	board.side_panel.tabs.current_tab = SidePanel.Tab.WAR
	stage.go_to_point(convoy.world_pos(world))
	await c._wait(1.5)
	await c._snap("transport-road")
