class_name GearPanel
extends GridContainer
## 내정 창 아래쪽: 도시별 군수품 (사용자 결정 2026-12-12: 무기·갑옷·등급 없이 하나, 쓰면 닳는 소모품)
##
## 줄 = 내 세력(플레이어) 도시. 칸 = [보급] 체크 / 갖춘 병사 / 한 달 만들 수 있는 수(공방 칸) / 지난달 새로 갖춤 / 모자람
## 체크를 바꾸면 city.make_arms 만 바꾸고, 실제 보급은 매달 1일 GearSystem 이 합니다.

var game: GameLoop
var _rows: Dictionary = {}  # 도시ID → [체크박스, 갖춘 병사, 공방, 지난달, 모자람]


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 6
	add_theme_constant_override("h_separation", 16)
	add_theme_constant_override("v_separation", 6)


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	for h in ["군수품", "매달 보급", "갖춘 병사", "한 달 최대 (공방)", "지난달 새로 갖춤", "모자람"]:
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
		for i in 4:
			var l := _label("", 14)
			add_child(l)
			labels.append(l)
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


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	return l
