extends Node

signal score_changed(score: int)
signal score_popup(amount: int, world_pos: Vector2)
signal time_updated(remaining: float)
signal game_over
signal difficulty_changed(level: int)
signal started   # 튜토리얼 대기(READY) → 타이머 시작(PLAYING)

# READY  = 입력 가능, 타이머 정지 (첫 판 튜토리얼)
# PAUSED = 설정창 등으로 일시정지 — 들어오기 전 상태로만 복귀
# OVER   = 한 판의 종료가 확정됨. 다시 PLAYING 으로 돌아가지 않음
enum State { READY, PLAYING, PAUSED, OVER }
enum EndReason { TIME_UP, NO_MOVES, CLEARED }

const GAME_TIME := 120.0

var state:               State     = State.READY
var _state_before_pause: State     = State.READY
var end_reason:          EndReason = EndReason.TIME_UP
var score:               int       = 0
var time_bonus:          int       = 0   # 완벽 클리어 시 남은 초
var time_left:           float     = GAME_TIME
var current_difficulty:  int       = 0   # 이번 보드 난이도 (0=미계산, 1~5=결과)
var tutorial_active:     bool      = false
var result:              Dictionary = {} # GameSession.record_game() 결과 (게임오버 패널용)

# ── 이번 게임 통계 ─────────────────────────────
var strawberries_removed: int = 0   # 제거된 딸기 총 개수
var groups_cleared:       int = 0   # 성공한 선택 횟수 (합=10 달성 횟수)
var best_single_clear:    int = 0   # 한 번에 가장 많이 지운 딸기 수
var big_clears:           int = 0   # 한 번에 5개 이상 지운 횟수

@onready var field: Node2D = get_node("../Field")

# 오디오 플레이어
@onready var bgm_player:       AudioStreamPlayer = get_node("../BgmPlayer")
@onready var sfx_match:        AudioStreamPlayer = get_node("../SfxMatch")
@onready var sfx_game_over:    AudioStreamPlayer = get_node("../SfxGameOver")

func _ready() -> void:
	field.apples_removed.connect(_on_apples_removed)
	field.difficulty_calculated.connect(_on_difficulty_calculated)

func accepts_input() -> bool:
	return state == State.READY or state == State.PLAYING

func start_game() -> void:
	score                = 0
	time_bonus           = 0
	time_left            = GAME_TIME
	strawberries_removed = 0
	groups_cleared       = 0
	best_single_clear    = 0
	big_clears           = 0
	# 첫 플레이 안내(타이머 정지 + 정답 강조)는 일반 모드만. 일일 기록판은 누구나 120초·강조 없음
	tutorial_active      = not GameSession.tutorial_done and GameSession.mode == GameSession.Mode.NORMAL
	state                = State.READY if tutorial_active else State.PLAYING
	score_changed.emit(score)
	time_updated.emit(time_left)

	if tutorial_active:
		field.show_hint(field.find_valid_move())

	# BGM 시작
	if bgm_player and not bgm_player.playing:
		bgm_player.play()

	# 시작부터 가능한 수가 없으면(주입 보드 등) 튜토리얼 대기에 갇히지 않게 바로 종료
	if field.find_valid_move().is_empty():
		_end_game(EndReason.NO_MOVES)

func pause_game() -> void:
	if accepts_input():
		_state_before_pause = state
		state = State.PAUSED

func resume_game() -> void:
	if state == State.PAUSED:
		state = _state_before_pause

func _process(delta: float) -> void:
	if state != State.PLAYING:
		return
	time_left -= delta
	time_updated.emit(time_left)
	if time_left <= 0.0:
		time_left = 0.0
		_end_game(EndReason.TIME_UP)

func _end_game(reason: EndReason) -> void:
	if state == State.OVER:
		return
	state      = State.OVER
	end_reason = reason
	field.clear_hint()

	if reason == EndReason.CLEARED:
		time_bonus = ceili(time_left)
		score += time_bonus
		score_changed.emit(score)

	# BGM 정지
	if bgm_player:
		bgm_player.stop()

	# 게임오버 사운드
	if sfx_game_over:
		sfx_game_over.play()

	result = GameSession.record_game(score, current_difficulty, strawberries_removed, groups_cleared, big_clears)

	# Google Play Games Services 보고 — 연습 모드는 제외
	var gpgs := get_node_or_null("/root/GPGSManager")
	if gpgs and GameSession.is_ranked():
		gpgs.on_game_over(score, strawberries_removed, best_single_clear)

	game_over.emit()

func _on_difficulty_calculated(level: int) -> void:
	current_difficulty = level
	difficulty_changed.emit(level)

func _on_apples_removed(count: int, world_pos: Vector2) -> void:
	score                += count
	strawberries_removed += count
	groups_cleared       += 1
	if count > best_single_clear:
		best_single_clear = count
	if count >= 5:
		big_clears += 1
	score_changed.emit(score)
	score_popup.emit(count, world_pos)

	# 매치 사운드
	if sfx_match:
		sfx_match.play()

	GameSession.complete_tutorial()   # 어느 모드든 첫 제거 = 규칙을 익힘 (이미 완료면 무시)

	# 튜토리얼: 첫 제거 순간 타이머 시작
	if state == State.READY:
		tutorial_active = false
		state = State.PLAYING
		started.emit()

	# 더 지울 수 없으면 타이머를 기다리지 않고 종료
	if field.active_count() == 0:
		_end_game(EndReason.CLEARED)
	elif field.find_valid_move().is_empty():
		_end_game(EndReason.NO_MOVES)
