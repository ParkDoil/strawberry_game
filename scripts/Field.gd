extends Node2D

# ── 상수 ─────────────────────────────────────────────
const COLS       := 17
const ROWS       := 10
const APPLE_SIZE := 50

const APPLE_SCENE := preload("res://scenes/Apple.tscn")

# ── 변수 ─────────────────────────────────────────────
signal apples_removed(count: int, world_pos: Vector2)
signal difficulty_calculated(level: int)

var grid:            Array[Array] = []
var drag_start:      Vector2      = Vector2.ZERO
var is_dragging:     bool         = false
var selected_apples: Array        = []
var prev_selected:   Array        = []
var difficulty:      int          = 0   # 0=미계산, 1~5=평가 결과

@onready var apple_container: Node2D    = $AppleContainer
@onready var selection_box:   ColorRect = $SelectionBox
@onready var gm:              Node      = get_node("../GameManager")

var sum_label:  Label       # 드래그 중 현재 합 표시
var hint_box:   ColorRect   # 튜토리얼/힌트 강조 박스
var _hint_tween: Tween

# ── 진입점 ───────────────────────────────────────────
func _ready() -> void:
	_build_overlays()
	if GameSession.board_seed == 0:   # 에디터에서 Main 씬을 바로 실행한 경우
		GameSession.board_seed = randi() + 1
	generate_field(GameSession.board_seed)

