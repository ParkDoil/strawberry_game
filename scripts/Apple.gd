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

## 수확: 납작 → 길쭉하게 튀어 오르며 과즙이 터지고, 돌면서 떨어져 사라짐
func _play_remove_animation() -> void:
	pivot_offset = size * 0.5
	z_index = 1   # 떨어질 때 아래 딸기들 위로
	var dir := 1.0 if randf() < 0.5 else -1.0   # 딸기마다 도는 방향이 다름
	var tween := create_tween().set_parallel(true)
	# 1) 눌림
	tween.tween_property(self, "scale", Vector2(1.25, 0.8), 0.05) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", -10.0 * dir, 0.05)
	# 2) 터짐: 길쭉하게 튀어 오르며 과즙
	tween.chain().tween_callback(_spawn_juice)
	tween.tween_property(self, "scale", Vector2(0.85, 1.35), 0.08) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation_degrees", 16.0 * dir, 0.08)
	tween.tween_property(self, "position:y", position.y - 12.0, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 3) 원래 모양으로 튕김
	tween.chain().tween_property(self, "scale", Vector2.ONE * 1.1, 0.06)
	# 4) 낙하
	tween.chain().tween_property(self, "position", position + Vector2(randf_range(6.0, 12.0) * dir, 46.0), 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "rotation_degrees", randf_range(50.0, 80.0) * dir, 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector2.ONE * 0.85, 0.3)
	tween.tween_property(self, "modulate:a", 0.0, 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(hide)

static var _drop_tex: GradientTexture2D

## 딸기 자리에서 사방으로 튀는 과즙 방울 (부모에 붙여 딸기 회전·투명도와 무관)
func _spawn_juice() -> void:
	if _drop_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.75, Color.WHITE)
		_drop_tex = GradientTexture2D.new()
		_drop_tex.gradient = g
		_drop_tex.fill = GradientTexture2D.FILL_RADIAL
		_drop_tex.fill_from = Vector2(0.5, 0.5)
		_drop_tex.fill_to = Vector2(1.0, 0.5)
		_drop_tex.width = 12
		_drop_tex.height = 12
	var p := CPUParticles2D.new()
	p.texture = _drop_tex
	p.position = position + size * 0.5
	p.z_index = 2
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 14
	p.lifetime = 0.5
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 180.0
	p.gravity = Vector2(0, 450)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.color = Color(1.0, 0.45, 0.48)
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	get_parent().add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
