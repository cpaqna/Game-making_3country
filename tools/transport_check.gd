extends SceneTree
## 물자 수송 점검 (사용자 요청 2027-01-02): 내 성끼리 식량·말·배를 골라 보내기, 합계 보존, 닿는 날, 못 보내는 까닭, 포위되면 돌아옴, 말을 빼앗김.
## 전국의 현 지도 사용. 실행: godot --headless --path . --script res://tools/transport_check.gd   (약 20초, 실패 시 종료코드 1)

const G := Transport.Goods

var _failed := 0
var world: World
var me := -1


func _init() -> void:
	world = World.create_new(190)
	EconomySystem.take_census(world)
	me = world.player_realm
	_check_food()
	_check_horses()
	_check_boats()
	_check_rules()
	_check_turned_back()
	_check_seized()
	print("결과: %s" % ("모두 통과" if _failed == 0 else "%d개 실패" % _failed))
	quit(1 if _failed > 0 else 0)


func _expect(title: String, ok: bool, detail: String = "") -> void:
	print("  %s %s  %s" % ["통과" if ok else "실패", title, detail])
	if not ok:
		_failed += 1


## 내 성 가운데 사람이 많고 길로 이어진 두 성 (days 이상 떨어진 곳)
func _pair(days: float) -> Array[int]:
	var src := -1
	for c in Realms.cities_of(world, me):
		if src < 0 or int(world.cities[c].census.farmers) > int(world.cities[src].census.farmers):
			src = c
	for c in Realms.cities_of(world, me):
		var p := Realms.find_path(world, src, c, me)
		if p.size() >= 2 and Realms.path_days(world, p) >= days:
			return [src, c]
	return [src, -1]


## 수송대만 움직임 (먹고 다치는 다른 일 없이 짐만 봄). 모두 끝나거나 limit 일이 지나면 멈춤. 첫 짐이 닿은 날 수를 돌려줌
func _march(to: int, goods: int, limit: int = 120) -> int:
	var before := Transport.stock(world.cities[to], goods)
	var hit := -1
	for d in range(1, limit + 1):
		world.today += 1
		for a in world.war.armies:
			if a.is_convoy() and a.state == Army.State.MARCH:
				Convoys.march(world, a)
		world.war.armies = world.war.armies.filter(func(a: Army) -> bool: return a.state != Army.State.DONE)
		if hit < 0 and Transport.stock(world.cities[to], goods) > before:
			hit = d
		if world.war.armies.is_empty():
			break
	return hit


func _check_food() -> void:
	print("[식량]")
	var p := _pair(1.0)
	var a := world.cities[p[0]]
	var b := world.cities[p[1]]
	a.food = 100000.0
	b.food = 0.0
	var o := Transport.offer(world, G.FOOD, a.id, b.id)
	_expect("보낼 수 있는 양과 닿는 날", o.most > 1000.0 and o.days > 0.0, "%s → %s 최대 %d, %.1f일" % [a.name, b.name, int(o.most), o.days])
	var amount := floorf(o.most * 0.6)
	var plan := Transport.load_out(G.FOOD, o, amount)
	var sent := Transport.send(world, G.FOOD, a.id, b.id, amount)
	var crew := 0
	for c in sent:
		crew += c.crew.size()
	_expect("창에 보인 대로 빠짐", absf(100000.0 - a.food - plan.food) < 1.0 and crew == plan.crew, "식량 %d, 짐꾼 %d명" % [int(plan.food), crew])
	_expect("받을 성으로 오는 중에 보임", Transport.incoming(world, b.id).size() == sent.size() and sent[0].by_hand, "%d대열" % sent.size())
	var day := _march(b.id, G.FOOD)
	_expect("고른 양이 그대로 닿음", absf(b.food - amount) < 1.0, "%d / %d" % [int(b.food), int(amount)])
	_expect("걸린 날이 알려 준 날과 같음", absf(day - o.days) <= 1.5, "%d일 (알려 준 %.1f일)" % [day, o.days])
	_expect("짐꾼이 모두 돌아옴", _free(), "")


