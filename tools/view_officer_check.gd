extends RefCounted
## 이 파일이 하는 일: view_check 가운데 "지휘관 창" 부분 (2027-01-02). view_check 가 출정 창을 연 채로 부릅니다. (혼자 돌리지 않음)


static func run(c, p: ExpeditionPanel) -> void:
	var store: PopulationStore = c.world.store
	var w: OfficerWindow = p.officer_window
	p.officer_button.pressed.emit()
	await c._frames(4)
	c._expect("[지휘관]: 총지휘·천인장·부대마다 백부장 자리", w.visible and w._post_cards.size() == 2 + w.kinds.size(), "부대 %s" % ", ".join(w.kinds))
	# 둘째 부대의 백부장을 고름
	var last: int = w.kinds.size() - 1
	w._select(OfficerPlan.Post.CAPTAIN, last)
	var people: Array = w._cards.keys()
	c._expect("맡길 사람은 백부장 이상", people.size() > 2 and people.slice(1).all(func(id): return store.rank[id] >= PopulationStore.Rank.CENTURION), "%d명" % (people.size() - 1))
	w._cards[people[2]].pressed.emit()
	w._select(OfficerPlan.Post.GENERAL, 0)
	w._cards[people[1]].pressed.emit()
	await c._frames(4)
	c._expect("고른 사람이 패와 단추에 적힘", w._post_cards[-1][0].sub == store.names[people[2]] and p.officer_button.text.contains(store.names[people[1]]), p.officer_button.text)
	await c._snap("8-officers")
	w._select(OfficerPlan.Post.CHILIARCH, 0)
	c._expect("천인장 자리에는 천인장 이상만", w._cards.keys().slice(1).all(func(id): return store.rank[id] >= PopulationStore.Rank.CHILIARCH), "%d명" % (w._cards.size() - 1))
	await c._frames(3)
	await c._snap("8-officers-chiliarch")
	w.close_window()
	await c._frames(3)
	await c._snap("8-officers-panel")
	p.set_meta("captain", people[2])


## 떠난 군대에서 고른 사람이 고른 부대를 이끄는지, 떠난 뒤 명단이 비는지
static func after(c, p: ExpeditionPanel, army: Army) -> void:
	c._expect("고른 백부장이 그 부대를 이끌고 떠남", army.units[-1].commander_id() == p.get_meta("captain"), c.world.store.names[army.units[-1].commander_id()])
	p.refresh()
	c._expect("떠난 사람은 명단에서 빠짐", p.officer_window.plan.people().is_empty(), "")
