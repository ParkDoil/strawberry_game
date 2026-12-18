extends CanvasLayer

const SETTINGS_SCENE := preload("res://scenes/Settings.tscn")
const SumChip := preload("res://scripts/SumChip.gd")
const BASKET_TEX := preload("res://assets/harvest_basket.png")
const UiIcons := preload("res://scripts/UiIcons.gd")
const STAR_OFF_ALPHA := 0.25
const RESULT_W     := 400.0
const RESULT_PAD_Y := 16.0
const RESULT_SEP   := 10.0

var difficulty_stars:   HBoxContainer
var timer_icon:         TextureRect
var timer_text:         Label
var score_label:        Label
var timer_bar:          ProgressBar
var fill_style:         StyleBoxFlat
var settings_btn:       Button
var tutorial_label:     Label
var hint_btn:           Button

var game_over_panel:    Panel
var end_title_label:    Label
var final_score_label:  Label
var best_score_label:   Label
var diff_best_label:    Label
var recent_label:       Label
var daily_label:        Label
var mission_label:      Label
var stats_label:        Label

var compare_label:      Label
var breakdown_label:    Label
var result_basket:      TextureRect
var best_trophy:        TextureRect
var result_blocker:     ColorRect
var result_header:      VBoxContainer
var result_middle:      VBoxContainer
var result_footer:      VBoxContainer
var sum_chip:           SumChip

var gm:     Node
var field:  Node
var ad_mgr: Node


# 전면광고가 닫히길 기다리는 이유 ("" = 기다리지 않음)
var _ad_wait: String = ""          # "result" | "title"
var _hint_used: bool = false
var _leaving:   bool = false   # 결과 버튼 중복 입력 방지 (씬 전환 예약 후)

func _ready() -> void:
	gm = get_node("../GameManager")
	field = get_node("../Field")
	gm.score_changed.connect(_on_score_changed)
	gm.score_popup.connect(_on_score_popup)
	gm.time_updated.connect(_on_time_updated)
	gm.game_over.connect(_on_game_over)
	gm.difficulty_changed.connect(_on_difficulty_changed)
	gm.started.connect(_on_game_started)

	_build_difficulty_label()
	_build_score_label()
	_build_settings_button()
	_build_timer_bar()
	_build_tutorial_label()
	_build_hint_button()
	_build_game_over_panel()

	# GameManager._ready에서 이미 difficulty_changed가 발생했을 수 있으므로 현재 값으로 초기화
	if gm.current_difficulty > 0:
		_on_difficulty_changed(gm.current_difficulty)

	# AdManager AutoLoad 연결
	ad_mgr = get_node_or_null("/root/AdManager")
	if ad_mgr:
		ad_mgr.interstitial_dismissed.connect(_on_interstitial_dismissed)
		ad_mgr.rewarded_availability_changed.connect(_on_rewarded_availability_changed)
		ad_mgr.rewarded_earned.connect(_on_rewarded_earned)
		ad_mgr.rewarded_closed.connect(_on_rewarded_closed)

	sum_chip = SumChip.new()
	add_child(sum_chip)
	field.selection_changed.connect(_on_selection_changed)
	field.selection_cleared.connect(sum_chip.hide_chip)

## Main._ready() 에서 gm.start_game() 직후 호출 — 시작 상태에 맞춰 HUD 표시
func on_game_started() -> void:
	tutorial_label.visible = gm.tutorial_active and gm.state != gm.State.OVER
	_refresh_hint_button()

func _on_selection_changed(total: int, count: int, screen_pos: Vector2) -> void:
	sum_chip.show_sum(total, count, screen_pos, SumChip.safe_rect_for(get_viewport()))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_reposition_difficulty_label()
		_reposition_score_label()
		_reposition_timer_bar()
		_reposition_game_over_panel()
		_reposition_settings_button()
		_reposition_tutorial_label()

# ──────────────────────────────────────────────
#  빌드 함수
# ──────────────────────────────────────────────
## 보드 난이도 별 5개 (star.png, 빈 별은 반투명)
func _build_difficulty_label() -> void:
	difficulty_stars = HBoxContainer.new()
	difficulty_stars.add_theme_constant_override("separation", 2)
	difficulty_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star := UiIcons.tex("star")
	for i in 5:
		var s := TextureRect.new()
		s.texture = star
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		s.custom_minimum_size = Vector2(22, 22)
		s.modulate.a = STAR_OFF_ALPHA
		difficulty_stars.add_child(s)
	add_child(difficulty_stars)
	_reposition_difficulty_label()

