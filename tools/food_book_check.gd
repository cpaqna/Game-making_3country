extends SceneTree
## 식량 장부 점검 (2027-01-02): 까닭별 합이 실제로 늘고 준 군주 식량과 맞는지 전국 지도로 반년 돌려 봄. 약 1분. 실패 시 종료코드 1
## 실행: godot --headless --path . --script res://tools/food_book_check.gd

const DAYS := 190
## 이번 달에 주인이 바뀐 성 표시
const LOST := -99

var failures := 0


func _init() -> void:
	var game := GameLoop.new()
	game.new_world(190)
	var world := game.world
	var start := PackedFloat64Array()
	var owner := PackedInt32Array()
	var worst := 0.0
	var where := ""
	var seen := FoodBook.empty()
	for c in world.cities:
		start.append(c.food)
		owner.append(c.realm)
	var checked := 0
	for d in DAYS:
		var before := world.get_month()
		game.simulation.step_day()
		for c in world.cities:
			if c.realm != owner[c.id]:
				owner[c.id] = LOST  # 달 안에 빼앗겼다 되찾아도 장부가 지워지므로 이번 달은 견주지 않음
		if world.get_month() != before:  # 지난달 칸이 막 채워짐 (오늘 적은 것은 이번 달 칸에)
			for c in world.cities:
				if c.realm == owner[c.id]:
					checked += 1
					var gap := absf(start[c.id] + FoodBook.total(c.food_last) + FoodBook.total(c.food_month) - c.food)
					if gap > worst:
						worst = gap
						where = c.name
				for i in seen.size():
					seen[i] = maxf(seen[i], absf(c.food_last[i]))
				start[c.id] = c.food - FoodBook.total(c.food_month)
				owner[c.id] = c.realm
	_expect("까닭별 합 = 실제 변동", worst < 1.0, "%d성·달, 가장 크게 어긋난 곳 %s %.3f" % [checked, where, worst])
	var used := []
	for i in seen.size():
		if seen[i] > 0.0:
			used.append(FoodBook.NAMES[i])
	_expect("여러 까닭이 적힘", used.size() >= 10, ", ".join(used))
	# 하루 변동: 세율과 녹봉을 바꾸면 날짜가 안 가도 바로 달라짐
	var city := world.cities[Commandery.bases_of(world, world.player_realm)[0]]
	var day := FoodBook.total(FoodBook.pace(city))
	city.tax_rate += 0.05
	var taxed := FoodBook.total(FoodBook.pace(city))
	city.soldier_pay += 1.0
	_expect("세율을 올리면 하루 변동이 늘고 녹봉을 올리면 줆", taxed > day and FoodBook.total(FoodBook.pace(city)) < taxed, "%.0f → %.0f" % [day, taxed])
	# 셈한 하루 변동 = 실제 하루 지출·수입
	Taxation.daily(city)
	var real := float(city.daily.food_in) - float(city.daily.food_out) - float(city.daily.food_spoiled)
	_expect("셈한 하루 변동 = 실제", absf(FoodBook.total(FoodBook.pace(city)) - real) < 0.01, "%.1f" % real)
	_expect("설명 글은 표로", FoodTip.city(world, city).contains("\t") and FoodTip.realm(world, city.realm).contains("세금"), "")
	print(FoodTip.realm(world, city.realm))
	print("결과: ", "모두 통과" if failures == 0 else "%d개 실패" % failures)
	quit(1 if failures > 0 else 0)


func _expect(what: String, ok: bool, detail: String) -> void:
	print("[%s] %s (%s)" % ["통과" if ok else "실패", what, detail])
	if not ok:
		failures += 1
