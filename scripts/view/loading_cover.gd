class_name LoadingCover
extends ColorRect
## 이 파일이 하는 일: 새 세계를 만들거나 저장한 것을 불러오는 동안 화면을 덮고 "만드는 중"이라고 알려 줍니다. (2026-12-24)
##
## 전국의 현이 들어와 사람이 100만 명쯤이라 만드는 데 수십 초가 걸립니다. 그동안 화면이 멈춘 것처럼 보이지 않게 합니다.

const MAKING := "190년의 천하를 만드는 중입니다…\n백성 약 100만 명을 한 사람씩 만들어서 수십 초쯤 걸립니다."

var _label := Label.new()
var _paused: Array[Node] = []  # 만드는 동안 멈춰 둔 노드


func _init() -> void:
	color = UiTheme.BG
	mouse_filter = Control.MOUSE_FILTER_STOP  # 만드는 동안 뒤쪽 버튼이 눌리지 않게
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var label := _label
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_font_override("font", UiTheme.serif())
	add_child(label)


## 화면을 덮고, 덮은 그림이 실제로 보일 때까지 기다림. 만드는 동안 parent 와 game 의 시간 흐름은 멈춤
static func show_over(parent: Control, game: Node, text := MAKING) -> LoadingCover:
	var cover := LoadingCover.new()
	cover._label.text = text
	parent.add_child(cover)
	cover._paused = [parent, game]
	for n in cover._paused:
		n.set_process(false)
	await RenderingServer.frame_post_draw
	return cover


func finish() -> void:
	for n in _paused:
		n.set_process(true)
	queue_free()