func _reposition_difficulty_label() -> void:
	if difficulty_stars == null:
		return
	# 좌상단 고정 — 게임판 가림을 최소화
	difficulty_stars.position = Vector2(12, 19)   # 상단 HUD 중심선 y=30 (설정 버튼 8~52)

func _build_score_label() -> void:
	score_label = Label.new()
	score_label.text = _score_text(0)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 24)
	score_label.add_theme_color_override("font_color", Color.WHITE)
	add_child(score_label)
	_reposition_score_label()

func _reposition_score_label() -> void:
	if score_label == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	score_label.size = Vector2(screen_size.x, 40)
	# 상단 중앙 — 과거 난이도 라벨이 있던 자리 (게임판 가림을 줄이기 위해 한 줄로 통합)
	score_label.position = Vector2(0, 10)   # 상단 HUD 중심선 y=30

## 모드 태그 + 점수: "[연습] 점수: 12"
func _score_text(score: int) -> String:
	var tag := ""
	match GameSession.mode:
		GameSession.Mode.DAILY:    tag = "[" + tr("DAILY_BUTTON") + "] "
		GameSession.Mode.PRACTICE: tag = "[" + tr("PRACTICE_LABEL") + "] "
	return tag + tr("SCORE_LABEL") + ": " + str(score)

func _build_settings_button() -> void:
	settings_btn = Button.new()
	settings_btn.custom_minimum_size = Vector2(44, 44)
	UiIcons.apply_icon_only(settings_btn, "settings", 28)
	settings_btn.pressed.connect(_on_settings_pressed)
	add_child(settings_btn)
	_reposition_settings_button()

func _reposition_settings_button() -> void:
	if settings_btn == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	settings_btn.position = Vector2(screen_size.x - 54, 8)

func _build_tutorial_label() -> void:
	tutorial_label = Label.new()
	tutorial_label.text = tr("TUTORIAL_HINT")
	tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_label.add_theme_font_size_override("font_size", 18)
	tutorial_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.5))
	tutorial_label.add_theme_color_override("font_outline_color", Color.BLACK)
	tutorial_label.add_theme_constant_override("outline_size", 5)
	tutorial_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_label.visible = false
	add_child(tutorial_label)
	_reposition_tutorial_label()

func _reposition_tutorial_label() -> void:
	if tutorial_label == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	tutorial_label.size = Vector2(screen_size.x - 240, 30)
	tutorial_label.position = Vector2(120, 40)

## 연습 모드 전용: 보상형 광고를 보고 남은 조합 하나를 강조 (판당 1회)
func _build_hint_button() -> void:
	hint_btn = Button.new()
	hint_btn.text = tr("HINT_BUTTON")
	hint_btn.custom_minimum_size = Vector2(0, 36)
	hint_btn.add_theme_font_size_override("font_size", 15)
	UiIcons.apply(hint_btn, "hint", 22)
	hint_btn.position = Vector2(10, 44)
	hint_btn.pressed.connect(_on_hint_pressed)
	hint_btn.visible = false
	add_child(hint_btn)

func _refresh_hint_button() -> void:
	if hint_btn == null:
		return
	hint_btn.visible = (
		GameSession.mode == GameSession.Mode.PRACTICE
		and not _hint_used
		and gm.accepts_input()
		and ad_mgr != null and ad_mgr.is_rewarded_available()
	)

