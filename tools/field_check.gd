extends SceneTree
## 들판 전투 자리 상세 격자(FieldMap) 점검 도구 (사용자 결정 2026-12-13: 전투 자리만 87m 상세 격자)
## 실행: godot --headless --path . --script res://tools/field_check.gd
## 확인: 큰 지형을 따름·잔 지형이 섞임·길·재현성·이동 속도·기병·높은 곳과 숲의 방어·실제 전투에서 지형 효과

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
	return fm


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
	var uphill := fm.damage_mult(low, high)
	var downhill := fm.damage_mult(high, low)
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
