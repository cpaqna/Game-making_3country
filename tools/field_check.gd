extends SceneTree
## 들판 전투 자리 상세 격자(FieldMap) 점검 도구 (사용자 결정 2026-12-13: 전투 자리만 87m 상세 격자)
## 실행: godot --headless --path . --script res://tools/field_check.gd
## 확인: 큰 지형을 따름·잔 지형이 섞임·길·재현성·이동 속도·기병·높은 곳과 숲의 방어·실제 전투에서 지형 효과
##   높이와 절벽 (2026-12-28): 지형별 특색·끊기지 않음·절벽 돌아가기·높은 곳 사거리·내리막 기병 돌격

var failures := 0
const Kind := WorldTerrain.Kind
const W := GameConfig.FIELD_WIDTH
const H := GameConfig.FIELD_HEIGHT


func _init() -> void:
	_check_follows_world()
	_check_road_and_seed()
	_check_speed()
	_check_damage()
	_check_battle_effect()
	_check_relief()
	_check_shot_range()
	_check_charge()
	_check_around_cliff()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 큰 지형 칸에서 가장 많은 지형이 전장에서도 가장 많음 (평지 진류 근처, 산·숲 지대)
func _check_follows_world() -> void:
	print("[큰 지형을 따름]")
	for spot in [Vector2(830, 548), Vector2(688, 100), Vector2(114, 100)]:
		var fm := FieldMap.generate(spot, W, H, Vector2.ZERO, 7)
		var c := fm.counts()
		var world_k := _world_major(fm)
		var field_k := _argmax(c)
		var mixed := 0
		for k in c.size():
			if c[k] > 0:
				mixed += 1
		print("   %s: 큰 지형 %s → 전장 %s" % [spot, WorldTerrain.NAMES[world_k], _counts_text(c)])
		_expect("%s 전장의 주 지형 = 큰 지형" % spot, field_k == world_k, WorldTerrain.NAMES[field_k])
		_expect("%s 잔 지형이 섞임" % spot, mixed >= 2, "%d종류" % mixed)


## 전장 아래 큰 지형 칸들에서 가장 많은 지형
func _world_major(fm: FieldMap) -> int:
	var c := PackedInt32Array()
	c.resize(WorldTerrain.NAMES.size())
	for y in H:
		for x in W:
			c[WorldTerrain.at(fm.origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * GameConfig.CITY_TILE_WORLD_UNITS)] += 1
	return _argmax(c)


func _check_road_and_seed() -> void:
	print("[길·재현성]")
	var a := FieldMap.generate(Vector2(830, 548), W, H, Vector2(1, 0.3), 11)
	var b := FieldMap.generate(Vector2(830, 548), W, H, Vector2(1, 0.3), 11)
	var c := FieldMap.generate(Vector2(830, 548), W, H, Vector2(1, 0.3), 12)
	var roads := 0
	for r in a.road:
		roads += r
	_expect("길이 전장을 가로지름", roads >= W and a.is_road(Vector2(W / 2.0, H / 2.0)), "길 %d칸" % roads)
	_expect("같은 씨앗 → 같은 전장", a.kinds == b.kinds, "")
	_expect("다른 씨앗 → 다른 잔 지형", a.kinds != c.kinds, "")
	var none := FieldMap.generate(Vector2(830, 548), W, H, Vector2.ZERO, 11)
	_expect("길 방향이 없으면 길 없음", none.road.count(1) == 0, "")


## 한 칸짜리 지형을 깐 전장 (시험용)
func _flat(kind: int) -> FieldMap:
	var fm := FieldMap.generate(Vector2(830, 548), W, H, Vector2.ZERO, 1)
	fm.kinds.fill(kind)
	fm.heights.fill(0.0)
	fm.cliff.fill(0)
	fm._any_cliff = -1
	return fm


## x 가 from 칸에서 to 칸까지 가는 동안 땅이 z (m) 까지 고르게 올라가고 그 뒤로는 평평함
func _ramp(fm: FieldMap, from: int, to: int, z: float) -> void:
	for i in fm.heights.size():
		fm.heights[i] = z * clampf(float(i % (W + 1) - from) / maxi(to - from, 1), 0.0, 1.0)