func _build_timer_bar() -> void:
	timer_bar = ProgressBar.new()
	timer_bar.min_value = 0.0
	timer_bar.max_value = 1.0
	timer_bar.value = 1.0
	timer_bar.show_percentage = false
	timer_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.15, 0.15, 0.15, 1.0)
	bg_style.set_border_width_all(2)
	bg_style.border_color = Color.BLACK
	bg_style.set_corner_radius_all(4)
	timer_bar.add_theme_stylebox_override("background", bg_style)

	fill_style = StyleBoxFlat.new()
	fill_style.bg_color = Color(0.0, 0.85, 0.2, 1.0)
	fill_style.set_border_width_all(2)
	fill_style.border_color = Color.BLACK
	fill_style.set_corner_radius_all(4)
	timer_bar.add_theme_stylebox_override("fill", fill_style)
	timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 보드 여백에서 시작한 드래그를 가로채지 않음

	add_child(timer_bar)

	# 남은 시간 m:ss — 막대와 같은 time_updated 로 갱신되어 정지 시 함께 멈춤
	timer_text = Label.new()
	timer_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	timer_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_text.add_theme_font_size_override("font_size", 18)
	timer_text.add_theme_color_override("font_color", Color.WHITE)
	timer_text.add_theme_color_override("font_outline_color", Color.BLACK)
	timer_text.add_theme_constant_override("outline_size", 4)
	timer_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_text.size = Vector2(48, 24)
	add_child(timer_text)

	timer_icon = TextureRect.new()
	timer_icon.texture = UiIcons.tex("timer")
	timer_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	timer_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	timer_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_icon.size = Vector2(24, 24)
	add_child(timer_icon)
	_reposition_timer_bar()

## 우측 세로 바 + 위에 타이머 아이콘. 설정 버튼(y 8~52) 아래부터 시작
func _reposition_timer_bar() -> void:
	if timer_bar == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	var bar_width  := 16.0
	var top        := 88.0
	var bar_height := screen_size.y * 0.9 - top
	timer_bar.custom_minimum_size = Vector2(bar_width, bar_height)
	timer_bar.size = Vector2(bar_width, bar_height)
	timer_bar.position = Vector2(screen_size.x - bar_width - 8.0, top)
	timer_icon.position = Vector2(timer_bar.position.x - 4.0, top - 28.0)
	timer_text.position = Vector2(timer_icon.position.x - 52.0, top - 28.0)   # 아이콘 왼쪽, 같은 줄

func _make_label(font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl

## variation: 공통 Theme(assets/ui_theme.tres)의 PrimaryButton / LowButton. 아이콘 스타일 복제 전에 지정.
func _make_button(text: String, handler: Callable, icon_name: String = "", variation: StringName = &"") -> Button:
	var btn := Button.new()
	btn.theme_type_variation = variation
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 44)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(handler)
	if icon_name != "":
		UiIcons.apply(btn, icon_name)
	return btn

