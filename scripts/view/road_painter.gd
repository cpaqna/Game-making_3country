class_name RoadPainter
extends RefCounted
## 이 파일이 하는 일: 전국 지도(WorldView)에 성과 성을 잇는 길을 그립니다. 화면 전용: World 를 읽기만 합니다.

const ROAD_COLOR := Color(0.80, 0.75, 0.62, 0.7)
## 벌판의 들길: 가는 점선 (2027-01-02)
const TRACK_COLOR := Color(0.88, 0.82, 0.66, 0.8)
const TRACK_WIDTH := 2.0
const TRACK_DASH := 7.0
const LABEL_COLOR := Color(0.95, 0.92, 0.8, 0.85)


## 길: 선 + 가운데 행군 일수 (도시 안이 보일 만큼 확대하면 숫자는 숨김)
static func draw(v: WorldView, world: World) -> void:
	var font := v.get_theme_default_font()
	var show_days := not v.is_detailed()
	var show_county := v.zoom >= WorldView.COUNTY_LABEL_ZOOM
	var width := clampf(v.zoom * 0.05, 2.0, 12.0)
	for road in world.roads:
		var a := v.to_screen(world.cities[road.x].world_pos)
		var b := v.to_screen(world.cities[road.y].world_pos)
		var small := world.cities[road.x].seat >= 0 and world.cities[road.y].seat >= 0  # 현과 현을 잇는 길
		if world.tracks.has(road):
			if not show_county:
				continue  # 멀리서는 도로만
			v.draw_dashed_line(a, b, TRACK_COLOR, TRACK_WIDTH, TRACK_DASH)
		else:
			v.draw_line(a, b, ROAD_COLOR, width * (1.0 if show_county or not small else 0.5), true)
		if show_days and (show_county or not small):
			v.draw_string(font, (a + b) / 2.0 + Vector2(-8, 4), "%s일" % ReportStyle.days(Realms.travel_days(world, road.x, road.y)),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 11, LABEL_COLOR)
