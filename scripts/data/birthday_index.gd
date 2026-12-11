class_name BirthdayIndex
extends RefCounted
## "오늘이 생일인 사람" 목록을 빠르게 찾기 위한 색인입니다.
##
## 1년은 360일이므로 바구니 360개를 만들고, 사람마다 자기 생일 바구니에 ID를 넣어 둡니다.
## 그러면 매일 9만 명 전부를 볼 필요 없이, 오늘 바구니(평균 250명 정도)만 보면 됩니다.
## 나이 먹기, 14세 성인 발현, 연령별 사망 검사를 생일에만 하기 때문에 필요합니다.
##
## 죽은 사람도 바구니에서 빼지 않습니다. 꺼내 쓰는 쪽에서 alive 를 확인합니다.

var _buckets: Array = []  # _buckets[0~359] = 그날 생일인 사람 ID 목록 (일반 Array)


func _init() -> void:
	_buckets.resize(GameConfig.DAYS_PER_YEAR)
	for i in GameConfig.DAYS_PER_YEAR:
		_buckets[i] = []


## 저장소의 모든 사람으로 색인을 새로 만듭니다. (게임 시작 시 1번)
func rebuild(store: PopulationStore) -> void:
	for i in GameConfig.DAYS_PER_YEAR:
		_buckets[i] = []
	for id in store.size():
		add(id, store.birth_day[id])


## 한 사람을 색인에 넣습니다. (새로 태어난 아이)
func add(id: int, birth_day: int) -> void:
	_buckets[day_of_year(birth_day)].append(id)


## day 날짜가 생일인 사람들의 ID 목록. (돌려받은 목록은 고치지 마세요)
func get_birthdays(day: int) -> Array:
	return _buckets[day_of_year(day)]


## 날짜를 "1년 중 몇 번째 날(0~359)"로 바꿉니다. 음수 날짜도 올바르게 처리합니다.
static func day_of_year(day: int) -> int:
	return posmod(day, GameConfig.DAYS_PER_YEAR)