func _check_horses() -> void:
	print("[말]")
	var p := _pair(1.0)
	var a := world.cities[p[0]]
	var b := world.cities[p[1]]
	a.food = 100000.0
	a.horses = 90
	b.horses = 5
	var o := Transport.offer(world, G.HORSES, a.id, b.id)
	var plan := Transport.load_out(G.HORSES, o, 70)
	var sent := Transport.send(world, G.HORSES, a.id, b.id, 70)
	_expect("말과 길에서 먹을 식량이 빠짐", a.horses == 20 and absf(100000.0 - a.food - plan.food) < 1.0, "식량 %d · 몰이꾼 %d명" % [int(plan.food), plan.crew])
	_expect("수레 없이 걷는 속도", sent.size() == 1 and sent[0].speed_factor() == 1.0, "")
	var day := _march(b.id, G.HORSES)
	_expect("말이 모두 닿음", b.horses == 75 and a.horses == 20, "%d일 (알려 준 %.1f일)" % [day, o.days])
	_expect("몰이꾼이 모두 돌아옴", _free(), "")


func _check_boats() -> void:
	print("[배]")
	# 내 나루 둘을 뱃길로 이음: 내 세력에 없으면 이웃 나루를 내 것으로 침
	var a: CityData = null
	var b: CityData = null
	for c in world.cities:
		if c.boats >= 2 and int(c.census.farmers) >= 400 and not Waterways.neighbors(world, c.id).is_empty():
			a = c
			b = world.cities[Waterways.neighbors(world, c.id)[0]]
			break
	var was := [a.realm, b.realm]
	a.realm = me
	b.realm = me
	a.food = 50000.0
	a.boats = 8
	b.boats = 1
	var o := Transport.offer(world, G.BOATS, a.id, b.id)
	_expect("나루에서 나루로", o.most >= 1.0 and o.boat, "%s → %s 최대 %d척 %.1f일" % [a.name, b.name, int(o.most), o.days])
	var n := mini(5, int(o.most))
	Transport.send(world, G.BOATS, a.id, b.id, n)
	var day := _march(b.id, G.BOATS)
	_expect("배가 닿아 그 성의 배가 됨", b.boats == 1 + n and a.boats == 8 - n, "%d일" % day)
	_expect("사공이 모두 돌아옴", _free(), "")
	b.realm = was[1]
	_expect("남의 나루로는 못 보냄", Transport.offer(world, G.BOATS, a.id, b.id).most == 0.0 or was[1] == me, "")
	a.realm = was[0]


func _check_rules() -> void:
	print("[못 보내는 까닭]")
	var p := _pair(1.0)
	var foe := -1
	for c in world.cities:
		if c.realm != me and c.realm != RealmData.NONE:
			foe = c.id
	world.cities[p[0]].horses = 0
	for t: Array in [["같은 성", G.FOOD, p[0], p[0]], ["남의 성", G.FOOD, p[0], foe], ["없는 말", G.HORSES, p[0], p[1]]]:
		var o := Transport.offer(world, t[1], t[2], t[3])
		_expect(t[0], o.most == 0.0 and o.why != "" and Transport.send(world, t[1], t[2], t[3], 100.0).is_empty(), o.why)


func _check_turned_back() -> void:
	print("[받을 성이 넘어감]")
	var p := _pair(2.0)
	var a := world.cities[p[0]]
	var b := world.cities[p[1]]
	a.food = 100000.0
	a.horses = 40
	Transport.send(world, G.HORSES, a.id, b.id, 40)
	b.realm = (me + 1) % world.realms.size()
	var b_had := b.horses
	_march(b.id, G.HORSES)
	_expect("말을 몰고 되돌아옴", a.horses == 40 and b.horses == b_had, "%d필" % a.horses)
	b.realm = me


func _check_seized() -> void:
	print("[말을 빼앗김]")
	var p := _pair(1.0)
	var a := world.cities[p[0]]
	a.food = 100000.0
	a.horses = 40
	var foe: CityData = null
	for c in world.cities:
		if c.realm != me and c.realm != RealmData.NONE:
			foe = c
	var had := foe.horses
	var convoy := Transport.send(world, G.HORSES, a.id, p[1], 40)[0]
	_expect("습격할 만한 짐으로 봄", ConvoyRaids.is_prey(convoy), "")
	ConvoyRaids.seize(world, convoy, foe.id, "시험")
	_expect("말이 그 성으로 넘어감", foe.horses == had + 40 and convoy.herd == 0, "")


func _free() -> bool:
	for a in world.war.armies:
		if a.is_convoy():
			return false
	for id in world.store.living_ids():
		if world.store.army_id[id] >= 0:
			return false
	return true
