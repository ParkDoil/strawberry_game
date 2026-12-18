extends CanvasLayer
## 규칙 레슨: 빈칸을 건너 합 10 만들기 (3 · 4 · 6 · 7).
## 보드 [3,4,6,7] 에서 합 10 은 [4,6] 뿐이고, 지우고 나면 [3,_,_,7] 만 남는다.
## → 별도 정답 검사 없이 Field 의 기존 판정만으로 순서가 강제된다.
## GameSession / GameManager / 광고 / GPGS 를 참조하지 않는다 (게임·기록 상태 불변).
## 레슨 점수(+2점 팝업)는 이 화면 안에서만 보여 준다.

const FIELD_SCENE := preload("res://scenes/Field.tscn")
const SumChip     := preload("res://scripts/SumChip.gd")
const UiIcons     := preload("res://scripts/UiIcons.gd")

const LESSON_NUMBERS: Array[int] = [3, 4, 6, 7]
const BOARD_SCALE := 1.6
const PANEL_SIZE  := Vector2(520, 340)
const BTN_SIZE    := Vector2(200, 48)
const MESSAGES    := ["LESSON_STEP1", "LESSON_STEP2", "LESSON_DONE"]

enum Step { STEP1, STEP2, DONE }

## 설정하면 "기록판 시작" 버튼을 함께 표시 (처음 하는 사용자의 오늘의 퍼즐 입장). add_child 전에 지정.
var on_start: Callable

var step: Step = Step.STEP1
var dim:       ColorRect
var panel:     Panel
var rule:      Label
var message:   Label
var field:     Node2D
var close_btn: Button
var start_btn: Button
var sum_chip:  SumChip

func _ready() -> void:
	layer = 20   # 설정창(10) 위
	SoundManager.duck(true)   # 열려 있는 동안 BGM 6dB 낮춤

	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP   # 아래 화면 클릭 차단
	add_child(dim)

	panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS   # 패널 위 누름을 Field(_unhandled_input)까지 보냄
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.08, 0.95)
	style.set_border_width_all(2)
	style.border_color = Color(0.55, 0.55, 0.55)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	# 득점 규칙 (모든 단계에서 고정)
	rule = Label.new()
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.add_theme_font_size_override("font_size", 15)
	rule.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	rule.position = Vector2(20, 12)
	rule.size     = Vector2(PANEL_SIZE.x - 40, 40)
	panel.add_child(rule)

	message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size", 20)
	message.add_theme_color_override("font_color", Color(1.0, 0.949, 0.804))
	message.position = Vector2(20, 54)
	message.size     = Vector2(PANEL_SIZE.x - 40, 56)
	panel.add_child(message)

	field = FIELD_SCENE.instantiate()
	panel.add_child(field)
	field.scale    = Vector2.ONE * BOARD_SCALE
	field.position = Vector2((PANEL_SIZE.x - LESSON_NUMBERS.size() * field.APPLE_SIZE * BOARD_SCALE) / 2.0, 120)
	field.input_gate = func() -> bool: return step != Step.DONE
	field.setup_numbers(LESSON_NUMBERS, LESSON_NUMBERS.size(), 1)
	field.apples_removed.connect(_on_apples_removed)

	close_btn = _make_button(queue_free)
	if on_start.is_valid():
		start_btn = _make_button(_on_start_pressed)
		start_btn.theme_type_variation = &"PrimaryButton"
		UiIcons.apply(start_btn, "daily", 26)
		var gap := 16.0
		var x0 := (PANEL_SIZE.x - BTN_SIZE.x * 2 - gap) / 2.0
		close_btn.position.x = x0
		start_btn.position.x = x0 + BTN_SIZE.x + gap

	sum_chip = SumChip.new()
	add_child(sum_chip)
	field.selection_changed.connect(_on_selection_changed)
	field.selection_cleared.connect(sum_chip.hide_chip)

	_layout()
	_refresh_text()

func _exit_tree() -> void:
	SoundManager.duck(false)

func _make_button(handler: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = BTN_SIZE
	btn.size     = BTN_SIZE
	btn.position = Vector2((PANEL_SIZE.x - BTN_SIZE.x) / 2.0, PANEL_SIZE.y - BTN_SIZE.y - 20)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(handler)
	panel.add_child(btn)
	return btn

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED and panel:
		_layout()

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	dim.position   = Vector2.ZERO
	dim.size       = vp
	panel.size     = PANEL_SIZE
	panel.position = (vp - PANEL_SIZE) / 2.0

func _refresh_text() -> void:
	rule.text      = tr("LESSON_RULE")
	message.text   = tr(MESSAGES[step])
	close_btn.text = tr("LESSON_CLOSE") if step == Step.DONE else tr("BACK_BUTTON")
	if start_btn:
		start_btn.text = tr("DAILY_START_BUTTON")

func _on_start_pressed() -> void:
	queue_free()       # 루트에 붙어 있어 씬 전환으로 사라지지 않음
	on_start.call()

func _on_apples_removed(count: int, world_pos: Vector2) -> void:
	SumChip.popup(self, tr("LESSON_POINTS") % count, world_pos)
	step = mini(step + 1, Step.DONE) as Step
	_refresh_text()

func _on_selection_changed(total: int, count: int, screen_pos: Vector2) -> void:
	sum_chip.show_sum(total, count, screen_pos, SumChip.safe_rect_for(get_viewport()))
