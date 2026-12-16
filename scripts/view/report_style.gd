class_name ReportStyle
extends RefCounted
## 이 파일이 하는 일: 옆 패널(상태창) 글자의 "모양"을 한곳에서 정합니다. (화면 전용)
##
## 상태창 가독성 정리 (사용자 요청 2026-12-16 "상태창 가독성이 너무 떨어져"):
##   - 묶음마다 금빛 제목(section)을 달아 어디에 무엇이 있는지 한눈에 보이게
##   - "이름은 흐리게, 숫자는 밝게" 두 칸짜리 표(kv)로 긴 문장 대신 짧은 항목으로
##   - 올해/작년, 보유/들어옴/나감처럼 비교하는 숫자는 표(table)로 줄을 맞춤
##   - 경고는 색과 ⚠ 표시로 따로 한 줄씩
## 색은 UiTheme 의 색 묶음을 그대로 써서 화면 전체와 어울리게 합니다.
## CityReport·RealmReport 가 이 함수들로 BBCode 글자를 만듭니다.

## 표 칸 사이 여백 (왼쪽, 위, 오른쪽, 아래 픽셀). 오른쪽 여백이 칸과 칸 사이를 벌려 줌
const CELL_PAD := "0,1,12,1"
## 묶음 제목 글자 크기
const SECTION_FONT := 17
## 나쁜 소식(굶주림·전사 등)과 주의(빠듯함) 색
const BAD := "#ff7f6e"
const WARN := "#f2b84b"
const GOOD := "#9fd68a"


## 색 → BBCode 용 "#rrggbb"
static func hex(c: Color) -> String:
	return "#" + c.to_html(false)


## 흐린 글자 (항목 이름·설명)
static func dim(text: String) -> String:
	return "[color=%s]%s[/color]" % [hex(UiTheme.TEXT_DIM), text]


## 금빛 강조 글자
static func gold(text: String) -> String:
	return "[color=%s]%s[/color]" % [hex(UiTheme.TEXT_ACCENT), text]


## 묶음 제목. first = 맨 위 묶음이면 위쪽 빈 줄을 뺌
static func section(title: String, first := false) -> String:
	var gap := "" if first else "\n"
	return "%s[font_size=%d][color=%s][b]%s[/b][/color][/font_size]\n" % [gap, SECTION_FONT, hex(UiTheme.GOLD), title]


## 경고 한 줄 (bad = 붉게, 아니면 누렇게)
static func alert(text: String, bad := true) -> String:
	return "[color=%s]⚠ %s[/color]\n" % [BAD if bad else WARN, text]


## 세력 색 네모 + 세력 이름
static func realm_chip(world: World, realm_id: int) -> String:
	return "[color=%s]■[/color] %s" % [hex(Realms.realm_color(world, realm_id)), Realms.realm_name(world, realm_id)]


## 표 칸 하나
static func cell(text: String) -> String:
	return "[cell padding=%s]%s[/cell]" % [CELL_PAD, text]


## "이름 값" 짝을 cols 쌍씩 한 줄에 늘어놓은 표. pairs = [["인구", "19,307"], ...]
## 이름은 흐리게, 값은 밝게 보입니다.
static func kv(pairs: Array, cols := 2) -> String:
	if pairs.is_empty():
		return ""
	var t := "[table=%d]" % (cols * 2)
	var n := 0
	for p in pairs:
		t += cell(dim(str(p[0]))) + cell(str(p[1]))
		n += 1
	# 마지막 줄의 빈칸 채우기 (표 칸 수가 맞지 않으면 줄이 어긋남)
	while n % cols != 0:
		t += cell("") + cell("")
		n += 1
	return t + "[/table]\n"


## 제목 줄이 있는 표. headers = ["구분", "올해", "작년"], rows = [["출생", "12", "30"], ...]
## 제목 줄은 흐리게, 첫 칸(항목 이름)은 그대로, 나머지 숫자는 밝게.
static func table(headers: Array, rows: Array) -> String:
	var t := "[table=%d]" % headers.size()
	for h in headers:
		t += cell(dim(str(h)))
	for r in rows:
		for v in r:
			t += cell(str(v))
	return t + "[/table]\n"
