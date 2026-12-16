extends Control
## 수확 퍼즐: 문제 목록 + 풀이 화면 (docs/design/strawberry-puzzle-plan.md, strawberry-puzzle-set.md).
## 일반·일일 기록, 주간 미션, 리더보드, 전면 광고와 무관하다. 저장은 문제별 완료 여부뿐.

const PuzzleData := preload("res://scripts/PuzzleData.gd")
const SumChip    := preload("res://scripts/SumChip.gd")
const UiIcons    := preload("res://scripts/UiIcons.gd")
const BASKET_TEX := preload("res://assets/harvest_basket.png")

const BG_COLOR     := Color(0x23 / 255.0, 0x3c / 255.0, 0x3a / 255.0)   # #233C3A
const COLOR_SUB    := Color(0.75, 0.85, 0.95)
const COLOR_GOAL   := Color(1.0, 0.949, 0.804)
const COLOR_WIN    := Color(1.0, 0.9, 0.2)
const COLOR_FAIL   := Color(1.0, 0.698, 0.357)
const LIST_COLUMNS := 4
const HEADER_H     := 116.0   # 풀이 화면 상단 (제목·목표·진행)
const FOOTER_H     := 68.0    # 풀이 화면 하단 버튼 줄
const MAX_SCALE    := 2.2

# LIST = 목록, PLAYING = 풀이 중, 나머지 = 결과 표시 (입력 닫힘)
enum State { LIST, PLAYING, WON, NO_TURNS, NO_MOVES }

var state: State = State.LIST
var index:     int = 0
var harvested: int = 0
var used:      int = 0

var area:        Control         # 하단 배너를 뺀 영역
var list_view:   VBoxContainer
var cards:       Array[Button] = []
var play_view:   Control
var title_lbl:   Label
var head_lbl:    Label           # 목표 → 결과 제목
var detail_lbl:  Label           # 진행 → 결과 설명
var footer:      HBoxContainer
var basket:      TextureRect
var sum_chip:    SumChip

@onready var field:     Node2D            = $Field
@onready var sfx_match: AudioStreamPlayer = $SfxMatch

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)
	move_child(bg, 0)

	area = Control.new()
	area.mouse_filter = MOUSE_FILTER_IGNORE
	area.set_anchors_preset(PRESET_FULL_RECT)
	add_child(area)
	_build_list_view()
	_build_play_view()

	sum_chip = SumChip.new()
	add_child(sum_chip)
	field.input_gate = func() -> bool: return state == State.PLAYING
	field.apples_removed.connect(_on_apples_removed)
	field.selection_changed.connect(_on_selection_changed)
	field.selection_cleared.connect(sum_chip.hide_chip)

	AdManager.banner_measured.connect(func(_h: float): _layout())
	resized.connect(_layout)
	_show_list()

# ──────────────────────────────────────────────
#  문제 목록
# ──────────────────────────────────────────────
func _build_list_view() -> void:
	list_view = VBoxContainer.new()
	list_view.mouse_filter = MOUSE_FILTER_IGNORE
	list_view.set_anchors_preset(PRESET_FULL_RECT)
	list_view.offset_left   =  40
	list_view.offset_right  = -40
	list_view.offset_top    =  14
	list_view.offset_bottom = -14
	list_view.add_theme_constant_override("separation", 12)
	area.add_child(list_view)

	# 머리줄: 타이틀로 / 모드 이름 / 빈칸(이름을 화면 가운데에)
	var head := HBoxContainer.new()
	list_view.add_child(head)
	var back := _make_button("TITLE_BUTTON", "home", _on_title_pressed)
	head.add_child(back)
	var name_lbl := _make_label(30, Color.WHITE)
	name_lbl.text = tr("PUZZLE_MODE")
	name_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(name_lbl)
	var balance := Control.new()
	balance.custom_minimum_size.x = back.custom_minimum_size.x
	head.add_child(balance)

	var grid := GridContainer.new()
	grid.columns = LIST_COLUMNS
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	list_view.add_child(grid)
	for i in PuzzleData.LIST.size():
		var card := Button.new()
		card.text = "%02d\n%s" % [i + 1, _title_of(i)]
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", 20)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.size_flags_vertical   = SIZE_EXPAND_FILL
		card.pressed.connect(_start.bind(i))
		var check := TextureRect.new()
		check.name = "Check"
		check.texture = UiIcons.tex("check")
		check.expand_mode  = TextureRect.EXPAND_IGNORE_SIZE
		check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		check.mouse_filter = MOUSE_FILTER_IGNORE
		check.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
		check.offset_left   = -38
		check.offset_right  = -12
		check.offset_top    =  12
		check.offset_bottom =  38
		card.add_child(check)
		grid.add_child(card)
		cards.append(card)

