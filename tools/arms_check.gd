extends SceneTree
## 병장기(무기·갑옷)를 화면 없이 점검하는 도구입니다.
## 실행: godot --headless --path . --script res://tools/arms_check.gd

var failures := 0


func _init() -> void:
	_check_start_and_tier()
	_check_production()
	_check_battle_effect()
	_check_losses()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _check_start_and_tier() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	for city in world.cities:
		var m := Arms.workshop_manager(world, city.id)
		print("   %s: 병사 %d, 무기 %s, 갑옷 %s, 공방 %d칸, 책임자 %s(행정 %d) → 최고 %d급" % [city.name, city.census.soldiers,
			Arms.stock_text(city.arms.weapon), Arms.stock_text(city.arms.armor), city.facilities.workshop_tiles,
			world.store.names[m] if m >= 0 else "-", int(world.store.admin[m]) if m >= 0 else 0, Arms.max_tier(world, city)])
	var c0 := world.cities[0]
	_expect("시작 창고 = 병사 수만큼 1급 무기", c0.arms.weapon[1] == int(c0.census.soldiers * GameConfig.START_WEAPON_RATIO), "%d자루" % c0.arms.weapon[1])
	# 공방이 적으면 1급만
	_expect("평원(공방 1칸)은 1급만", Arms.max_tier(world, world.cities[2]) == 1, "%d급" % Arms.max_tier(world, world.cities[2]))


## 한 달 제작: 군수물자를 써서 최고 티어를 만듦. 공방이 없으면 못 만듦
func _check_production() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var c := world.cities[0]
	var goods := c.goods
	var tier := Arms.max_tier(world, c)
	var before: int = c.arms.weapon[tier] + c.arms.armor[tier]
	var made := Arms.produce_month(world, c)
	var after: int = c.arms.weapon[tier] + c.arms.armor[tier]
	_expect("진류 한 달 제작", after > before and c.goods < goods, "%d급 무기 %d·갑옷 %d 제작, 군수 %d → %d" % [tier, made.weapon, made.armor, int(goods), int(c.goods)])
	c.make_arms = false
	var none := Arms.produce_month(world, c)
	_expect("제작 끄면 안 만듦", none.weapon == 0 and none.armor == 0, "0")


## 같은 병사라도 3급 병장기를 갖추면 훨씬 유리
func _check_battle_effect() -> void:
	var ratios := []
	for good in [false, true]:
		var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
		EconomySystem.take_census(world)
		if good:
			world.cities[1].arms = {"weapon": [0, 0, 0, 2000], "armor": [0, 0, 0, 2000]}
		var b := Battle.create_field(world, 0, 1000, 1, 1000)
		b.run_to_end()
		ratios.append(float(b.killed[1]) / maxi(b.killed[0], 1))
		print("   ", "제남 3급 " if good else "보통 ", b.summary())
	_expect("3급 병장기 → 교환비 크게 개선", ratios[1] < ratios[0] * 0.6, "제남 전사 ÷ 진류 전사 %.2f → %.2f" % ratios)


## 전사·포로가 된 사람의 병장기는 사라지고, 산 사람 것은 창고로 돌아옴
func _check_losses() -> void:
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var c := world.cities[1]
	var before := Arms.total(c.arms.weapon)
	var b := Battle.create_field(world, 0, 1000, 1, 1000)
	var during := Arms.total(c.arms.weapon)
	b.run_to_end()
	var after := Arms.total(c.arms.weapon)
	var lost: int = before - after
	_expect("병장기 반납과 손실", during < before and lost > 0 and lost <= b.killed[1] + b.captured[1],
			"제남 무기 %d → 출정 중 %d → %d (잃음 %d, 전사+포로 %d)" % [before, during, after, lost, b.killed[1] + b.captured[1]])


func _expect(label: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s: %s" % ["OK " if ok else "실패", label, detail])