func _build_overlays() -> void:
	sum_label = Label.new()
	sum_label.visible = false
	sum_label.z_index = 20
	sum_label.add_theme_font_size_override("font_size", 28)
	sum_label.add_theme_color_override("font_outline_color", Color.BLACK)
	sum_label.add_theme_constant_override("outline_size", 6)
	sum_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sum_label)

	hint_box = ColorRect.new()
	hint_box.visible = false
	hint_box.z_index = 10
	hint_box.color = Color(1.0, 0.9, 0.2, 0.45)
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint_box)

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  1. 숫자 배열 생성 (합이 반드시 10의 배수)
#  같은 시드 → 같은 보드 (오늘의 퍼즐 / 같은 판 연습)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func _generate_numbers(rng: RandomNumberGenerator) -> Array[int]:
	var numbers: Array[int] = []

	while true:
		numbers.clear()

		for i in range(COLS * ROWS - 1):
			numbers.append(rng.randi_range(1, 9))

		var current_sum: int = 0
		for n in numbers:
			current_sum += n

		var remainder:  int = current_sum % 10
		var last_value: int = (10 - remainder) % 10

		if last_value == 0:
			last_value = 10
		if last_value < 1 or last_value > 9:
			continue

		numbers.append(last_value)
		# Array.shuffle() 는 전역 난수를 써서 시드 고정이 안 됨 → Fisher-Yates
		for i in range(numbers.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := numbers[i]
			numbers[i] = numbers[j]
			numbers[j] = tmp
		break

	return numbers

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  2. 필드 생성
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func generate_field(board_seed: int) -> void:
	for child in apple_container.get_children():
		child.queue_free()
	grid.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = board_seed
	var numbers: Array[int] = _generate_numbers(rng)

	for row in range(ROWS):
		grid.append([])
		for col in range(COLS):
			var index:  int = row * COLS + col
			var number: int = numbers[index]

			var apple = APPLE_SCENE.instantiate()
			apple_container.add_child(apple)
			apple.position = Vector2(col * APPLE_SIZE, row * APPLE_SIZE)
			apple.init(number, row, col)
			grid[row].append(apple)

	# 보드 난이도 평가 (1 ~ 5)
	difficulty = _evaluate_difficulty(numbers)
	emit_signal("difficulty_calculated", difficulty)

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  2-1. 난이도 평가 (1=매우 쉬움 ~ 5=매우 어려움)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func _evaluate_difficulty(numbers: Array[int]) -> int:
	# 1) 총합 점수 — 합이 클수록 제거 여지가 많아 쉬움
	var total_sum: int = 0
	for n in numbers:
		total_sum += n
	# 실측 범위 ≈ 780 ~ 910 (10,000개 보드 시뮬 기반)
	# 정규화: 780 이하=1.0(어려움), 910 이상=0.0(쉬움)
	var sum_score: float = clamp((910.0 - total_sum) / 130.0, 0.0, 1.0)

	# 2) "10이 되는 인접 조합" 밀도 — 많을수록 쉬움
	var rect_count: int = _count_sum10_rects(numbers)
	# 실측 범위 ≈ 25 ~ 50
	# 정규화: 25 이하=1.0(어려움), 50 이상=0.0(쉬움)
	var rect_score: float = clamp((50.0 - rect_count) / 25.0, 0.0, 1.0)

	# 3) 숫자 분포 점수 — 5의 개수와 극단(1,9) 편중도
	var dist_score: float = _calc_distribution_score(numbers)

	# 가중 합산 (합계 40% + 인접조합 40% + 분포 20%)
	var raw: float = sum_score * 0.4 + rect_score * 0.4 + dist_score * 0.2

	# 0.0 ~ 1.0 → 1 ~ 5 별 등급
	# 10,000개 보드 시뮬레이션 기반 분위수로 튜닝 → 각 등급 약 20% 분포
	if raw < 0.30:
		return 1
	elif raw < 0.38:
		return 2
	elif raw < 0.44:
		return 3
	elif raw < 0.52:
		return 4
	else:
		return 5

# 보드 안 1x2 / 2x1 / 2x2 직사각형 중 합이 10인 조합의 개수
func _count_sum10_rects(numbers: Array[int]) -> int:
	var count: int = 0
	# 가로 1x2
	for r in range(ROWS):
		for c in range(COLS - 1):
			var a: int = numbers[r * COLS + c]
			var b: int = numbers[r * COLS + c + 1]
			if a + b == 10:
				count += 1
	# 세로 2x1
	for r in range(ROWS - 1):
		for c in range(COLS):
			var a: int = numbers[r * COLS + c]
			var b: int = numbers[(r + 1) * COLS + c]
			if a + b == 10:
				count += 1
	# 2x2
	for r in range(ROWS - 1):
		for c in range(COLS - 1):
			var s: int = (
				numbers[r * COLS + c] +
				numbers[r * COLS + c + 1] +
				numbers[(r + 1) * COLS + c] +
				numbers[(r + 1) * COLS + c + 1]
			)
			if s == 10:
				count += 1
	return count

# 숫자 분포 평가 — 0.0(쉬움) ~ 1.0(어려움)
func _calc_distribution_score(numbers: Array[int]) -> float:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]  # idx 1..9 사용
	for n in numbers:
		counts[n] += 1

	var total: int = numbers.size()
	var five_ratio:  float = float(counts[5]) / float(total)
	var small_ratio: float = float(counts[1] + counts[2] + counts[3]) / float(total)
	var large_ratio: float = float(counts[8] + counts[9]) / float(total)

	# 5 비율이 높으면 쉬움 (5+5 페어 증가)
	# 이상적 five_ratio ≈ 1/9 ≈ 0.111
	var five_term: float = clamp(1.0 - (five_ratio / 0.111), 0.0, 1.0)

	# 작은 수 비율이 너무 높으면 10 만들기 어려움 (1+1+1+…)
	# 이상적 small_ratio ≈ 3/9 ≈ 0.333
	var small_term: float = clamp((small_ratio - 0.333) * 3.0, 0.0, 1.0)

	# 큰 수 비율이 너무 높으면 조합 유연성 ↓
	# 이상적 large_ratio ≈ 2/9 ≈ 0.222
	var large_term: float = clamp((large_ratio - 0.222) * 3.0, 0.0, 1.0)

	return clamp((five_term + small_term + large_term) / 3.0, 0.0, 1.0)

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  3. 유틸 — 영역 안의 활성 사과 목록 반환
#  TextureButton 은 Control 상속 → Node2D 캐스팅 불가
#  Control 로 캐스팅 후 position 접근, 결과는 원본 참조로 저장
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func get_apples_in_rect(rect: Rect2) -> Array:
	var result: Array = []
	for row in range(ROWS):
		for col in range(COLS):
			var apple = grid[row][col]
			if apple == null:
				continue
			var apple_control := apple as Control
			if apple_control == null or not apple_control.is_active():
				continue
			var center: Vector2 = apple_control.position + Vector2(APPLE_SIZE, APPLE_SIZE) * 0.5
			if rect.has_point(center):
				result.append(apple)
	return result

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  4. 유틸 — 합 계산
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func calc_sum(apples: Array) -> int:
	var total: int = 0
	for apple in apples:
		total += apple.number
	return total