func _show_list() -> void:
	state = State.LIST
	list_view.visible = true
	play_view.visible = false
	field.visible     = false
	# 첫 미완료 문제를 강조하고 기본 포커스로 (모두 완료면 첫 문제에 포커스만)
	var next := -1
	for i in cards.size():
		var done: bool = PuzzleData.LIST[i]["id"] in GameSession.puzzles_done
		if not done and next < 0:
			next = i
		cards[i].get_node("Check").visible = done
		cards[i].theme_type_variation = &"PrimaryButton" if i == next else &"LowButton"
	cards[maxi(next, 0)].grab_focus(true)
	_layout()

# ──────────────────────────────────────────────
#  풀이 화면
# ──────────────────────────────────────────────
func _build_play_view() -> void:
	play_view = Control.new()
	play_view.mouse_filter = MOUSE_FILTER_IGNORE
	play_view.set_anchors_preset(PRESET_FULL_RECT)
	area.add_child(play_view)

	var head := VBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.set_anchors_preset(PRESET_TOP_WIDE)
	head.offset_top = 10
	head.add_theme_constant_override("separation", 2)
	play_view.add_child(head)
	title_lbl  = _make_label(16, COLOR_SUB)
	head_lbl   = _make_label(24, COLOR_GOAL)
	detail_lbl = _make_label(19, Color.WHITE)
	for lbl in [title_lbl, head_lbl, detail_lbl]:
		head.add_child(lbl)

	basket = TextureRect.new()
	basket.texture = BASKET_TEX
	basket.expand_mode  = TextureRect.EXPAND_IGNORE_SIZE
	basket.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	basket.mouse_filter = MOUSE_FILTER_IGNORE
	play_view.add_child(basket)

	footer = HBoxContainer.new()
	footer.mouse_filter = MOUSE_FILTER_IGNORE
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.set_anchors_preset(PRESET_BOTTOM_WIDE)
	footer.offset_top    = -FOOTER_H + 8
	footer.offset_bottom = -12
	footer.add_theme_constant_override("separation", 14)
	play_view.add_child(footer)

## 처음 시작·다시 풀기·다음 문제 공통: 같은 배치, 0개, 전체 횟수로
func _start(i: int) -> void:
	var p: Dictionary = PuzzleData.LIST[i]
	index     = i
	harvested = 0
	used      = 0
	state     = State.PLAYING
	var numbers: Array[int] = []
	numbers.assign(p["numbers"])
	field.setup_numbers(numbers, p["cols"], p["rows"])
	list_view.visible = false
	play_view.visible = true
	field.visible     = true
	title_lbl.text = "%02d · %s" % [i + 1, _title_of(i)]
	_refresh_play()
	_layout()

func _on_apples_removed(count: int, world_pos: Vector2) -> void:
	harvested += count
	used      += 1
	SumChip.popup(self, "+" + str(count), world_pos)
	sfx_match.play()
	# 마지막 횟수에 목표를 채우면 성공이 우선
	var p: Dictionary = PuzzleData.LIST[index]
	if harvested >= p["target"]:
		state = State.WON
		GameSession.complete_puzzle(p["id"])
	elif used >= p["limit"]:
		state = State.NO_TURNS
	elif field.find_valid_move().is_empty():
		state = State.NO_MOVES
	_refresh_play()

