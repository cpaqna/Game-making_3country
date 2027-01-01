class_name PopulationStore
extends RefCounted
## 전 세계 모든 사람을 보관하는 "인구 저장소"입니다. (설계서 1장 개별 인구 데이터 구조)
##
## [왜 이런 구조인가]
## 9만 명을 사람마다 Dictionary(사전)로 만들면 메모리를 많이 쓰고 계산도 느립니다.
## 그래서 "열 단위 배열" 방식을 씁니다. 엑셀 표를 떠올리면 쉽습니다.
##   - 한 사람 = 표의 한 줄(행). 줄 번호가 곧 그 사람의 고유 ID입니다.
##   - 능력치 하나 = 표의 한 칸(열). 예) might 배열에는 모든 사람의 무력이 순서대로 들어 있습니다.
##   - 즉, ID가 1234인 사람의 무력은 might[1234], 나이는 get_age(1234, 오늘) 입니다.
##
## [영속성 원칙]
## 직업이 바뀌거나 다른 도시로 이주해도 같은 줄(ID)을 계속 쓰므로
## 능력치와 가족 관계가 그대로 유지됩니다.
## 사람이 죽으면 줄을 지우지 않고 alive 값을 0으로 바꿉니다. (ID가 절대 재사용되지 않도록)
##
## [사용 규칙]
## 값을 "바꿀" 때는 이 파일의 함수(set_..., marry 등)를 통해서만 바꿉니다.
## 값을 "읽을" 때는 store.might[id] 처럼 배열을 직접 읽어도 됩니다.


# ─────────────────────────────────────────────
# 분류 값 (숫자로 저장하고, 화면에는 이름표를 붙여 보여줌)
# ─────────────────────────────────────────────

enum Gender { MALE, FEMALE }
## 직업 (사용자 결정 2026-12-12: 공병·상인 직종 없이 백성·병사·장교만)
##   FARMER = 백성: 농사짓고, 휴농기엔 노역(군역)에 나가고, 틈틈이 장사도 함 (EconomySystem 이 인구 조사 때 나눠 셈)
##   OFFICIAL = 문관(장교), SOLDIER = 병사 (계급이 백부장 이상이면 무관 장교)
enum Role { CHILD, FARMER, OFFICIAL, SOLDIER, REFUGEE, BANDIT }  # BANDIT: 패잔병이 산적이 됨 (Bandits, 2026-12-15)
enum Rank { COMMONER, SQUAD_LEADER, CENTURION, CHILIARCH, GENERAL, OFFICIAL }
## 6대 능력치 번호 (set_stat / get_stat 에서 사용)
## 용인술(JUDGMENT)·아첨(FLATTERY)은 2026-12-22 추가 (사용자 결정: 군주의 용인술이 낮으면 아첨꾼을 가까이 함, Patronage)
enum Stat { LEADERSHIP, MIGHT, POLITICS, ADMIN, FARMING, LABOR, JUDGMENT, FLATTERY }
const STAT_COUNT := 8

const GENDER_NAMES := ["남", "여"]
const ROLE_NAMES := ["아동", "백성", "문관", "병사", "유민", "도적"]
const RANK_NAMES := ["평민", "십인장", "백부장", "천인장", "장군", "문관"]
const STAT_NAMES := ["통솔", "무력", "모사", "행정", "농업", "역부", "용인", "아첨"]
## 출신 (인재 시스템, 사용자 결정 2026-12-12): 과거 문과·무과 합격, 특채(천거)
enum Origin { NONE, CIVIL_EXAM, MILITARY_EXAM, RECOMMENDED }
const ORIGIN_NAMES := ["", "문과", "무과", "특채"]

## "없음"을 뜻하는 ID (예: 배우자가 없으면 spouse_id = -1)
const NO_ID := -1
## "아주 오래전"을 뜻하는 날짜. 게임 시작 때부터 그 직업이었던 사람(적응 완료)에게 씀
const LONG_AGO := -1000000


# ─────────────────────────────────────────────
# 데이터 열(배열)들. 모든 배열의 길이는 항상 같습니다.
# ─────────────────────────────────────────────

