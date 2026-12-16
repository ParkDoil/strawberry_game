# GameSession.gd — AutoLoad Singleton
# 씬 전환 사이에 이번 판의 모드/보드 시드를 넘기고, 기록·주간 미션을 저장합니다.
# 저장 파일은 AppSettings와 같은 save_data.cfg의 [Records] 섹션입니다.

extends Node

enum Mode { NORMAL, DAILY, PRACTICE }

const SAVE_PATH  := "user://save_data.cfg"
const SECTION    := "Records"
const MAIN_SCENE := "res://scenes/Main.tscn"
const RECENT_MAX := 5

# 주간 미션 풀 — 주차 번호로 순환 (번역 키의 %d 에 goal 이 들어감)
const MISSIONS := [
	{"key": "MISSION_GAMES",       "goal": 10},
	{"key": "MISSION_REMOVED",     "goal": 500},
	{"key": "MISSION_BIG_CLEAR",   "goal": 5},
	{"key": "MISSION_HARD_GROUPS", "goal": 30},
	{"key": "MISSION_SCORE_100",   "goal": 3},
	{"key": "MISSION_DAILY",       "goal": 3},
]

# ── 이번 판 ─────────────────────────────────────
var mode: Mode = Mode.NORMAL
var board_seed: int = 0   # 0 = Field 가 새 랜덤 시드를 정함

# ── 같은 판 비교 (저장하지 않음 — 앱이 켜져 있는 동안만) ──
var compare_seed:  int = 0    # 비교 기준 보드
var compare_score: int = -1   # 그 보드의 직전 완료 점수 (-1 = 없음)

# ── 저장 기록 ───────────────────────────────────
var best_score:       int   = 0
var best_by_diff:     Array = [0, 0, 0, 0, 0, 0]   # idx 1~5 = 보드 별 등급
var recent:           Array = []                   # 최근 점수, 최신이 앞
var daily_date:       int   = 0                    # 첫 도전을 시작한 날 (YYYYMMDD)
var daily_score:      int   = -1                   # 그날 첫 도전 점수 (-1 = 끝까지 안 함)
var tutorial_done:    bool  = false
var mission_week:     int   = -1
var mission_progress: int   = 0
var puzzles_done:     Array = []                   # 완료한 수확 퍼즐 id (PuzzleData)

func _ready() -> void:
	_load()
	_roll_mission_week()

# ──────────────────────────────────────────────
#  판 시작
# ──────────────────────────────────────────────
func start(new_mode: Mode, new_seed: int = 0) -> void:
	mode = new_mode
	board_seed = new_seed if new_seed != 0 else randi() + 1
	if mode != Mode.PRACTICE:
		clear_compare()
	if mode == Mode.DAILY:
		# 첫 도전은 시작 시점에 소모 — 보드를 보고 나가서 다시 받는 것을 막음
		daily_date  = today_key()
		daily_score = -1
		_save()
	get_tree().change_scene_to_file(MAIN_SCENE)

## 오늘의 퍼즐: 오늘 첫 도전이면 기록 모드, 이미 했으면 같은 보드로 연습
func start_daily() -> void:
	start(Mode.PRACTICE if is_daily_played() else Mode.DAILY, today_key())

## 방금 보드를 연습 모드로 다시.
## prev_score >= 0: 방금 끝낸 점수를 비교 기준으로 (결과창 "같은 판 연습")
## prev_score <  0: 끝내지 않은 판 (설정 "다시 시작") — 같은 보드면 기준 유지, 아니면 초기화
func replay(prev_score: int = -1) -> void:
	if prev_score >= 0:
		compare_seed  = board_seed
		compare_score = prev_score
	elif compare_seed != board_seed:
		clear_compare()
	start(Mode.PRACTICE, board_seed)

func clear_compare() -> void:
	compare_seed  = 0
	compare_score = -1

## 설정창의 "다시 시작": 일반 게임은 새 보드, 오늘의 퍼즐/연습은 같은 보드 연습
func restart() -> void:
	if mode == Mode.NORMAL:
		start(Mode.NORMAL)
	else:
		replay()

func is_ranked() -> bool:
	return mode != Mode.PRACTICE

func is_daily_played() -> bool:
	return daily_date == today_key()

func complete_tutorial() -> void:
	if tutorial_done:
		return
	tutorial_done = true
	_save()

## 수확 퍼즐 완료. 반복 완료는 한 번으로 취급하고, 이후 실패해도 지우지 않는다.
func complete_puzzle(id: String) -> void:
	if id in puzzles_done:
		return
	puzzles_done.append(id)
	_save()

