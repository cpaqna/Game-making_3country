extends SceneTree
## 현성 대·중·소 틀(CastleClass)을 화면 없이 점검하는 도구입니다. (전국의 현 지도 사용. 약 30초)
## 실행: godot --headless --path . --script res://tools/castle_check.gd

const S := CityMap.Structure
var failures := 0
var world: World


func _init() -> void:
	world = World.create_new(190)
	_check_classes()
	_check_maps()
	_check_rivers()
	_check_inside_room()
	_check_siege_rules()
	_check_siege_speed()
	_check_stairs()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _castles(c: int) -> Array:
	return world.cities.filter(func(x: CityData) -> bool: return int(x.map_settings.get("castle", -1)) == c)


## 등급: 현마다 하나씩, 소가 가장 많고 대가 가장 적음. 옛 18개 성은 등급 없이 크기 그대로
func _check_classes() -> void:
	var n := [_castles(0).size(), _castles(1).size(), _castles(2).size()]
	_expect("현마다 등급이 있음", n[0] + n[1] + n[2] == world.cities.size() - 18, "소 %d · 중 %d · 대 %d" % n)
	_expect("소 > 중 > 대", n[0] > n[1] and n[1] > n[2] and n[2] > 0, "")
	var seats_ok := _castles(CastleClass.SMALL).all(func(x: CityData) -> bool: return x.seat != x.id)
	_expect("치소는 중 이상", seats_ok, "")


## 지도: 등급의 반지름, 성문 수, 성문마다 다리와 바깥 길, 성벽이 빈틈없이 둘러짐
func _check_maps() -> void:
	for c in 3:
		var bad := 0
		for city: CityData in _castles(c):
			var m := city.map
			var counts := m.count_structures()
			var r: int = GameConfig.CASTLE_RADIUS[c]
			var ring := 8 * r
			if m.castle != c or m.wall_radius != r or int(counts.get(S.GATE, 0)) != GameConfig.CASTLE_GATES[c] \
					or int(counts.get(S.WALL, 0)) + int(counts.get(S.GATE, 0)) != ring:
				bad += 1
		_expect("%s성 지도: 크기·성문 수·이어진 성벽" % CastleClass.NAMES[c], bad == 0, "반지름 %d칸, 성문 %d곳, 어긋난 성 %d" % [
			GameConfig.CASTLE_RADIUS[c], GameConfig.CASTLE_GATES[c], bad])


## 강가 소성의 성문은 강을 마주 보지 않음
func _check_rivers() -> void:
	var rivers := 0
	var bad := 0
	for city: CityData in _castles(CastleClass.SMALL):
		var river := str(city.map_settings.get("river", "none"))
		if river == "none":
			continue
		rivers += 1
		var toward: Vector2i = {"north": Vector2i(0, -1), "south": Vector2i(0, 1), "west": Vector2i(-1, 0), "east": Vector2i(1, 0)}[river]
		if toward in SiegeMap.new(city.map).gate_dirs:
			bad += 1
	_expect("강가 소성은 강 쪽에 성문을 내지 않음", rivers > 0 and bad == 0, "강가 소성 %d곳, 어긋난 곳 %d" % [rivers, bad])


## 작은 성안에도 태수부·병영·군창이 들어감
func _check_inside_room() -> void:
	var bad := 0
	for city: CityData in _castles(CastleClass.SMALL):
		var counts := city.map.count_structures()
		if int(counts.get(S.GOVERNOR, 0)) != 4 or int(counts.get(S.BARRACKS, 0)) < 1 or int(counts.get(S.GRANARY, 0)) < GameConfig.GRANARY_TILES:
			bad += 1
	_expect("소성 안에 태수부·병영·군창이 모두 있음", bad == 0, "모자란 성 %d" % bad)


## 공성전 값: 성이 클수록 해자가 깊고 성문이 튼튼하고 성벽이 높음. 옛 성은 예전 값 그대로
func _check_siege_rules() -> void:
	var sm: Array[SiegeMap] = []
	for c in 3:
		sm.append(SiegeMap.new(_castles(c)[0].map))
	_expect("해자·성문·성벽이 등급마다 다름", sm[0].moat_work < sm[1].moat_work and sm[1].moat_work < sm[2].moat_work
			and sm[0].gate_full < sm[1].gate_full and sm[1].gate_full < sm[2].gate_full
			and sm[0].ladder_ticks < sm[1].ladder_ticks and sm[1].ladder_ticks < sm[2].ladder_ticks,
			"해자 %d/%d/%d" % [sm[0].moat_work, sm[1].moat_work, sm[2].moat_work])
	var old := SiegeMap.new(world.cities[0].map)
	_expect("옛 성은 예전 값 그대로", old.moat_work == GameConfig.MOAT_FILL_WORK and old.gate_full == GameConfig.GATE_HP
			and old.ladder_ticks == GameConfig.LADDER_CLIMB_TICKS and old.gates.size() == 4, "")


