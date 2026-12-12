class_name ArmsPanel
extends GridContainer
## 내정 창 아래쪽: 도시별 병장기(무기·갑옷) 창고와 공방 제작 켜기/끄기 (설계서 3-B)
##
## 줄 = 내 세력(플레이어) 도시. 칸 = [제작] 체크 / 만들 수 있는 최고 티어(공방 칸 수·책임자 행정력) / 무기 / 갑옷 / 지난달 제작
## 체크를 바꾸면 city.make_arms 만 바꾸고, 실제 제작은 매달 1일 ArmsSystem 이 합니다.

var game: GameLoop
var _rows: Dictionary = {}  # 도시ID → [체크박스, 티어 Label, 무기 Label, 갑옷 Label, 제작 Label]


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 6
	add_theme_constant_override("h_separation", 16)
	add_theme_constant_override("v_separation", 6)


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	for h in ["병장기", "공방 제작", "만들 수 있는 최고 등급", "무기 창고", "갑옷 창고", "지난달 제작"]:
		add_child(_label(h, 16))
	for city_id in Realms.cities_of(game.world, game.world.player_realm):
		var city := game.world.cities[city_id]
		add_child(_label(city.name, 16))
		var check := CheckBox.new()
		check.text = "제작"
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
		var m := Arms.workshop_manager(world, city.id)
		row[1].text = "%d급 (공방 %d칸, 책임자 %s 행정 %d)" % [Arms.max_tier(world, city), city.facilities.workshop_tiles,
				world.store.names[m] if m >= 0 else "-", int(world.store.admin[m]) if m >= 0 else 0]
		row[2].text = Arms.stock_text(city.arms.weapon)
		row[3].text = Arms.stock_text(city.arms.armor)
		row[4].text = "무기 %d · 갑옷 %d" % [city.last_arms_made.weapon, city.last_arms_made.armor]


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	return l