func active_count() -> int:
	var n := 0
	for row in grid:
		for apple in row:
			if apple != null:
				n += 1
	return n

## 남은 딸기 중 합이 10인 직사각형 하나(면적 최소)를 찾아 그 딸기들을 반환. 없으면 [].
## 2D 누적합 + 오른쪽 확장 시 합이 줄지 않으므로 10 초과면 끊음 → 17x10 에서 수천 회.
func find_valid_move() -> Array:
	var w := COLS + 1
	var ps := PackedInt32Array()
	ps.resize((ROWS + 1) * w)
	for r in range(ROWS):
		for c in range(COLS):
			var apple = grid[r][c]
			var v: int = apple.number if apple != null else 0
			ps[(r + 1) * w + c + 1] = v + ps[r * w + c + 1] + ps[(r + 1) * w + c] - ps[r * w + c]

	var best: Array = []
	var best_area := ROWS * COLS + 1
	for r1 in range(ROWS):
		for r2 in range(r1, ROWS):
			for c1 in range(COLS):
				for c2 in range(c1, COLS):
					var s := ps[(r2 + 1) * w + c2 + 1] - ps[r1 * w + c2 + 1] - ps[(r2 + 1) * w + c1] + ps[r1 * w + c1]
					if s > 10:
						break
					if s == 10:
						var area := (r2 - r1 + 1) * (c2 - c1 + 1)
						if area < best_area:
							best_area = area
							best = [r1, c1, r2, c2]
						break

	var result: Array = []
	if best.is_empty():
		return result
	for r in range(best[0], best[2] + 1):
		for c in range(best[1], best[3] + 1):
			if grid[r][c] != null:
				result.append(grid[r][c])
	return result

## 딸기 묶음을 노란 박스로 깜빡이며 강조 (튜토리얼 / 광고 힌트)
func show_hint(apples: Array) -> void:
	clear_hint()
	if apples.is_empty():
		return
	var min_rc := Vector2i(COLS, ROWS)
	var max_rc := Vector2i(-1, -1)
	for apple in apples:
		min_rc = Vector2i(mini(min_rc.x, apple.grid_col), mini(min_rc.y, apple.grid_row))
		max_rc = Vector2i(maxi(max_rc.x, apple.grid_col), maxi(max_rc.y, apple.grid_row))
	hint_box.position = Vector2(min_rc) * APPLE_SIZE
	hint_box.size     = Vector2(max_rc - min_rc + Vector2i.ONE) * APPLE_SIZE
	hint_box.modulate.a = 1.0
	hint_box.visible  = true
	_hint_tween = create_tween().set_loops()
	_hint_tween.tween_property(hint_box, "modulate:a", 0.25, 0.5)
	_hint_tween.tween_property(hint_box, "modulate:a", 1.0, 0.5)