# ──────────────────────────────────────────────
#  결과 기록 — 연습 모드는 아무것도 저장하지 않음
# ──────────────────────────────────────────────
func record_game(score: int, difficulty: int, removed: int, groups: int, big_clears: int) -> Dictionary:
	var r := {"ranked": is_ranked(), "new_best": false, "new_diff_best": false, "mission_done": false}
	if not is_ranked():
		return r

	if score > best_score:
		best_score = score
		r.new_best = true
	if difficulty >= 1 and difficulty <= 5 and score > best_by_diff[difficulty]:
		best_by_diff[difficulty] = score
		r.new_diff_best = true

	recent.push_front(score)
	while recent.size() > RECENT_MAX:
		recent.pop_back()

	if mode == Mode.DAILY:
		daily_score = score

	_roll_mission_week()
	var goal: int = mission()["goal"]
	var was_done := mission_progress >= goal
	mission_progress += _mission_gain(score, difficulty, removed, groups, big_clears)
	r.mission_done = not was_done and mission_progress >= goal

	_save()
	return r

# ──────────────────────────────────────────────
#  주간 미션
# ──────────────────────────────────────────────
func mission() -> Dictionary:
	return MISSIONS[posmod(_week_key(), MISSIONS.size())]

func mission_text() -> String:
	_roll_mission_week()
	var m := mission()
	var goal: int = m["goal"]
	var s := tr("MISSION_LABEL") + ": " + (tr(m["key"]) % goal) + " (%d/%d)" % [mini(mission_progress, goal), goal]
	if mission_progress >= goal:
		s += " " + tr("MISSION_DONE")
	return s

func _mission_gain(score: int, difficulty: int, removed: int, groups: int, big_clears: int) -> int:
	match mission()["key"]:
		"MISSION_GAMES":       return 1
		"MISSION_REMOVED":     return removed
		"MISSION_BIG_CLEAR":   return big_clears
		"MISSION_HARD_GROUPS": return groups if difficulty >= 4 else 0
		"MISSION_SCORE_100":   return 1 if score >= 100 else 0
		"MISSION_DAILY":       return 1 if mode == Mode.DAILY else 0
	return 0

func _roll_mission_week() -> void:
	var wk := _week_key()
	if wk == mission_week:
		return
	mission_week     = wk
	mission_progress = 0
	_save()

# ──────────────────────────────────────────────
#  날짜 (기기 현지 시간 기준)
# ──────────────────────────────────────────────
static func today_key() -> int:
	var d := Time.get_date_dict_from_system()
	return d.year * 10000 + d.month * 100 + d.day

## 월요일 시작 주차 번호. 1970-01-01 은 목요일이므로 +3일 보정.
static func _week_key() -> int:
	var bias_min: int = Time.get_time_zone_from_system().get("bias", 0)
	var days := floori((Time.get_unix_time_from_system() + bias_min * 60) / 86400.0)
	return floori((days + 3) / 7.0)

# ──────────────────────────────────────────────
#  Load / Save
# ──────────────────────────────────────────────
func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	best_score       = cfg.get_value(SECTION, "best_score", 0)
	best_by_diff     = cfg.get_value(SECTION, "best_by_diff", best_by_diff)
	recent           = cfg.get_value(SECTION, "recent", [])
	daily_date       = cfg.get_value(SECTION, "daily_date", 0)
	daily_score      = cfg.get_value(SECTION, "daily_score", -1)
	tutorial_done    = cfg.get_value(SECTION, "tutorial_done", best_score > 0)  # 기존 유저는 튜토리얼 생략
	mission_week     = cfg.get_value(SECTION, "mission_week", -1)
	mission_progress = cfg.get_value(SECTION, "mission_progress", 0)
	puzzles_done     = cfg.get_value(SECTION, "puzzles_done", [])
	if best_by_diff.size() != 6:
		best_by_diff = [0, 0, 0, 0, 0, 0]

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)   # 기존 데이터(Settings 섹션 등) 유지
	cfg.set_value(SECTION, "best_score",       best_score)
	cfg.set_value(SECTION, "best_by_diff",     best_by_diff)
	cfg.set_value(SECTION, "recent",           recent)
	cfg.set_value(SECTION, "daily_date",       daily_date)
	cfg.set_value(SECTION, "daily_score",      daily_score)
	cfg.set_value(SECTION, "tutorial_done",    tutorial_done)
	cfg.set_value(SECTION, "mission_week",     mission_week)
	cfg.set_value(SECTION, "mission_progress", mission_progress)
	cfg.set_value(SECTION, "puzzles_done",     puzzles_done)
	cfg.save(SAVE_PATH)
