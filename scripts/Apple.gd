extends TextureButton

enum State {
	NORMAL,
	SELECTED,
	REMOVED
}

# Field.SelState 순서와 같음: NONE, UNDER, EXACT, OVER
const SEL_UNDER := 1
const SEL_EXACT := 2
const SEL_OVER  := 3

const COLOR_NORMAL    := Color(0, 0, 0, 0)
const COLOR_EXACT_BG  := Color(1.0, 0.949, 0.804, 0.25)   # 크림 #FFF2CD 25%
const COLOR_MARK      := Color(1.0, 0.949, 0.804)         # 크림 #FFF2CD
const COLOR_MARK_OVER := Color(1.0, 0.698, 0.357)         # 주황 #FFB25B
const MARK_LEN   := 12.0
const MARK_WIDTH := 3.0

var number:        int   = 0
var grid_row:      int   = 0
var grid_col:      int   = 0
var current_state: State = State.NORMAL
var _sel:          int   = 0

@onready var label:   Label     = $Label
@onready var overlay: ColorRect = $ColorRect

# ── 초기화 ───────────────────────────────────────────
func init(n: int, row: int, col: int) -> void:
	number   = n
	grid_row = row
	grid_col = col
	# add_child() 이후 호출되므로 @onready 변수가 이미 준비된 상태
	label.text    = str(number)
	overlay.color = COLOR_NORMAL

func _ready() -> void:
	# 크기 강제 고정 (이미지 원본 크기 무시)
	ignore_texture_size = true
	stretch_mode        = TextureButton.STRETCH_SCALE
	custom_minimum_size = Vector2(50, 50)
	size                = Vector2(50, 50)

	label.text                 = str(number)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)

	# 선택 채움이 숫자를 가리지 않도록 Label 아래로
	move_child(overlay, 0)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = COLOR_NORMAL
	mouse_filter  = Control.MOUSE_FILTER_IGNORE

# ── 상태 변경 ─────────────────────────────────────────
## sel: Field.SelState (SELECTED 일 때만 의미 있음)
func set_state(new_state: State, sel: int = 0) -> void:
	if current_state == State.REMOVED:
		return
	current_state = new_state
	_sel = sel if new_state == State.SELECTED else 0
	overlay.color = COLOR_EXACT_BG if _sel == SEL_EXACT else COLOR_NORMAL
	queue_redraw()
	if new_state == State.REMOVED:
		_play_remove_animation()

func is_active() -> bool:
	return current_state != State.REMOVED

## 선택된 칸의 네 모서리 L자 표시 — 텍스처 위, 자식 Label(숫자) 아래에 그려짐
func _draw() -> void:
	if _sel < SEL_UNDER:
		return
	var c := COLOR_MARK_OVER if _sel == SEL_OVER else COLOR_MARK
	var r := Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3.0)
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var dx := MARK_LEN if corner.x == r.position.x else -MARK_LEN
		var dy := MARK_LEN if corner.y == r.position.y else -MARK_LEN
		draw_line(corner, corner + Vector2(dx, 0), c, MARK_WIDTH)
		draw_line(corner, corner + Vector2(0, dy), c, MARK_WIDTH)

func _play_remove_animation() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	tween.tween_callback(func(): hide())
