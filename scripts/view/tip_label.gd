class_name TipLabel
extends Label
## 이 파일이 하는 일: 커서를 올리면 설명이 표(LedgerTip)로 뜰 수 있는 글자입니다. (화면 전용)


func _make_custom_tooltip(for_text: String) -> Object:
	return LedgerTip.make(for_text)