func _build_game_over_panel() -> void:
	# 결과창 뒤 전체 화면 차단층 — 결과·광고 대기 중 HUD/보드 터치를 막음
	result_blocker = ColorRect.new()
	result_blocker.color = Color(0, 0, 0, 0.45)
	result_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	result_blocker.visible = false
	add_child(result_blocker)

	game_over_panel = Panel.new()

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.08, 0.08, 0.93)
	panel_style.set_border_width_all(2)
	panel_style.border_color = Color(0.55, 0.55, 0.55)
	panel_style.set_corner_radius_all(10)
	game_over_panel.add_theme_stylebox_override("panel", panel_style)

	# 상단(종료 사유·최종 점수) / 가운데 스크롤(기록·미션·통계) / 하단(다음 행동) 고정
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left   =  20
	root.offset_right  = -20
	root.offset_top    =  RESULT_PAD_Y
	root.offset_bottom = -RESULT_PAD_Y
	root.add_theme_constant_override("separation", RESULT_SEP)
	game_over_panel.add_child(root)

	result_header = VBoxContainer.new()
	result_header.add_theme_constant_override("separation", 4)
	root.add_child(result_header)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	result_middle = VBoxContainer.new()
	result_middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_middle.add_theme_constant_override("separation", 6)
	scroll.add_child(result_middle)

	result_footer = VBoxContainer.new()
	result_footer.add_theme_constant_override("separation", 8)
	root.add_child(result_footer)

	end_title_label   = _make_label(28, Color.WHITE)
	final_score_label = _make_label(24, Color(1.0, 0.9, 0.2))
	breakdown_label   = _make_label(15, Color(0.85, 0.85, 0.85))
	compare_label     = _make_label(17, Color(1.0, 0.949, 0.804))
	best_score_label  = _make_label(17, Color(0.7, 0.9, 1.0))
	diff_best_label   = _make_label(15, Color(1.0, 0.85, 0.25))
	recent_label      = _make_label(15, Color(0.75, 0.75, 0.75))
	daily_label       = _make_label(15, Color(0.6, 1.0, 0.7))
	mission_label     = _make_label(15, Color(1.0, 0.75, 0.9))
	stats_label       = _make_label(14, Color(0.75, 0.75, 0.75))
	# 종료 제목 + 수확 바구니 (종료 사유와 무관한 장식 — 공간이 모자라면 가장 먼저 숨김)
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 10)
	result_basket = TextureRect.new()
	result_basket.texture = BASKET_TEX
	result_basket.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result_basket.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result_basket.custom_minimum_size = Vector2(64, 64)
	title_row.add_child(result_basket)
	end_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF   # HBox 안에서 폭이 0으로 접히지 않게
	title_row.add_child(end_title_label)
	result_header.add_child(title_row)
	for node in [final_score_label, breakdown_label, compare_label]:
		result_header.add_child(node)

	# 최고 기록 줄: 트로피 + 문구 (연습 모드에선 트로피 숨김)
	var best_row := HBoxContainer.new()
	best_row.alignment = BoxContainer.ALIGNMENT_CENTER
	best_row.add_theme_constant_override("separation", 6)
	best_trophy = TextureRect.new()
	best_trophy.texture = UiIcons.tex("trophy")
	best_trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	best_trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	best_trophy.custom_minimum_size = Vector2(22, 22)
	best_row.add_child(best_trophy)
	best_score_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	best_row.add_child(best_score_label)

	for node in [best_row, diff_best_label, recent_label, daily_label, mission_label]:
		result_middle.add_child(node)
	result_middle.add_child(HSeparator.new())
	result_middle.add_child(stats_label)

	# 다음 행동 — 방금 끝난 모드에 따라 주/보조 순서 (기획서 2장 "결과 버튼의 의미")
	#   일반 → 새 게임 / 같은 판 연습,  일일 → 같은 판 연습 / 새 게임,  연습 → 같은 판 다시 연습 / 새 게임
	var new_first := GameSession.mode == GameSession.Mode.NORMAL
	var replay_key := "REPLAY_AGAIN_BUTTON" if GameSession.mode == GameSession.Mode.PRACTICE else "REPLAY_BUTTON"
	var new_btn := _make_button(tr("NEW_GAME_BUTTON"), _on_restart_pressed, "berry",
		&"PrimaryButton" if new_first else &"")
	var replay_btn := _make_button(tr(replay_key), _on_replay_pressed, "replay",
		&"" if new_first else &"PrimaryButton")
	for btn in ([new_btn, replay_btn] if new_first else [replay_btn, new_btn]):
		result_footer.add_child(btn)
	result_footer.add_child(_make_button(tr("TITLE_BUTTON"), _on_title_pressed, "home", &"LowButton"))

	add_child(game_over_panel)
	game_over_panel.visible = false
	_reposition_game_over_panel()

func _reposition_game_over_panel() -> void:
	if game_over_panel == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	result_blocker.position = Vector2.ZERO
	result_blocker.size = screen_size
	var max_h := screen_size.y - 20.0
	# 높이는 내용(보이는 줄)에 맞춤. 화면이 낮으면 장식 바구니부터 숨기고, 그래도 넘치면 가운데만 스크롤
	# 숨겨져 있던 줄바꿈 라벨은 폭이 0 이라 높이가 크게 잡힘 → 측정 전에 실제 폭을 넣어 둠
	for box in [result_header, result_middle]:
		for c in box.get_children():
			if c is Label:
				c.size.x = RESULT_W - 40.0
	result_basket.visible = true
	var content_h := _result_content_h()
	if content_h > max_h:
		result_basket.visible = false
		content_h = _result_content_h()
	var panel_size := Vector2(RESULT_W, minf(content_h, max_h))
	game_over_panel.size = panel_size
	game_over_panel.position = (screen_size - panel_size) / 2.0

func _result_content_h() -> float:
	return result_header.get_combined_minimum_size().y + result_middle.get_combined_minimum_size().y \
		+ result_footer.get_combined_minimum_size().y + RESULT_SEP * 2 + RESULT_PAD_Y * 2


