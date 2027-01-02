class_name ProvisionBox
extends HBoxContainer
## 이 파일이 하는 일: 출정 창의 "군량" 칸. 며칠분을 가져갈지 정합니다. (사용자 결정 2027-01-02)
## [알맞게]가 켜져 있으면 목적지에 닿아 얼마간 버틸 만큼을 저절로 따라가고, 숫자를 고치면 꺼집니다. 셈은 Provisions 가 합니다.

signal changed

var _days: SpinBox
var _auto: Button


func _init() -> void:
	add_theme_constant_override("separation", 8)
	_days = SpinBox.new()
	_days.min_value = 1
	_days.max_value = GameConfig.PROVISION_MAX_DAYS
	_days.value = GameConfig.TRAIN_DAYS
	_days.suffix = "일분"
	_days.custom_minimum_size.x = 160
	_days.tooltip_text = "떠나는 날부터 먹을 수 있는 날입니다. 병사가 지고 갈 수 있는 만큼이면 수레 없이 빠르게 가고,\n더 많으면 수레에 실어 수레 속도로 갑니다"
	_days.value_changed.connect(func(_v: float) -> void:
		_auto.set_pressed_no_signal(false)
		changed.emit())
	add_child(_days)
	_auto = Button.new()
	_auto.text = "알맞게"
	_auto.toggle_mode = true
	_auto.button_pressed = true
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.tooltip_text = "목적지에 닿은 뒤 %d일을 더 버틸 만큼 (적어도 %d일분)" % [GameConfig.SUPPLY_ARRIVE_SPARE_DAYS, GameConfig.TRAIN_DAYS]
	_auto.toggled.connect(func(_on: bool) -> void: changed.emit())
	add_child(_auto)


func is_auto() -> bool:
	return _auto.button_pressed


func days() -> int:
	return int(_days.value)


## 길과 병력이 정해진 뒤: 한도를 맞추고, [알맞게]면 알맞은 일수로 바꿈. 정해진 일수를 돌려줌
func fit(most: int, suggested: int) -> int:
	var d := mini(suggested if is_auto() else days(), most)
	_days.set_block_signals(true)
	_days.max_value = most
	_days.value = d
	_days.set_block_signals(false)
	return d


## 병사가 지고 가는 것만으로 모자라 수레가 필요한지 ([알맞게]는 늘 넉넉히 실음)
func with_train(count: int, cavalry: int) -> bool:
	return is_auto() or Provisions.needs_train(count, cavalry, days())