func clear_hint() -> void:
	if _hint_tween:
		_hint_tween.kill()
		_hint_tween = null
	if hint_box:
		hint_box.visible = false

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  5. 사과 제거
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func remove_apples(apples: Array) -> int:
	for apple in apples:
		grid[apple.grid_row][apple.grid_col] = null
		apple.set_state(apple.State.REMOVED)
	return apples.size()

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  6. 마우스 입력 처리
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
func _input(event: InputEvent) -> void:
	# 일시정지·게임 종료 시 입력 무시
	if not gm.accepts_input():
		# 드래그 중이었다면 상태 초기화
		if is_dragging:
			is_dragging           = false
			selection_box.visible = false
			sum_label.visible     = false
			for apple in prev_selected:
				if apple != null and apple.is_active():
					apple.set_state(apple.State.NORMAL)
			selected_apples.clear()
			prev_selected.clear()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_drag_start(get_local_mouse_position())
			else:
				_on_drag_end()

	elif event is InputEventMouseMotion and is_dragging:
		_on_drag_update(get_local_mouse_position())

# ── 드래그 시작 ──────────────────────────────────────
func _on_drag_start(pos: Vector2) -> void:
	# 이전 드래그 잔상 초기화
	for apple in prev_selected:
		if apple != null and apple.is_active():
			apple.set_state(apple.State.NORMAL)
	prev_selected.clear()
	selected_apples.clear()

	# selection_box 완전 초기화 (이전 위치·크기 제거)
	# visible 은 _on_drag_update 에서 실제 움직임이 있을 때만 켬
	selection_box.visible  = false
	selection_box.size     = Vector2.ZERO
	selection_box.position = Vector2.ZERO

	drag_start  = pos
	is_dragging = true

# ── 드래그 중 ────────────────────────────────────────
func _on_drag_update(pos: Vector2) -> void:
	var rect := Rect2(drag_start, pos - drag_start).abs()

	# 최소 4px 이상 움직였을 때만 박스 표시 (단순 클릭과 구분)
	selection_box.visible  = rect.size.x > 4 or rect.size.y > 4
	selection_box.position = rect.position
	selection_box.size     = rect.size

	# 이전 선택 초기화
	for apple in prev_selected:
		if apple != null and apple.is_active():
			apple.set_state(apple.State.NORMAL)

	selected_apples = get_apples_in_rect(rect)
	var total: int  = calc_sum(selected_apples)
	var is_valid    := total == 10

	for apple in selected_apples:
		var state = apple.State.SELECTED_VALID if is_valid else apple.State.SELECTED_INVALID
		apple.set_state(state)

	selection_box.color = Color(1, 0.2, 0.2, 0.2) if is_valid else Color(0.2, 0.5, 1, 0.2)
	prev_selected       = selected_apples.duplicate()

	# 현재 합 — 손가락에 가리지 않게 우상단에 표시
	sum_label.visible  = selection_box.visible and not selected_apples.is_empty()
	sum_label.text     = str(total)
	sum_label.position = pos + Vector2(18, -48)
	sum_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35) if is_valid else Color.WHITE)

# ── 드래그 종료 ──────────────────────────────────────
func _on_drag_end() -> void:
	is_dragging           = false
	selection_box.visible = false
	sum_label.visible     = false

	var total: int = calc_sum(selected_apples)

	if total == 10 and selected_apples.size() > 0:
		# 제거 전에 중심 좌표 계산 (로컬 → 월드)
		var local_center := Vector2.ZERO
		for apple in selected_apples:
			var ac := apple as Control
			local_center += ac.position + Vector2(APPLE_SIZE * 0.5, APPLE_SIZE * 0.5)
		local_center /= selected_apples.size()
		var world_center := to_global(local_center)

		var count := remove_apples(selected_apples)
		clear_hint()
		emit_signal("apples_removed", count, world_center)
	else:
		for apple in selected_apples:
			if apple != null and apple.is_active():
				apple.set_state(apple.State.NORMAL)

	selected_apples.clear()
	prev_selected.clear()