func _check_speed() -> void:
	print("[이동 속도·기병]")
	var p := Vector2(10, 10)
	var plain := _flat(Kind.PLAIN)
	var forest := _flat(Kind.FOREST)
	var marsh := _flat(Kind.MARSH)
	print("   보병: 평지 %.2f · 숲 %.2f · 늪 %.2f | 기병: 평지 %.2f · 숲 %.2f" % [plain.speed_mult(p, false), forest.speed_mult(p, false),
		marsh.speed_mult(p, false), plain.speed_mult(p, true), forest.speed_mult(p, true)])
	_expect("숲·늪은 평지보다 느림", forest.speed_mult(p, false) < plain.speed_mult(p, false) and marsh.speed_mult(p, false) < forest.speed_mult(p, false), "")
	_expect("기병은 평지에서만 빠름", plain.speed_mult(p, true) > plain.speed_mult(p, false) and forest.speed_mult(p, true) == forest.speed_mult(p, false), "")
	_expect("숲에서는 기병 돌격 불가", plain.cavalry_ground(p) and not forest.cavalry_ground(p), "")
	forest.road[forest.index_of(p)] = 1
	_expect("숲 속 길은 빠르고 기병도 달림", forest.speed_mult(p, false) > 0.8 and forest.cavalry_ground(p), "%.2f" % forest.speed_mult(p, false))


func _check_damage() -> void:
	print("[피해 배율]")
	var fm := _flat(Kind.PLAIN)
	var low := Vector2(10, 10)
	var high := Vector2(11, 10)
	var flat := fm.damage_mult(low, high)
	fm.kinds[fm.index_of(high)] = Kind.HILLS
	_ramp(fm, 10, 12, 40.0)
	var uphill := fm.damage_mult(low, high)
	var downhill := fm.damage_mult(high, low)
	fm.heights.fill(0.0)
	fm.kinds[fm.index_of(high)] = Kind.MARSH
	var in_marsh := fm.damage_mult(low, high)
	print("   평지끼리 %.2f · 언덕 위를 침 %.2f · 언덕에서 내려침 %.2f · 늪 속을 침 %.2f" % [flat, uphill, downhill, in_marsh])
	_expect("언덕 위의 적은 덜 맞음", uphill < flat * 0.85, "")
	_expect("내려치는 쪽은 손해 없음", downhill >= flat, "")
	_expect("늪 속의 적은 더 맞음", in_marsh > flat, "")


## 같은 병력 1,000 vs 1,000: 수비(1쪽)가 언덕에 서면 평지일 때보다 덜 죽음 (세 번 합계)
func _check_battle_effect() -> void:
	print("[실제 전투에서 지형]")
	var dead := {}
	for terrain in ["평지", "언덕"]:
		var lost := [0, 0]
		for seed in [1, 2, 3]:
			var world := World.create_new(190 + seed, GameConfig.TESTBED_CITY_COUNT)
			var b := Battle.create_field(world, 0, 1000, 1, 1000)
			b.field_map = _flat(Kind.PLAIN)
			if terrain == "언덕":
				_ramp(b.field_map, W - 12, W - 8, 60.0)
				for y in H:
					for x in range(W - 9, W):  # 수비가 선 자리만 언덕 (공격은 아래에서 올려침)
						b.field_map.kinds[y * W + x] = Kind.HILLS
			for u in b.units:
				if u.side == 1:
					u.order = BattleOrders.Order.HOLD  # 언덕을 지킴
			b.run_to_end()
			lost[0] += b.killed[0]
			lost[1] += b.killed[1]
		dead[terrain] = lost
		print("   수비가 %s에서 사수: 공격측 전사 %d · 수비측 전사 %d" % [terrain, lost[0], lost[1]])
	var plain_ratio: float = float(dead["평지"][1]) / maxi(dead["평지"][0], 1)
	var hill_ratio: float = float(dead["언덕"][1]) / maxi(dead["언덕"][0], 1)
	_expect("언덕을 지키면 교환비가 좋아짐", hill_ratio < plain_ratio, "수비 전사/공격 전사 %.2f → %.2f" % [plain_ratio, hill_ratio])


