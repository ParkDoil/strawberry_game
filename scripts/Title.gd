extends Node2D

const SETTINGS_SCENE := preload("res://scenes/Settings.tscn")
const LESSON_SCENE   := preload("res://scenes/Lesson.tscn")
const TITLE_ART      := preload("res://assets/title_harvest.webp")
const UiIcons        := preload("res://scripts/UiIcons.gd")
const BG_COLOR := Color(0x23 / 255.0, 0x3c / 255.0, 0x3a / 255.0)   # 짙은 청록 #233C3A (image-production-plan)

var title_lbl:    Label
var sub_lbl:      Label
var start_btn:    Button
var daily_btn:    Button
var daily_note:   Label
var puzzle_btn:   Button
var rules_btn:    Button
var settings_btn: Button
var info_lbl:     Label
var _daily_shown_played: bool = false
var ui_root:      Control

func _ready() -> void:
	GameSession.clear_compare()   # 타이틀로 오면 같은 판 비교 기준 초기화
	SoundManager.clear_round()
	SoundManager.stop_bgm()   # 게임 도중 나와도 BGM 정지 — 타이틀·퍼즐은 BGM 없음
	_apply_background()
	_build_ui()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_apply_background()
		_resize_ui()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_refresh_ui()   # 백그라운드에 있는 동안 날짜가 바뀌었을 수 있음

# ──────────────────────────────────────────────
#  배경 (단색 #1E2A3A)
# ──────────────────────────────────────────────
func _apply_background() -> void:
	var bg = get_node_or_null("Background")
	if not (bg is ColorRect):
		if bg:
			bg.queue_free()
		bg = ColorRect.new()
		bg.name = "Background"
		bg.z_index = -10
		add_child(bg)
		move_child(bg, 0)
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	(bg as ColorRect).color        = BG_COLOR
	(bg as ColorRect).size         = screen_size
	(bg as ColorRect).position     = Vector2.ZERO
	(bg as ColorRect).mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 수확 작업대 그림 — 화면을 덮도록 중앙 기준 확대 (가장자리 잘림 허용, 가운데는 빈 면)
	var art := get_node_or_null("BackgroundArt") as TextureRect
	if art == null:
		art = TextureRect.new()
		art.name = "BackgroundArt"
		art.texture = TITLE_ART
		art.expand_mode  = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.z_index = -9
		add_child(art)
		move_child(art, 1)
	art.position = Vector2.ZERO
	art.size     = screen_size

# ──────────────────────────────────────────────
#  UI 빌드 (코드로 전체 생성)
# ──────────────────────────────────────────────
func _build_ui() -> void:
	# 기존 UI 루트가 있으면 제거
	var old := get_node_or_null("UIRoot")
	if old:
		old.queue_free()

	# 전체 화면을 덮는 Control (Node2D 자식이므로 크기 명시 필요)
	ui_root = Control.new()
	ui_root.name = "UIRoot"
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui_root)
	_resize_ui()

	# 화면 중앙 정렬
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.custom_minimum_size = Vector2(500, 0)
	center.add_child(vbox)

	# 게임 타이틀
	title_lbl = Label.new()
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 52)
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title_lbl)

	# 부제목
	sub_lbl = Label.new()
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 18)
	sub_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	vbox.add_child(sub_lbl)

	# 여백
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(spacer)

	# 게임 시작 버튼
	start_btn = Button.new()
	start_btn.custom_minimum_size = Vector2(0, 56)
	start_btn.theme_type_variation = &"PrimaryButton"   # 기본 행동 — 크림 채움
	start_btn.add_theme_font_size_override("font_size", 22)
	start_btn.pressed.connect(_on_start_pressed)
	UiIcons.apply(start_btn, "berry", 30)
	vbox.add_child(start_btn)

	# 오늘의 퍼즐 (모두 같은 보드, 하루 첫 도전만 기록)
	daily_btn = Button.new()
	daily_btn.custom_minimum_size = Vector2(0, 48)
	daily_btn.add_theme_font_size_override("font_size", 20)
	daily_btn.pressed.connect(_on_daily_pressed)
	UiIcons.apply(daily_btn, "daily", 30)
	vbox.add_child(daily_btn)

	# 첫 도전 전 안내 — 시작하면 기회가 소모됨을 미리 알림 (확인창 없음)
	daily_note = Label.new()
	daily_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	daily_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	daily_note.add_theme_font_size_override("font_size", 14)
	daily_note.add_theme_color_override("font_color", Color(1.0, 0.949, 0.804))
	vbox.add_child(daily_note)

	# 수확 퍼즐 (고정 문제, 기록·미션과 무관)
	puzzle_btn = Button.new()
	puzzle_btn.custom_minimum_size = Vector2(0, 48)
	puzzle_btn.add_theme_font_size_override("font_size", 20)
	puzzle_btn.pressed.connect(_on_puzzle_pressed)
	UiIcons.apply(puzzle_btn, "hint", 30)
	vbox.add_child(puzzle_btn)

	# 규칙 보기 · 설정은 한 줄에 — 하단 배너와 겹치지 않게 전체 높이를 유지
	var low_row := HBoxContainer.new()
	low_row.add_theme_constant_override("separation", 12)
	vbox.add_child(low_row)

	# 규칙 보기 (빈칸 활용 미니 레슨)
	rules_btn = Button.new()
	rules_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_btn.custom_minimum_size = Vector2(0, 44)
	rules_btn.theme_type_variation = &"LowButton"
	rules_btn.add_theme_font_size_override("font_size", 18)
	rules_btn.pressed.connect(_on_rules_pressed)
	UiIcons.apply(rules_btn, "rules", 30)
	low_row.add_child(rules_btn)

	# 설정 버튼
	settings_btn = Button.new()
	settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_btn.custom_minimum_size = Vector2(0, 44)
	settings_btn.theme_type_variation = &"LowButton"
	settings_btn.add_theme_font_size_override("font_size", 18)
	settings_btn.pressed.connect(_on_settings_pressed)
	UiIcons.apply(settings_btn, "settings", 30)
	low_row.add_child(settings_btn)

	# 최고 기록 + 이번 주 미션
	info_lbl = Label.new()
	info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 16)
	info_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	vbox.add_child(info_lbl)

	_refresh_ui()

