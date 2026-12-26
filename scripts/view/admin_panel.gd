class_name AdminPanel
extends GridContainer
## 내정 창의 내용: 도시별 직업 비율을 조정하는 표입니다. (설계서 3-A 인구 배분)
##
## 줄 = 내 세력(플레이어) 도시, 칸 = 병사 / 문관 목표 비율과 [−] [+] 버튼, 나머지 백성(이번 달 노역 인원),
## 병사 녹봉 배수, 성벽 관리, 인구 정책(세율 [−][+], 유민 받기·구휼 체크).
## (사용자 결정 2026-12-12: 직업은 백성·병사·장교(문관·무관)뿐. 무관 = 백부장 이상 병사)
## 군을 현으로 나눈 곳은 함께 병사를 모으는 현들을 한 줄로 묶고(Commandery), 버튼은 그 현 모두에 적용 (2026-12-23)
## 버튼을 누르면 RoleAllocator 에게 "목표 비율을 바꿔 달라"고 요청만 하고,
## 실제로 누구를 바꿀지는 sim 쪽 코드가 정합니다. (화면은 데이터를 직접 고치지 않음)

const KEYS := ["soldier", "official"]
const KEY_NAMES := {"soldier": "병사", "official": "문관"}
## [−] [+] 한 번에 바뀌는 비율 (문관은 적은 수라 잘게)
const KEY_STEPS := {"soldier": GameConfig.ROLE_RATIO_STEP, "official": GameConfig.OFFICIAL_RATIO_STEP}

var game: GameLoop
## _value_labels[도시ID][키] = 비율과 인원을 보여주는 Label (내 세력 도시만)
var _value_labels: Dictionary = {}
var _farmer_labels: Dictionary = {}
## 성벽 칸: 내구도 글자와 "식량으로 관리" 체크 (Walls)
var _wall_labels: Dictionary = {}
var _wall_checks: Dictionary = {}
## 병사 녹봉 배수 글자 (Recruitment)
var _pay_labels: Dictionary = {}
## 인구 정책 칸: _policy_checks[도시ID] = {"tax": 세율 Label, "accept_refugees"·"relief": CheckBox} (PopulationPolicy)
var _policy_checks: Dictionary = {}


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 1 + KEYS.size() + 4
	add_theme_constant_override("h_separation", 18)
	add_theme_constant_override("v_separation", 10)


## 세계가 새로 만들어질 때마다 표를 다시 만듭니다.
func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_value_labels.clear()
	_farmer_labels.clear()
	_wall_labels.clear()
	_wall_checks.clear()
	_policy_checks.clear()
	_pay_labels.clear()

	add_child(_header("도시"))
	for key in KEYS:
		add_child(_header("%s (성인 중 비율)" % KEY_NAMES[key]))
	add_child(_header("병사 녹봉"))
	add_child(_header("백성 (이번 달 노역)"))
	add_child(_header("성벽·성문 (관리)"))
	add_child(_header("세금·유민"))

	for city_id in Commandery.bases_of(game.world, game.world.player_realm):
		var city := game.world.cities[city_id]
		add_child(_header(Commandery.label(game.world, city_id)))
		var labels := {}
		for key in KEYS:
			var cell := HBoxContainer.new()
			cell.add_child(_small_button("−", _on_change.bind(city.id, key, -float(KEY_STEPS[key]))))
			var value := Label.new()
			value.custom_minimum_size.x = 130
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if key == "soldier":
				value.tooltip_text = "병사는 호구 장부에 오른 백성에게서만 새로 뽑습니다. 장부율이 낮으면 정한 비율보다 적게 모입니다 (태수 창)"
				value.mouse_filter = Control.MOUSE_FILTER_PASS
			cell.add_child(value)
			cell.add_child(_small_button("+", _on_change.bind(city.id, key, float(KEY_STEPS[key]))))
			add_child(cell)
			labels[key] = value
		_value_labels[city.id] = labels
		add_child(_pay_cell(city.id))
		var farmer := Label.new()
		add_child(farmer)
		_farmer_labels[city.id] = farmer
		var wall_cell := HBoxContainer.new()
		var wall_label := Label.new()
		wall_label.custom_minimum_size.x = 150
		wall_cell.add_child(wall_label)
		var check := CheckBox.new()
		check.text = "식량으로 관리"
		check.tooltip_text = "노역이 모자라거나 방어건물을 짓는 동안, 모자란 관리를 일꾼을 사서 군주 식량(품삯)으로 메웁니다"
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void:
			for c in _group(city.id):
				c.wall_upkeep_food = on)
		wall_cell.add_child(check)
		add_child(wall_cell)
		_wall_labels[city.id] = wall_label
		_wall_checks[city.id] = check
		add_child(_policy_cell(city.id))
	refresh()


