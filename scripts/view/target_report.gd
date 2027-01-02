class_name TargetReport
extends RefCounted
## 이 파일이 하는 일: 출정할 대상 성의 사정(병사·군량·훈련도·성벽 등)을 출정 창과 지도 안내에 보여 줄 조각으로 만듭니다.
## (사용자 요청 2027-01-02: "출정란에 대상 성의 병사, 군량, 훈련도 등 출정에 필요한 정보도 표시되게 하자")
##
## 정보망(Intel.knows_city) 안이면 실제 값, 밖이면 병사만 어림값으로 보이고 나머지는 "모름"입니다 (척후를 보내면 보임).
## 성의 크기와 민병은 누구나 아는 것(인구·성)이라 언제나 보입니다. 읽기만 하고 아무것도 바꾸지 않습니다.

const S := preload("res://scripts/view/report_style.gd")


## 이 성의 민병 수. 정보망 밖이면 병사를 어림한 값으로 셈 (도시 정보와 같이 씀)
static func militia(world: World, t: int) -> int:
	var city := world.cities[t]
	if Intel.knows_city(world, world.player_realm, t):
		return Militia.count(city)
	return roundi(Militia.believed_extra(city, Intel.believed_soldiers(world, world.player_realm, t)) / GameConfig.MILITIA_STRENGTH)


## 출정 창: 대상 성 묶음. members = 병사를 내는 우리 성들 (훈련도를 견주어 보임)
static func blocks(world: World, t: int, members: PackedInt32Array) -> Array:
	var city := world.cities[t]
	var mine := city.realm == world.player_realm
	var known := Intel.knows_city(world, world.player_realm, t)
	var soldiers := Intel.believed_soldiers(world, world.player_realm, t)
	var helpers := 0 if mine else militia(world, t)
	var out := [S.section("%s %s" % ["옮겨 갈 성" if mine else "대상", TargetPick.title(world, t)])]
	var men := S.stat("병사", S.comma(roundi(soldiers)) if known else "약 %s" % S.comma(roundi(soldiers)),
		"민병 %s" % S.comma(helpers) if helpers > 0 else ("" if known else "어림"),
		{"tip": "민병은 병사가 모자랄 때 성을 지키러 나서는 백성입니다. 민병만 있는 성은 우리가 압도적이면 항복합니다"})
	if not known:
		out.append(S.stats([men, S.stat("군량", "모름"), S.stat("훈련도", "모름"), S.stat("성벽", "모름")]))
		out.append(S.note("정보망 밖이라 병사는 어림입니다. 척후를 보내면 모두 볼 수 있습니다."))
		out.append(_castle(city))
		return out
	var has_men: bool = city.census.soldiers > 0
	out.append(S.stats([men,
		S.stat("군량", "%s일분" % S.comma(int(city.food_reserve_days())), "식량 %s" % S.short(city.food),
			{"tip": "군주 비축으로 지금처럼 먹고 버틸 수 있는 날. 둘러싸면 수확이 거의 끊겨 더 빨리 줄어듭니다"}),
		S.stat("훈련도", str(int(city.census.get("soldier_xp", 0.0))) if has_men else "없음", "우리 %d" % roundi(xp_of(world, members)),
			{"tip": "훈련과 실전으로 쌓은 병사들의 평균 전투 경험(0~100). 낮으면 무력이 다 나오지 않습니다"}),
		S.stat("성벽", "%d%%" % int(city.wall_condition), "성문 %d%%" % int(city.gate_condition),
			{"tip": "성문이 낡으면 빨리 뚫리고, 성벽이 낡으면 성벽 위에서 쏘는 힘이 약해집니다"}),
	]))
	if has_men:
		out.append(S.row("병사 무력 · 사기", "%d · %d" % [int(city.census.get("soldier_might", 0.0)), int(city.census.get("soldier_morale", 100.0))]))
	if city.civil_hunger > 0.0 and not mine:
		out.append(S.row("백성", "굶주리는 중", "", {"tone": "good", "tip": "굶주린 성은 둘러싸면 빨리 떨어지고, 민병만 있으면 항복합니다"}))
	out.append(_castle(city))
	return out


## 지도 안내 띠: "병사 120명 · 군량 45일분 · 훈련도 18" / 모르면 "병사 약 120명 (어림)"
static func line(world: World, t: int) -> String:
	var city := world.cities[t]
	var soldiers := S.comma(roundi(Intel.believed_soldiers(world, world.player_realm, t)))
	if not Intel.knows_city(world, world.player_realm, t):
		return "병사 약 %s명 (어림)" % soldiers
	var text := "병사 %s명 · 군량 %s일분" % [soldiers, S.comma(int(city.food_reserve_days()))]
	return text + (" · 훈련도 %d" % int(city.census.get("soldier_xp", 0.0)) if city.census.soldiers > 0 else "")


static func _castle(city: CityData) -> Dictionary:
	return S.row("성", "%s성" % CastleClass.NAMES[city.map.castle],
		"한 변 약 %.1fkm" % ((city.map.wall_radius * 2 + 1) * GameConfig.CITY_TILE_METERS / 1000.0))


## 이 성들 병사의 평균 훈련도 (병사 수로 가중)
static func xp_of(world: World, members: PackedInt32Array) -> float:
	var sum := 0.0
	var n := 0
	for c in members:
		var k := int(world.cities[c].census.soldiers)
		sum += float(world.cities[c].census.get("soldier_xp", 0.0)) * k
		n += k
	return sum / maxi(n, 1)