var names := PackedStringArray()        # 이름
var gender := PackedByteArray()         # 성별 (Gender)
var birth_day := PackedInt32Array()     # 태어난 날 (게임 시작일 = 0, 그 이전은 음수). 나이는 여기서 계산
var spouse_id := PackedInt32Array()     # 배우자 ID (없으면 -1)
var father_id := PackedInt32Array()     # 아버지 ID (모르면 -1)
var mother_id := PackedInt32Array()     # 어머니 ID (모르면 -1)
var city_id := PackedInt32Array()       # 사는 도시 번호 (한 바이트면 성을 256곳까지만 넣을 수 있어 4바이트로, 2026-12-23)
var role := PackedByteArray()           # 직업 (Role)
var rank := PackedByteArray()           # 계급 (Rank)
var role_since := PackedInt32Array()    # 지금 직업을 시작한 날 (전환 적응 기간 계산용)
var alive := PackedByteArray()          # 1 = 생존, 0 = 사망
## 출정 중인 군대 번호 (Army.id). 없으면 -1. 군대에 있는 사람은 도시 인구 조사·직업 배분·유민에서 빠지고
## 군대가 들고 간 식량을 먹습니다. city_id 는 고향(출발 도시) 그대로 둡니다.
var army_id := PackedInt32Array()

# 6대 능력치 (0~100, 소수점까지 저장해서 경험치가 조금씩 쌓이게 함)
# 여기 저장되는 값은 "보정 전 원래 실력"입니다. 나이·성별 보정은 StatModifiers 에서 계산합니다.
var leadership := PackedFloat32Array()  # 통솔
var might := PackedFloat32Array()       # 무력
var politics := PackedFloat32Array()    # 모사력
var admin := PackedFloat32Array()       # 행정력
var farming := PackedFloat32Array()     # 농업
var labor := PackedFloat32Array()       # 역부
var judgment := PackedFloat32Array()    # 용인술: 사람을 알아보고 능력대로 쓰는 힘 (군주일 때 뜻이 있음, Patronage)
var flattery := PackedFloat32Array()    # 아첨: 높을수록 용인술 낮은 군주에게 잘 뽑힘 (화면에 보이지 않음)
## 능력치마다의 성장 한계 (2026-12-22 사용자 결정: 잠재력이 총량을 정하고 능력치마다 무작위로 나뉨).
## 한 줄에 STAT_COUNT 칸씩: stat_caps[id * STAT_COUNT + stat]. PopulationGenerator.roll_caps 가 채움 (0 = 아직 안 정함 → 잠재력이 한계)
var stat_caps := PackedByteArray()

var stamina := PackedByteArray()        # 체력 (0~100). 0이 되면 사망
var morale := PackedByteArray()         # 사기 (0~150, 100 = 보통)
var potential := PackedByteArray()      # 잠재력 (0~100). 능력치가 자랄 수 있는 한계
var merits := PackedInt32Array()        # 공적
var experience := PackedFloat32Array()  # 전투 경험 0~100: 훈련과 실전으로 쌓임 (무력과 따로, 사용자 결정 2027-01-01)
var origin := PackedByteArray()         # 출신 (Origin): 과거 문과·무과, 특채로 뽑혔는지 (인재 시스템)
var home_city := PackedInt32Array()     # 출신지: 태어난(처음 명부에 오른) 도시 번호. 이사·유민이 돼도 그대로
var loyalty := PackedByteArray()        # 지금 섬기는 군주(사는 성의 세력)에 대한 충성 0~100 (문관·장교에게 뜻이 있음, Loyalty, 2026-12-22)

## 현재 살아 있는 사람 수 (매번 세지 않도록 따로 기록)
var alive_count := 0

# ─────────────────────────────────────────────
# 명단 (2026-12-23 속도 개선, IdList). 전체 줄(죽은 사람 포함)을 훑는 대신 이 명단만 훑습니다.
# 죽거나 이사 간 사람이 잠시 남아 있을 수 있으니 alive·city_id·role 은 꼭 다시 확인하세요.
# 직업·도시를 set_role / set_city 가 아닌 배열로 직접 바꾸면 명단에서 빠지므로 안 됩니다.
# ─────────────────────────────────────────────

var _living := IdList.new()             # 산 사람 모두
var _special := IdList.new()            # 문관·병사·유민·도적 (아동·백성이 아닌 사람)
var _by_city: Array[IdList] = []        # 성마다 사는 사람 (출정 중인 사람도 고향 성에 있음)


## 산 사람 ID (작은 번호부터)
func living_ids() -> PackedInt32Array:
	return _living.ids()


## 문관·병사·유민·도적 ID (작은 번호부터). 아동·백성은 없음
func special_ids() -> PackedInt32Array:
	return _special.ids()


## 이 성에 사는 사람 ID (작은 번호부터)
func resident_ids(city: int) -> PackedInt32Array:
	return _city_list(city).ids()


