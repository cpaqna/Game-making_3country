extends SceneTree
## 입체 성 화면의 포위군 점검 (2027-01-02, IsoCampLayer): 둘러싼 군대·막사·성벽 위 수비가 보이는지. 전국의 현 지도. 약 30초. 실패 시 종료코드 1
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/view_camp_check.gd
##       (실제로 그려야 하므로 --headless 로는 안 됨. SHOT_DIR 을 주면 화면을 그 폴더에 저장)

var failures := 0
var board: Control
var world: World
var iso: IsoCityView


func _init() -> void:
	root.size = Vector2i(1600, 900)
	_run.call_deferred()


func _run() -> void:
	root.add_child(load("res://scenes/main.tscn").instantiate())
	while board == null or board.world == null:
		await process_frame
		for n in root.find_children("*", "", true, false):
			if "side_panel" in n and "stage" in n:
				board = n
	world = board.world
	iso = board.stage.iso_view
	board.game.time.request_pause("점검")
	await _check("작은 군대", 50, CastleClass.SMALL)
	await _check("큰 군대", 900, CastleClass.MEDIUM)
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 내 세력의 병사 men 명으로 castle 등급의 주인 없는 성을 둘러싸고 그 성을 확대해 봄
func _check(what: String, men: int, castle: int) -> void:
	var from := world.cities[0]
	for c in world.cities:
		if c.realm >= 0 and c.census.soldiers > from.census.soldiers:
			from = c
	world.player_realm = from.realm
	var target: CityData = null
	for c in world.cities:
		if c.realm < 0 and int(c.map_settings.get("castle", -1)) == castle and Militia.defenders(c) > 20 \
				and (target == null or c.world_pos.distance_to(from.world_pos) < target.world_pos.distance_to(from.world_pos)):
			target = c
	var army := Army.new()
	army.id = world.war.next_army_id
	world.war.next_army_id += 1
	army.realm = from.realm
	army.home_city = from.id
	army.label = "시험군"
	army.path = [target.id] as Array[int]
	army.units = ArmyBuilder.build(world, from.id, men, 0)
	Expedition.arm_archers(army.units, 200 if men > 200 else 0)
	for id in army.member_ids():
		world.store.set_army(id, army.id)
	world.war.armies.append(army)
	Blockades.start(world, army, target.id)
	board.stage.show_country()
	board.stage.go_to_point(target.world_pos)
	await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	if not iso.visible:
		board.stage.go_to_city(target.id)
		await _wait(GameConfig.FLY_TO_SECONDS + 0.3)
	await _wait(1.0)
	_expect("입체 화면이 열림", iso.visible and iso._city_id == target.id, target.name)
	var shown := 0
	var guards := 0
	var bad := 0
	var sides := {}
	for u: BattleUnit in iso._camp_layer._troops:
		if u.side == 1:
			guards += 1
			continue
		shown += u.alive_count
		sides[u.facing] = true
		var t := SiegeBattle.tile_of(u.pos)
		if not IsoCampLayer._open(target.map, t) or target.map.is_inside_wall(t.x, t.y):
			bad += 1
	_expect("%s: 병사가 모두 보임" % what, shown == army.alive_count(), "%d / %d명" % [shown, army.alive_count()])
	_expect("%s: 성을 에워싸고 들판에 섬" % what, sides.size() >= 3 and bad == 0, "%d면, 잘못 선 십 %d" % [sides.size(), bad])
	_expect("%s: 막사" % what, not iso._camp_layer._tents.is_empty(), "%d채" % iso._camp_layer._tents.size())
	print("   성벽 위 수비 %d십 (정보망 안이면 보임)" % guards)
	await _snap("camp-%d" % men)
	iso.focus_center(0.55)
	await _wait(2.6)
	await _snap("camp-%d-near" % men)
	Blockades.lift(world, world.war.blockade_at(target.id))
	await _wait(0.2)
	_expect("%s: 포위를 풀면 사라짐" % what, iso._camp_layer._troops.is_empty() and iso._camp_layer._tents.is_empty())


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _snap(name: String) -> void:
	await process_frame
	await process_frame
	var dir := OS.get_environment("SHOT_DIR")
	if dir != "":
		root.get_texture().get_image().save_png(dir.path_join(name + ".png"))


func _expect(what: String, ok: bool, detail: String = "") -> void:
	if not ok:
		failures += 1
	print("[%s] %s %s" % ["통과" if ok else "실패", what, "- " + detail if detail != "" else ""])
