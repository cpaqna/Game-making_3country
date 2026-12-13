class_name AdminPanel
extends GridContainer
## 내정 창의 내용: 도시별 직업 비율을 조정하는 표입니다. (설계서 3-A 인구 배분)
##
## 줄 = 내 세력(플레이어) 도시, 칸 = 병사 / 문관 목표 비율과 [−] [+] 버튼, 나머지 백성(이번 달 노역 인원),
## 성벽 관리, 인구 정책(유민 받기·출산 장려·세금 경감 체크).
## (사용자 결정 2026-12-12: 직업은 백성·병사·장교(문관·무관)뿐. 무관 = 백부장 이상 병사)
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
## 성벽 칸: 내구도 글자와 "금으로 관리" 체크 (Walls)
var _wall_labels: Dictionary = {}
var _wall_checks: Dictionary = {}
## 인구 정책 칸: _policy_checks[도시ID][정책 키] = CheckBox (PopulationPolicy)
var _policy_checks: Dictionary = {}


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 1 + KEYS.size() + 3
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

	add_child(_header("도시"))
	for key in KEYS:
		add_child(_header("%s (성인 중 비율)" % KEY_NAMES[key]))
	add_child(_header("백성 (이번 달 노역)"))
	add_child(_header("성벽·성문 (관리)"))
	add_child(_header("인구 정책"))

	for city_id in Realms.cities_of(game.world, game.world.player_realm):
		var city := game.world.cities[city_id]
		add_child(_header(city.name))
		var labels := {}
		for key in KEYS:
			var cell := HBoxContainer.new()
			cell.add_child(_small_button("−", _on_change.bind(city.id, key, -float(KEY_STEPS[key]))))
			var value := Label.new()
			value.custom_minimum_size.x = 130
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(value)
			cell.add_child(_small_button("+", _on_change.bind(city.id, key, float(KEY_STEPS[key]))))
			add_child(cell)
			labels[key] = value
		_value_labels[city.id] = labels
		var farmer := Label.new()
		add_child(farmer)
		_farmer_labels[city.id] = farmer
		var wall_cell := HBoxContainer.new()
		var wall_label := Label.new()
		wall_label.custom_minimum_size.x = 150
		wall_cell.add_child(wall_label)
		var check := CheckBox.new()
		check.text = "금으로 관리"
		check.tooltip_text = "노역이 모자라거나 방어건물을 짓는 동안, 모자란 관리를 금으로 메웁니다"
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void: game.world.cities[city.id].wall_upkeep_gold = on)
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
		var s: Dictionary = summaries[city.id]
		for key in KEYS:
			var role: int = RoleAllocator.RULES[key].role
			_value_labels[city.id][key].text = "%.1f%%  (%d명)" % [city.role_targets[key] * 100.0, s.roles[role]]
		_farmer_labels[city.id].text = "%d명 (%d명)" % [s.roles[PopulationStore.Role.FARMER], int(city.census.get("corvee", 0))]
		_wall_labels[city.id].text = "%d%% · %d%% (%d%%)" % [int(city.wall_condition), int(city.gate_condition),
			int(float(city.daily.get("upkeep", 1.0)) * 100)]
		_wall_checks[city.id].set_pressed_no_signal(city.wall_upkeep_gold)
		for key in PopulationPolicy.KEYS:
			_policy_checks[city.id][key].set_pressed_no_signal(PopulationPolicy.is_on(city, key))


func _on_change(city_id: int, key: String, step: float) -> void:
	var current: float = game.world.cities[city_id].role_targets[key]
	RoleAllocator.set_target(game.world, city_id, key, current + step)
	refresh()


## 인구 정책 세 가지 체크 (유민 받기·출산 장려·세금 경감). 누르면 그 성의 정책 값만 바꿈
const POLICY_TIPS := {
	"accept_refugees": "끄면 유민이 이 성으로 오지도 정착하지도 않습니다 (땅이 빠듯할 때 기근을 막음)",
	"encourage_births": "아이가 더 많이 태어납니다. 아이 하나에 금 %d" % int(GameConfig.POLICY_BIRTH_GOLD),
	"tax_relief": "세금을 덜 걷는 대신 유민이 몰려오고 백성이 덜 떠납니다",
}


func _policy_cell(city_id: int) -> HBoxContainer:
	var cell := HBoxContainer.new()
	var checks := {}
	for key in PopulationPolicy.KEYS:
		var check := CheckBox.new()
		check.text = PopulationPolicy.NAMES[key]
		check.tooltip_text = POLICY_TIPS[key]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void: game.world.cities[city_id].policy[key] = on)
		cell.add_child(check)
		checks[key] = check
	_policy_checks[city_id] = checks
	return cell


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
