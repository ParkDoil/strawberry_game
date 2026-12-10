extends Node2D

const SETTINGS_SCENE := preload("res://scenes/Settings.tscn")
const BG_COLOR := Color(0x1e / 255.0, 0x2a / 255.0, 0x3a / 255.0)

var title_lbl:    Label
var sub_lbl:      Label
var start_btn:    Button
var daily_btn:    Button
var settings_btn: Button
var info_lbl:     Label
var _daily_shown_played: bool = false
var ui_root:      Control

func _ready() -> void:
	_apply_background()
	_build_ui()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_apply_background()
		_resize_ui()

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
	vbox.add_theme_constant_override("separation", 20)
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
	spacer.custom_minimum_size = Vector2(0, 24)
	vbox.add_child(spacer)

	# 게임 시작 버튼
	start_btn = Button.new()
	start_btn.custom_minimum_size = Vector2(0, 64)
	start_btn.add_theme_font_size_override("font_size", 22)
	start_btn.pressed.connect(_on_start_pressed)
	vbox.add_child(start_btn)

	# 오늘의 퍼즐 (모두 같은 보드, 하루 첫 도전만 기록)
	daily_btn = Button.new()
	daily_btn.custom_minimum_size = Vector2(0, 56)
	daily_btn.add_theme_font_size_override("font_size", 20)
	daily_btn.pressed.connect(_on_daily_pressed)
	vbox.add_child(daily_btn)

	# 설정 버튼
	settings_btn = Button.new()
	settings_btn.custom_minimum_size = Vector2(0, 56)
	settings_btn.add_theme_font_size_override("font_size", 20)
	settings_btn.pressed.connect(_on_settings_pressed)
	vbox.add_child(settings_btn)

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
		settings_btn.text = "⚙  " + tr("SETTINGS_TITLE")
	if daily_btn:
		_daily_shown_played = GameSession.is_daily_played()
		if _daily_shown_played:
			daily_btn.text = tr("DAILY_PRACTICE_BUTTON")
			if GameSession.daily_score >= 0:
				daily_btn.text += "  ·  " + str(GameSession.daily_score)
		else:
			daily_btn.text = tr("DAILY_BUTTON")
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
	GameSession.start_daily()

func _on_settings_pressed() -> void:
	var settings := SETTINGS_SCENE.instantiate()
	get_tree().root.add_child(settings)
	settings.set_quit_visible(false)    # 타이틀에서는 나가기 버튼 숨김
	settings.set_restart_visible(false) # 타이틀에서는 다시 시작 버튼 숨김
	settings.connect("settings_closed", _on_settings_closed)

func _on_settings_closed() -> void:
	_refresh_ui()
