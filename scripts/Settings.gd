extends CanvasLayer

signal settings_closed
signal quit_to_title
signal restart_game

const URL_PRIVACY := "https://parkdoil.github.io/policy/strawberry-game.html#privacy"
const URL_TERMS   := "https://parkdoil.github.io/policy/strawberry-game.html#terms"

var main_panel:       Panel
var lang_panel:       Panel
var sound_btn:        Button
var quit_btn:         Button
var restart_btn:      Button
var _leaderboard_btn: Button
var _achievements_btn: Button
var _privacy_btn:     Button
var _terms_btn:       Button
var _privacy_options_btn: Button

# 패널 내 갱신이 필요한 레이블/버튼 참조
var _title_lbl:    Label
var _lang_btn:     Button
var _back_btn:     Button
var _lang_title:   Label
var _lang_buttons: Array = []

# AppSettings 오토로드 핸들
@onready var _app_settings: Node = get_node_or_null("/root/AppSettings")

func _ready() -> void:
	layer = 10
	_build_overlay()
	_build_main_panel()
	_build_lang_panel()
	lang_panel.visible = false

# ──────────────────────────────────────────────
#  외부에서 인게임 전용 버튼 표시 여부 제어
# ──────────────────────────────────────────────
func set_quit_visible(show: bool) -> void:
	if quit_btn:
		quit_btn.visible = show
	_update_panel_size()

func set_restart_visible(show: bool) -> void:
	if restart_btn:
		restart_btn.visible = show
	_update_panel_size()

# ──────────────────────────────────────────────
#  인게임 버튼 표시 여부에 따라 패널 높이 재계산
# ──────────────────────────────────────────────
func _update_panel_size() -> void:
	if not main_panel:
		return
	# 인게임 버튼 2개가 모두 없고, 광고 개인정보 버튼도 숨겨진 상태의 기본 높이.
	# 각 40-height 버튼은 40 + separation 10 = 50,
	# 각 52-height 버튼은 52 + separation 10 = 62.
	var base_h := 476.0
	if _privacy_options_btn and _privacy_options_btn.visible:
		base_h += 50.0
	if restart_btn and restart_btn.visible:
		base_h += 62.0
	if quit_btn and quit_btn.visible:
		base_h += 62.0
	_center_panel(main_panel, Vector2(420.0, base_h))

# ──────────────────────────────────────────────
#  반투명 오버레이
# ──────────────────────────────────────────────
func _build_overlay() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.65)
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	overlay.size = screen_size
	overlay.position = Vector2.ZERO
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

# ──────────────────────────────────────────────
#  공통 패널 스타일
# ──────────────────────────────────────────────
func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.15, 1.0)
	style.border_width_left   = 2
	style.border_width_right  = 2
	style.border_width_top    = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.45, 0.45, 0.45)
	style.corner_radius_top_left     = 10
	style.corner_radius_top_right    = 10
	style.corner_radius_bottom_left  = 10
	style.corner_radius_bottom_right = 10
	return style

func _center_panel(panel: Panel, size: Vector2) -> void:
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	panel.size = size
	panel.position = (screen_size - size) / 2.0

