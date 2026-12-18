extends Node2D
## 숫자 딸기 보드. 크기·숫자·입력 허용 여부를 소유자가 주입한다.
## 본 게임(Main)은 setup_random(), 규칙 레슨(Lesson)은 setup_numbers() 를 쓴다.

# ── 상수 ─────────────────────────────────────────────
const APPLE_SIZE := 50
const DRAG_THRESHOLD := 4.0   # 이보다 작게 움직이면 탭으로 보고 판정하지 않음
const MAX_BOARD_TRIES := 50   # 가능한 수가 없는 보드 재생성 상한 (무한 루프 방어)

const APPLE_SCENE := preload("res://scenes/Apple.tscn")

## 드래그 선택 상태 (SelectionBox · Apple · SumChip 이 같은 값을 씀)
enum SelState { NONE, UNDER, EXACT, OVER }

# ── 시그널 ───────────────────────────────────────────
signal apples_removed(count: int, world_pos: Vector2)
signal difficulty_calculated(level: int)
signal selection_changed(total: int, count: int, screen_pos: Vector2)
signal selection_cleared

# ── 변수 ─────────────────────────────────────────────
var cols: int = 17
var rows: int = 10
var input_gate: Callable = func() -> bool: return true

var grid:            Array[Array] = []
var drag_start:      Vector2      = Vector2.ZERO
var is_dragging:     bool         = false
var selected_apples: Array        = []
var difficulty:      int          = 0   # 0=미계산, 1~5=평가 결과

@onready var apple_container: Node2D  = $AppleContainer
@onready var selection_box:   Control = $SelectionBox

var hint_box:   ColorRect   # 튜토리얼/힌트 강조 박스
var _hint_tween: Tween

# ── 진입점 ───────────────────────────────────────────
func _ready() -> void:
	hint_box = ColorRect.new()
	hint_box.visible = false
	hint_box.z_index = 10
	hint_box.color = Color(1.0, 0.9, 0.2, 0.45)
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint_box)

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  1. 보드 설정
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## 시드로 17x10 보드 생성 + 난이도 평가. 같은 시드 → 같은 보드.
## 처음 배열에 합 10 이 하나도 없으면 같은 rng 를 이어서 다시 생성한다.
## (가능한 수가 있는 시드는 rng 호출 순서가 그대로라 기존 보드가 바뀌지 않음)
func setup_random(board_seed: int) -> void:
	cols = 17
	rows = 10
	var rng := RandomNumberGenerator.new()
	rng.seed = board_seed
	var numbers: Array[int] = _generate_numbers(rng)
	var tries := 1
	while _find_move_rect(PackedInt32Array(numbers), cols, rows).is_empty() and tries < MAX_BOARD_TRIES:
		numbers = _generate_numbers(rng)
		tries += 1
	_build_grid(numbers)

	difficulty = _evaluate_difficulty(numbers)
	difficulty_calculated.emit(difficulty)

## 숫자 배열을 그대로 배치 (레슨·테스트용). 가능 수 검사 / 난이도 평가 없음.
func setup_numbers(numbers: Array[int], c: int, r: int) -> void:
	cols = c
	rows = r
	_build_grid(numbers)

func _build_grid(numbers: Array[int]) -> void:
	clear_hint()
	for child in apple_container.get_children():
		child.queue_free()
	grid.clear()
	for row in range(rows):
		grid.append([])
		for col in range(cols):
			var apple = APPLE_SCENE.instantiate()
			apple_container.add_child(apple)
			apple.position = Vector2(col * APPLE_SIZE, row * APPLE_SIZE)
			apple.init(numbers[row * cols + col], row, col)
			grid[row].append(apple)

