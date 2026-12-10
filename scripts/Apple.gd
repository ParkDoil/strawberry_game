extends TextureButton

enum State {
	NORMAL,
	SELECTED_VALID,
	SELECTED_INVALID,
	REMOVED
}

const COLOR_NORMAL  := Color(0, 0, 0, 0)
const COLOR_VALID   := Color(1, 0.2, 0.2, 0.45)
const COLOR_INVALID := Color(0.2, 0.5, 1, 0.35)

var number:        int   = 0
var grid_row:      int   = 0
var grid_col:      int   = 0
var current_state: State = State.NORMAL

@onready var label:   Label     = $Label
@onready var overlay: ColorRect = $ColorRect

# ── 초기화 ───────────────────────────────────────────
func init(n: int, row: int, col: int) -> void:
	number   = n
	grid_row = row
	grid_col = col
	# add_child() 이후 호출되므로 @onready 변수가 이미 준비된 상태
	# 여기서 직접 라벨을 업데이트해야 0으로 보이는 문제가 해결됨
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

	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = COLOR_NORMAL
	mouse_filter  = Control.MOUSE_FILTER_IGNORE

# ── 상태 변경 ─────────────────────────────────────────
func set_state(new_state: State) -> void:
	if current_state == State.REMOVED:
		return
	current_state = new_state
	match new_state:
		State.NORMAL:
			overlay.color = COLOR_NORMAL
			show()
		State.SELECTED_VALID:
			overlay.color = COLOR_VALID
		State.SELECTED_INVALID:
			overlay.color = COLOR_INVALID
		State.REMOVED:
			_play_remove_animation()

func is_active() -> bool:
	return current_state != State.REMOVED

func _play_remove_animation() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	tween.tween_callback(func(): hide())
