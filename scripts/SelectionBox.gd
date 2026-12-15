extends Control
## 드래그 선택 사각형 — 채우지 않고 윤곽선만 그린다. 상태는 Field.SelState.

const COLOR_NORMAL := Color(1.0, 0.949, 0.804, 0.6)   # 크림 60%
const COLOR_EXACT  := Color(1.0, 0.949, 0.804, 1.0)   # 크림
const COLOR_OVER   := Color(1.0, 0.698, 0.357, 1.0)   # 주황 #FFB25B

var _state: int = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_state(state: int) -> void:
	if _state == state:
		return
	_state = state
	queue_redraw()

func _draw() -> void:
	var exact := _state == 2   # Field.SelState.EXACT
	var color := COLOR_EXACT if exact else (COLOR_OVER if _state == 3 else COLOR_NORMAL)
	draw_rect(Rect2(Vector2.ZERO, size), color, false, 4.0 if exact else 2.0)
