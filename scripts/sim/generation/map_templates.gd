class_name MapTemplates
extends RefCounted
## 이 파일이 하는 일: 현(縣)의 도시 지도를 미리 만든 틀에서 베껴 빠르게 만듭니다. (2026-12-23)
##
## 성마다 지형을 새로 그리면 수백 곳을 만드는 데 30초 가까이 걸립니다. 현은 크기가 비슷하므로
## "현성 등급(대·중·소, CastleClass) × 강이 흐르는 쪽 × 모양 번호"마다 지형·성벽·해자·길만 그린 틀을 하나씩 만들어 기억해 두고,
## 현마다 그 틀을 베낀 뒤 건물·농지만 그 현 인구에 맞춰 놓습니다. (치소가 옛 18개 성이면 예전처럼 MapGenerator 가 새로 그림)
## 틀은 정해진 번호(seed)로 그리므로 언제나 같고, 틀 고르기와 건물 자리만 world.rng 를 씁니다.

const S := CityMap.Structure

## 틀 하나: 지도 + 가까운 순으로 정렬해 둔 빈 칸들
class Template:
	var map: CityMap
	var inside: Array[Vector2i] = []   # 성안 빈 칸 (중심에서 가까운 순)
	var outside: Array[Vector2i] = []  # 성 밖 빈 평지 (가까운 순)

## 틀 열쇠 → Template (세계를 만드는 동안만 기억)
var _cache := {}


## 이 성의 지도를 틀에서 만들지 (군에 딸린 현이고, 고증 성벽 크기가 없는 성)
static func fits(city: CityData) -> bool:
	return city.seat >= 0 and city.hanja != ""


func make(rng: RandomNumberGenerator, city: CityData, summary: Dictionary) -> CityMap:
	var r := WallSize.radius(city, int(summary.total))
	var castle := int(city.map_settings.get("castle", CastleClass.LARGE))
	var t := _template(r, castle, str(city.map_settings.get("river", "none")), rng.randi() % GameConfig.COUNTY_MAP_VARIANTS)
	var m := CityMap.new()
	m.width = t.map.width
	m.height = t.map.height
	m.center = t.map.center
	m.wall_radius = r
	m.castle = castle
	# 배열은 반드시 duplicate: 그냥 넘기면 현마다 같은 배열을 함께 고치게 됨
	m.terrain = t.map.terrain.duplicate()
	m.structure = t.map.structure.duplicate()
	m.inside_wall = t.map.inside_wall.duplicate()
	m.site_structure = t.map.site_structure.duplicate()
	m.site_progress = t.map.site_progress.duplicate()
	MapGenerator.place_inner_buildings(rng, m, city, summary, t.inside.duplicate())
	MapGenerator.place_outer_land(rng, m, city, summary, t.outside)
	return m


func _template(r: int, castle: int, river: String, variant: int) -> Template:
	var key := "%d:%d:%s:%d" % [r, castle, river, variant]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var size := 2 * (r + GameConfig.CITY_MAP_MARGIN)
	var t := Template.new()
	t.map = MapGenerator.draw_land(rng, size, r, river, castle)
	t.inside = MapGenerator.near_free_tiles(t.map, true)
	t.outside = MapGenerator.near_free_tiles(t.map, false)
	_cache[key] = t
	return t