# ──────────────────────────────────────────────
#  메인 설정 패널
# ──────────────────────────────────────────────
func _build_main_panel() -> void:
	var panel_size := Vector2(420, 600)  # 인게임 기준 최대 크기 (이후 _update_panel_size로 조정됨)
	main_panel = Panel.new()
	main_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_center_panel(main_panel, panel_size)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left   =  20
	vbox.offset_right  = -20
	vbox.offset_top    =  16
	vbox.offset_bottom = -16
	vbox.add_theme_constant_override("separation", 10)
	main_panel.add_child(vbox)

	# 제목 + 닫기
	var title_row := HBoxContainer.new()
	vbox.add_child(title_row)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	title_row.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(38, 38)
	close_btn.pressed.connect(_on_close_pressed)
	title_row.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	# ── Privacy Policy 버튼 ────────────────────
	_privacy_btn = Button.new()
	_privacy_btn.custom_minimum_size = Vector2(0, 40)
	_privacy_btn.add_theme_font_size_override("font_size", 15)
	_privacy_btn.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	_privacy_btn.pressed.connect(_on_privacy_pressed)
	vbox.add_child(_privacy_btn)

	# ── Terms of Service 버튼 ──────────────────
	_terms_btn = Button.new()
	_terms_btn.custom_minimum_size = Vector2(0, 40)
	_terms_btn.add_theme_font_size_override("font_size", 15)
	_terms_btn.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	_terms_btn.pressed.connect(_on_terms_pressed)
	vbox.add_child(_terms_btn)

	# ── 광고 개인정보 설정 (UMP 재진입) ────────
	# 동의가 필요한 지역(EEA/UK/미국 규제 주 등)에서만 버튼이 보이도록
	# AdManager.is_privacy_options_available() 로 가시성을 제어합니다.
	_privacy_options_btn = Button.new()
	_privacy_options_btn.custom_minimum_size = Vector2(0, 40)
	_privacy_options_btn.add_theme_font_size_override("font_size", 15)
	_privacy_options_btn.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	_privacy_options_btn.pressed.connect(_on_privacy_options_pressed)
	vbox.add_child(_privacy_options_btn)
	_refresh_privacy_options_visibility()

	# AdManager 가 지역/상태 변화 시 시그널을 쏘면 즉시 반영
	var _ad_mgr := get_node_or_null("/root/AdManager")
	if _ad_mgr and _ad_mgr.has_signal("privacy_options_availability_changed"):
		_ad_mgr.privacy_options_availability_changed.connect(_on_privacy_options_availability_changed)

	vbox.add_child(HSeparator.new())

	# ── 리더보드 버튼 ──────────────────────────
	_leaderboard_btn = Button.new()
	_leaderboard_btn.custom_minimum_size = Vector2(0, 44)
	_leaderboard_btn.add_theme_font_size_override("font_size", 16)
	_leaderboard_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_leaderboard_btn.pressed.connect(_on_leaderboard_pressed)
	vbox.add_child(_leaderboard_btn)

	# ── 업적 버튼 ─────────────────────────────
	_achievements_btn = Button.new()
	_achievements_btn.custom_minimum_size = Vector2(0, 44)
	_achievements_btn.add_theme_font_size_override("font_size", 16)
	_achievements_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_achievements_btn.pressed.connect(_on_achievements_pressed)
	vbox.add_child(_achievements_btn)

	vbox.add_child(HSeparator.new())

	# ── 사운드 토글 ────────────────────────────
	sound_btn = Button.new()
	sound_btn.custom_minimum_size = Vector2(0, 52)
	sound_btn.add_theme_font_size_override("font_size", 18)
	sound_btn.pressed.connect(_on_sound_toggled)
	vbox.add_child(sound_btn)

	# ── 언어 선택 ──────────────────────────────
	_lang_btn = Button.new()
	_lang_btn.custom_minimum_size = Vector2(0, 52)
	_lang_btn.add_theme_font_size_override("font_size", 18)
	_lang_btn.pressed.connect(_show_lang_panel)
	vbox.add_child(_lang_btn)

	# ── 다시 시작 버튼 (인게임 전용) ───────────
	restart_btn = Button.new()
	restart_btn.custom_minimum_size = Vector2(0, 52)
	restart_btn.add_theme_font_size_override("font_size", 18)
	restart_btn.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	restart_btn.pressed.connect(_on_restart_pressed)
	vbox.add_child(restart_btn)

	# ── 타이틀로 나가기 버튼 (인게임 전용) ─────
	quit_btn = Button.new()
	quit_btn.custom_minimum_size = Vector2(0, 52)
	quit_btn.add_theme_font_size_override("font_size", 18)
	quit_btn.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
	quit_btn.pressed.connect(_on_quit_pressed)
	vbox.add_child(quit_btn)

	add_child(main_panel)
	_refresh_main_texts()
	_update_panel_size()  # 초기 크기 확정 (버튼 기본 visible=true 상태 기준)

# ──────────────────────────────────────────────
#  언어 선택 패널
# ──────────────────────────────────────────────
func _build_lang_panel() -> void:
	var panel_size := Vector2(420, 360)
	lang_panel = Panel.new()
	lang_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_center_panel(lang_panel, panel_size)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left   =  20
	vbox.offset_right  = -20
	vbox.offset_top    =  16
	vbox.offset_bottom = -16
	vbox.add_theme_constant_override("separation", 12)
	lang_panel.add_child(vbox)

	# 제목 행: 뒤로 + 타이틀 + 닫기
	var title_row := HBoxContainer.new()
	vbox.add_child(title_row)

	_back_btn = Button.new()
	_back_btn.custom_minimum_size = Vector2(80, 38)
	_back_btn.pressed.connect(_hide_lang_panel)
	title_row.add_child(_back_btn)

	_lang_title = Label.new()
	_lang_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lang_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lang_title.add_theme_font_size_override("font_size", 20)
	_lang_title.add_theme_color_override("font_color", Color.WHITE)
	title_row.add_child(_lang_title)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(38, 38)
	close_btn.pressed.connect(_on_close_pressed)
	title_row.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	# 언어 버튼 목록
	_lang_buttons.clear()
	var langs: Array = [
		["ko", "LANG_KO"],
		["en", "LANG_EN"],
		["ja", "LANG_JA"],
	]
	for lang in langs:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 52)
		btn.add_theme_font_size_override("font_size", 18)
		var locale: String = lang[0]
		var key:    String = lang[1]
		btn.pressed.connect(func(): _on_lang_selected(locale))
		_lang_buttons.append({"btn": btn, "key": key})
		vbox.add_child(btn)

	add_child(lang_panel)
	_refresh_lang_texts()

