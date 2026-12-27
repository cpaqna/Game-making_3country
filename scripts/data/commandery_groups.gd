class_name CommanderyGroups
extends RefCounted
## 이 파일이 하는 일: "함께 병사를 모으는 현들"의 묶음을 하루 동안 기억해 두는 그릇입니다. (규칙은 Commandery)
##
## 성의 주인이나 포위가 바뀌면 clear() 로 지웁니다. 날이 바뀌면 저절로 다시 계산합니다.

var day := -1
## 성 번호 → 그 성이 딸린 묶음의 집결지 (군을 나누지 않은 성은 자기 자신)
var base_of := PackedInt32Array()
## 집결지 → 묶음의 성 번호들
var members := {}
## 세력 번호 → 요충지 나루들 (KeyPorts). 달마다, 또는 성의 주인이 바뀌면 다시 셈
var key_ports := {}
var ports_month := -1


func clear() -> void:
	day = -1
	ports_month = -1