# ──────────────────────────────────────────────
#  색상 갱신
# ──────────────────────────────────────────────
func _update_bar_color(ratio: float) -> void:
	if fill_style == null:
		return
	if ratio > 0.5:
		fill_style.bg_color = Color(0.0, 0.85, 0.2, 1.0)    # 초록
	elif ratio > 0.25:
		fill_style.bg_color = Color(0.95, 0.8, 0.0, 1.0)    # 노랑
	else:
		fill_style.bg_color = Color(0.9, 0.1, 0.1, 1.0)     # 빨강

# ──────────────────────────────────────────────
#  시그널 핸들러 – GameManager
# ──────────────────────────────────────────────
func _on_score_changed(score: int) -> void:
	if score_label:
		score_label.text = _score_text(score)

func _on_difficulty_changed(level: int) -> void:
	if difficulty_stars == null:
		return
	var lv: int = clamp(level, 1, 5)
	for i in 5:
		difficulty_stars.get_child(i).modulate.a = 1.0 if i < lv else STAR_OFF_ALPHA

func _on_game_started() -> void:
	tutorial_label.visible = false

func _on_score_popup(amount: int, world_pos: Vector2) -> void:
	SumChip.popup(self, "+" + str(amount), world_pos)

func _on_time_updated(remaining: float) -> void:
	var ratio: float = remaining / gm.GAME_TIME
	if timer_bar:
		timer_bar.value = ratio
	_update_bar_color(ratio)
	if timer_text:
		timer_text.text = format_time(remaining)

## 남은 초를 올림한 m:ss (최솟값 0). 120 → 2:00, 11.2 → 0:12, -0.01 → 0:00
static func format_time(remaining: float) -> String:
	var s := maxi(ceili(remaining), 0)
	@warning_ignore("integer_division")
	return "%d:%02d" % [s / 60, s % 60]

func _on_game_over() -> void:
	var r: Dictionary = gm.result
	var ranked: bool = r.get("ranked", false)
	tutorial_label.visible = false
	hint_btn.visible = false
	sum_chip.hide_chip()
	# 종료 확정 즉시 HUD 입력 차단 — 광고 대기·복귀·결과 표시 중 설정/힌트가 열리지 않게
	settings_btn.disabled = true
	hint_btn.disabled = true
	result_blocker.visible = true

	match gm.end_reason:
		gm.EndReason.NO_MOVES: end_title_label.text = tr("END_NO_MOVES")
		gm.EndReason.CLEARED:  end_title_label.text = tr("END_CLEARED")
		_:                     end_title_label.text = tr("GAMEOVER_TITLE")

	final_score_label.text = tr("FINAL_SCORE") + ": " + str(gm.score)
	# 완전 제거 시: 딸기 점수 + 시간 보너스 내역
	breakdown_label.visible = gm.time_bonus > 0
	breakdown_label.text = tr("SCORE_BREAKDOWN") % [gm.score - gm.time_bonus, gm.time_bonus]

	# 연습: 최종 점수 바로 아래에 직전 같은 판과의 차이만 (세션 내에서만)
	compare_label.visible = not ranked and GameSession.compare_seed == GameSession.board_seed \
		and GameSession.compare_score >= 0
	if compare_label.visible:
		var diff: int = gm.score - GameSession.compare_score
		compare_label.text = tr("COMPARE_SAME") if diff == 0 else tr("COMPARE_DIFF") % ("%+d" % diff)

	best_trophy.visible = ranked
	if ranked:
		best_score_label.text = tr("BEST_SCORE") + ": " + str(GameSession.best_score) + ("  NEW!" if r.new_best else "")
	else:
		best_score_label.text = tr("PRACTICE_NOTE")

	var lv: int = gm.current_difficulty
	diff_best_label.visible = ranked and lv >= 1 and lv <= 5
	if diff_best_label.visible:
		diff_best_label.text = (tr("DIFF_BEST") % lv) + ": " + str(GameSession.best_by_diff[lv]) \
			+ ("  NEW!" if r.new_diff_best else "")

	recent_label.visible = ranked and not GameSession.recent.is_empty()   # 연습 화면에선 기록전 목록 숨김
	recent_label.text = tr("RECENT_SCORES") + ": " + " · ".join(PackedStringArray(GameSession.recent.map(func(s): return str(s))))

	daily_label.visible = GameSession.mode == GameSession.Mode.DAILY
	daily_label.text = tr("DAILY_SCORE") + ": " + str(gm.score)

	mission_label.text = GameSession.mission_text()
	if r.get("mission_done", false):
		mission_label.text = "★ " + mission_label.text

	stats_label.text = "%s %d · %s %d · %s %d" % [
		tr("STAT_REMOVED"), gm.strawberries_removed,
		tr("STAT_GROUPS"), gm.groups_cleared,
		tr("STAT_BEST_ONE"), gm.best_single_clear,
	]

	_reposition_game_over_panel()

	# 전면광고가 준비되어 있으면 먼저 표시 → 닫힌 후 게임오버 패널 표시
	if ad_mgr and ad_mgr.show_interstitial():
		_ad_wait = "result"
	else:
		_show_result()

