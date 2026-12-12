class_name GearPanel
extends GridContainer
## 내정 창 아래쪽: 도시별 군수품 (사용자 결정 2026-12-12: 무기·갑옷·등급 없이 하나, 쓰면 닳는 소모품)
##
## 줄 = 내 세력(플레이어) 도시. 칸 = [보급] 체크 / 갖춘 병사 / 한 달 만들 수 있는 수(공방 칸) / 지난달 새로 갖춤 / 모자람
##        / 말 수 / [말 사기] 버튼 (Horses: 시장에서 금으로, 한 달 한도 있음)
## 체크를 바꾸면 city.make_arms 만 바꾸고, 실제 보급은 매달 1일 GearSystem 이 합니다.

var game: GameLoop
var _rows: Dictionary = {}  # 도시ID → [체크박스, 갖춘 병사, 공방, 지난달, 모자람, 말, 말 사기 버튼]

## 말 사기 버튼 한 번에 사는 수
const HORSE_BUY_STEP := 10


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 8
	add_theme_constant_override("h_separation", 16)
	add_theme_constant_override("v_separation", 6)


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	for h in ["군수품", "매달 보급", "갖춘 병사", "한 달 최대 (공방)", "지난달 새로 갖춤", "모자람", "말", "말 사기"]:
		add_child(_label(h, 16))
	for city_id in Realms.cities_of(game.world, game.world.player_realm):
		var city := game.world.cities[city_id]
		add_child(_label(city.name, 16))
		var check := CheckBox.new()
		check.text = "보급"
		check.tooltip_text = "한 벌에 군수물자 %d. 주둔 중 약 %d일, 출정 중엔 %.0f배 빨리 닳음" % [int(GameConfig.GEAR_GOODS_COST),
			GameConfig.GEAR_LIFE_DAYS, GameConfig.GEAR_MARCH_WEAR]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void: game.world.cities[city.id].make_arms = on)
		add_child(check)
		var labels := [check]
		for i in 5:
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
		_rows[city.id] = labels
	refresh()


func refresh() -> void:
	var world := game.world
	if world == null or _rows.is_empty():
		return
	for city_id in _rows:
		var city := world.cities[city_id]
		var row: Array = _rows[city.id]
		row[0].set_pressed_no_signal(city.make_arms)
		row[1].text = CityReport.gear_text(city)
		row[2].text = "%d벌 (공방 %d칸)" % [city.facilities.workshop_tiles * GameConfig.GEAR_PER_WORKSHOP_TILE, city.facilities.workshop_tiles]
		row[3].text = "%d벌" % city.last_gear_made
		row[4].text = ("%d명" % city.gear_short) if city.gear_short > 0 else "-"
		row[5].text = "%d필%s" % [city.horses, " (산지)" if city.horse_land else ""]
		var buy: Button = row[6]
		buy.text = "%d필 (금 %d)" % [HORSE_BUY_STEP, int(HORSE_BUY_STEP * Horses.price(city))]
		buy.disabled = Horses.can_buy(city) < HORSE_BUY_STEP
		buy.tooltip_text = "이번 달 더 살 수 있는 말 %d필 (한 달 %d필까지). 말은 하루 식량 %.0f을 먹음" % [
			maxi(GameConfig.HORSE_BUY_PER_MONTH - city.horses_bought, 0), GameConfig.HORSE_BUY_PER_MONTH, GameConfig.HORSE_FOOD_PER_DAY]


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	return l