## 지형마다 높낮이가 다름: 평지는 낮고 산은 높고 절벽이 있음. 두 진영은 늘 이어지고, 완만해야 할 곳에는 절벽이 없음
func _check_relief() -> void:
	print("[높이와 절벽]")
	var spans := []
	var cliffs := []
	var joined := true
	var clear := true
	var steep := 0.0
	var fronts := [0, 0]
	for spot in [Vector2(897, 706), Vector2(671, 259), Vector2(497, 886)]:  # 평지·구릉·산
		var span := 0.0
		var cliff := 0
		for n in 12:
			var fm := FieldMap.generate(spot, W, H, [Vector2(1, 0.3), Vector2(0.2, 1), Vector2.ZERO][n % 3], n)
			var lo := INF
			var hi := -INF
			for z in fm.heights:
				lo = minf(lo, z)
				hi = maxf(hi, z)
			span += (hi - lo) / 12.0
			cliff += fm.cliff.count(1)
			fronts[0 if fm.front > 0 else 1] += 1
			joined = joined and not _path(fm, Vector2(2.5, H / 2.0), Vector2(W - 2.5, H / 2.0)).is_empty()
			for i in fm.cliff.size():
				if fm.cliff[i] == 1 and fm.road[i] == 1:
					clear = false
			# 가파른 쪽(front)의 반대로는 완만함 (입체 화면에서 산 뒤가 가려지지 않게)
			for y in H:
				for x in W:
					var c := y * (W + 1) + x
					for d: int in [1, W + 1]:
						steep = maxf(steep, (fm.heights[c + d] - fm.heights[c]) * fm.front)
		spans.append(span)
		cliffs.append(cliff / 12.0)
	print("   높낮이 차 평균: 평지 %dm · 구릉 %dm · 산 %dm | 절벽 칸: 평지 %.1f · 구릉 %.1f · 산 %.1f" % (spans + cliffs))
	_expect("평지 < 구릉 < 산 순으로 높낮이가 큼", spans[0] < spans[1] and spans[1] < spans[2] and spans[2] > 150.0, "")
	_expect("산에는 절벽, 평지에는 없음", cliffs[0] == 0.0 and cliffs[2] > 20.0, "")
	_expect("절벽이 있어도 두 진영은 이어짐, 길 위에는 절벽 없음", joined and clear, "")
	_expect("뒤로 가는 비탈은 완만함", steep <= GameConfig.FIELD_BACK_SLOPE_MAX + 0.1, "%.1fm" % steep)
	_expect("가파른 쪽은 전장마다 다름", fronts[0] > 0 and fronts[1] > 0, str(fronts))


func _path(fm: FieldMap, a: Vector2, b: Vector2) -> Array:
	return fm.walk()._grid.get_id_path(Vector2i(a), Vector2i(b))


## 높은 데서 쏘면 멀리 나감: 사거리 숫자와, 실제로 평지에선 못 닿는 적을 맞히는지
func _check_shot_range() -> void:
	print("[높은 곳의 사거리]")
	var b := _duel(true, false)
	var a := b.units[0]
	var e := _first_foe(b)
	a.pos = Vector2(20.5, 15)
	e.pos = Vector2(26.0, 15)  # 5.5칸: 평지 사거리(4칸) 밖
	b.grid.rebuild(b.units)
	var flat := b.shot_range(a, e)
	var reach_flat := BattleArchery.target_of(b, a) != null
	for i in b.field_map.heights.size():
		b.field_map.heights[i] = 80.0 if i % (W + 1) <= 21 else 0.0
	var high := b.shot_range(a, e)
	var low := b.shot_range(e, a)
	var reach_high := BattleArchery.target_of(b, a) != null
	print("   평지 %.1f칸 · 80m 위에서 %.1f칸 · 80m 아래에서 %.1f칸" % [flat, high, low])
	_expect("높은 데서 쏘면 멀리, 올려 쏘면 짧게", high > flat and low < flat, "")
	_expect("평지에서 못 닿던 적에게 언덕에서는 닿음", not reach_flat and reach_high, "")