## 이 성들에 사는 산 사람 ID (성 순서대로, 성마다 작은 번호부터). city_ids 가 비어 있으면 산 사람 모두.
## 꺼내는 김에 그 성 명단에서 죽은 사람·이사 간 사람을 지웁니다.
func people_of(city_ids: PackedInt32Array) -> PackedInt32Array:
	if city_ids.is_empty():
		return living_ids()
	var out := PackedInt32Array()
	for c in city_ids:
		var here := PackedInt32Array()
		for id in resident_ids(c):
			if alive[id] == 1 and city_id[id] == c:
				here.append(id)
		_city_list(c).replace(here)
		out.append_array(here)
	return out


func _city_list(city: int) -> IdList:
	while _by_city.size() <= city:
		_by_city.append(IdList.new())
	return _by_city[city]


## 산 사람·특별 직업 명단에 남은 죽은 사람과 백성으로 돌아간 사람을 지웁니다. (해마다 1월 1일 LifecycleSystem)
## 성별 명단은 달마다 people_of 가 지웁니다.
func compact_lists() -> void:
	var living := PackedInt32Array()
	var special := PackedInt32Array()
	for id in _living.ids():
		if alive[id] == 0:
			continue
		living.append(id)
		if role[id] >= Role.OFFICIAL:
			special.append(id)
	_living.replace(living)
	_special.replace(special)


# ─────────────────────────────────────────────
# 사람 추가 / 사망
# ─────────────────────────────────────────────

## 전체 줄 수 (죽은 사람 포함). 새로 추가될 사람의 ID가 이 값이 됩니다.
func size() -> int:
	return gender.size()


## 새 사람을 한 명 추가하고 그 사람의 ID를 돌려줍니다.
## 능력치는 모두 0, 직업은 아동, 계급은 평민으로 시작합니다.
func add_person(p_name: String, p_gender: int, p_birth_day: int, p_city: int) -> int:
	var id := size()
	names.append(p_name)
	gender.append(p_gender)
	birth_day.append(p_birth_day)
	spouse_id.append(NO_ID)
	father_id.append(NO_ID)
	mother_id.append(NO_ID)
	city_id.append(p_city)
	role.append(Role.CHILD)
	rank.append(Rank.COMMONER)
	role_since.append(LONG_AGO)
	alive.append(1)
	army_id.append(NO_ID)
	leadership.append(0.0)
	might.append(0.0)
	politics.append(0.0)
	admin.append(0.0)
	farming.append(0.0)
	labor.append(0.0)
	judgment.append(0.0)
	flattery.append(0.0)
	stat_caps.resize(stat_caps.size() + STAT_COUNT)
	stamina.append(100)
	morale.append(GameConfig.START_MORALE)
	potential.append(0)
	merits.append(0)
	experience.append(0.0)
	origin.append(Origin.NONE)
	home_city.append(p_city)
	loyalty.append(GameConfig.START_LOYALTY)
	alive_count += 1
	_living.add(id)
	_city_list(p_city).add(id)
	return id


## 사람을 사망 처리합니다. 줄은 남기고 alive만 0으로 바꿉니다.
## 배우자가 있었다면 배우자는 미혼(사별) 상태가 됩니다.
func kill(id: int) -> void:
	if alive[id] == 0:
		return
	alive[id] = 0
	alive_count -= 1
	var partner := spouse_id[id]
	if partner != NO_ID:
		spouse_id[partner] = NO_ID
		spouse_id[id] = NO_ID


func is_alive(id: int) -> bool:
	return alive[id] == 1


# ─────────────────────────────────────────────
# 값 읽기 도우미
# ─────────────────────────────────────────────

## 오늘 날짜(today) 기준 만 나이. 생일 기준으로 자동 계산되므로 따로 나이를 올릴 필요가 없습니다.
func get_age(id: int, today: int) -> int:
	return (today - birth_day[id]) / GameConfig.DAYS_PER_YEAR


## 능력치 번호(Stat)로 값을 읽습니다.
func get_stat(id: int, stat: int) -> float:
	match stat:
		Stat.LEADERSHIP: return leadership[id]
		Stat.MIGHT: return might[id]
		Stat.POLITICS: return politics[id]
		Stat.ADMIN: return admin[id]
		Stat.FARMING: return farming[id]
		Stat.LABOR: return labor[id]
		Stat.JUDGMENT: return judgment[id]
		Stat.FLATTERY: return flattery[id]
	return 0.0


# ─────────────────────────────────────────────
# 값 바꾸기 도우미
# ─────────────────────────────────────────────

