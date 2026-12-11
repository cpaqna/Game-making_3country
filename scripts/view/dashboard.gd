extends Control
## 인구 대시보드 화면 (View). 설계서 Phase 1 의 "대시보드 UI" 첫 버전입니다.
##
## 이 파일은 화면 그리기만 담당합니다. 계산은 모두 sim 폴더 코드가 하고,
## 여기서는 World 와 PopulationStats 의 결과를 "읽어서 글자로 보여주기"만 합니다.
## 지금은 도형·글자만 쓰는 임시 화면이며, 나중에 그림 리소스로 바꾸기 쉽도록
## 화면 요소를 코드 한곳(_build_ui)에서 만듭니다.
##
## 이번 단계에서는 시간이 흐르지 않습니다. (시간 흐름·일시정지는 다음 단계에서 추가)

## 같은 숫자면 언제나 같은 9만 명이 만들어집니다. [다시 생성] 버튼은 숫자를 하나씩 올립니다.
var world_seed := 190
## 인재 명단에 보여줄 최대 인원
const TALENT_SHOW_COUNT := 40

var world: World
var header_label: Label
var city_labels: Array[RichTextLabel] = []
var talent_label: RichTextLabel


func _ready() -> void:
	_build_ui()
	_generate_world()


## 화면 뼈대: 위쪽 제목줄 + 가운데 도시 3칸 + 아래 인재 명단
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	header_label = Label.new()
	header_label.add_theme_font_size_override("font_size", 22)
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(header_label)
	var regen := Button.new()
	regen.text = "다시 생성"
	regen.pressed.connect(_on_regenerate_pressed)
	top.add_child(regen)

	var cities_row := HBoxContainer.new()
	cities_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cities_row.size_flags_stretch_ratio = 2.0
	root.add_child(cities_row)
	for i in 3:
		var label := _make_text_panel()
		cities_row.add_child(label)
		city_labels.append(label)

	talent_label = _make_text_panel()
	root.add_child(talent_label)


func _make_text_panel() -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return label


func _generate_world() -> void:
	var started := Time.get_ticks_msec()
	world = World.create_new(world_seed)
	var elapsed := Time.get_ticks_msec() - started
	header_label.text = "%s   |   총 인구 %s명   |   생성 시간 %.1f초   |   seed %d" % [
		world.date_text(), _comma(world.store.alive_count), elapsed / 1000.0, world_seed]
	_refresh()


func _on_regenerate_pressed() -> void:
	world_seed += 1
	_generate_world()


## 화면의 모든 글자를 최신 데이터로 다시 씁니다.
func _refresh() -> void:
	var summaries := PopulationStats.summarize(world)
	for i in mini(world.cities.size(), city_labels.size()):
		city_labels[i].text = _city_text(world.cities[i], summaries[i])
	talent_label.text = _talent_text()


func _city_text(city: CityData, s: Dictionary) -> String:
	var t := "[font_size=20][b]%s[/b][/font_size]  (%s)\n" % [city.name, city.description]
	t += "인구 %s명  (남 %s / 여 %s)\n" % [_comma(s.total), _comma(s.male), _comma(s.female)]
	t += "기혼 %s명 (%s쌍)\n\n" % [_comma(s.married), _comma(s.married / 2)]

	t += "[b]연령 구간[/b]\n"
	for i in PopulationStats.AGE_BAND_NAMES.size():
		t += "  %s: %s명 (%d%%)\n" % [PopulationStats.AGE_BAND_NAMES[i], _comma(s.age_bands[i]), _pct(s.age_bands[i], s.total)]

	t += "\n[b]직업[/b]\n"
	for i in PopulationStore.ROLE_NAMES.size():
		t += "  %s: %s명\n" % [PopulationStore.ROLE_NAMES[i], _comma(s.roles[i])]

	t += "\n[b]지휘관[/b]  십인장 %d / 백부장 %d / 천인장 %d / 문관 %d\n" % [
		s.ranks[PopulationStore.Rank.SQUAD_LEADER], s.ranks[PopulationStore.Rank.CENTURION],
		s.ranks[PopulationStore.Rank.CHILIARCH], s.ranks[PopulationStore.Rank.OFFICIAL]]

	t += "\n[b]성인 평균 능력치[/b]\n  "
	for i in PopulationStore.STAT_NAMES.size():
		t += "%s %.1f  " % [PopulationStore.STAT_NAMES[i], s.avg_stats[i]]

	t += "\n\n[b]물자[/b]  식량 %s / 군수 %s / 금 %s\n" % [_comma(int(city.food)), _comma(int(city.goods)), _comma(int(city.gold))]
	t += "치안 %d / 교화도 %d" % [int(city.security), int(city.education)]
	return t


## 잠재력 85 이상 인재 명단 (역사 인물 + 무명 인재)
func _talent_text() -> String:
	var store := world.store
	var ids := FamousPeopleLoader.find_talents(world, 85)
	# 잠재력 높은 순으로 정렬해서 상위 TALENT_SHOW_COUNT 명만 보여줍니다.
	var sorted: Array[Vector2i] = []
	for id in ids:
		sorted.append(Vector2i(store.potential[id], id))
	sorted.sort()
	sorted.reverse()
	var t := "[b]인재 명단 (잠재력 85 이상 %d명 중 상위 %d명)[/b]   이름(도시, 나이, 직업/계급) 잠재력 · 통솔/무력/모사/행정\n" % [
		ids.size(), mini(ids.size(), TALENT_SHOW_COUNT)]
	var parts := PackedStringArray()
	for entry in sorted.slice(0, TALENT_SHOW_COUNT):
		var id: int = entry.y
		parts.append("%s(%s,%d세,%s/%s) 잠%d · %d/%d/%d/%d" % [
			store.names[id], world.cities[store.city_id[id]].name, store.get_age(id, world.today),
			PopulationStore.ROLE_NAMES[store.role[id]], PopulationStore.RANK_NAMES[store.rank[id]],
			store.potential[id], store.leadership[id], store.might[id], store.politics[id], store.admin[id]])
	t += "   ".join(parts)
	return t


func _pct(part: int, whole: int) -> int:
	return 0 if whole == 0 else part * 100 / whole


## 12345 → "12,345"
func _comma(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
