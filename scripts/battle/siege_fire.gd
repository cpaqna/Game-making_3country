class_name SiegeFire
extends RefCounted
## 공성전의 성 밖 방화(청야) 규칙. (설계서 4-C, 전령 명령 "방화")
## 수비측이 성 밖 건물을 스스로 태워 공격측이 쓰지 못하게 하고, 불길이 한동안 근처 공격측을 태웁니다.
## 불탄 건물은 도시 지도에서 영구히 사라집니다. 상태(burned, fire_left 등)는 SiegeBattle 에 있습니다.


const BURNABLE := [CityMap.Structure.MARKET, CityMap.Structure.FARMLAND, CityMap.Structure.DOCK,
		CityMap.Structure.MANOR, CityMap.Structure.HOUSING, CityMap.Structure.PASTURE,
		CityMap.Structure.BARRACKS, CityMap.Structure.GRANARY, CityMap.Structure.SCHOOL]


## 성 밖 건물을 불태움. 건물은 도시 지도에서 영구히 사라지고, 불길이 FIRE_TICKS 동안 근처 적을 태움
static func burn_outside(b: SiegeBattle) -> void:
	if b.burned or not Weather.fire_ok(b.weather):
		return  # 비가 오면 불이 붙지 않음 (전령 명령은 날이 갠 뒤 다시 내려야 함)
	b.burned = true
	var m := b.siege.map
	var r := m.wall_radius + GameConfig.MOAT_GAP + 1 + GameConfig.BURN_RADIUS_EXTRA
	for y in m.height:
		for x in m.width:
			if maxi(absi(x - m.center.x), absi(y - m.center.y)) > r or m.is_inside_wall(x, y):
				continue
			var i := m.index(x, y)
			if m.structure[i] in BURNABLE:
				m.structure[i] = CityMap.Structure.NONE
				b.fire_tiles[i] = true
				b.burned_tiles += 1
	b.fire_left = GameConfig.FIRE_TICKS
	Facilities.refresh(b.world.cities[b.side_city[1]])


## 불 난 칸이나 그 옆에 있는 공격측 부대는 불길에 휩싸임
static func burn_damage(b: SiegeBattle) -> void:
	if b.fire_left <= 0:
		return
	b.fire_left -= 1
	var m := b.siege.map
	for u in b.units:
		if u.side != 0 or not u.is_on_field():
			continue
		var t := SiegeBattle.tile_of(u.pos)
		var hot := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q := t + Vector2i(dx, dy)
				if m.in_bounds(q.x, q.y) and b.fire_tiles.has(m.index(q.x, q.y)):
					hot = true
		if not hot:
			continue
		u.morale = maxf(u.morale - GameConfig.FIRE_MORALE_LOSS, 0.0)
		for i in u.alive_indices():
			u.hp[i] -= GameConfig.FIRE_DAMAGE * b.world.rng.randf_range(0.5, 1.5)
			if u.hp[i] <= 0.0:
				b.kill_member(u, i)