## 같은 현에 등급만 바꿔 놓고 같은 군대로 치면 소성이 가장 빨리 뚫리고, 소성은 두 면만 침
func _check_siege_speed() -> void:
	var city: CityData = _castles(CastleClass.MEDIUM).filter(func(x: CityData) -> bool: return x.census.population > 1500)[0]
	var ticks := []
	var fronts := []
	for c in 3:
		_set_castle(city, c)
		var b := _siege(city, 600)
		while not b.finished and not b.moat_filled:
			b.step()
		ticks.append(b.tick)
		fronts.append(b.fronts.size())
		b.run_to_end()
		_expect("%s성: 큰 군대가 끝까지 싸워 결판이 남" % CastleClass.NAMES[c], b.winner == 0 and b.tick < GameConfig.MAX_BATTLE_TICKS,
				"승자 %d, %d틱, %s" % [b.winner, b.tick, b.fronts_text()])
	_expect("작은 성일수록 해자를 빨리 건넘", ticks[0] < ticks[1] and ticks[1] < ticks[2], "%s 틱" % [ticks])
	_expect("소성은 두 면, 중·대는 네 면", fronts[0] == 2 and fronts[1] == 4 and fronts[2] == 4, str(fronts))


## 수비가 안 뚫린 면의 성벽 위에만 남아도 성안 계단으로 올라가 결판을 냄 (2026-12-27 에 찾은 무승부)
func _check_stairs() -> void:
	var city: CityData = _castles(CastleClass.MEDIUM).filter(func(x: CityData) -> bool: return x.census.population > 1500)[1]
	var b := _siege(city, 600)
	var guards := b.units.filter(func(u: BattleUnit) -> bool: return u.side == 1)
	var last := b.fronts[guards[0].front]  # 수비가 있는 면
	for u in b.units:
		# 다른 면의 수비와, 이 면을 치던 공격측을 없앰 → 성벽 위 수비에 닿을 길은 다른 문으로 들어가 계단을 오르는 것뿐
		if (u.side == 1) != (u.front == last.index):
			u.state = BattleUnit.State.GONE
	var stuck := 0
	while not b.finished:
		b.step()
		for u in b.units:
			if u.is_on_field() and not u.on_wall and u.climb <= 0 and b.siege.is_solid(SiegeBattle.tile_of(u.pos)):
				stuck += 1
	_expect("성벽 위에만 남은 수비를 계단으로 올라가 침", b.winner == 0 and b.tick > 10 and b.tick < GameConfig.MAX_BATTLE_TICKS and not last.breached,
			"승자 %d, %d틱" % [b.winner, b.tick])
	_expect("성벽 칸 속에 갇힌 십 없음", stuck == 0, "%d번" % stuck)


func _set_castle(city: CityData, c: int) -> void:
	city.map_settings["castle"] = c
	city.map_settings["river"] = "none"
	city.map = MapTemplates.new().make(world.rng, city, PopulationStats.summarize(world)[city.id])


## 가장 큰 성의 백성 1,000명까지를 병사로 돌려 이 현을 침
func _siege(city: CityData, n: int) -> SiegeBattle:
	var src := world.cities[0]
	for x in world.cities:
		if x.census.population > src.census.population:
			src = x
	var have := int(src.census.soldiers)
	for id in world.store.people_of(PackedInt32Array([src.id])):
		if have >= n:
			break
		if world.store.alive[id] == 1 and world.store.role[id] == PopulationStore.Role.FARMER:
			world.store.set_role(id, PopulationStore.Role.SOLDIER)
			have += 1
	EconomySystem.take_census(world, PackedInt32Array([src.id, city.id]))
	return SiegeBattle.create_siege(world, src.id, n, city.id)


func _expect(what: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("[%s] %s %s" % ["통과" if ok else "실패", what, "- " + detail if detail != "" else ""])
