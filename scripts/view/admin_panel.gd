class_name AdminPanel
extends GridContainer
## 내정 창의 내용: 도시별 직업 비율을 조정하는 표입니다. (설계서 3-A 인구 배분)
##
## 줄 = 내 세력(플레이어) 도시, 칸 = 병사 / 문관 목표 비율과 [−] [+] 버튼, 나머지 백성(이번 달 노역 인원).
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


func setup(p_game: GameLoop) -> void:
	game = p_game
	columns = 1 + KEYS.size() + 1
	add_theme_constant_override("h_separation", 18)
	add_theme_constant_override("v_separation", 10)


## 세계가 새로 만들어질 때마다 표를 다시 만듭니다.
func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_value_labels.clear()
	_farmer_labels.clear()

	add_child(_header("도시"))
	for key in KEYS:
		add_child(_header("%s (성인 중 비율)" % KEY_NAMES[key]))
	add_child(_header("백성 (이번 달 노역)"))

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


func _on_change(city_id: int, key: String, step: float) -> void:
	var current: float = game.world.cities[city_id].role_targets[key]
	RoleAllocator.set_target(game.world, city_id, key, current + step)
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