func _resize_ui() -> void:
	if ui_root == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	ui_root.position = Vector2.ZERO
	ui_root.size     = screen_size

# ──────────────────────────────────────────────
#  번역 텍스트 갱신
# ──────────────────────────────────────────────
func _refresh_ui() -> void:
	if title_lbl:
		title_lbl.text = tr("TITLE_LABEL")
	if sub_lbl:
		sub_lbl.text = tr("SUBTITLE_LABEL")
	if start_btn:
		start_btn.text = tr("START_BUTTON")
	if settings_btn:
		settings_btn.text = tr("SETTINGS_TITLE")
	if rules_btn:
		rules_btn.text = tr("RULES_BUTTON")
	if puzzle_btn:
		puzzle_btn.text = tr("PUZZLE_MODE")
	if daily_btn:
		# 미입장 / 완료(0점 포함) / 입장 후 미완료(daily_score == -1)
		_daily_shown_played = GameSession.is_daily_played()
		if not _daily_shown_played:
			daily_btn.text = tr("DAILY_BUTTON")
		elif GameSession.daily_score >= 0:
			daily_btn.text = tr("DAILY_PRACTICE_SCORE") % GameSession.daily_score
		else:
			daily_btn.text = tr("DAILY_PRACTICE_INCOMPLETE")
		daily_note.text    = tr("DAILY_NOTE")
		daily_note.visible = not _daily_shown_played
	if info_lbl:
		info_lbl.text = tr("BEST_SCORE") + ": " + str(GameSession.best_score) + "\n" + GameSession.mission_text()

# ──────────────────────────────────────────────
#  버튼 핸들러
# ──────────────────────────────────────────────
func _on_start_pressed() -> void:
	GameSession.start(GameSession.Mode.NORMAL)

func _on_daily_pressed() -> void:
	# 타이틀을 띄운 채 자정을 넘긴 경우: 버튼 문구(연습)와 실제 동작(새 날 기록 판)이 어긋나지 않게 먼저 갱신
	if _daily_shown_played != GameSession.is_daily_played():
		_refresh_ui()
		return
	# 처음 하는 사용자의 기록판 입장: 레슨을 먼저 띄우고 "기록판 시작"으로 바로 넘어갈 수 있게.
	# 레슨만 보고 닫으면 기회는 남음 (실제 기록판 시작 시 GameSession.start 에서 소모)
	if not GameSession.tutorial_done and not GameSession.is_daily_played():
		var lesson := LESSON_SCENE.instantiate()
		lesson.on_start = GameSession.start_daily
		get_tree().root.add_child(lesson)
		return
	GameSession.start_daily()

func _on_puzzle_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/Puzzle.tscn")

func _on_rules_pressed() -> void:
	get_tree().root.add_child(LESSON_SCENE.instantiate())

func _on_settings_pressed() -> void:
	var settings := SETTINGS_SCENE.instantiate()
	get_tree().root.add_child(settings)
	settings.set_quit_visible(false)    # 타이틀에서는 나가기 버튼 숨김
	settings.set_restart_visible(false) # 타이틀에서는 다시 시작 버튼 숨김
	settings.connect("settings_closed", _on_settings_closed)

func _on_settings_closed() -> void:
	_refresh_ui()