## 결과창 표시 — 광고 없는 경로와 광고 닫힘 경로가 같이 씀. 판마다 한 번
func _show_result() -> void:
	game_over_panel.visible = true
	SoundManager.play_end(&"game_over")

# ──────────────────────────────────────────────
#  시그널 핸들러 – AdManager
# ──────────────────────────────────────────────
func _on_interstitial_dismissed() -> void:
	var reason := _ad_wait
	_ad_wait = ""
	match reason:
		"title":  get_tree().change_scene_to_file("res://scenes/Title.tscn")
		"result": _show_result()

func _on_rewarded_availability_changed(_available: bool) -> void:
	_refresh_hint_button()

func _on_hint_pressed() -> void:
	if _hint_used or ad_mgr == null or gm.state == gm.State.OVER:
		return
	gm.pause_game()
	hint_btn.visible = false
	if not ad_mgr.show_rewarded():
		gm.resume_game()
		_refresh_hint_button()

## 보상을 실제로 받았을 때만 판당 1회 사용 처리 — 표시 실패/중도 닫기는 재시도 가능
func _on_rewarded_earned() -> void:
	_hint_used = true
	_refresh_hint_button()   # 보상 콜백이 닫힘보다 늦게 와도 버튼 숨김
	if gm.state != gm.State.OVER:
		field.show_hint(field.find_valid_move())

func _on_rewarded_closed() -> void:
	gm.resume_game()
	_refresh_hint_button()

# ──────────────────────────────────────────────
#  버튼 핸들러
# ──────────────────────────────────────────────
## 결과 버튼은 한 번만 — 씬 전환이 예약된 뒤의 추가 입력 무시
func _leave() -> bool:
	if _leaving:
		return false
	_leaving = true
	return true

func _on_restart_pressed() -> void:
	if _leave():
		GameSession.start(GameSession.Mode.NORMAL)

func _on_replay_pressed() -> void:
	if _leave():
		GameSession.replay(gm.score)   # 방금 끝낸 최종 점수가 다음 연습의 비교 기준

func _on_restart_from_settings() -> void:
	# 설정창에서 다시 시작 → 광고 없이 즉시 재시작
	GameSession.restart()

func _on_title_pressed() -> void:
	# 게임오버 패널에서 타이틀 이동 → 전면광고 없이 바로 이동
	if _leave():
		get_tree().change_scene_to_file("res://scenes/Title.tscn")

func _on_settings_pressed() -> void:
	if gm.state == gm.State.OVER:   # 종료된 판에서는 설정을 열지 않음 (키보드 활성화 포함)
		return
	gm.pause_game()
	var settings := SETTINGS_SCENE.instantiate()
	get_tree().root.add_child(settings)
	settings.connect("settings_closed", _on_settings_closed)
	settings.connect("quit_to_title", _on_quit_to_title)
	settings.connect("restart_game", _on_restart_from_settings)

func _on_settings_closed() -> void:
	# 종료된 판은 PAUSED 가 아니므로 다시 시작되지 않음
	gm.resume_game()
	_refresh_hint_button()
	if score_label:
		score_label.text = _score_text(gm.score)

func _on_quit_to_title() -> void:
	# 게임 도중 타이틀로 나가기 → 전면광고 표시 후 이동
	gm.pause_game()
	if ad_mgr and ad_mgr.show_interstitial():
		_ad_wait = "title"
	else:
		get_tree().change_scene_to_file("res://scenes/Title.tscn")