# ──────────────────────────────────────────────
#  텍스트 즉시 갱신
# ──────────────────────────────────────────────
func _refresh_main_texts() -> void:
	if _title_lbl:
		_title_lbl.text = tr("SETTINGS_TITLE")
	if sound_btn:
		var is_on: bool = _app_settings.sound_on if _app_settings else true
		sound_btn.text = tr("SOUND_BUTTON_ON") if is_on else tr("SOUND_BUTTON_OFF")
	if _lang_btn:
		_lang_btn.text = tr("LANGUAGE_BUTTON")
	if _privacy_btn:
		_privacy_btn.text = tr("PRIVACY_BUTTON")
	if _terms_btn:
		_terms_btn.text = tr("TERMS_BUTTON")
	if _privacy_options_btn:
		_privacy_options_btn.text = tr("PRIVACY_OPTIONS_BUTTON")
	if _leaderboard_btn:
		_leaderboard_btn.text = tr("LEADERBOARD_BUTTON")
	if _achievements_btn:
		_achievements_btn.text = tr("ACHIEVEMENTS_BUTTON")
	if restart_btn:
		restart_btn.text = tr("RESTART_BUTTON")
	if quit_btn:
		quit_btn.text = tr("QUIT_BUTTON")

func _refresh_lang_texts() -> void:
	if _back_btn:
		_back_btn.text = tr("BACK_BUTTON")
	if _lang_title:
		_lang_title.text = tr("LANGUAGE_SELECT")
	for item in _lang_buttons:
		(item["btn"] as Button).text = tr(item["key"])

# ──────────────────────────────────────────────
#  패널 전환
# ──────────────────────────────────────────────
func _show_lang_panel() -> void:
	main_panel.visible = false
	lang_panel.visible = true

func _hide_lang_panel() -> void:
	lang_panel.visible = false
	main_panel.visible = true

# ──────────────────────────────────────────────
#  이벤트 핸들러
# ──────────────────────────────────────────────
func _on_sound_toggled() -> void:
	if _app_settings == null:
		return
	_app_settings.set_sound(not _app_settings.sound_on)
	if sound_btn:
		sound_btn.text = tr("SOUND_BUTTON_ON") if _app_settings.sound_on else tr("SOUND_BUTTON_OFF")

func _on_lang_selected(locale: String) -> void:
	if _app_settings:
		_app_settings.set_locale(locale)
	else:
		TranslationServer.set_locale(locale)
	_refresh_main_texts()
	_refresh_lang_texts()
	_hide_lang_panel()

func _on_restart_pressed() -> void:
	emit_signal("restart_game")
	queue_free()

func _on_quit_pressed() -> void:
	emit_signal("quit_to_title")
	queue_free()

func _on_close_pressed() -> void:
	emit_signal("settings_closed")
	queue_free()

func _on_privacy_pressed() -> void:
	OS.shell_open(URL_PRIVACY)

func _on_terms_pressed() -> void:
	OS.shell_open(URL_TERMS)

func _on_privacy_options_pressed() -> void:
	var ad_mgr := get_node_or_null("/root/AdManager")
	if ad_mgr and ad_mgr.has_method("show_privacy_options_form"):
		ad_mgr.show_privacy_options_form()

func _refresh_privacy_options_visibility() -> void:
	if _privacy_options_btn == null:
		return
	var ad_mgr := get_node_or_null("/root/AdManager")
	var available: bool = false
	if ad_mgr and ad_mgr.has_method("is_privacy_options_available"):
		available = ad_mgr.is_privacy_options_available()
	_privacy_options_btn.visible = available
	_update_panel_size()

func _on_privacy_options_availability_changed(_available: bool) -> void:
	_refresh_privacy_options_visibility()

func _on_leaderboard_pressed() -> void:
	var gpgs := get_node_or_null("/root/GPGSManager")
	if gpgs:
		gpgs.show_leaderboard()

func _on_achievements_pressed() -> void:
	var gpgs := get_node_or_null("/root/GPGSManager")
	if gpgs:
		gpgs.show_achievements()