## 상단 문구와 하단 버튼을 현재 상태로 갱신
func _refresh_play() -> void:
	var p: Dictionary = PuzzleData.LIST[index]
	var all: bool = p["target"] == p["numbers"].size()
	var retry_key := "PUZZLE_RETRY"
	var last := index == PuzzleData.LIST.size() - 1
	match state:
		State.PLAYING:
			head_lbl.text   = tr("PUZZLE_GOAL_ALL" if all else "PUZZLE_GOAL").format({"n": p["target"], "k": p["limit"]})
			detail_lbl.text = tr("PUZZLE_PROGRESS").format({"n": harvested, "k": p["limit"] - used})
		State.WON:
			head_lbl.text   = tr("PUZZLE_WON")
			detail_lbl.text = tr("PUZZLE_WON_ALL_DETAIL" if all else "PUZZLE_WON_DETAIL").format({"n": harvested, "k": used})
		_:
			head_lbl.text   = tr("PUZZLE_NO_TURNS" if state == State.NO_TURNS else "END_NO_MOVES")
			detail_lbl.text = tr("PUZZLE_FAIL_DETAIL").format({"n": harvested, "t": p["target"]})
			retry_key = "PUZZLE_RETRY_SAME"
	head_lbl.add_theme_color_override("font_color",
		COLOR_GOAL if state == State.PLAYING else (COLOR_WIN if state == State.WON else COLOR_FAIL))
	basket.visible = state == State.WON and field.active_count() == 0   # 빈 보드 자리

	for c in footer.get_children():
		footer.remove_child(c)
		c.queue_free()
	var failed := state == State.NO_TURNS or state == State.NO_MOVES
	if state == State.WON and not last:
		_add_footer("PUZZLE_NEXT", "berry", _start.bind(index + 1), true)
	if state == State.WON and last:
		_add_footer("PUZZLE_LIST", "rules", _show_list, true)
		_add_footer(retry_key, "replay", _start.bind(index))
	else:
		_add_footer(retry_key, "replay", _start.bind(index), failed)
		_add_footer("PUZZLE_LIST", "rules", _show_list)
	if state != State.PLAYING:
		footer.get_child(0).grab_focus(true)

func _add_footer(key: String, icon_name: String, handler: Callable, primary: bool = false) -> void:
	footer.add_child(_make_button(key, icon_name, handler, primary))

# ──────────────────────────────────────────────
#  배치 — 배너·화면 크기에 맞춰 보드를 헤더와 버튼 사이 가운데에
# ──────────────────────────────────────────────
func _layout() -> void:
	area.offset_bottom = -AdManager.get_banner_vp_height()
	var p: Dictionary = PuzzleData.LIST[index]
	var cells: Vector2 = Vector2(p["cols"], p["rows"]) * field.APPLE_SIZE
	var free := Rect2(0, HEADER_H, size.x, size.y + area.offset_bottom - HEADER_H - FOOTER_H)
	var s := minf(MAX_SCALE, minf(free.size.x * 0.9 / cells.x, free.size.y / cells.y))
	field.scale    = Vector2.ONE * s
	field.position = free.get_center() - cells * s / 2.0
	basket.size     = Vector2.ONE * minf(180.0, free.size.y)
	basket.position = free.get_center() - basket.size / 2.0

# ──────────────────────────────────────────────
#  공용
# ──────────────────────────────────────────────
func _title_of(i: int) -> String:
	return tr("PUZZLE_" + String(PuzzleData.LIST[i]["id"]).to_upper())

func _make_label(font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl

func _make_button(key: String, icon_name: String, handler: Callable, primary: bool = false) -> Button:
	var btn := Button.new()
	btn.text = tr(key)
	btn.theme_type_variation = &"PrimaryButton" if primary else &"LowButton"
	btn.custom_minimum_size = Vector2(200, 48)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(handler)
	UiIcons.apply(btn, icon_name)
	return btn

func _on_selection_changed(total: int, count: int, screen_pos: Vector2) -> void:
	sum_chip.show_sum(total, count, screen_pos, SumChip.safe_rect_for(get_viewport()))

func _on_title_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/Title.tscn")
