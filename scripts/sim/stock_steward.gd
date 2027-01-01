class_name StockSteward
extends RefCounted
## 이 파일이 하는 일: 나라 곡식을 맡은 관리 대사농(大司農)과 비축 알림 (사용자 결정 2027-01-01)
##
## "나라 식량 사정이 안 좋아져서 유지 못하는 상황이 오면 관련 관직(농림부장관 같은?)에 있는 자가 알려주는걸로"
## 대사농은 후한에서 나라의 곡식과 재정을 맡던 벼슬입니다 (구경의 하나).
##   - 플레이어 세력에만 둠 (AI 는 알림이 필요 없음). 태수처럼 군주의 용인술대로 행정을 보아 저절로 뽑음 (Patronage). 태수·군주는 뺌
##   - 죽거나 떠나거나 충성이 낮아지면 매달 1일 다시 뽑음
##   - 비축 목표를 채우던 나라가 못 채우게 된 달, 또는 STOCK_WARN_MONTHS 달 안에 그리될 것 같은 달에 알림.
##     못 채우는 채로 몫이 STOCK_WARN_DROP 넘게 더 떨어지면 다시 알림. 같은 형편이 이어질 때는 되풀이하지 않음

const NO_ID := PopulationStore.NO_ID


static func monthly(world: World) -> void:
	var me := world.player_realm
	if me < 0 or me >= world.realms.size():
		return
	var realm := world.realms[me]
	if not _fit(world, me, realm.steward):
		realm.steward = pick(world, me)
	var o := StockPolicy.outlook(world, me)
	var left := StockPolicy.months_left(o)
	if left <= 0.0:
		if realm.stock_warned < 0.0 or o.fill < realm.stock_warned - GameConfig.STOCK_WARN_DROP:
			realm.stock_warned = o.fill
			_tell(world, realm, "나라 식량 %s으로는 정하신 비축(%s)을 지킬 수 없습니다. 모든 성을 목표의 %d%%까지만 채웁니다%s" % [
					FoodRelief._num(o.have), FoodRelief._num(o.need), int(o.fill * 100.0), _month_text(o)])
	elif left <= GameConfig.STOCK_WARN_MONTHS:
		if not realm.stock_soon:
			realm.stock_soon = true
			_tell(world, realm, "이대로면 %d달 안에 정하신 비축을 지킬 수 없게 됩니다%s" % [maxi(ceili(left), 1), _month_text(o)])
	elif o.have >= o.need * GameConfig.STOCK_KEEP:  # 넉넉히 되찾은 뒤에야 다음 알림을 준비
		realm.stock_warned = -1.0
		realm.stock_soon = false


## 정책을 바꾸면: 창에서 이미 모자란 것을 보고 정했으므로 그 형편은 다시 알리지 않음
static func reset(world: World, realm_id: int) -> void:
	var realm := world.realms[realm_id]
	var o := StockPolicy.outlook(world, realm_id)
	realm.stock_warned = o.fill if o.have < o.need else -1.0
	realm.stock_soon = StockPolicy.months_left(o) <= GameConfig.STOCK_WARN_MONTHS


static func _month_text(o: Dictionary) -> String:
	return " (지난 한 달 %s%s)" % ["+" if o.month >= 0.0 else "−", FoodRelief._num(absf(o.month))] if o.known else ""


static func _tell(world: World, realm: RealmData, text: String) -> void:
	var cities := Realms.cities_of(world, realm.id)
	if cities.is_empty():
		return
	var at := world.store.city_id[realm.steward] if realm.steward != NO_ID else cities[0]
	FoodRelief.alert(world, world.cities[at], "stock", "%s: %s" % [title(world, realm), text], 0)


## "대사농 만총" (맡은 사람이 없으면 "창고지기")
static func title(world: World, realm: RealmData) -> String:
	return "대사농 %s" % world.store.names[realm.steward] if _fit(world, realm.id, realm.steward) else "창고지기"


static func _fit(world: World, realm_id: int, id: int) -> bool:
	if id == NO_ID:
		return false
	var s := world.store
	return s.alive[id] == 1 and s.role[id] == PopulationStore.Role.OFFICIAL and s.army_id[id] < 0 and id != world.realms[realm_id].ruler_id \
			and world.cities[s.city_id[id]].realm == realm_id and s.loyalty[id] >= GameConfig.LOYALTY_COUNCIL_MIN


## 군주 눈에 가장 좋아 보이는 문관 (용인술이 높으면 행정이 뛰어난 사람, 낮으면 아첨꾼)
static func pick(world: World, realm_id: int) -> int:
	var governors := Governors.all_ids(world)
	var j := Patronage.judgment(world, realm_id)
	var best := NO_ID
	var top := -INF
	for c in Realms.cities_of(world, realm_id):
		for id in world.cities[c].census.get("official_ids", PackedInt32Array()):
			if governors.has(id) or not _fit(world, realm_id, id):
				continue
			var score := Patronage.blend(j, world.store.admin[id], Patronage.steady_favor(world.store, id))
			if score > top:
				top = score
				best = id
	return best
