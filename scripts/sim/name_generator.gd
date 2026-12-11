class_name NameGenerator
extends RefCounted
## 백성들의 이름을 무작위로 지어 줍니다. (성 + 이름 두 글자, 한글 독음)
## 목록에 글자를 추가하면 이름이 더 다양해집니다.

const SURNAMES := [
	"왕", "이", "장", "유", "진", "양", "조", "황", "주", "오",
	"서", "손", "마", "호", "곽", "하", "고", "임", "나", "정",
	"사", "송", "당", "허", "한", "풍", "등", "팽", "소", "전",
	"동", "원", "반", "우", "채", "위", "방", "노", "여", "염",
]

const MALE_SYLLABLES := [
	"충", "의", "무", "덕", "문", "명", "승", "건", "강", "용",
	"호", "평", "안", "수", "달", "성", "영", "진", "국", "백",
	"자", "공", "원", "량", "기", "언", "통", "광", "숭", "보",
]

const FEMALE_SYLLABLES := [
	"화", "옥", "란", "연", "희", "숙", "정", "향", "선", "미",
	"월", "소", "아", "영", "혜", "경", "운", "주", "매", "청",
]


## 성별에 맞는 이름을 하나 만듭니다. surname(성)을 주면 그 성을 쓰고, 비우면 무작위.
static func make_name(rng: RandomNumberGenerator, gender: int, surname: String = "") -> String:
	if surname.is_empty():
		surname = SURNAMES[rng.randi() % SURNAMES.size()]
	var pool: Array = MALE_SYLLABLES if gender == PopulationStore.Gender.MALE else FEMALE_SYLLABLES
	var first: String = pool[rng.randi() % pool.size()]
	var second: String = pool[rng.randi() % pool.size()]
	return surname + first + second


## 이름에서 성(첫 글자)을 뽑습니다. 아이가 아버지 성을 물려받을 때 씁니다.
## (하후·제갈 같은 두 글자 성은 지금은 첫 글자만 물려받습니다)
static func surname_of(full_name: String) -> String:
	return full_name.substr(0, 1)