## 능력치 하나를 설정합니다. 0~100 범위를 벗어나지 않게 자릅니다.
func set_stat(id: int, stat: int, value: float) -> void:
	var v := clampf(value, 0.0, 100.0)
	match stat:
		Stat.LEADERSHIP: leadership[id] = v
		Stat.MIGHT: might[id] = v
		Stat.POLITICS: politics[id] = v
		Stat.ADMIN: admin[id] = v
		Stat.FARMING: farming[id] = v
		Stat.LABOR: labor[id] = v
		Stat.JUDGMENT: judgment[id] = v
		Stat.FLATTERY: flattery[id] = v


## 이 능력치가 자랄 수 있는 한계 (아직 안 나눴으면 잠재력)
func stat_cap(id: int, stat: int) -> float:
	var c := stat_caps[id * STAT_COUNT + stat]
	return float(c) if c > 0 else float(potential[id])


func set_stat_cap(id: int, stat: int, value: float) -> void:
	stat_caps[id * STAT_COUNT + stat] = clampi(roundi(value), 1, 100)


## 능력치에 경험치를 더합니다. 단, 잠재력(potential)을 넘어서 자라지는 않습니다.
## 이미 잠재력보다 높은 값이면 그대로 둡니다. 잠재력이 높을수록 같은 경험에서 더 많이 자랍니다 (인재 시스템)
func add_stat_experience(id: int, stat: int, amount: float) -> void:
	var current := get_stat(id, stat)
	var cap := stat_cap(id, stat)  # 능력치마다의 한계 (2026-12-22)
	if current >= cap:
		return
	var g := GameConfig.TALENT_GROWTH_MIN + float(potential[id]) * GameConfig.TALENT_GROWTH_PER_POTENTIAL  # 성장 속도는 잠재력
	set_stat(id, stat, minf(current + amount * g, cap))


## 직업을 바꿉니다. since_day 는 새 직업을 시작한 날 (생략하면 '오래전' = 적응 완료로 봄)
func set_role(id: int, new_role: int, since_day: int = LONG_AGO) -> void:
	role[id] = new_role
	if new_role >= Role.OFFICIAL:  # 문관·병사·유민·도적
		_special.add(id)
	role_since[id] = since_day


func set_experience(id: int, value: float) -> void:
	experience[id] = clampf(value, 0.0, 100.0)


func set_rank(id: int, new_rank: int) -> void:
	rank[id] = new_rank


func set_city(id: int, new_city: int) -> void:
	city_id[id] = new_city
	_city_list(new_city).add(id)


## 군대에 넣거나(군대 번호) 빼기(-1)
func set_army(id: int, army: int) -> void:
	army_id[id] = army


func set_origin(id: int, value: int) -> void:
	origin[id] = value


func set_loyalty(id: int, value: float) -> void:
	loyalty[id] = clampi(roundi(value), 0, 100)


func set_potential(id: int, value: int) -> void:
	potential[id] = clampi(value, 0, 100)


func set_stamina(id: int, value: int) -> void:
	stamina[id] = clampi(value, 0, 100)


func set_morale(id: int, value: int) -> void:
	morale[id] = clampi(value, 0, 150)


func set_parents(id: int, father: int, mother: int) -> void:
	father_id[id] = father
	mother_id[id] = mother


## 두 사람을 부부로 연결합니다. (두 사람 모두 미혼이어야 함)
func marry(a: int, b: int) -> void:
	spouse_id[a] = b
	spouse_id[b] = a


# ─────────────────────────────────────────────
# 디버그 / 화면 표시용
# ─────────────────────────────────────────────

## 한 사람의 정보를 읽기 쉬운 사전(Dictionary)으로 묶어 돌려줍니다.
## 화면에 한 명의 상세 정보를 띄울 때만 쓰고, 대량 계산에는 쓰지 마세요(느림).
func to_dictionary(id: int, today: int) -> Dictionary:
	return {
		"id": id,
		"name": names[id],
		"gender": GENDER_NAMES[gender[id]],
		"age": get_age(id, today),
		"spouse_id": spouse_id[id],
		"city_id": city_id[id],
		"role": ROLE_NAMES[role[id]],
		"rank": RANK_NAMES[rank[id]],
		"alive": alive[id] == 1,
		"leadership": leadership[id],
		"might": might[id],
		"politics": politics[id],
		"admin": admin[id],
		"farming": farming[id],
		"labor": labor[id],
		"stamina": stamina[id],
		"morale": morale[id],
		"potential": potential[id],
		"merits": merits[id],
		"origin": ORIGIN_NAMES[origin[id]],
	}
