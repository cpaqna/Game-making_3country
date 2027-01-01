class_name Patronage
extends RefCounted
## 이 파일이 하는 일: 군주의 용인술과 아첨 (사용자 결정 2026-12-22)
## 용인술(Stat.JUDGMENT)이 높은 군주는 능력대로 사람을 쓰고, 낮은 군주는 아첨하는 무리를 가까이 해서
## 거의 운과 아첨(Stat.FLATTERY)으로 씀. 이름 없는 문관·무관의 양과 질이 중요하고 역사 인물은 그중 한 명일 뿐이라는 설정.
## 기용 점수 = 용인 × 능력 + (1 - 용인) × 눈에 든 정도, 눈에 든 정도 = 아첨 × PATRON_FLATTERY_SCALE + 무작위(±PATRON_NOISE).
## (용인 = 군주 용인술 ÷ 100. 군주가 없거나 죽었으면 PATRON_DEFAULT_JUDGMENT)
## 쓰이는 곳: 과거 석차(Talent.exams, 아첨으로 붙는 사람도 생김) · 특채(아첨꾼이 천거됨) · 공적 승진 ·
##           세력 지력에 드는 참모 고르기(AiStrategy) · 천인장·장군 빈자리(OfficerRanks.favored, 2027-01-01) · 빼앗은 성에서 남은 관리를 계속 쓸지(Loyalty.on_capture).
## (2026-12-23) 과거 석차·특채·성 안 요직 배치(Registry)는 그 성 태수의 용인술로 함 (city_judgment). (2027-01-01) 거기에 군주의 용인술을 합침. 참모·빼앗은 성 관리는 군주. 천인장·장군 승진도 태수와 군주를 합침.
## 플레이어가 과거 급제자를 직접 고르는 것은 플레이어 본인의 판단이라 건드리지 않음 (후보 명단 추리기에는 들어감).

const Stat := PopulationStore.Stat


## 세력 군주의 용인 (0~1)
static func judgment(world: World, realm_id: int) -> float:
	if realm_id < 0 or realm_id >= world.realms.size():
		return GameConfig.PATRON_DEFAULT_JUDGMENT
	var rid := world.realms[realm_id].ruler_id
	if rid < 0 or world.store.alive[rid] == 0:
		return GameConfig.PATRON_DEFAULT_JUDGMENT  # 군주가 없거나 죽음 (아직 후계 규칙이 없음)
	return world.store.judgment[rid] / 100.0


## 그 성의 인사(요직·과거 석차·천거·천인장과 장군 승진)에 쓰는 용인: 태수와 군주를 합침 = 태수 × (1 - PATRON_RULER_SHARE) + 군주 × PATRON_RULER_SHARE
## (사용자 결정 2027-01-01). 태수가 없고 군주가 그 성에 살면 군주 그대로 → 둘 다 없으면 멀리 있는 군주의 용인 × GOVERNOR_VACANT_JUDGMENT.
## 섬기는 군주가 없으면(후계 전) 태수만, 주인 없는 성은 능력대로
static func city_judgment(world: World, city: CityData) -> float:
	if city.realm < 0:
		return GameConfig.PATRON_DEFAULT_JUDGMENT
	var head := Governors.head(world, city)
	if head >= 0:
		var own := world.store.judgment[head] / 100.0
		var rid := world.realms[city.realm].ruler_id
		if head == rid or rid < 0 or world.store.alive[rid] == 0:
			return own
		return lerpf(own, judgment(world, city.realm), GameConfig.PATRON_RULER_SHARE)
	return judgment(world, city.realm) * GameConfig.GOVERNOR_VACANT_JUDGMENT


## 도시마다 그 성에서 사람을 고르는 이의 용인 (한 번에 여러 사람을 볼 때)
static func judgment_by_city(world: World) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for c in world.cities:
		out.append(city_judgment(world, c))
	return out


## 기용 점수: 능력(merit)과 눈에 든 정도(favor)를 용인(j)으로 섞음
static func blend(j: float, merit: float, favor: float) -> float:
	return j * merit + (1.0 - j) * favor


## 눈에 든 정도 (매번 새 무작위, world.rng). scale = 능력 점수의 크기 (능력치 두 개 합이면 2)
static func favor(world: World, id: int, scale: float = 1.0) -> float:
	var noise := world.rng.randf_range(-GameConfig.PATRON_NOISE, GameConfig.PATRON_NOISE)
	return (world.store.flattery[id] * GameConfig.PATRON_FLATTERY_SCALE + noise) * scale


## 눈에 든 정도 (사람마다 늘 같은 무작위: 참모 고르기처럼 매달 다시 보는 곳에서 뒤죽박죽 바뀌지 않게)
static func steady_favor(store: PopulationStore, id: int) -> float:
	var h := ((id * 2654435761) >> 8) % 2001  # 사람 번호로 만든 고정 값 0~2000
	var noise := (h / 1000.0 - 1.0) * GameConfig.PATRON_NOISE
	return store.flattery[id] * GameConfig.PATRON_FLATTERY_SCALE + noise


## 빼앗은 성에서 남겠다는 관리를 새 군주가 계속 쓰는지 (용인술 높으면 유능한 사람만, 낮으면 운과 아첨)
static func keeps(world: World, realm_id: int, id: int) -> bool:
	var store := world.store
	var merit := (store.politics[id] + store.admin[id]) * 0.5 if store.role[id] == PopulationStore.Role.OFFICIAL \
			else (store.might[id] + store.leadership[id]) * 0.5
	return blend(judgment(world, realm_id), merit, favor(world, id)) >= GameConfig.PATRON_KEEP_SCORE


## 공적이 찬 사람을 실제로 올려 주는지 (용인술이 낮으면 아첨하는 사람을 먼저 올림). 태수와 군주를 합친 용인 (2027-01-01)
static func promotes(world: World, id: int) -> bool:
	var j := city_judgment(world, world.cities[world.store.city_id[id]])
	var liked := clampf(world.store.flattery[id] / GameConfig.PATRON_PROMOTE_FLATTERY_REF, 0.0, 1.0)
	return world.rng.randf() < j + (1.0 - j) * liked
