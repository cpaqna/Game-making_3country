extends SceneTree
## 날씨 점검 도구 (Weather, 2026-12-15)
## 실행: godot --headless --path . --script res://tools/weather_check.gd

var failures := 0
const K := Weather.Kind


func _init() -> void:
	_check_seasons()
	_check_archers()
	_check_mud()
	_check_fire()
	_check_march()
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


## 여름 장마철에 비가 잦고 겨울엔 드묾, 비가 며칠 이어짐, 북쪽 겨울엔 눈
func _check_seasons() -> void:
	print("[계절]")
	var world := World.create_new(190, GameConfig.NO_COUNTIES)  # 전국 지도 (실제 위도)
	var wet_by_month := PackedInt32Array(); wet_by_month.resize(12)
	var snow := 0
	var after_wet := [0, 0]  # [어제 젖음, 그중 오늘도 젖음]
	var after_dry := [0, 0]
	var prev := -1
	for d in GameConfig.DAYS_PER_YEAR * 10:
		Weather.daily(world)
		var k := world.weather[0]
		var wet := k != K.CLEAR
		if wet:
			wet_by_month[world.get_month() - 1] += 1
		if k == K.SNOW:
			snow += 1
		if prev >= 0:
			if prev != K.CLEAR:
				after_wet[0] += 1
				after_wet[1] += 1 if wet else 0
			else:
				after_dry[0] += 1
				after_dry[1] += 1 if wet else 0
		prev = k
		world.today += 1
	var jan := wet_by_month[0] / 10.0
	var jul := wet_by_month[6] / 10.0
	print("   %s(위도 %.1f) 10년 평균 한 달 궂은 날: 1월 %.1f일 · 7월 %.1f일, 눈 %d일" % [world.cities[0].name, Weather.latitude(world.cities[0]), jan, jul, snow])
	_expect("여름(7월)이 겨울(1월)보다 훨씬 궂음", jul > jan * 2.5, "")
	var expect_jul: float = GameConfig.WEATHER_RAIN_BY_MONTH[6] * GameConfig.DAYS_PER_MONTH
	_expect("7월 궂은 날이 표대로", absf(jul - expect_jul) < 3.0, "표 %.1f일" % expect_jul)
	var pw := float(after_wet[1]) / maxi(after_wet[0], 1)
	var pd := float(after_dry[1]) / maxi(after_dry[0], 1)
	_expect("궂은 날이 이어짐", pw > pd * 2.0, "어제 궂으면 %.0f%%, 어제 맑으면 %.0f%%" % [pw * 100.0, pd * 100.0])
	_expect("북쪽 겨울엔 눈", snow > 0, "%d일" % snow)


func _battle(seed_value: int, weather: int) -> Battle:
	var world := World.create_new(seed_value, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var a := ArmyBuilder.build(world, 0, 600, 0)
	var b := ArmyBuilder.build(world, 1, 600, 1)
	for u in b:
		u.archer = true
	var battle := Battle.create_from_units(world, [0, 1], a, b)
	battle.weather = weather
	return battle


## 비 오는 날 궁병: 맞붙기 전 화살 전사가 줄어듦
func _check_archers() -> void:
	print("[비 오는 날 활]")
	var dead := {}
	for w in [K.CLEAR, K.RAIN, K.HEAVY_RAIN]:
		var total := 0
		for s in range(1, 4):
			var b := _battle(400 + s, w)
			var before_melee := 0
			while not b.finished and b.tick < 400:
				b.step()
				var engaged := false
				for u in b.units:
					engaged = engaged or u.state == BattleUnit.State.ENGAGED
				if not engaged:
					before_melee = b.killed[0]
			total += before_melee
		dead[w] = total
	print("   맞붙기 전 화살 전사 (3번 합): 맑음 %d · 비 %d · 큰비 %d" % [dead[K.CLEAR], dead[K.RAIN], dead[K.HEAVY_RAIN]])
	_expect("비가 오면 화살이 덜 맞음", dead[K.RAIN] < dead[K.CLEAR] * 0.8 and dead[K.HEAVY_RAIN] < dead[K.RAIN], "")


## 진창: 전장 이동이 느리고 기병 돌격이 약함
func _check_mud() -> void:
	print("[진창]")
	var b := _battle(410, K.CLEAR)
	var u := b.units[0]
	var dry := b._speed_mult(u)
	b.weather = K.HEAVY_RAIN
	var wet := b._speed_mult(u)
	_expect("큰비엔 전장 이동이 느림", wet < dry, "맑음 %.2f → 큰비 %.2f" % [dry, wet])
	var bonus_dry := GameConfig.CAVALRY_CHARGE_MULT - 1.0
	var bonus_wet := bonus_dry * Weather.charge_mult(K.HEAVY_RAIN)
	_expect("큰비엔 기병 돌격 효과가 줄어듦", bonus_wet < bonus_dry, "돌격 덤 +%.0f%% → +%.0f%%" % [bonus_dry * 100.0, bonus_wet * 100.0])


## 비가 오면 성 밖 방화가 안 됨
func _check_fire() -> void:
	print("[방화]")
	var world := World.create_new(190, GameConfig.TESTBED_CITY_COUNT)
	EconomySystem.take_census(world)
	var b := SiegeBattle.create_siege(world, 0, 2000, 2)
	b.weather = K.RAIN
	b.burn_outside()
	var wet_burn := b.burned_tiles
	b.weather = K.CLEAR
	b.burn_outside()
	_expect("비 오면 불이 안 붙고, 갠 뒤엔 붙음", wet_burn == 0 and b.burned_tiles > 0, "비 %d칸 · 갠 뒤 %d칸" % [wet_burn, b.burned_tiles])


## 행군: 궂은 날이 이어지면 같은 길을 더 오래 걸음
func _check_march() -> void:
	print("[행군]")
	var days := []
	for w in [K.CLEAR, K.HEAVY_RAIN]:
		var world := World.create_new(190, GameConfig.NO_COUNTIES)  # 전국 지도: 진류(0) → 제남(1)
		EconomySystem.take_census(world)
		var sim := Simulation.new(world)
		sim.add_system(EconomySystem.new(world))
		sim.add_system(WarSystem.new())
		world.weather.resize(world.cities.size())
		world.weather.fill(w)
		var army := Expedition.dispatch(world, 0, 300, 1, false)
		var d := 0
		if army == null:
			_expect("출정", false, "진류에서 출정 실패")
			return
		while army.state == Army.State.MARCH and d < 120:
			sim.step_day()
			d += 1
		days.append(d)
	_expect("큰비엔 행군이 느림", days[1] > days[0], "맑음 %d일 · 큰비 %d일" % [days[0], days[1]])


func _expect(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("  %s %s  %s" % ["✓" if ok else "✗", name, detail])
