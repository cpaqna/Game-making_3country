class_name OfficerPlan
extends RefCounted
## 이 파일이 하는 일: 출정할 때 플레이어가 고른 지휘관 명단입니다. (사용자 요청 2027-01-02: "백인장, 천인장은 내가 고를 수 있게 해줘.")
##
## 총지휘 한 사람, 천인장 몇 사람, 부대(백인단)마다 백부장 한 사람을 정할 수 있고, 비워 둔 자리는 예전처럼 저절로 채워집니다 (ArmyPicker).
## 총지휘와 천인장도 백인단 하나씩을 직접 이끌기 때문에(BattleCommand) 부대를 따로 정해 주지 않으면 비어 있는 첫 부대를 맡습니다.
## 그래서 고른 사람은 부대 수보다 많을 수 없고, 넘치면 먼저 고른 쪽에서 하나를 뺍니다 (set_post).
## 여기서는 계급을 따지지 않습니다. 계급이 모자라면 그 직을 못 맡는 규칙은 BattleCommand, 고를 수 있는 사람은 창(OfficerWindow)이 거릅니다.

enum Post { GENERAL, CHILIARCH, CAPTAIN }

## 총지휘 (사람 ID, -1 = 알아서)
var general := -1
## 천인장: 자리 번호 → 사람 ID
var chiliarchs := {}
## 백부장: 부대 번호(ArmyBuilder.unit_sizes 의 차례) → 사람 ID
var captains := {}


## 총지휘만 정한 명단
static func of(p_general: int) -> OfficerPlan:
	var p := OfficerPlan.new()
	p.general = p_general
	return p


## 고른 사람 모두 (한 사람이 두 자리를 맡아도 한 번만)
func people() -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: int in captains.values() + [general] + chiliarchs.values():
		if id >= 0 and not out.has(id):
			out.append(id)
	return out


## 부대 n 개의 자리: 부대 번호 → 이끌 사람. 백부장부터 앉히고, 부대가 없는 총지휘·천인장은 비어 있는 앞 부대부터
func seats(n: int) -> Dictionary:
	var out := {}
	for u: int in captains:
		if u < n:
			out[u] = captains[u]
	var at := 0
	for id in people():
		if out.values().has(id):
			continue
		while out.has(at):
			at += 1
		if at >= n:
			break
		out[at] = id
	return out


## 그 자리에 고른 사람 (-1 = 알아서)
func at_post(post: Post, slot: int) -> int:
	match post:
		Post.GENERAL:
			return general
		Post.CHILIARCH:
			return chiliarchs.get(slot, -1)
	return captains.get(slot, -1)


## 그 자리에 사람을 앉힘 (id = -1 이면 비움). n = 부대 수
func set_post(post: Post, slot: int, id: int, n: int) -> void:
	if id >= 0:  # 한 사람은 부대 하나만, 총지휘와 천인장 중 하나만
		if post == Post.CAPTAIN:
			_forget(captains, id)
		else:
			_forget(chiliarchs, id)
			general = -1 if general == id else general
	match post:
		Post.GENERAL:
			general = id
		Post.CHILIARCH:
			_put(chiliarchs, slot, id)
		Post.CAPTAIN:
			_put(captains, slot, id)
	# 부대보다 사람이 많으면 방금 고른 사람이 아닌 쪽을 뺌
	while people().size() > n:
		if post == Post.CAPTAIN and not chiliarchs.is_empty():
			chiliarchs.erase(chiliarchs.keys().max())
		elif post == Post.CAPTAIN and general >= 0:
			general = -1
		elif not captains.is_empty():
			captains.erase(captains.keys().max())
		elif post == Post.CHILIARCH and general >= 0:
			general = -1
		else:
			chiliarchs.erase(chiliarchs.keys().max())


## 병력이나 병종이 바뀌어 부대가 달라짐: 같은 병종의 같은 차례 부대로 옮기고, 없어진 부대의 백부장은 지움
func refit(old_kinds: PackedStringArray, new_kinds: PackedStringArray, chiliarch_slots: int) -> void:
	var moved := {}
	for u: int in captains:
		if u >= old_kinds.size():
			continue
		var at := new_kinds.find(old_kinds[u])
		var to := at + u - old_kinds.find(old_kinds[u])
		if at >= 0 and to < new_kinds.size() and new_kinds[to] == old_kinds[u]:
			moved[to] = captains[u]
	captains = moved
	for s: int in chiliarchs.keys():
		if s >= chiliarch_slots:
			chiliarchs.erase(s)
	if new_kinds.size() == 1 and general >= 0:  # 부대 하나면 총지휘가 곧 그 부대의 백부장
		captains = {0: general}
		general = -1
	while people().size() > new_kinds.size() and not captains.is_empty():
		captains.erase(captains.keys().max())


## 떠날 수 없게 된 사람(이미 출정함·죽음·직업이 바뀜)을 뺌
func drop_missing(allowed: PackedInt32Array) -> void:
	if not allowed.has(general):
		general = -1
	for d: Dictionary in [chiliarchs, captains]:
		for k in d.keys():
			if not allowed.has(d[k]):
				d.erase(k)


static func _put(d: Dictionary, slot: int, id: int) -> void:
	if id >= 0:
		d[slot] = id
	else:
		d.erase(slot)


static func _forget(d: Dictionary, id: int) -> void:
	for k in d.keys():
		if d[k] == id:
			d.erase(k)