# 숫자 배열 생성 (합이 반드시 10의 배수)
func _generate_numbers(rng: RandomNumberGenerator) -> Array[int]:
	var numbers: Array[int] = []

	while true:
		numbers.clear()

		for i in range(cols * rows - 1):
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
#  2. 난이도 평가 (1=매우 쉬움 ~ 5=매우 어려움) — 17x10 기준 튜닝값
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
	for r in range(rows):
		for c in range(cols - 1):
			if numbers[r * cols + c] + numbers[r * cols + c + 1] == 10:
				count += 1
	# 세로 2x1
	for r in range(rows - 1):
		for c in range(cols):
			if numbers[r * cols + c] + numbers[(r + 1) * cols + c] == 10:
				count += 1
	# 2x2
	for r in range(rows - 1):
		for c in range(cols - 1):
			var s: int = (
				numbers[r * cols + c] +
				numbers[r * cols + c + 1] +
				numbers[(r + 1) * cols + c] +
				numbers[(r + 1) * cols + c + 1]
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

	# 5 비율이 높으면 쉬움 (5+5 페어 증가). 이상적 five_ratio ≈ 1/9
	var five_term: float = clamp(1.0 - (five_ratio / 0.111), 0.0, 1.0)
	# 작은 수 비율이 너무 높으면 10 만들기 어려움. 이상적 small_ratio ≈ 3/9
	var small_term: float = clamp((small_ratio - 0.333) * 3.0, 0.0, 1.0)
	# 큰 수 비율이 너무 높으면 조합 유연성 ↓. 이상적 large_ratio ≈ 2/9
	var large_term: float = clamp((large_ratio - 0.222) * 3.0, 0.0, 1.0)

	return clamp((five_term + small_term + large_term) / 3.0, 0.0, 1.0)

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  3. 선택 · 합 계산
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## 사각형 안에 중심이 들어간 활성 딸기. 경계 포함 → 높이·너비 0 인 직선 드래그도 선택됨.
func get_apples_in_rect(rect: Rect2) -> Array:
	var result: Array = []
	for row in range(rows):
		for col in range(cols):
			var apple = grid[row][col]
			if apple == null or not apple.is_active():
				continue
			var center: Vector2 = (apple as Control).position + Vector2(APPLE_SIZE, APPLE_SIZE) * 0.5
			if center.x >= rect.position.x and center.x <= rect.end.x \
					and center.y >= rect.position.y and center.y <= rect.end.y:
				result.append(apple)
	return result

## 딸기 묶음을 감싸는 셀 경계 (Field 로컬 좌표)
func _apples_bounds(apples: Array) -> Rect2:
	var min_rc := Vector2i(cols, rows)
	var max_rc := Vector2i(-1, -1)
	for apple in apples:
		min_rc = Vector2i(mini(min_rc.x, apple.grid_col), mini(min_rc.y, apple.grid_row))
		max_rc = Vector2i(maxi(max_rc.x, apple.grid_col), maxi(max_rc.y, apple.grid_row))
	return Rect2(Vector2(min_rc) * APPLE_SIZE, Vector2(max_rc - min_rc + Vector2i.ONE) * APPLE_SIZE)

func calc_sum(apples: Array) -> int:
	var total: int = 0
	for apple in apples:
		total += apple.number
	return total

static func sel_state_for(total: int, count: int) -> SelState:
	if count == 0:
		return SelState.NONE
	if total == 10:
		return SelState.EXACT
	return SelState.OVER if total > 10 else SelState.UNDER

func active_count() -> int:
	var n := 0
	for row in grid:
		for apple in row:
			if apple != null:
				n += 1
	return n

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  4. 가능한 수 탐색
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## 값 배열(빈칸=0)에서 합 10인 직사각형 하나(면적 최소)를 [r1, c1, r2, c2] 로. 없으면 [].
## 2D 누적합 + 오른쪽 확장 시 합이 줄지 않으므로 10 초과면 끊음 → 17x10 에서 수천 회.
static func _find_move_rect(values: PackedInt32Array, c_count: int, r_count: int) -> Array:
	var w := c_count + 1
	var ps := PackedInt32Array()
	ps.resize((r_count + 1) * w)
	for r in range(r_count):
		for c in range(c_count):
			ps[(r + 1) * w + c + 1] = values[r * c_count + c] + ps[r * w + c + 1] + ps[(r + 1) * w + c] - ps[r * w + c]

	var best: Array = []
	var best_area := r_count * c_count + 1
	for r1 in range(r_count):
		for r2 in range(r1, r_count):
			for c1 in range(c_count):
				for c2 in range(c1, c_count):
					var s := ps[(r2 + 1) * w + c2 + 1] - ps[r1 * w + c2 + 1] - ps[(r2 + 1) * w + c1] + ps[r1 * w + c1]
					if s > 10:
						break
					if s == 10:
						var area := (r2 - r1 + 1) * (c2 - c1 + 1)
						if area < best_area:
							best_area = area
							best = [r1, c1, r2, c2]
						break
	return best

## 남은 딸기 중 합 10 묶음 하나를 딸기 배열로 반환. 없으면 [].
func find_valid_move() -> Array:
	var values := PackedInt32Array()
	values.resize(rows * cols)
	for r in range(rows):
		for c in range(cols):
			var apple = grid[r][c]
			values[r * cols + c] = apple.number if apple != null else 0

	var result: Array = []
	var best := _find_move_rect(values, cols, rows)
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
	var bounds := _apples_bounds(apples)
	hint_box.position = bounds.position
	hint_box.size     = bounds.size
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
#  6. 입력 처리
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## 누름은 GUI 가 처리하지 않은 것만 받는다 → HUD 버튼에서 시작한 누름은 버튼 소유 (보드로 끌어도 선택 안 함).
## 보드·여백 위에는 입력을 막는 Control 이 없어(IGNORE/PASS) 그대로 들어온다.
func _unhandled_input(event: InputEvent) -> void:
	if not input_gate.call():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_on_drag_start(get_local_mouse_position())

## 시작된 드래그의 이동·놓기는 GUI 위를 지나가도 끝까지 받는다.
func _input(event: InputEvent) -> void:
	# 일시정지·게임 종료·레슨 완료 등 입력 차단 시
	if not input_gate.call():
		if is_dragging:
			_cancel_drag()
		return
	if not is_dragging:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_on_drag_end(get_local_mouse_position())

	elif event is InputEventMouseMotion:
		_on_drag_update(get_local_mouse_position())

func _drag_rect(pos: Vector2) -> Rect2:
	return Rect2(drag_start, pos - drag_start).abs()

func _is_tap(rect: Rect2) -> bool:
	return rect.size.x <= DRAG_THRESHOLD and rect.size.y <= DRAG_THRESHOLD

## 이전 선택 표시를 지우고 새 선택을 표시
func _apply_selection(apples: Array, state: SelState) -> void:
	for apple in selected_apples:
		if apple != null and apple.is_active():
			apple.set_state(apple.State.NORMAL)
	selected_apples = apples
	for apple in selected_apples:
		apple.set_state(apple.State.SELECTED, state)

func _cancel_drag() -> void:
	is_dragging = false
	selection_box.visible = false
	_apply_selection([], SelState.NONE)
	selection_cleared.emit()

# ── 드래그 시작 ──────────────────────────────────────
func _on_drag_start(pos: Vector2) -> void:
	_apply_selection([], SelState.NONE)
	# visible 은 실제 움직임이 있을 때만 켬
	selection_box.visible  = false
	selection_box.size     = Vector2.ZERO
	selection_box.position = Vector2.ZERO
	drag_start  = pos
	is_dragging = true

# ── 드래그 중 ────────────────────────────────────────
func _on_drag_update(pos: Vector2) -> void:
	var rect := _drag_rect(pos)
	if _is_tap(rect):
		selection_box.visible = false
		_apply_selection([], SelState.NONE)
		selection_cleared.emit()
		return

	var apples := get_apples_in_rect(rect)
	var total  := calc_sum(apples)
	var state  := sel_state_for(total, apples.size())

	# 선택된 칸이 있으면 그 칸들의 외곽에 맞춰 그림 → 높이 0 직선 드래그도 숫자를 가로지르지 않음
	var box := rect if apples.is_empty() else _apples_bounds(apples).grow(2)
	selection_box.visible  = true
	selection_box.position = box.position
	selection_box.size     = box.size
	selection_box.set_state(state)
	_apply_selection(apples, state)

	if state == SelState.NONE:
		selection_cleared.emit()
	else:
		selection_changed.emit(total, apples.size(), get_global_transform_with_canvas() * pos)

# ── 드래그 종료 — 손을 놓은 위치로 선택을 다시 계산해 판정 ──
func _on_drag_end(pos: Vector2) -> void:
	is_dragging = false
	selection_box.visible = false
	selection_cleared.emit()

	var rect := _drag_rect(pos)
	var apples: Array = [] if _is_tap(rect) else get_apples_in_rect(rect)

	if calc_sum(apples) == 10:
		# 제거 전에 중심 좌표 계산 (로컬 → 월드)
		var local_center := Vector2.ZERO
		for apple in apples:
			local_center += (apple as Control).position + Vector2(APPLE_SIZE, APPLE_SIZE) * 0.5
		local_center /= apples.size()
		var world_center := to_global(local_center)

		_apply_selection(apples, SelState.EXACT)   # 마지막 motion 기준 잔여 표시 정리
		selected_apples = []                        # 제거될 딸기는 NORMAL 로 되돌리지 않음
		var count := remove_apples(apples)
		clear_hint()
		SoundManager.play_harvest(count)
		apples_removed.emit(count, world_center)
	else:
		_apply_selection([], SelState.NONE)