## 표의 숫자를 최신 상태로 고칩니다.
func refresh() -> void:
	var world := game.world
	if world == null or _value_labels.is_empty():
		return
	var summaries := PopulationStats.summarize(world)
	for city_id in _value_labels:
		var city := world.cities[city_id]
		var counts := {"corvee": 0}
		for role in PopulationStore.Role.values():
			counts[role] = 0
		for c in _group(city.id):
			for role in PopulationStore.Role.values():
				counts[role] += int(summaries[c.id].roles[role])
			counts["corvee"] += int(c.census.get("corvee", 0))
		for key in KEYS:
			_value_labels[city.id][key].text = "%.1f%%  (%d명)" % [city.role_targets[key] * 100.0, counts[RoleAllocator.RULES[key].role]]
		_farmer_labels[city.id].text = "%d명 (%d명)" % [counts[PopulationStore.Role.FARMER], counts["corvee"]]
		_wall_labels[city.id].text = "%d%% · %d%% (%d%%)" % [int(city.wall_condition), int(city.gate_condition),
			int(float(city.daily.get("upkeep", 1.0)) * 100)]
		_wall_checks[city.id].set_pressed_no_signal(city.wall_upkeep_food)
		_pay_labels[city.id].text = "%.1f배" % city.soldier_pay
		_policy_checks[city.id]["relief"].set_pressed_no_signal(PopulationPolicy.is_on(city, "relief"))
		_policy_checks[city.id]["accept_refugees"].set_pressed_no_signal(PopulationPolicy.accepts_refugees(city))
		_policy_checks[city.id]["tax"].text = "세율 %d%% (먹고살 %d%%) · 백성 곡식 %d일" % [roundi(city.tax_rate * 100),
				roundi(city.subsistence_tax * 100), int(CivilGranary.days(city))]


func _on_change(city_id: int, key: String, step: float) -> void:
	var current: float = game.world.cities[city_id].role_targets[key]
	RoleAllocator.set_target(game.world, city_id, key, current + step)
	refresh()


## 인구 정책 칸: 세율 [−] 값 [+] 과 [유민 받기] 체크. 누르면 그 성의 값만 바꿈 (PopulationPolicy)
func _policy_cell(city_id: int) -> VBoxContainer:
	var box := VBoxContainer.new()  # 한 줄에 다 넣으면 창이 화면보다 넓어져 두 줄로 (윗줄 세율, 아랫줄 징발·풀기·정책)
	var cell := HBoxContainer.new()
	box.add_child(cell)
	var parts := {}
	cell.add_child(_small_button("−", _on_tax.bind(city_id, -GameConfig.TAX_STEP)))
	var tax := Label.new()
	tax.custom_minimum_size.x = 290
	tax.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tax.tooltip_text = "세율: 거둔 식량 중 성 비축으로 걷는 몫. 괄호 = 백성이 딱 먹고살 세율.\n낮추면 출산·유민 유입·백성 곡식(학당), 높이면 비축이 늘지만 백성이 굶고 떠남"
	tax.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_child(tax)
	parts["tax"] = tax
	cell.add_child(_small_button("+", _on_tax.bind(city_id, GameConfig.TAX_STEP)))
	cell = HBoxContainer.new()
	box.add_child(cell)
	# 백성 곡식 징발·풀기 (2026-12-22): 백성이 CIVIL_TRANSFER_DAYS 일 먹을 만큼씩
	var levy := _small_button("징발", _on_civil.bind(city_id, true))
	levy.tooltip_text = "백성 곡식을 거둬 성 비축으로 옮김 (백성 %d일분). 백성 곡식이 줄면 치안이 떨어짐" % int(GameConfig.CIVIL_TRANSFER_DAYS)
	cell.add_child(levy)
	var give := _small_button("풀기", _on_civil.bind(city_id, false))
	give.tooltip_text = "성 비축을 백성에게 풂 (백성 %d일분). 백성 곡식이 늘면 치안이 오름" % int(GameConfig.CIVIL_TRANSFER_DAYS)
	cell.add_child(give)
	for key in PopulationPolicy.KEYS:
		var check := CheckBox.new()
		check.text = PopulationPolicy.NAMES[key]
		check.tooltip_text = PopulationPolicy.TIPS[key]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void:
			for c in _group(city_id):
				c.policy[key] = on)
		cell.add_child(check)
		parts[key] = check
	_policy_checks[city_id] = parts
	return box


## 녹봉 칸: [−] 배수 [+] (Recruitment, 2026-12-24)
func _pay_cell(city_id: int) -> HBoxContainer:
	var cell := HBoxContainer.new()
	cell.add_child(_small_button("−", _on_pay.bind(city_id, -GameConfig.SOLDIER_PAY_STEP)))
	var label := Label.new()
	label.custom_minimum_size.x = 60
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.tooltip_text = "후하게 주면 유민과 장부에 없는 백성도 병사로 지원하고, 떨어진 사기가 빨리 돌아오고 덜 도망갑니다.\n대신 날마다 그만큼 군주 식량이 더 나갑니다"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_child(label)
	_pay_labels[city_id] = label
	cell.add_child(_small_button("+", _on_pay.bind(city_id, GameConfig.SOLDIER_PAY_STEP)))
	return cell


func _on_pay(city_id: int, step: float) -> void:
	Recruitment.set_pay(game.world, city_id, game.world.cities[city_id].soldier_pay + step)
	refresh()


## 백성 곡식 징발(levy = true) 또는 비축 풀기
func _on_civil(city_id: int, levy: bool) -> void:
	for city in _group(city_id):
		var amount := CivilGranary.step_amount(city)
		if levy:
			CivilGranary.levy(city, amount)
		else:
			CivilGranary.release(city, amount)
		CivilGranary.update_security(city)
	refresh()


## 이 줄이 맡는 성들 (함께 병사를 모으는 현들, 나누지 않은 성은 그 성 하나)
func _group(city_id: int) -> Array[CityData]:
	return game.world.pick_cities(Commandery.group(game.world, city_id))


func _on_tax(city_id: int, step: float) -> void:
	for city in _group(city_id):
		PopulationPolicy.set_tax(city, city.tax_rate + step)
	refresh()


func _header(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	return label


func _small_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.x = 32
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b
