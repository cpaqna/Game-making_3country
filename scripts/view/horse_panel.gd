class_name HorsePanel
extends GridContainer
## 내정 창 아래쪽: 도시별 말과 배 (사용자 결정 2026-12-12: 말은 매우 비싸서 따로 셈, 기병에 씀. 2026-12-22: 배도 비싼 자원)
##
## 줄 = 내 세력(플레이어) 도시. 칸 = 말 수 / 하루 먹는 식량 / 이번 달 더 살 수 있는 수 / [말 사기] / [배 만들기] 버튼
## 버튼은 Horses.buy·Boats.build 만 부르고, 늙음·굶주림은 매달 1일 HorseSystem 이 합니다.
## (2026-12-22: 말 팔기·군주 말 번식 없앰. 말 값은 말 산지에서 멀수록 비쌈)

var game: GameLoop
var _rows: Dictionary = {}  # 도시ID → [말, 먹이, 살 수 있는 수, 말 사기 버튼, 배 만들기 버튼]

## 말 사기 버튼 한 번에 사는 수
const HORSE_BUY_STEP := 10


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 6
	add_theme_constant_override("h_separation", 36)
	add_theme_constant_override("v_separation", 8)


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	for h in ["성", "말", "하루 먹이", "이번 달에 더 살 수 있는 말", "말 사기", "배 만들기"]:
		add_child(_header(h))
	for city_id in Realms.cities_of(game.world, game.world.player_realm):
		var city := game.world.cities[city_id]
		# 딸린 현은 집결지 줄에 합침. 나루터가 있는 강가 현만 배를 만들 수 있게 따로 보임 (2026-12-23)
		if Commandery.base(game.world, city_id) != city_id and Boats.monthly_limit(city) <= 0:
			continue
		add_child(_label(Commandery.label(game.world, city_id) if Commandery.base(game.world, city_id) == city_id else "    " + city.name, UiTheme.FONT_BASE))
		var labels := []
		for i in 3:
			var l := _label("", UiTheme.FONT_BASE)
			add_child(l)
			labels.append(l)
		var buy := Button.new()
		buy.focus_mode = Control.FOCUS_NONE
		buy.pressed.connect(func() -> void:
			Horses.buy(game.world.cities[city.id], HORSE_BUY_STEP)
			refresh())
		add_child(buy)
		labels.append(buy)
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
		var horses := city.horses
		if Commandery.base(world, city_id) == city_id:
			horses = 0
			for c in Commandery.group(world, city_id):
				horses += world.cities[c].horses
		row[0].text = "%d필%s" % [horses, " (산지)" if city.horse_land else ""]
		row[1].text = "%d" % int(city.horses * GameConfig.HORSE_FOOD_PER_DAY)
		row[2].text = "%d필" % maxi(GameConfig.HORSE_BUY_PER_MONTH - city.horses_bought, 0)
		var buy: Button = row[3]
		buy.text = "%d필 사기 · 식량 %s" % [HORSE_BUY_STEP, ReportStyle.comma(int(HORSE_BUY_STEP * Horses.price(city)))]
		buy.tooltip_text = "한 필에 식량 %s, 말 산지의 %.1f배 값" % [ReportStyle.comma(int(Horses.price(city))), city.horse_price_mult]
		buy.disabled = Horses.can_buy(city) < HORSE_BUY_STEP
		var boat: Button = row[4]
		if Boats.monthly_limit(city) <= 0:
			boat.text = "나루터 없음"
			boat.disabled = true
		else:
			boat.text = "1척 만들기 · 식량 %s (지금 %d척)" % [ReportStyle.comma(int(GameConfig.BOAT_FOOD_COST)), city.boats]
			boat.disabled = Boats.can_build(city) < 1


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _header(text: String) -> Label:
	var l := _label(text, 15)
	l.add_theme_color_override("font_color", UiTheme.INK_DIM)
	return l
