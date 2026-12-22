class_name HorsePanel
extends GridContainer
## 내정 창 아래쪽: 도시별 말과 배 (사용자 결정 2026-12-12: 말은 매우 비싸서 따로 셈, 기병에 씀. 2026-12-22: 배도 비싼 자원)
##
## 줄 = 내 세력(플레이어) 도시. 칸 = 말 수 / 하루 먹는 식량 / 이번 달 더 살 수 있는 수 / [말 사기] / [말 팔기] / [배 만들기] 버튼
## 버튼은 Horses.buy·Horses.sell 만 부르고 (말 팔기는 2026-12-20 사용자 요청), 번식·굶주림은 매달 1일 HorseSystem 이 합니다.

var game: GameLoop
var _rows: Dictionary = {}  # 도시ID → [말, 먹이, 살 수 있는 수, 말 사기 버튼, 말 팔기 버튼, 배 만들기 버튼]

## 말 사기·팔기 버튼 한 번에 사고파는 수
const HORSE_BUY_STEP := 10


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 7
	add_theme_constant_override("h_separation", 16)
	add_theme_constant_override("v_separation", 6)


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	for h in ["말", "가진 말", "하루 먹이 (식량)", "이번 달 살 수 있음", "말 사기", "말 팔기", "배 (강가 성)"]:
		add_child(_label(h, 16))
	for city_id in Realms.cities_of(game.world, game.world.player_realm):
		var city := game.world.cities[city_id]
		add_child(_label(city.name, 16))
		var labels := []
		for i in 3:
			var l := _label("", 14)
			add_child(l)
			labels.append(l)
		var buy := Button.new()
		buy.focus_mode = Control.FOCUS_NONE
		buy.pressed.connect(func() -> void:
			Horses.buy(game.world.cities[city.id], HORSE_BUY_STEP)
			refresh())
		add_child(buy)
		labels.append(buy)
		var sell := Button.new()
		sell.focus_mode = Control.FOCUS_NONE
		sell.pressed.connect(func() -> void:
			Horses.sell(game.world.cities[city.id], HORSE_BUY_STEP)
			refresh())
		add_child(sell)
		labels.append(sell)
		var boat := Button.new()
		boat.focus_mode = Control.FOCUS_NONE
		boat.pressed.connect(func() -> void:
			Boats.build(game.world.cities[city.id], 1)
			refresh())
		add_child(boat)
		labels.append(boat)
		_rows[city.id] = labels
	refresh()


func refresh() -> void:
	var world := game.world
	if world == null or _rows.is_empty():
		return
	for city_id in _rows:
		var city := world.cities[city_id]
		var row: Array = _rows[city.id]
		row[0].text = "%d필%s" % [city.horses, " (산지)" if city.horse_land else ""]
		row[1].text = "%d" % int(city.horses * GameConfig.HORSE_FOOD_PER_DAY)
		row[2].text = "%d필 (한 필 식량 %d)" % [maxi(GameConfig.HORSE_BUY_PER_MONTH - city.horses_bought, 0), int(Horses.price(city))]
		var buy: Button = row[3]
		buy.text = "%d필 (식량 %d)" % [HORSE_BUY_STEP, int(HORSE_BUY_STEP * Horses.price(city))]
		buy.disabled = Horses.can_buy(city) < HORSE_BUY_STEP
		var sell: Button = row[4]
		sell.text = "%d필 (식량 +%d)" % [HORSE_BUY_STEP, int(HORSE_BUY_STEP * Horses.sell_price(city))]
		sell.disabled = Horses.can_sell(city) < HORSE_BUY_STEP
		var boat: Button = row[5]
		if Boats.monthly_limit(city) <= 0:
			boat.text = "배 %d척 (나루터 없음)" % city.boats
			boat.disabled = true
		else:
			boat.text = "배 %d척 · 1척 만들기 (식량 %d)" % [city.boats, int(GameConfig.BOAT_FOOD_COST)]
			boat.disabled = Boats.can_build(city) < 1


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	return l
