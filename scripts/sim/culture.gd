class_name Culture
extends RefCounted
## 문화(교화) 발달 (사용자 결정 2026-12-12: 문화는 인구·상업으로 오르고, 문화 건물은 저절로 생김)
##
## 교화도(CityData.education)는 학당 칸 수가 정하는 목표(학당 1칸 = EDUCATION_PER_SCHOOL_TILE)를 향해 매달 조금씩 움직임
## (Facilities.drift_education). 이 파일은 학당이 언제 생기고 없어지는지를 정함:
##   - 생김: 매달 성마다 확률. 상업이 넉넉할수록(세금을 낮춰 상업이 발달할수록), 인구가 많을수록 잘 생김.
##           학당 한계 = 인구 PEOPLE_PER_SCHOOL_LIMIT 명마다 1칸 (최대 SCHOOL_LIMIT_MAX). 백성이 굶으면 안 생김.
##   - 없어짐: 백성이 많이 굶거나 치안이 무너지면 드물게 문을 닫음.
## 교화도가 오르면: 14세 성인 능력치·인재 출현(FamilySystem), 천거 확률·과거 급제자 능력치(Talent),
##   유민 매력도·정착(MigrationSystem), 정보망 거리(Intel)가 좋아짐.

const S := CityMap.Structure


## 매달 결산일 (NaturalGrowthSystem 이 자연 발생 뒤에 부름. city_ids 를 비우면 모든 성)
static func monthly(world: World, city_ids: PackedInt32Array = PackedInt32Array()) -> void:
	for city in world.pick_cities(city_ids):
		if city.map == null:
			continue
		var schools: int = city.facilities.get("school_tiles", 0)
		if (city.civil_hunger >= GameConfig.CULTURE_CLOSE_HUNGER or city.security < GameConfig.CULTURE_CLOSE_SECURITY) \
				and schools > 0:
			if world.rng.randf() < GameConfig.CULTURE_SCHOOL_CLOSE_CHANCE:
				_close_school(world, city)
			continue
		if schools < school_limit(city) and world.rng.randf() < school_chance(city):
			_open_school(world, city)


## 학당 한계 칸 수
static func school_limit(city: CityData) -> int:
	return clampi(int(city.census.get("population", 0)) / GameConfig.PEOPLE_PER_SCHOOL_LIMIT, 1, GameConfig.SCHOOL_LIMIT_MAX)


## 새 학당이 생길 한 달 확률 (한계에 닿았거나 백성이 굶으면 0)
static func school_chance(city: CityData) -> float:
	if city.civil_hunger > 0.0 or int(city.facilities.get("school_tiles", 0)) >= school_limit(city):
		return 0.0
	var pop_factor := clampf(float(city.census.get("population", 0)) / GameConfig.CULTURE_POP_REF, 0.5, 2.0)
	# 2026-12-22: 상업 대신 백성 곡식(= 치안)이 넉넉할수록 (상업을 없앰)
	return GameConfig.CULTURE_SCHOOL_CHANCE * city.security / GameConfig.CULTURE_SECURITY_REF * pop_factor


## 한 해 동안 새 학당이 하나라도 생길 확률 (화면용)
static func yearly_chance(city: CityData) -> float:
	return 1.0 - pow(1.0 - school_chance(city), 12.0)


static func _open_school(world: World, city: CityData) -> void:
	var tile := NaturalGrowth.find_tile(city.map, "inside")
	if tile.x < 0:
		tile = NaturalGrowth.find_tile(city.map, "outside")
	if tile.x < 0:
		return
	city.map.set_structure(tile.x, tile.y, S.SCHOOL)
	Facilities.refresh(city)
	if city.realm == world.player_realm and not Governors.is_county(city):
		FoodRelief.alert(world, city, "culture", "%s에 선비들이 새 학당을 열었습니다 (학당 %d칸, 교화도가 %d까지 오릅니다)" % [
			city.name, city.facilities.school_tiles, int(city.facilities.education_target)], 0)


static func _close_school(world: World, city: CityData) -> void:
	var m := city.map
	for i in m.structure.size():
		if m.structure[i] == S.SCHOOL:
			m.set_structure(i % m.width, i / m.width, S.NONE)
			break
	Facilities.refresh(city)
	if city.realm == world.player_realm and not Governors.is_county(city):
		FoodRelief.alert(world, city, "culture", "%s의 학당 하나가 문을 닫았습니다 (백성이 굶거나 치안이 무너짐). 교화도가 %d까지 내려갑니다" % [
			city.name, int(city.facilities.education_target)], 0)