## 기병이 내리막으로 달려들면 더 세고, 오르막이면 약함
func _check_charge() -> void:
	print("[내리막 기병 돌격]")
	var fm := _flat(Kind.PLAIN)
	var atk := Vector2(20, 15)
	var def := Vector2(20.6, 15)
	var level := fm.charge_impact(atk, def)
	_ramp(fm, 10, 30, 300.0)
	var up := fm.charge_impact(atk, def)
	var down := fm.charge_impact(def, atk)
	fm.kinds.fill(Kind.HILLS)
	var hill_down := fm.charge_impact(def, atk)
	var hill_up := fm.charge_impact(atk, def)
	fm.kinds.fill(Kind.FOREST)
	print("   돌격 덤: 평지 ×%.1f · 내리막 ×%.1f · 오르막 ×%.1f · 구릉 내리막 ×%.1f" % [level, down, up, hill_down])
	_expect("내리막 > 평지 > 오르막", down > level and level > up and up > 0.0, "")
	_expect("구릉에서는 내리막 돌격만, 숲에서는 안 됨", hill_down > level and hill_up == 0.0 and fm.charge_impact(def, atk) == 0.0, "")
	# 실제 전투: 기병이 비탈 위에서 내려오면 평지보다 궁병을 더 많이 쓰러뜨림
	var dead := []
	for z: float in [0.0, 200.0]:
		var total := 0
		for seed in 6:
			var b := _duel(false, true, 300 + seed)
			for u in b.units:
				u.pos.x = 18.0 + u.pos.x * 0.1 if u.side == 0 else 30.0 + (u.pos.x - 52.0) * 0.1
			for c in b.companies:  # 대열 중심도 같이 옮김
				c.anchor.x = 18.0 if c.side == 0 else 30.0
			for i in b.field_map.heights.size():
				b.field_map.heights[i] = z * (1.0 - clampf((i % (W + 1) - 18.0) / 12.0, 0.0, 1.0))
			for n in 20:  # 맞부딪친 직후만 (더 가면 어느 쪽이든 궁병이 거의 전멸해 차이가 묻힘)
				b.step()
			total += b.killed[1]
		dead.append(total)
	_expect("비탈을 달려 내려온 기병이 더 많이 쓰러뜨림", dead[1] > dead[0], "평지 %d명 → 내리막 %d명" % dead)


## 100명씩 맞붙는 시험 전투 (평지). 공격측은 궁병 또는 기병, 방어측은 궁병(화살 없음)
func _duel(archer: bool, cavalry: bool, seed_value: int = 190) -> Battle:
	var world := World.create_new(seed_value, GameConfig.TESTBED_CITY_COUNT)
	var mine := ArmyBuilder.build(world, 0, 100, 0)
	var foes := ArmyBuilder.build(world, 1, 100, 1)
	mine[0].archer = archer
	mine[0].cavalry = cavalry
	mine[0].horses = 100 if cavalry else 0
	foes[0].archer = true
	var b := Battle.create_from_units(world, [0, 1], mine, foes)
	b.field_map = _flat(Kind.PLAIN)
	for u in b.units:
		if u.side == 1:
			u.volleys = 0
	return b


func _first_foe(b: Battle) -> BattleUnit:
	for u in b.units:
		if u.side == 1:
			return u
	return null


## 두 군대 사이에 긴 절벽이 있어도 절벽을 밟지 않고 돌아가 맞붙음
func _check_around_cliff() -> void:
	print("[절벽 돌아가기]")
	var b := _duel(false, false)
	for y in range(5, H):
		b.field_map.cliff[y * W + 30] = 1
	var on_cliff := 0
	while not b.finished and b.killed[0] + b.killed[1] == 0:
		b.step()
		for u in b.units:
			on_cliff += 1 if b.field_map.is_cliff(u.pos) else 0
	_expect("절벽을 돌아가 맞붙음", b.killed[0] + b.killed[1] > 0 and on_cliff == 0, "%d틱 만에, 절벽 밟음 %d번" % [b.tick, on_cliff])


func _argmax(c: PackedInt32Array) -> int:
	var best := 0
	for k in c.size():
		if c[k] > c[best]:
			best = k
	return best


func _counts_text(c: PackedInt32Array) -> String:
	var parts := PackedStringArray()
	for k in c.size():
		if c[k] > 0:
			parts.append("%s %d" % [WorldTerrain.NAMES[k], c[k]])
	return ", ".join(parts)


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
