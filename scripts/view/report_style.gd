class_name ReportStyle
extends RefCounted
## 이 파일이 하는 일: 정보창에 넣을 "내용 조각"을 만듭니다. (화면 전용)
##
## CityReport·RealmReport·WarPanel 등은 이 함수들로 조각 목록(Array)을 만들고, InfoSheet 가 그 목록을 받아
## 자리를 잡아 그립니다. 조각은 모두 Dictionary 이고 "k"(종류)가 있습니다. 글자 크기·색은 InfoSheet 가 정합니다.
## 새 정보를 넣을 때 지킬 것 (2026-12-29 정보창 새 디자인):
##   - 한 줄에 값 하나. 값 옆 괄호 대신 sub(작은 글씨 아랫줄)나 tip(마우스 올리면 뜨는 설명)을 씀
##   - 비교하는 숫자는 table (숫자는 오른쪽 맞춤), 한계가 있는 값은 ratio 막대
##   - 자주 안 보는 묶음은 section(..., true) 로 접어 둠. 비어 있는 묶음은 아예 넣지 않음
## tone(색): "" 보통, "bad" 붉은색, "warn" 누런색, "good" 하늘색, "dim" 흐림


## 성 이름 같은 큰 제목. chip = 세력 색, mark = 깃발의 성씨 한자
static func title(text: String, small: String, chip: Color, mark: String, chip_text: String, desc := "") -> Dictionary:
	return {"k": "title", "text": text, "small": small, "chip": chip, "mark": mark, "chip_text": chip_text, "desc": desc}


## 묶음 제목. 누르면 접고 펼침. folded = 처음에 접혀 있을지
static func section(text: String, folded := false, note_text := "") -> Dictionary:
	return {"k": "section", "text": text, "folded": folded, "note": note_text}


## 큰 숫자 칸들. items = [stat(...), ...] 한 줄에 나란히
static func stats(items: Array) -> Dictionary:
	return {"k": "stats", "items": items}


static func stat(label: String, value: String, sub := "", opt := {}) -> Dictionary:
	return {"label": label, "value": value, "sub": sub}.merged(opt)


## 이름 — 값 한 줄. sub = 아랫줄 작은 설명. opt: ratio(0~1 막대), tone, link, tip
static func row(label: String, value: String, sub := "", opt := {}) -> Dictionary:
	return {"k": "row", "label": label, "value": value, "sub": sub}.merged(opt)


## 표. 첫 칸은 왼쪽, 나머지는 오른쪽 맞춤. rows = [line([...]), ...]
static func table(headers: Array, rows: Array) -> Dictionary:
	return {"k": "table", "headers": headers, "rows": rows}


## 표 한 줄. cells 의 칸은 글자나 [글자, tone]. opt: link(줄 전체를 누름), on(고른 줄), chip(세력 색 깃발)·mark(깃발 한자), strong(합계 줄)
static func line(cells: Array, opt := {}) -> Dictionary:
	return {"cells": cells}.merged(opt)


## 누를 수 있는 이름표들. items = [{"t": 이름, "sub": "3일", "link": "5"}, ...]
static func chips(label: String, items: Array) -> Dictionary:
	return {"k": "chips", "label": label, "items": items}


## 군대·전투·포위 하나. lines = 아랫줄들, actions = [{"t": 글자, "link": 이름}] 버튼들
static func card(chip: Color, text: String, value: String, lines: Array, opt := {}) -> Dictionary:
	return {"k": "card", "chip": chip, "text": text, "value": value, "lines": lines}.merged(opt)


## 흐린 설명 글
static func note(text: String) -> Dictionary:
	return {"k": "note", "text": text}


## 경고 한 칸 (bad = 붉게, 아니면 누렇게)
static func alert(text: String, bad := true) -> Dictionary:
	return {"k": "alert", "text": text, "tone": "bad" if bad else "warn"}


## 비율이 기준 아래면 나쁜 색 이름
static func low(value: float, bad_under: float, warn_under: float) -> String:
	return "bad" if value < bad_under else ("warn" if value < warn_under else "")


## 날수: 열흘 안쪽은 소수 한 자리까지 (1.4 → "1.4", 12.3 → "12")
static func days(d: float) -> String:
	return str(roundi(d)) if d >= 9.95 else "%.1f" % d


## 12345 → "12,345"
static func comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## 늘고 준 양: "+1,234", "−3.2만"
static func signed(n: float) -> String:
	return ("−" if n <= -0.5 else "+") + short(absf(n))


## 큰 수를 짧게: 1,000,435 → "100만", 145,094 → "14.5만"
static func short(n: float) -> String:
	if absf(n) < 10000.0:
		return comma(int(n))
	var man := n / 10000.0
	return ("%.1f만" % man) if absf(man) < 100.0 else "%s만" % comma(roundi(man))
